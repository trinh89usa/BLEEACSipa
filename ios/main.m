#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import <CoreBluetooth/CoreBluetooth.h>
#import <objc/runtime.h>
#import <objc/message.h>
#include <dlfcn.h>

// ============================================================================
// BLE Continuity / Nearby Recovery Parser (ported from nearby_probe.m)
// ============================================================================

static NSDictionary *RecoveryFieldsFromData(NSData *data) {
    if (!data || data.length < 2) return nil;
    const uint8_t *b = (const uint8_t *)data.bytes;
    if (b[0] != 0x4c || b[1] != 0x00) return nil;
    NSDictionary *match = nil;
    for (NSUInteger pos = 2; pos < data.length; ) {
        if (data.length - pos < 2) return nil;
        uint8_t type = b[pos++];
        uint8_t length = b[pos++];
        if (length > data.length - pos) return nil;
        if (type == 0x0f && length >= 3 && b[pos + 1] == 0x25) {
            if ((b[pos] & 0x80) && length < 5) return nil;
            match = @{
                @"nearbyActionType": @37,
                @"nearbyActionFlags": @(b[pos]),
                @"nearbyActionLength": @(length)
            };
        }
        pos += length;
    }
    return match;
}

// ============================================================================
// SetupKit EACS Runtime Bridge (ported from nearby_eacs.m)
// ============================================================================

static id gClient = nil;
static Class gBaseClass = Nil;
static BOOL gDone = YES;
static BOOL gPrompted = NO;
static unsigned gStepCount = 0;
static BOOL gAuthProbe = NO;
static BOOL gEacsMode = NO;
static BOOL gEacsSent = NO;
static BOOL gConfigValidated = NO;
static BOOL gEventRegistered = NO;
static NSString *gPendingPin = nil;
static void (^gLogCallback)(NSString *msg) = nil;
static void (^gStateCallback)(BOOL running) = nil;

static void EmitLog(NSString *msg) {
    if (!msg) return;
    dispatch_async(dispatch_get_main_queue(), ^{
        if (gLogCallback) gLogCallback(msg);
    });
}

static void SetRunningState(BOOL running) {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (gStateCallback) gStateCallback(running);
    });
}

static BOOL ReviewedConfig(id config) {
    return [config isKindOfClass:[NSDictionary class]]
        && [config[@"NeRDIntent"] isEqual:@"NeRDIntentRecoveryMenu"]
        && [config[@"NeRDSupportsMessaging"] isEqual:@YES]
        && [config[@"NeRDSupportsOOBMessaging"] isEqual:@YES]
        && [config[@"NeRDVersionKey"] isEqual:@2]
        && [config[@"NeRDSupportsEACS"] isEqual:@NO];
}

static BOOL AllowedMessage(id eventID, id message) {
    return [eventID isEqual:@"osrEventID"]
        && [message isEqual:@{@"NeRDCommand": @"NeRDCommandEACS"}];
}

static void CallObj(id o, NSString *s, id v) {
    ((void (*)(id, SEL, id))objc_msgSend)(o, NSSelectorFromString(s), v);
}
static void CallInt(id o, NSString *s, int v) {
    ((void (*)(id, SEL, int))objc_msgSend)(o, NSSelectorFromString(s), v);
}
static void CallBool(id o, NSString *s, BOOL v) {
    ((void (*)(id, SEL, BOOL))objc_msgSend)(o, NSSelectorFromString(s), v);
}
static id CallGet(id o, NSString *s) {
    return ((id (*)(id, SEL))objc_msgSend)(o, NSSelectorFromString(s));
}

static void FinishSession(NSString *reason) {
    if (gDone) return;
    gDone = YES;
    EmitLog([NSString stringWithFormat:@"[SESSION] %@\n", reason ?: @"Finished."]);
    if (gClient) {
        ((void (*)(id, SEL))objc_msgSend)(gClient, NSSelectorFromString(@"invalidate"));
        gClient = nil;
    }
    gPendingPin = nil;
    SetRunningState(NO);
}

static void OnlyBasicStep(id self, SEL sel, id step) {
    if (gDone) return;
    if (![NSStringFromClass([step class]) isEqualToString:@"SKStepBasicConfigClient"] || ++gStepCount != 1) {
        FinishSession(@"Rejected unexpected/additional setup step; aborted before transport activation.");
        return;
    }
    struct objc_super superInfo = { self, gBaseClass };
    ((void (*)(struct objc_super *, SEL, id))objc_msgSendSuper)(&superInfo, sel, step);
}

static void GuardedBusinessEvent(id self, SEL sel, id eventID, id message, id options, id completion) {
    if (gDone || !gEacsMode || !gConfigValidated || !gEventRegistered || gEacsSent || !AllowedMessage(eventID, message)) {
        FinishSession(@"Blocked unexpected or repeated application command.");
        return;
    }
    gEacsSent = YES;
    EmitLog(@"[EACS] Submitting ONE experimental EACS command. No retry or recovery fallback.\n");
    struct objc_super info = { self, gBaseClass };
    ((void (*)(struct objc_super *, SEL, id, id, id, id))objc_msgSendSuper)(&info, sel, eventID, message, options, completion);
}

static void SendEACSIfReady(void) {
    if (gDone || !gEacsMode || !gConfigValidated || !gEventRegistered || gEacsSent) return;
    void (^completion)(NSError *) = ^(NSError *error) {
        if (error) {
            FinishSession([NSString stringWithFormat:@"EACS transport error (%@ %ld): outcome uncertain; do NOT retry automatically.", error.domain, (long)error.code]);
        } else {
            EmitLog(@"[EACS] Transport accepted; waiting for device status (not proof of erase yet).\n");
        }
    };
    ((void (*)(id, SEL, id, id, id, id))objc_msgSend)(
        gClient,
        NSSelectorFromString(@"sendEventID:eventMessage:options:completionHandler:"),
        @"osrEventID",
        @{@"NeRDCommand": @"NeRDCommandEACS"},
        nil,
        completion
    );
}

static BOOL GuardedRunSteps(id self, SEL sel) {
    if (gAuthProbe) {
        FinishSession(@"Authentication-only probe blocks all configuration steps.");
        return NO;
    }
    struct objc_super superInfo = { self, gBaseClass };
    return ((BOOL (*)(struct objc_super *, SEL))objc_msgSendSuper)(&superInfo, sel);
}

static BOOL LoadAndCheckSetupKit(void) {
    if (!dlopen("/System/Library/PrivateFrameworks/SetupKit.framework/SetupKit", RTLD_LAZY | RTLD_LOCAL)) {
        EmitLog(@"[ERROR] Cannot dlopen SetupKit.framework on this iOS runtime.\n");
        return NO;
    }
    NSDictionary *requirements = @{
        @"SKDevice": @[@"setIdentifier:"],
        @"SKEventBasicConfigUpdated": @[@"basicConfig"],
        @"SKSetupClient": @[
            @"setPeerDevice:", @"setSetupType:", @"setPasswordType:",
            @"setSkipWifi:", @"skipWifi", @"setClientConfig:",
            @"setDispatchQueue:", @"setControlFlags:",
            @"setConditionalPersistent:", @"setPersistentPairing:",
            @"setReversePairing:", @"setEventHandler:",
            @"setAuthPromptHandler:", @"setAuthCompletionHandler:",
            @"setOverallCompletionHandler:",
            @"registerEventID:options:eventHandler:completionHandler:",
            @"sendEventID:eventMessage:options:completionHandler:",
            @"activateWithCompletion:", @"tryPassword:", @"invalidate", @"_addStep:"
        ]
    };
    BOOL ok = YES;
    for (NSString *name in requirements) {
        Class c = NSClassFromString(name);
        for (NSString *s in requirements[name]) {
            Method m = c ? class_getInstanceMethod(c, NSSelectorFromString(s)) : NULL;
            if (!m) {
                EmitLog([NSString stringWithFormat:@"[MISSING] %@ %@\n", name, s]);
                ok = NO;
            }
        }
    }
    if (ok) {
        EmitLog(@"[OK] SetupKit.framework loaded and all required selectors are present.\n");
    }
    return ok;
}

static Class EnsureGuardedClientClass(void) {
    Class existing = NSClassFromString(@"LocalOneEACSClient");
    if (existing) return existing;

    gBaseClass = NSClassFromString(@"SKSetupClient");
    if (!gBaseClass) return Nil;

    Class sub = objc_allocateClassPair(gBaseClass, "LocalOneEACSClient", 0);
    if (!sub) return Nil;

    Method addM = class_getInstanceMethod(gBaseClass, NSSelectorFromString(@"_addStep:"));
    SEL businessSel = NSSelectorFromString(@"sendEventID:eventMessage:options:completionHandler:");
    Method bizM = class_getInstanceMethod(gBaseClass, businessSel);
    SEL runSel = NSSelectorFromString(@"_runSteps");
    Method runM = class_getInstanceMethod(gBaseClass, runSel);

    if (!addM || !bizM || !runM) return Nil;

    class_addMethod(sub, NSSelectorFromString(@"_addStep:"), (IMP)OnlyBasicStep, method_getTypeEncoding(addM));
    class_addMethod(sub, businessSel, (IMP)GuardedBusinessEvent, method_getTypeEncoding(bizM));
    class_addMethod(sub, runSel, (IMP)GuardedRunSteps, method_getTypeEncoding(runM));
    objc_registerClassPair(sub);
    return sub;
}

static void StartSetupKitSession(NSString *uuidStr, NSString *pinCode, BOOL isAuthProbeOnly) {
    if (!gDone) {
        FinishSession(@"Stopping previous session...");
    }
    NSUUID *uuid = [[NSUUID alloc] initWithUUIDString:uuidStr];
    if (!uuid) {
        EmitLog(@"[ERROR] Invalid BLE UUID format.\n");
        return;
    }
    if (!LoadAndCheckSetupKit()) return;

    Class probeClass = EnsureGuardedClientClass();
    if (!probeClass) {
        EmitLog(@"[ERROR] Failed to register LocalOneEACSClient subclass.\n");
        return;
    }

    gDone = NO;
    gPrompted = NO;
    gStepCount = 0;
    gAuthProbe = isAuthProbeOnly;
    gEacsMode = !isAuthProbeOnly;
    gEacsSent = NO;
    gConfigValidated = NO;
    gEventRegistered = NO;
    gPendingPin = [pinCode copy];
    SetRunningState(YES);

    gClient = [[probeClass alloc] init];
    id device = [[NSClassFromString(@"SKDevice") alloc] init];
    CallObj(device, @"setIdentifier:", uuid.UUIDString);
    CallObj(gClient, @"setPeerDevice:", device);
    CallObj(gClient, @"setDispatchQueue:", dispatch_get_main_queue());
    CallInt(gClient, @"setSetupType:", 1);
    CallInt(gClient, @"setPasswordType:", 2);
    CallInt(gClient, @"setControlFlags:", 0);
    CallBool(gClient, @"setSkipWifi:", YES);
    CallBool(gClient, @"setPersistentPairing:", NO);
    CallBool(gClient, @"setConditionalPersistent:", NO);
    CallBool(gClient, @"setReversePairing:", NO);

    if (!((BOOL (*)(id, SEL))objc_msgSend)(gClient, NSSelectorFromString(@"skipWifi"))) {
        FinishSession(@"skipWifi verification failed.");
        return;
    }

    CallObj(gClient, @"setClientConfig:", @{
        @"NeRDVersionKey": @2,
        @"NeRDSupportsMessaging": @YES,
        @"NeRDSupportsOOBMessaging": @YES
    });

    CallObj(gClient, @"setEventHandler:", ^(id event) {
        if (gDone) return;
        if ([event isKindOfClass:NSClassFromString(@"SKEventBasicConfigUpdated")]) {
            id config = CallGet(event, @"basicConfig");
            EmitLog([NSString stringWithFormat:@"[CONFIG] Received BasicConfig: %@\n", config]);
            if (!ReviewedConfig(config)) {
                FinishSession(@"Device configuration differs from reviewed conditions; no command sent.");
                return;
            }
            gConfigValidated = YES;
            SendEACSIfReady();
        } else {
            EmitLog([NSString stringWithFormat:@"[EVENT] %@\n", NSStringFromClass([event class])]);
        }
    });

    CallObj(gClient, @"setAuthPromptHandler:", ^(int passwordType, unsigned flags, int throttle) {
        (void)flags;
        if (gDone) return;
        if (gPrompted || throttle > 0 || throttle < -1 || passwordType != 2) {
            FinishSession(@"Unexpected/repeated/throttled authentication prompt; stopping.");
            return;
        }
        gPrompted = YES;
        if (gAuthProbe) {
            EmitLog(@"[AUTH PROBE] Challenge reached! Observe the 6-digit code on target device. Disconnecting in 20s...\n");
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 20 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
                FinishSession(@"Auth probe finished without submitting a code.");
            });
            return;
        }
        NSString *code = gPendingPin;
        BOOL valid = (code.length == 6) &&
            ([code rangeOfCharacterFromSet:[[NSCharacterSet decimalDigitCharacterSet] invertedSet]].location == NSNotFound);
        if (!valid) {
            FinishSession(@"Invalid 6-digit PIN code; stopping.");
            return;
        }
        EmitLog(@"[AUTH] Submitting 6-digit pairing code...\n");
        CallObj(gClient, @"tryPassword:", code);
    });

    CallObj(gClient, @"setAuthCompletionHandler:", ^(NSError *error) {
        if (error) {
            FinishSession([NSString stringWithFormat:@"Pairing failed (%@ %ld); no retry.", error.domain, (long)error.code]);
        } else {
            EmitLog(@"[AUTH] Pairing succeeded; validating BasicConfig...\n");
        }
    });

    CallObj(gClient, @"setOverallCompletionHandler:", ^(NSError *error) {
        if (gDone) return;
        if (error) {
            FinishSession([NSString stringWithFormat:@"Setup ended (%@ %ld). Do NOT retry automatically.", error.domain, (long)error.code]);
        } else if (!gConfigValidated) {
            FinishSession(@"Setup completed without validated BasicConfig; no command sent.");
        } else {
            EmitLog(@"[SETUP] Local setup steps completed; waiting for EACS status...\n");
        }
    });

    void (^messageHandler)(id, id, id) = ^(id eventID, id message, id options) {
        (void)options;
        if (gDone || ![eventID isEqual:@"osrEventID"] || ![message isKindOfClass:[NSDictionary class]]) return;
        id state = message[@"NeRDState"];
        if (![state isKindOfClass:[NSString class]]) return;
        EmitLog([NSString stringWithFormat:@"[STATE] Device state: %@\n", state]);
        if ([state isEqual:@"NeRDStateEACSSuccess"]) {
            if (!gEacsSent) {
                FinishSession(@"Unexpected status before command; stopping.");
                return;
            }
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 3 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
                FinishSession(@"Device reports EACS marking success. Wait for progress bar & reboot.");
            });
        } else if ([state isEqual:@"NeRDStateEACSFailed"]) {
            FinishSession(@"Device reports EACS failed. No fallback command sent.");
        } else {
            FinishSession(@"Unexpected device state; stopping.");
        }
    };

    void (^registered)(NSError *) = ^(NSError *error) {
        if (error) {
            FinishSession([NSString stringWithFormat:@"Could not register osrEventID (%@ %ld).", error.domain, (long)error.code]);
            return;
        }
        gEventRegistered = YES;
        SendEACSIfReady();
    };

    ((void (*)(id, SEL, id, id, id, id))objc_msgSend)(
        gClient,
        NSSelectorFromString(@"registerEventID:options:eventHandler:completionHandler:"),
        @"osrEventID", nil, messageHandler, registered
    );

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 120 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        FinishSession(@"120s deadline reached; disconnecting.");
    });

    EmitLog([NSString stringWithFormat:@"[CONNECT] Connecting via BLE to UUID %@...\n", uuid.UUIDString]);
    NSString *activation = @"_activateBLEWithCompletion:";
    if (![gClient respondsToSelector:NSSelectorFromString(activation)]) {
        activation = @"activateWithCompletion:";
    }
    if (!isAuthProbeOnly && [gClient respondsToSelector:NSSelectorFromString(@"_prepareSteps")]) {
        ((void (*)(id, SEL))objc_msgSend)(gClient, NSSelectorFromString(@"_prepareSteps"));
        if (gStepCount != 1) {
            FinishSession(@"Expected exactly one BasicConfig step; aborted.");
            return;
        }
    }
    CallObj(gClient, activation, ^(NSError *error) {
        if (error) {
            FinishSession([NSString stringWithFormat:@"Activation failed (%@ %ld). Note: Sideloaded apps without private entitlements are blocked by iOS XPC.", error.domain, (long)error.code]);
        }
    });
}

// ============================================================================
// UIKit Model & Main ViewController
// ============================================================================

@interface BLEDeviceItem : NSObject
@property (nonatomic, copy) NSString *uuid;
@property (nonatomic, copy) NSString *name;
@property (nonatomic, strong) NSNumber *rssi;
@property (nonatomic, assign) BOOL isNeRD;
@end
@implementation BLEDeviceItem
@end

@interface MainViewController : UIViewController <CBCentralManagerDelegate, UITableViewDataSource, UITableViewDelegate, UITextFieldDelegate>
@property (nonatomic, strong) CBCentralManager *central;
@property (nonatomic, strong) NSMutableArray<BLEDeviceItem *> *devices;
@property (nonatomic, strong) NSMutableDictionary<NSString *, BLEDeviceItem *> *deviceMap;
@property (nonatomic, assign) BOOL isScanning;
@property (nonatomic, assign) BOOL isVI;
@property (nonatomic, assign) BOOL nerdOnly;

@property (nonatomic, strong) UISegmentedControl *langSegment;
@property (nonatomic, strong) UISegmentedControl *filterSegment;
@property (nonatomic, strong) UITableView *tableView;
@property (nonatomic, strong) UITextField *uuidField;
@property (nonatomic, strong) UIButton *btnCopyUuid;
@property (nonatomic, strong) UITextField *pinField;
@property (nonatomic, strong) UITextField *confirmField;
@property (nonatomic, strong) UISwitch *ownerSwitch;
@property (nonatomic, strong) UILabel *ownerLabel;
@property (nonatomic, strong) UIButton *scanBtn;
@property (nonatomic, strong) UIButton *probeBtn;
@property (nonatomic, strong) UIButton *eraseBtn;
@property (nonatomic, strong) UIButton *checkBtn;
@property (nonatomic, strong) UILabel *logHeaderLabel;
@property (nonatomic, strong) UIButton *clearLogBtn;
@property (nonatomic, strong) UITextView *logView;
@end

@implementation MainViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor systemBackgroundColor];
    self.isVI = YES;
    self.nerdOnly = YES;
    self.devices = [NSMutableArray array];
    self.deviceMap = [NSMutableDictionary dictionary];

    __weak typeof(self) weakSelf = self;
    gLogCallback = ^(NSString *msg) {
        [weakSelf appendLog:msg];
    };
    gStateCallback = ^(BOOL running) {
        weakSelf.probeBtn.enabled = !running;
        [weakSelf updateEraseButtonState];
    };

    [self setupUI];
    [self applyLanguage];
    [self appendLog:@"[READY] Nearby Recovery EACS iOS initialized.\nTap 'Scan BLE' to discover nearby Apple devices.\n"];
}

- (void)setupUI {
    UILayoutGuide *safe = self.view.safeAreaLayoutGuide;

    // Top bar: Language + Filter
    self.langSegment = [[UISegmentedControl alloc] initWithItems:@[@"Tiếng Việt", @"English"]];
    self.langSegment.selectedSegmentIndex = 0;
    [self.langSegment addTarget:self action:@selector(langChanged:) forControlEvents:UIControlEventValueChanged];

    self.filterSegment = [[UISegmentedControl alloc] initWithItems:@[@"NeRD Only", @"All Apple"]];
    self.filterSegment.selectedSegmentIndex = 0;
    [self.filterSegment addTarget:self action:@selector(filterChanged:) forControlEvents:UIControlEventValueChanged];

    UIStackView *topBar = [[UIStackView alloc] initWithArrangedSubviews:@[self.langSegment, self.filterSegment]];
    topBar.axis = UILayoutConstraintAxisHorizontal;
    topBar.distribution = UIStackViewDistributionFillEqually;
    topBar.spacing = 8;

    // Device List TableView
    self.tableView = [[UITableView alloc] initWithFrame:CGRectZero style:UITableViewStylePlain];
    self.tableView.dataSource = self;
    self.tableView.delegate = self;
    self.tableView.layer.borderWidth = 1.0;
    self.tableView.layer.borderColor = [UIColor separatorColor].CGColor;
    self.tableView.layer.cornerRadius = 8.0;
    self.tableView.rowHeight = 46;

    // UUID Row + Copy UUID Button
    self.uuidField = [self makeField:@"BLE UUID"];
    self.uuidField.font = [UIFont monospacedSystemFontOfSize:13 weight:UIFontWeightRegular];

    self.btnCopyUuid = [self makeButtonWithColor:[UIColor systemIndigoColor] action:@selector(onCopyUuidTapped)];
    self.btnCopyUuid.titleLabel.font = [UIFont boldSystemFontOfSize:12];
    [self.btnCopyUuid.widthAnchor constraintEqualToConstant:88].active = YES;

    UIStackView *uuidRow = [[UIStackView alloc] initWithArrangedSubviews:@[self.uuidField, self.btnCopyUuid]];
    uuidRow.axis = UILayoutConstraintAxisHorizontal;
    uuidRow.spacing = 6;

    // PIN + Confirm Row
    self.pinField = [self makeField:@"6-digit PIN"];
    self.pinField.keyboardType = UIKeyboardTypeNumberPad;
    self.pinField.font = [UIFont monospacedSystemFontOfSize:14 weight:UIFontWeightMedium];

    self.confirmField = [self makeField:@"XOA / ERASE"];
    self.confirmField.autocapitalizationType = UITextAutocapitalizationTypeAllCharacters;

    UIStackView *pinRow = [[UIStackView alloc] initWithArrangedSubviews:@[self.pinField, self.confirmField]];
    pinRow.axis = UILayoutConstraintAxisHorizontal;
    pinRow.distribution = UIStackViewDistributionFillEqually;
    pinRow.spacing = 8;

    // Owner Switch Row
    self.ownerSwitch = [[UISwitch alloc] init];
    [self.ownerSwitch addTarget:self action:@selector(updateEraseButtonState) forControlEvents:UIControlEventValueChanged];
    self.ownerLabel = [[UILabel alloc] init];
    self.ownerLabel.font = [UIFont systemFontOfSize:12];
    self.ownerLabel.numberOfLines = 2;

    UIStackView *ownerRow = [[UIStackView alloc] initWithArrangedSubviews:@[self.ownerSwitch, self.ownerLabel]];
    ownerRow.axis = UILayoutConstraintAxisHorizontal;
    ownerRow.alignment = UIStackViewAlignmentCenter;
    ownerRow.spacing = 8;

    // Action Buttons
    self.scanBtn = [self makeButtonWithColor:[UIColor systemBlueColor] action:@selector(onScanTapped)];
    self.checkBtn = [self makeButtonWithColor:[UIColor systemGrayColor] action:@selector(onCheckTapped)];
    UIStackView *btnRow1 = [[UIStackView alloc] initWithArrangedSubviews:@[self.scanBtn, self.checkBtn]];
    btnRow1.axis = UILayoutConstraintAxisHorizontal;
    btnRow1.distribution = UIStackViewDistributionFillEqually;
    btnRow1.spacing = 8;

    self.probeBtn = [self makeButtonWithColor:[UIColor systemOrangeColor] action:@selector(onProbeTapped)];
    self.eraseBtn = [self makeButtonWithColor:[UIColor systemRedColor] action:@selector(onEraseTapped)];
    self.eraseBtn.enabled = NO;
    self.eraseBtn.alpha = 0.45;
    UIStackView *btnRow2 = [[UIStackView alloc] initWithArrangedSubviews:@[self.probeBtn, self.eraseBtn]];
    btnRow2.axis = UILayoutConstraintAxisHorizontal;
    btnRow2.distribution = UIStackViewDistributionFillEqually;
    btnRow2.spacing = 8;

    // Log Header Row + Clear Log Button
    self.logHeaderLabel = [[UILabel alloc] init];
    self.logHeaderLabel.font = [UIFont boldSystemFontOfSize:12];
    self.logHeaderLabel.textColor = [UIColor secondaryLabelColor];

    self.clearLogBtn = [self makeButtonWithColor:[UIColor systemGray2Color] action:@selector(onClearLogTapped)];
    self.clearLogBtn.titleLabel.font = [UIFont boldSystemFontOfSize:11];
    [self.clearLogBtn.widthAnchor constraintEqualToConstant:88].active = YES;

    UIStackView *logHeaderRow = [[UIStackView alloc] initWithArrangedSubviews:@[self.logHeaderLabel, self.clearLogBtn]];
    logHeaderRow.axis = UILayoutConstraintAxisHorizontal;
    logHeaderRow.alignment = UIStackViewAlignmentCenter;
    logHeaderRow.spacing = 8;

    // Log View
    self.logView = [[UITextView alloc] init];
    self.logView.editable = NO;
    self.logView.font = [UIFont monospacedSystemFontOfSize:11 weight:UIFontWeightRegular];
    self.logView.backgroundColor = [UIColor secondarySystemBackgroundColor];
    self.logView.layer.cornerRadius = 8.0;
    self.logView.layer.borderWidth = 1.0;
    self.logView.layer.borderColor = [UIColor separatorColor].CGColor;

    UIStackView *mainStack = [[UIStackView alloc] initWithArrangedSubviews:@[
        topBar, self.tableView, uuidRow, pinRow, ownerRow, btnRow1, btnRow2, logHeaderRow, self.logView
    ]];
    mainStack.axis = UILayoutConstraintAxisVertical;
    mainStack.spacing = 8;
    mainStack.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:mainStack];

    [NSLayoutConstraint activateConstraints:@[
        [mainStack.topAnchor constraintEqualToAnchor:safe.topAnchor constant:8],
        [mainStack.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor constant:12],
        [mainStack.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor constant:-12],
        [mainStack.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor constant:-8],
        [self.tableView.heightAnchor constraintEqualToConstant:145],
        [uuidRow.heightAnchor constraintEqualToConstant:36],
        [pinRow.heightAnchor constraintEqualToConstant:36],
        [btnRow1.heightAnchor constraintEqualToConstant:40],
        [btnRow2.heightAnchor constraintEqualToConstant:40],
        [logHeaderRow.heightAnchor constraintEqualToConstant:28]
    ]];

    UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(dismissKeyboard)];
    tap.cancelsTouchesInView = NO;
    [self.view addGestureRecognizer:tap];
}

- (UITextField *)makeField:(NSString *)placeholder {
    UITextField *tf = [[UITextField alloc] init];
    tf.borderStyle = UITextBorderStyleRoundedRect;
    tf.placeholder = placeholder;
    tf.autocorrectionType = UITextAutocorrectionTypeNo;
    tf.delegate = self;
    [tf addTarget:self action:@selector(updateEraseButtonState) forControlEvents:UIControlEventEditingChanged];
    return tf;
}

- (UIButton *)makeButtonWithColor:(UIColor *)color action:(SEL)sel {
    UIButton *btn = [UIButton buttonWithType:UIButtonTypeSystem];
    btn.backgroundColor = color;
    [btn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    btn.titleLabel.font = [UIFont boldSystemFontOfSize:13];
    btn.layer.cornerRadius = 8.0;
    [btn addTarget:self action:sel forControlEvents:UIControlEventTouchUpInside];
    return btn;
}

- (void)dismissKeyboard {
    [self.view endEditing:YES];
}

- (BOOL)textFieldShouldReturn:(UITextField *)textField {
    [textField resignFirstResponder];
    return YES;
}

- (void)langChanged:(UISegmentedControl *)sender {
    self.isVI = (sender.selectedSegmentIndex == 0);
    [self applyLanguage];
}

- (void)filterChanged:(UISegmentedControl *)sender {
    self.nerdOnly = (sender.selectedSegmentIndex == 0);
    [self appendLog:self.nerdOnly ? @"[FILTER] NeRD Recovery Only\n" : @"[FILTER] All Apple BLE Advertisements\n"];
}

- (void)applyLanguage {
    if (self.isVI) {
        self.uuidField.placeholder = @"Chọn từ danh sách hoặc dán BLE UUID...";
        [self.btnCopyUuid setTitle:@"Copy UUID" forState:UIControlStateNormal];
        self.pinField.placeholder = @"Mã PIN 6 số";
        self.confirmField.placeholder = @"Gõ XOA";
        self.ownerLabel.text = @"Tôi là chủ sở hữu / có quyền xóa dữ liệu thiết bị này";
        [self.scanBtn setTitle:self.isScanning ? @"Dừng Quét" : @"1. Quét BLE (20s)" forState:UIControlStateNormal];
        [self.checkBtn setTitle:@"Kiểm tra SetupKit" forState:UIControlStateNormal];
        [self.probeBtn setTitle:@"2. Thử gọi PIN" forState:UIControlStateNormal];
        [self.eraseBtn setTitle:@"3. Xóa EACS" forState:UIControlStateNormal];
        self.logHeaderLabel.text = @"Nhật ký thực thi (Output)";
        [self.clearLogBtn setTitle:@"Xóa Log" forState:UIControlStateNormal];
    } else {
        self.uuidField.placeholder = @"Select from list or paste BLE UUID...";
        [self.btnCopyUuid setTitle:@"Copy UUID" forState:UIControlStateNormal];
        self.pinField.placeholder = @"6-digit PIN";
        self.confirmField.placeholder = @"Type ERASE";
        self.ownerLabel.text = @"I am the owner / authorized to erase this device";
        [self.scanBtn setTitle:self.isScanning ? @"Stop Scan" : @"1. Scan BLE (20s)" forState:UIControlStateNormal];
        [self.checkBtn setTitle:@"Check SetupKit" forState:UIControlStateNormal];
        [self.probeBtn setTitle:@"2. Auth Probe" forState:UIControlStateNormal];
        [self.eraseBtn setTitle:@"3. Erase EACS" forState:UIControlStateNormal];
        self.logHeaderLabel.text = @"Execution Log (Output)";
        [self.clearLogBtn setTitle:@"Clear Log" forState:UIControlStateNormal];
    }
    [self updateEraseButtonState];
}

- (void)updateEraseButtonState {
    NSString *uuidStr = [self.uuidField.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    NSString *pinStr = [self.pinField.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    NSString *word = [[self.confirmField.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]] uppercaseString];
    NSString *required = self.isVI ? @"XOA" : @"ERASE";

    BOOL validUUID = ([[NSUUID alloc] initWithUUIDString:uuidStr] != nil);
    BOOL validPin = (pinStr.length == 6) && ([pinStr rangeOfCharacterFromSet:[[NSCharacterSet decimalDigitCharacterSet] invertedSet]].location == NSNotFound);
    BOOL ok = gDone && validUUID && validPin && self.ownerSwitch.isOn && [word isEqualToString:required];

    self.eraseBtn.enabled = ok;
    self.eraseBtn.alpha = ok ? 1.0 : 0.45;
}

- (void)appendLog:(NSString *)text {
    self.logView.text = [self.logView.text stringByAppendingString:text];
    if (self.logView.text.length > 0) {
        NSRange bottom = NSMakeRange(self.logView.text.length - 1, 1);
        [self.logView scrollRangeToVisible:bottom];
    }
}

// MARK: - Actions

- (void)onCopyUuidTapped {
    [self dismissKeyboard];
    NSString *uuidStr = [self.uuidField.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (uuidStr.length == 0) {
        [self appendLog:self.isVI ? @"[!] Chưa có UUID để sao chép.\n" : @"[!] No UUID to copy.\n"];
        return;
    }
    [UIPasteboard generalPasteboard].string = uuidStr;
    [self appendLog:[NSString stringWithFormat:self.isVI ? @"[COPY] Đã sao chép UUID: %@\n" : @"[COPY] Copied UUID: %@\n", uuidStr]];
}

- (void)onClearLogTapped {
    [self dismissKeyboard];
    self.logView.text = @"";
}

- (void)onCheckTapped {
    [self dismissKeyboard];
    LoadAndCheckSetupKit();
}

- (void)onScanTapped {
    [self dismissKeyboard];
    if (self.isScanning) {
        [self stopScan];
        return;
    }
    [self.devices removeAllObjects];
    [self.deviceMap removeAllObjects];
    [self.tableView reloadData];

    self.isScanning = YES;
    [self applyLanguage];
    [self appendLog:self.isVI ? @"\n[SCAN] Bắt đầu quét BLE trong 20 giây...\n" : @"\n[SCAN] Starting 20s BLE scan...\n"];

    if (!self.central) {
        self.central = [[CBCentralManager alloc] initWithDelegate:self queue:dispatch_get_main_queue()];
    } else if (self.central.state == CBManagerStatePoweredOn) {
        [self.central scanForPeripheralsWithServices:nil options:@{CBCentralManagerScanOptionAllowDuplicatesKey: @YES}];
    }

    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 20 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        if (weakSelf.isScanning) {
            [weakSelf stopScan];
        }
    });
}

- (void)stopScan {
    if (self.central && self.central.state == CBManagerStatePoweredOn) {
        [self.central stopScan];
    }
    self.isScanning = NO;
    [self applyLanguage];
    [self appendLog:[NSString stringWithFormat:@"[SCAN] Stopped. Found %lu device(s).\n", (unsigned long)self.devices.count]];
}

- (void)onProbeTapped {
    [self dismissKeyboard];
    if (self.isScanning) [self stopScan];
    NSString *uuidStr = [self.uuidField.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    StartSetupKitSession(uuidStr, @"", YES);
}

- (void)onEraseTapped {
    [self dismissKeyboard];
    if (self.isScanning) [self stopScan];
    NSString *uuidStr = [self.uuidField.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    NSString *pinStr = [self.pinField.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    StartSetupKitSession(uuidStr, pinStr, NO);
}

// MARK: - CBCentralManagerDelegate

- (void)centralManagerDidUpdateState:(CBCentralManager *)central {
    if (central.state == CBManagerStatePoweredOn && self.isScanning) {
        [central scanForPeripheralsWithServices:nil options:@{CBCentralManagerScanOptionAllowDuplicatesKey: @YES}];
    } else if (central.state == CBManagerStateUnauthorized || central.state == CBManagerStateUnsupported) {
        [self appendLog:[NSString stringWithFormat:@"[ERROR] Bluetooth unavailable (state=%ld).\n", (long)central.state]];
        [self stopScan];
    }
}

- (void)centralManager:(CBCentralManager *)central
 didDiscoverPeripheral:(CBPeripheral *)peripheral
     advertisementData:(NSDictionary<NSString *, id> *)advertisementData
                  RSSI:(NSNumber *)RSSI {
    NSData *mfg = advertisementData[CBAdvertisementDataManufacturerDataKey];
    const uint8_t *bytes = (const uint8_t *)mfg.bytes;
    BOOL isApple = (mfg.length >= 2 && bytes[0] == 0x4c && bytes[1] == 0x00);
    if (!isApple) return;

    NSDictionary *nerd = RecoveryFieldsFromData(mfg);
    if (self.nerdOnly && !nerd) return;

    NSString *uuid = peripheral.identifier.UUIDString;
    BLEDeviceItem *item = self.deviceMap[uuid];
    if (!item) {
        item = [BLEDeviceItem new];
        item.uuid = uuid;
        item.name = advertisementData[CBAdvertisementDataLocalNameKey] ?: peripheral.name ?: @"Apple Device";
        item.rssi = RSSI ?: @0;
        item.isNeRD = (nerd != nil);
        self.deviceMap[uuid] = item;
        [self.devices addObject:item];
        [self appendLog:[NSString stringWithFormat:@"[FOUND] %@ | RSSI:%@ | %@\n", uuid, item.rssi, item.isNeRD ? @"NeRD" : @"Apple"]];
    } else {
        item.rssi = RSSI ?: item.rssi;
        if (nerd) item.isNeRD = YES;
    }

    [self.devices sortUsingComparator:^NSComparisonResult(BLEDeviceItem *a, BLEDeviceItem *b) {
        if (a.isNeRD != b.isNeRD) return a.isNeRD ? NSOrderedAscending : NSOrderedDescending;
        return [b.rssi compare:a.rssi];
    }];
    [self.tableView reloadData];
}

// MARK: - UITableViewDataSource / Delegate

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section {
    return (NSInteger)self.devices.count;
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath {
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:@"dev"];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:@"dev"];
    }
    BLEDeviceItem *item = self.devices[indexPath.row];
    cell.textLabel.text = item.uuid;
    cell.textLabel.font = [UIFont monospacedSystemFontOfSize:11 weight:UIFontWeightSemibold];
    cell.detailTextLabel.text = [NSString stringWithFormat:@"%@  |  RSSI: %@ dBm  |  %@",
                                 item.name, item.rssi, item.isNeRD ? @"[NeRD Recovery]" : @"[Apple BLE]"];
    cell.detailTextLabel.font = [UIFont systemFontOfSize:11];
    return cell;
}

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath {
    BLEDeviceItem *item = self.devices[indexPath.row];
    self.uuidField.text = item.uuid;
    [self updateEraseButtonState];
    [self appendLog:[NSString stringWithFormat:@"[SELECT] %@\n", item.uuid]];
}

@end

// ============================================================================
// AppDelegate & Entry Point
// ============================================================================

@interface AppDelegate : UIResponder <UIApplicationDelegate>
@property (nonatomic, strong) UIWindow *window;
@end

@implementation AppDelegate
- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)launchOptions {
    self.window = [[UIWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
    self.window.rootViewController = [[MainViewController alloc] init];
    [self.window makeKeyAndVisible];
    return YES;
}
@end
@interface AppDelegate : UIResponder <UIApplicationDelegate>
@property (nonatomic, strong) UIWindow *window;
@end

@implementation AppDelegate
- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)launchOptions {
    self.window = [[UIWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
    self.window.rootViewController = [[MainViewController alloc] init];
    [self.window makeKeyAndVisible];
    return YES;
}
@end

int main(int argc, char *argv[]) {
    @autoreleasepool {
        return UIApplicationMain(argc, argv, nil, NSStringFromClass([AppDelegate class]));
    }
}
int main(int argc, char *argv[]) {
    @autoreleasepool {
        return UIApplicationMain(argc, argv, nil, NSStringFromClass([AppDelegate class]));
    }
}

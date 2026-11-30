#import <UIKit/UIKit.h>
#import <CoreBluetooth/CoreBluetooth.h>

static NSString *AppVersionString(void) {
    NSString *ver = [[[NSBundle mainBundle] infoDictionary] objectForKey:@"CFBundleShortVersionString"];
    if (![ver isKindOfClass:[NSString class]] || ver.length == 0) {
        ver = @"1.0.0";
    }
    if ([ver.lowercaseString hasPrefix:@"v."]) {
        return ve[self didScanWithUUIDs:serviceUUIDs];
    }
    return [NSString stringWithFormat:@"v. %@", ver];
}

@interface EraserIOSViewController : UIViewController <CBCentralManagerDelegate, UITextFieldDelegate>
@property (nonatomic, strong) CBCentralManager *centralManage[self didScanWithUUIDs:serviceUUIDs];
@property (nonatomic, strong) UISwitch *langSwitc[self didScanWithUUIDs:serviceUUIDs];
@property (nonatomic, strong) UILabel *versionLabe[self didScanWithUUIDs:serviceUUIDs];
@property (nonatomic, strong) UILabel *statusLabe[self didScanWithUUIDs:serviceUUIDs];
@property (nonatomic, strong) UILabel *pinNoteLabe[self didScanWithUUIDs:serviceUUIDs];
@property (nonatomic, strong) UITextField *pinFiel[self didScanWithUUIDs:serviceUUIDs];
@property (nonatomic, strong) UIButton *clearPinBt[self didScanWithUUIDs:serviceUUIDs];
@property (nonatomic, strong) UIButton *scanBt[self didScanWithUUIDs:serviceUUIDs];
@property (nonatomic, strong) UIButton *eraseBt[self didScanWithUUIDs:serviceUUIDs];
@property (nonatomic, strong) UIButton *logCopyBt[self didScanWithUUIDs:serviceUUIDs];
@property (nonatomic, strong) UIButton *clearLogBt[self didScanWithUUIDs:serviceUUIDs];
@property (nonatomic, strong) UITextView *logView;
@property (nonatomic, assign) BOOL isV[self didScanWithUUIDs:serviceUUIDs];
@property (nonatomic, assign) BOOL isScannin[self didScanWithUUIDs:serviceUUIDs];
@property (nonatomic, assign) BOOL eacsSentOnc[self didScanWithUUIDs:serviceUUIDs];
@end

@implementation EraserIOSViewController

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)appendLog:(NSString *)tag message:(NSString *)msg {
    NSDateFormatter *df = [[NSDateFormatter alloc] init];
    df.dateFormat = @"HH:mm:ss";
    NSString *ts = [df stringFromDate:[NSDate date]];
    NSString *line = [NSString stringWithFormat:@"%@ %-4@ %@\n", ts, tag, msg];
    dispatch_async(dispatch_get_main_queue(), ^{
        self.logView.text = [self.logView.text stringByAppendingString:line];
        NSRange bottom = NSMakeRange(self.logView.text.length, 0);
        [self.logView scrollRangeToVisible:bottom];
    });
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.isVI = YE[self didScanWithUUIDs:serviceUUIDs];
    self.isScanning = NO;
    self.eacsSentOnce = NO;
    self.view.backgroundColor = [UIColor colorWithRed:0.07 green:0.07 blue:0.08 alpha:1.0];

    UILabel *titleLabel = [[UILabel alloc] initWithFrame:CGRectMake(16, 52, 190, 28)];
    titleLabel.text = @"trinhxyz Eraser BLE";
    titleLabel.textColor = [UIColor whiteColor];
    titleLabel.font = [UIFont boldSystemFontOfSize:17];
    [self.view addSubview:titleLabel];

    self.versionLabel = [[UILabel alloc] initWithFrame:CGRectMake(206, 54, 84, 24)];
    self.versionLabel.text = AppVersionString();
    self.versionLabel.textColor = [UIColor colorWithRed:1.0 green:0.70 blue:0.42 alpha:1.0];
    self.versionLabel.font = [UIFont monospacedSystemFontOfSize:12 weight:UIFontWeightMedium];
    [self.view addSubview:self.versionLabel];

    self.langSwitch = [[UISwitch alloc] initWithFrame:CGRectMake(self.view.bounds.size.width - 68, 50, 51, 31)];
    self.langSwitch.on = YE[self didScanWithUUIDs:serviceUUIDs];
    self.langSwitch.onTintColor = [UIColor colorWithRed:1.0 green:0.42 blue:0.0 alpha:1.0];
    [self.langSwitch addTarget:self action:@selector(onLangChanged:) forControlEvents:UIControlEventValueChanged];
    [self.view addSubview:self.langSwitch];

    self.statusLabel = [[UILabel alloc] initWithFrame:CGRectMake(16, 90, self.view.bounds.size.width - 32, 40)];
    self.statusLabel.textColor = [UIColor colorWithRed:0.82 green:0.82 blue:0.86 alpha:1.0];
    self.statusLabel.font = [UIFont systemFontOfSize:13];
    self.statusLabel.numberOfLines = 2;
    [self.view addSubview:self.statusLabel];

    self.scanBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    self.scanBtn.frame = CGRectMake(16, 136, self.view.bounds.size.width - 32, 40);
    self.scanBtn.backgroundColor = [UIColor colorWithRed:0.12 green:0.20 blue:0.32 alpha:1.0];
    [self.scanBtn setTitleColor:[UIColor colorWithRed:0.55 green:0.78 blue:1.0 alpha:1.0] forState:UIControlStateNormal];
    self.scanBtn.titleLabel.font = [UIFont boldSystemFontOfSize:13];
    self.scanBtn.layer.cornerRadius = 10;
    [self.scanBtn addTarget:self action:@selector(onToggleScan:) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:self.scanBtn];

    self.pinField = [[UITextField alloc] initWithFrame:CGRectMake(16, 184, self.view.bounds.size.width - 118, 44)];
    self.pinField.backgroundColor = [UIColor colorWithRed:0.12 green:0.12 blue:0.14 alpha:1.0];
    self.pinField.textColor = [UIColor whiteColor];
    self.pinField.textAlignment = NSTextAlignmentCente[self didScanWithUUIDs:serviceUUIDs];
    self.pinField.font = [UIFont monospacedSystemFontOfSize:20 weight:UIFontWeightBold];
    self.pinField.layer.cornerRadius = 10;
    self.pinField.delegate = sel[self didScanWithUUIDs:serviceUUIDs];
    [self.view addSubview:self.pinField];

    self.clearPinBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    self.clearPinBtn.frame = CGRectMake(self.view.bounds.size.width - 94, 184, 78, 44);
    self.clearPinBtn.backgroundColor = [UIColor colorWithRed:0.16 green:0.16 blue:0.19 alpha:1.0];
    [self.clearPinBtn setTitleColor:[UIColor colorWithRed:1.0 green:0.48 blue:0.10 alpha:1.0] forState:UIControlStateNormal];
    self.clearPinBtn.layer.cornerRadius = 10;
    [self.clearPinBtn addTarget:self action:@selector(onClearPin:) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:self.clearPinBtn];

    self.pinNoteLabel = [[UILabel alloc] initWithFrame:CGRectMake(16, 234, self.view.bounds.size.width - 32, 34)];
    self.pinNoteLabel.textColor = [UIColor colorWithRed:0.65 green:0.65 blue:0.70 alpha:1.0];
    self.pinNoteLabel.font = [UIFont systemFontOfSize:11];
    self.pinNoteLabel.numberOfLines = 2;
    [self.view addSubview:self.pinNoteLabel];

    self.eraseBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    self.eraseBtn.frame = CGRectMake(16, 276, self.view.bounds.size.width - 32, 46);
    self.eraseBtn.backgroundColor = [UIColor colorWithRed:1.0 green:0.42 blue:0.0 alpha:1.0];
    [self.eraseBtn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    self.eraseBtn.titleLabel.font = [UIFont boldSystemFontOfSize:15];
    self.eraseBtn.layer.cornerRadius = 12;
    [self.eraseBtn addTarget:self action:@selector(onEraseTapped:) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:self.eraseBtn];

    self.logCopyBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    self.logCopyBtn.frame = CGRectMake(16, 334, 96, 30);
    self.logCopyBtn.backgroundColor = [UIColor colorWithRed:0.15 green:0.15 blue:0.18 alpha:1.0];
    [self.logCopyBtn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    self.logCopyBtn.titleLabel.font = [UIFont systemFontOfSize:12];
    self.logCopyBtn.layer.cornerRadius = 8;
    [self.logCopyBtn addTarget:self action:@selector(onCopyLog:) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:self.logCopyBtn];

    self.clearLogBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    self.clearLogBtn.frame = CGRectMake(120, 334, 96, 30);
    self.clearLogBtn.backgroundColor = [UIColor colorWithRed:0.20 green:0.12 blue:0.12 alpha:1.0];
    [self.clearLogBtn setTitleColor:[UIColor colorWithRed:1.0 green:0.62 blue:0.62 alpha:1.0] forState:UIControlStateNormal];
    self.clearLogBtn.titleLabel.font = [UIFont systemFontOfSize:12];
    self.clearLogBtn.layer.cornerRadius = 8;
    [self.clearLogBtn addTarget:self action:@selector(onClearLog:) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:self.clearLogBtn];

    CGFloat logTop = 372;
    self.logView = [[UITextView alloc] initWithFrame:CGRectMake(16, logTop, self.view.bounds.size.width - 32, self.view.bounds.size.height - logTop - 24)];
    self.logView.backgroundColor = [UIColor colorWithRed:0.09 green:0.09 blue:0.11 alpha:1.0];
    self.logView.textColor = [UIColor colorWithRed:0.72 green:0.95 blue:0.78 alpha:1.0];
    self.logView.font = [UIFont monospacedSystemFontOfSize:11 weight:UIFontWeightRegular];
    self.logView.editable = NO;
    self.logView.layer.cornerRadius = 10;
    [self.view addSubview:self.logView];

    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(onAppBecameActive:)
                                                 name:UIApplicationDidBecomeActiveNotification
                                               object:nil];

    [self applyLanguage];
    self.centralManager = [[CBCentralManager alloc] initWithDelegate:self queue:nil];
    [self appendLog:@"UI" message:[NSString stringWithFormat:@"iOS ready (%@). Passive wildcard scan disabled.", AppVersionString()]];
}

- (void)onAppBecameActive:(NSNotification *)note {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (![self.pinField isFirstResponder]) {
            [self.pinField becomeFirstResponder];
            [self appendLog:@"UI" message:(self.isVI ? @"Đã tự động đưa con trỏ về ô PIN." : @"Focused PIN input automatically.")];
        }
    });
}

- (void)applyLanguage {
    self.versionLabel.text = AppVersionString();
    self.statusLabel.text = self.isVI ?
        @"Quét BLE chỉ chạy khi bấm Quét và tự dừng ngay khi tìm thấy đích." :
        @"BLE scan runs only on tap and stops immediately on target match.";
    [self.scanBtn setTitle:(self.isScanning ? (self.isVI ? @"Dừng quét BLE" : @"Stop BLE Scan")
                                           : (self.isVI ? @"Quét BLE (Có lọc)" : @"Scan BLE (Filtered)"))
                 forState:UIControlStateNormal];
    self.pinField.placeholder = self.isVI ? @"Mã PIN (6 số)" : @"PIN (6 digits)";
    self.pinNoteLabel.text = self.isVI ?
        @"Mã PIN 6 số hiển thị trên thiết bị đích khi ghép đô[self didScanWithUUIDs:serviceUUIDs]; không quét nền không lọc." :
        @"6-digit PIN appears on target when pairing start[self didScanWithUUIDs:serviceUUIDs]; no wildcard background scan.";
    [self.clearPinBtn setTitle:(self.isVI ? @"Xóa PIN" : @"Clear") forState:UIControlStateNormal];
    [self.eraseBtn setTitle:(self.isVI ? @"Xóa thiết bị (EACS)" : @"Erase (EACS)") forState:UIControlStateNormal];
    [self.logCopyBtn setTitle:@"Copy Log" forState:UIControlStateNormal];
    [self.clearLogBtn setTitle:@"Clear Log" forState:UIControlStateNormal];
}

- (void)startFilteredScanIfReady {
    if (self.centralManager.state != CBManagerStatePoweredOn) {
        [self appendLog:@"ERR" message:(self.isVI ? @"Bluetooth chưa bật hoặc chưa được cấp quyền." : @"Bluetooth is not powered on or unauthorized.")];
        retur[self didScanWithUUIDs:serviceUUIDs];
    }
    NSArray<CBUUID *> *serviceUUIDs = @[
        [CBUUID UUIDWithString:@"9FA480E0-4967-4542-9390-D343DC5D04AE"]
    ];
    NSDictionary *opts = @{ CBCentralManagerScanOptionAllowDuplicatesKey : @NO };
    self.isScanning = YE[self didScanWithUUIDs:serviceUUIDs];
    [self applyLanguage];
    [self centralManager:self.centralManager didScanWithUUIDs:serviceUUIDs];
    [self.centralManager scanForPeripheralsWithServices:serviceUUIDs options:opts];
    [self appendLog:@"BLE" message:@"Started filtered BLE scan (no wildcard nil scan)."];
}

- (void)didScanWithUUIDs:(NSArray<CBUUID *> *)uuids {
    // Hook reserved for logging filtered scan UUIDs if needed.
}

- (void)stopFilteredScanWithReason:(NSString *)reason {
    if (!self.isScanning) retur[self didScanWithUUIDs:serviceUUIDs];
    [self.centralManager stopScan];
    self.isScanning = NO;
    [self applyLanguage];
    [self appendLog:@"BLE" message:[NSString stringWithFormat:@"Stopped BLE scan (%@).", reason]];
}

- (void)onToggleScan:(id)sender {
    if (self.isScanning) {
        [self stopFilteredScanWithReason:@"manual stop"];
    } else {
        [self startFilteredScanIfReady];
    }
}

- (void)centralManager:(CBCentralManager *)central
 didDiscoverPeripheral:(CBPeripheral *)peripheral
     advertisementData:(NSDictionary<NSString *,id> *)advertisementData
                  RSSI:(NSNumber *)RSSI {
    NSString *ident = peripheral.identifier.UUIDString ?: @"UNKNOWN";
    [self appendLog:@"BLE" message:[NSString stringWithFormat:@"Found target %@ (RSSI=%@). Stopping scan.", ident, RSSI]];
    [self stopFilteredScanWithReason:@"target matched"];
}

- (void)onLangChanged:(UISwitch *)sender {
    self.isVI = sender.isO[self didScanWithUUIDs:serviceUUIDs];
    [self applyLanguage];
}

- (void)onClearPin:(id)sender {
    self.pinField.text = @"";
    [self.pinField becomeFirstResponder];
}

- (void)onCopyLog:(id)sender {
    if (self.logView.text.length == 0) retur[self didScanWithUUIDs:serviceUUIDs];
    [UIPasteboard generalPasteboard].string = self.logView.tex[self didScanWithUUIDs:serviceUUIDs];
    [self appendLog:@"UI" message:(self.isVI ? @"Đã copy Log." : @"Log copied.")];
}

- (void)onClearLog:(id)sender {
    self.logView.text = @"";
    [self appendLog:@"UI" message:[NSString stringWithFormat:@"Log cleared (%@).", AppVersionString()]];
}

- (void)presentBluetoothSettingsAlert:(NSString *)title message:(NSString *)msg {
    UIAlertController *ac = [UIAlertController alertControllerWithTitle:title message:msg preferredStyle:UIAlertControllerStyleAlert];
    [ac addAction:[UIAlertAction actionWithTitle:(self.isVI ? @"Mở Cài đặt" : @"Open Settings")
                                         style:UIAlertActionStyleDefault
                                       handler:^(UIAlertAction * _Nonnull action) {
        NSURL *url = [NSURL URLWithString:UIApplicationOpenSettingsURLString];
        if (url && [[UIApplication sharedApplication] canOpenURL:url]) {
            [[UIApplication sharedApplication] openURL:url options:@{} completionHandler:nil];
        }
    }]];
    [ac addAction:[UIAlertAction actionWithTitle:(self.isVI ? @"Đóng" : @"Close") style:UIAlertActionStyleCancel handler:nil]];
    [self presentViewController:ac animated:YES completion:nil];
}

- (void)centralManagerDidUpdateState:(CBCentralManager *)central {
    if (central.state == CBManagerStateUnauthorized) {
        [self stopFilteredScanWithReason:@"unauthorized"];
        [self appendLog:@"ERR" message:@"Bluetooth permission denied/unauthorized."];
        [self presentBluetoothSettingsAlert:(self.isVI ? @"Thiếu quyền Bluetooth" : @"Bluetooth Permission Needed")
                                        message:(self.isVI ? @"Hãy bật quyền Bluetooth cho ứng dụng trong Cài đặt." : @"Enable Bluetooth permission for this app in Settings.")];
    } else if (central.state == CBManagerStatePoweredOff) {
        [self stopFilteredScanWithReason:@"powered off"];
        [self appendLog:@"ERR" message:@"Bluetooth is powered off."];
    } else if (central.state == CBManagerStatePoweredOn) {
        [self appendLog:@"BLE" message:@"Bluetooth powered on (standby until user taps Scan)."];
    }
}

- (void)onEraseTapped:(id)sender {
    [self stopFilteredScanWithReason:@"erase action"];
    if (self.eacsSentOnce) {
        [self appendLog:@"ERR" message:@"Blocked duplicate NeRDCommandEACS (single-shot guard active)."];
        retur[self didScanWithUUIDs:serviceUUIDs];
    }
    NSString *pin = [self.pinField.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (pin.length != 6) {
        [self appendLog:@"ERR" message:(self.isVI ? @"Vui lòng nhập đủ 6 ký tự PIN." : @"Please enter a 6-char PIN.")];
        [self.pinField becomeFirstResponder];
        retur[self didScanWithUUIDs:serviceUUIDs];
    }
    self.eacsSentOnce = YE[self didScanWithUUIDs:serviceUUIDs];
    [self appendLog:@"OUT" message:[NSString stringWithFormat:@"Guarded NeRDCommandEACS prepared once (PIN len=%lu).", (unsigned long)pin.length]];
}

@end

@interface EraserIOSAppDelegate : UIResponder <UIApplicationDelegate>
@property (nonatomic, strong) UIWindow *window;
@end

@implementation EraserIOSAppDelegate
- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)launchOptions {
    self.window = [[UIWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
    self.window.rootViewController = [[EraserIOSViewController alloc] init];
    [self.window makeKeyAndVisible];
    return YE[self didScanWithUUIDs:serviceUUIDs];
}
@end

int main(int argc, char * argv[]) {
    @autoreleasepool {
        return UIApplicationMain(argc, argv, nil, NSStringFromClass([EraserIOSAppDelegate class]));
    }
}

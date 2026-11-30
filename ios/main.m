#import <UIKit/UIKit.h>
#import <CoreBluetooth/CoreBluetooth.h>

static NSString *AppVersionString(void) {
    NSString *ver = [[[NSBundle mainBundle] infoDictionary] objectForKey:@"CFBundleShortVersionString"];
    if (![ver isKindOfClass:[NSString class]] || ver.length == 0) {
        ver = @"1.0.0";
    }
    if ([ver.lowercaseString hasPrefix:@"v."]) {
        return ver;
    }
    return [NSString stringWithFormat:@"v. %@", ver];
}

@interface EraserIOSViewController : UIViewController <CBCentralManagerDelegate>
@property (nonatomic, strong) CBCentralManager *centralManager;
@property (nonatomic, strong) UISwitch *langSwitch;
@property (nonatomic, strong) UILabel *versionLabel;
@property (nonatomic, strong) UILabel *statusLabel;
@property (nonatomic, strong) UILabel *pinNoteLabel;
@property (nonatomic, strong) UITextField *pinField;
@property (nonatomic, strong) UIButton *clearPinBtn;
@property (nonatomic, strong) UIButton *eraseBtn;
@property (nonatomic, strong) UIButton *copyLogBtn;
@property (nonatomic, strong) UIButton *clearLogBtn;
@property (nonatomic, strong) UITextView *logView;
@property (nonatomic, assign) BOOL isVI;
@property (nonatomic, assign) BOOL eacsSentOnce;
@end

@implementation EraserIOSViewController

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
    self.isVI = YES;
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
    self.langSwitch.on = YES;
    self.langSwitch.onTintColor = [UIColor colorWithRed:1.0 green:0.42 blue:0.0 alpha:1.0];
    [self.langSwitch addTarget:self action:@selector(onLangChanged:) forControlEvents:UIControlEventValueChanged];
    [self.view addSubview:self.langSwitch];

    self.statusLabel = [[UILabel alloc] initWithFrame:CGRectMake(16, 90, self.view.bounds.size.width - 32, 44)];
    self.statusLabel.textColor = [UIColor colorWithRed:0.82 green:0.82 blue:0.86 alpha:1.0];
    self.statusLabel.font = [UIFont systemFontOfSize:13];
    self.statusLabel.numberOfLines = 2;
    [self.view addSubview:self.statusLabel];

    self.pinField = [[UITextField alloc] initWithFrame:CGRectMake(16, 144, self.view.bounds.size.width - 118, 44)];
    self.pinField.backgroundColor = [UIColor colorWithRed:0.12 green:0.12 blue:0.14 alpha:1.0];
    self.pinField.textColor = [UIColor whiteColor];
    self.pinField.textAlignment = NSTextAlignmentCenter;
    self.pinField.font = [UIFont monospacedSystemFontOfSize:20 weight:UIFontWeightBold];
    self.pinField.layer.cornerRadius = 10;
    [self.view addSubview:self.pinField];

    self.clearPinBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    self.clearPinBtn.frame = CGRectMake(self.view.bounds.size.width - 94, 144, 78, 44);
    self.clearPinBtn.backgroundColor = [UIColor colorWithRed:0.16 green:0.16 blue:0.19 alpha:1.0];
    [self.clearPinBtn setTitleColor:[UIColor colorWithRed:1.0 green:0.48 blue:0.10 alpha:1.0] forState:UIControlStateNormal];
    self.clearPinBtn.layer.cornerRadius = 10;
    [self.clearPinBtn addTarget:self action:@selector(onClearPin:) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:self.clearPinBtn];

    self.pinNoteLabel = [[UILabel alloc] initWithFrame:CGRectMake(16, 194, self.view.bounds.size.width - 32, 34)];
    self.pinNoteLabel.textColor = [UIColor colorWithRed:0.65 green:0.65 blue:0.70 alpha:1.0];
    self.pinNoteLabel.font = [UIFont systemFontOfSize:11];
    self.pinNoteLabel.numberOfLines = 2;
    [self.view addSubview:self.pinNoteLabel];

    self.eraseBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    self.eraseBtn.frame = CGRectMake(16, 236, self.view.bounds.size.width - 32, 46);
    self.eraseBtn.backgroundColor = [UIColor colorWithRed:1.0 green:0.42 blue:0.0 alpha:1.0];
    [self.eraseBtn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    self.eraseBtn.titleLabel.font = [UIFont boldSystemFontOfSize:15];
    self.eraseBtn.layer.cornerRadius = 12;
    [self.eraseBtn addTarget:self action:@selector(onEraseTapped:) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:self.eraseBtn];

    self.copyLogBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    self.copyLogBtn.frame = CGRectMake(16, 294, 96, 30);
    self.copyLogBtn.backgroundColor = [UIColor colorWithRed:0.15 green:0.15 blue:0.18 alpha:1.0];
    [self.copyLogBtn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    self.copyLogBtn.titleLabel.font = [UIFont systemFontOfSize:12];
    self.copyLogBtn.layer.cornerRadius = 8;
    [self.copyLogBtn addTarget:self action:@selector(onCopyLog:) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:self.copyLogBtn];

    self.clearLogBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    self.clearLogBtn.frame = CGRectMake(120, 294, 96, 30);
    self.clearLogBtn.backgroundColor = [UIColor colorWithRed:0.20 green:0.12 blue:0.12 alpha:1.0];
    [self.clearLogBtn setTitleColor:[UIColor colorWithRed:1.0 green:0.62 blue:0.62 alpha:1.0] forState:UIControlStateNormal];
    self.clearLogBtn.titleLabel.font = [UIFont systemFontOfSize:12];
    self.clearLogBtn.layer.cornerRadius = 8;
    [self.clearLogBtn addTarget:self action:@selector(onClearLog:) forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:self.clearLogBtn];

    CGFloat logTop = 332;
    self.logView = [[UITextView alloc] initWithFrame:CGRectMake(16, logTop, self.view.bounds.size.width - 32, self.view.bounds.size.height - logTop - 24)];
    self.logView.backgroundColor = [UIColor colorWithRed:0.09 green:0.09 blue:0.11 alpha:1.0];
    self.logView.textColor = [UIColor colorWithRed:0.72 green:0.95 blue:0.78 alpha:1.0];
    self.logView.font = [UIFont monospacedSystemFontOfSize:11 weight:UIFontWeightRegular];
    self.logView.editable = NO;
    self.logView.layer.cornerRadius = 10;
    [self.view addSubview:self.logView];

    [self applyLanguage];
    self.centralManager = [[CBCentralManager alloc] initWithDelegate:self queue:nil];
    [self appendLog:@"UI" message:[NSString stringWithFormat:@"iOS ready (%@).", AppVersionString()]];
}

- (void)applyLanguage {
    self.versionLabel.text = AppVersionString();
    self.statusLabel.text = self.isVI ?
        @"Đưa thiết bị đích vào Nearby Recovery và chuẩn bị phiên ghép đôi." :
        @"Put target in Nearby Recovery and prepare pairing session.";
    self.pinField.placeholder = self.isVI ? @"Mã PIN (6 số)" : @"PIN (6 digits)";
    self.pinNoteLabel.text = self.isVI ?
        @"Mã PIN 6 số hiển thị trên thiết bị đích khi ghép đôi; không có sẵn khi mới quét." :
        @"6-digit PIN appears on target when pairing starts; not in passive BLE adv.";
    [self.clearPinBtn setTitle:(self.isVI ? @"Xóa PIN" : @"Clear") forState:UIControlStateNormal];
    [self.eraseBtn setTitle:(self.isVI ? @"Xóa thiết bị (EACS)" : @"Erase (EACS)") forState:UIControlStateNormal];
    [self.copyLogBtn setTitle:@"Copy Log" forState:UIControlStateNormal];
    [self.clearLogBtn setTitle:@"Clear Log" forState:UIControlStateNormal];
}

- (void)onLangChanged:(UISwitch *)sender {
    self.isVI = sender.isOn;
    [self applyLanguage];
}

- (void)onClearPin:(id)sender {
    self.pinField.text = @"";
}

- (void)onCopyLog:(id)sender {
    if (self.logView.text.length == 0) return;
    [UIPasteboard generalPasteboard].string = self.logView.text;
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
        [self appendLog:@"ERR" message:@"Bluetooth permission denied/unauthorized."];
        [self presentBluetoothSettingsAlert:(self.isVI ? @"Thiếu quyền Bluetooth" : @"Bluetooth Permission Needed")
                                        message:(self.isVI ? @"Hãy bật quyền Bluetooth cho ứng dụng trong Cài đặt." : @"Enable Bluetooth permission for this app in Settings.")];
    } else if (central.state == CBManagerStatePoweredOff) {
        [self appendLog:@"ERR" message:@"Bluetooth is powered off."];
    } else if (central.state == CBManagerStatePoweredOn) {
        [self appendLog:@"BLE" message:@"Bluetooth powered on."];
    }
}

- (void)onEraseTapped:(id)sender {
    if (self.eacsSentOnce) {
        [self appendLog:@"ERR" message:@"Blocked duplicate NeRDCommandEACS (single-shot guard active)."];
        return;
    }
    NSString *pin = [self.pinField.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (pin.length != 6) {
        [self appendLog:@"ERR" message:(self.isVI ? @"Vui lòng nhập đủ 6 ký tự PIN." : @"Please enter a 6-char PIN.")];
        return;
    }
    self.eacsSentOnce = YES;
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
    return YES;
}
@end

int main(int argc, char * argv[]) {
    @autoreleasepool {
        return UIApplicationMain(argc, argv, nil, NSStringFromClass([EraserIOSAppDelegate class]));
    }
}

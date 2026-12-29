#import "HTPN.h"
#import <objc/runtime.h>

static NSTimeInterval lastTouch;

NSUserDefaults *HTPNPrefs(void) {
    static NSUserDefaults *d;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        d = [[NSUserDefaults alloc] initWithSuiteName:@"com.xxhtpnxx.safarihtpn"];
        [d registerDefaults:@{
            @"dock": @YES, @"address": @YES, @"strip": @YES, @"iconsOnly": @NO, @"perRow": @8, @"rowCount": @2, @"googleSuggest": @NO, @"translateTo": @"vi",
            @"blockApp": @YES, @"blockCookie": @YES, @"blockRedirect": @YES,
        }];
    });
    return d;
}

BOOL HTPNFlag(NSString *key) { return [HTPNPrefs() boolForKey:key]; }
void HTPNSetFlag(NSString *key, BOOL on) { HTPNSetValue(key, @(on)); }
NSInteger HTPNPerRow(void) { return MIN(8, MAX(5, [HTPNPrefs() integerForKey:@"perRow"])); }

NSInteger HTPNRowCount(void) { return MIN(3, MAX(1, [HTPNPrefs() integerForKey:@"rowCount"])); }

// Safari chạy trong sandbox nên không đọc chung cfprefs với app Cài đặt. Hai bên trao đổi
// qua một tệp trong /var/jb/var/mobile. Không truy cập được thì cài đặt trong Safari vẫn dùng bình thường.
static NSString *SharedPath(void) { return @"/var/jb/var/mobile/Library/Preferences/com.xxhtpnxx.safarihtpn.shared.plist"; }
BOOL HTPNSharedReadable(void) { return [NSDictionary dictionaryWithContentsOfFile:SharedPath()] != nil; }

void HTPNSetValue(NSString *key, id value) {
    [HTPNPrefs() setObject:value forKey:key];
    NSMutableDictionary *all = [NSMutableDictionary dictionaryWithContentsOfFile:SharedPath()] ?: [NSMutableDictionary new];
    all[key] = @{@"v": value, @"t": @(NSDate.date.timeIntervalSince1970)};
    [all writeToFile:SharedPath() atomically:YES];
}

void HTPNPullShared(void) {
    NSDictionary *all = [NSDictionary dictionaryWithContentsOfFile:SharedPath()];
    double last = [HTPNPrefs() doubleForKey:@"pulled"], newest = last;
    NSArray *flags = @[@"dock", @"address", @"strip", @"iconsOnly", @"blockApp", @"blockCookie", @"blockRedirect", @"googleSuggest", @"perRow", @"rowCount"];
    for (NSString *key in all) {
        NSDictionary *e = [all[key] isKindOfClass:NSDictionary.class] ? all[key] : nil;
        double t = [e[@"t"] isKindOfClass:NSNumber.class] ? [e[@"t"] doubleValue] : 0;
        if (t <= last) continue;
        newest = MAX(newest, t);
        BOOL number = [flags containsObject:key] && [e[@"v"] isKindOfClass:NSNumber.class];
        BOOL text = [key isEqual:@"translateTo"] && [e[@"v"] isKindOfClass:NSString.class];
        if (number || text) [HTPNPrefs() setObject:e[@"v"] forKey:key];
    }
    if (newest > last) [HTPNPrefs() setDouble:newest forKey:@"pulled"];
}

static void SharedChanged(CFNotificationCenterRef c, void *o, CFStringRef n, const void *obj, CFDictionaryRef info) {
    dispatch_async(dispatch_get_main_queue(), ^{ HTPNPullShared(); HTPNDockReload(); });
}
NSTimeInterval HTPNSinceTouch(void) { return NSProcessInfo.processInfo.systemUptime - lastTouch; }

void HTPNSwizzle(Class cls, SEL sel, id (^make)(IMP)) {
    Method m = cls ? class_getInstanceMethod(cls, sel) : NULL;
    if (!m) return;
    // Method kế thừa thì thêm bản riêng cho cls, để không đổi class cha.
    class_addMethod(cls, sel, method_getImplementation(m), method_getTypeEncoding(m));
    m = class_getInstanceMethod(cls, sel);
    method_setImplementation(m, imp_implementationWithBlock(make(method_getImplementation(m))));
}

UIWindow *HTPNWindow(void) {
    UIWindow *fallback = nil;
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:UIWindowScene.class] || scene.activationState == UISceneActivationStateUnattached) continue;
        for (UIWindow *w in ((UIWindowScene *)scene).windows) {
            if (w.hidden || w.windowLevel != UIWindowLevelNormal || !w.rootViewController) continue;
            if (w.isKeyWindow && scene.activationState == UISceneActivationStateForegroundActive) return w;
            if (!fallback) fallback = w;
        }
    }
    return fallback;
}

UIViewController *HTPNTop(void) {
    UIViewController *vc = HTPNWindow().rootViewController;
    while (vc.presentedViewController && !vc.presentedViewController.isBeingDismissed) vc = vc.presentedViewController;
    return vc;
}

UIColor *HTPNColor(NSString *name) {
    static NSDictionary *table;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        table = @{ // tối, sáng
            @"bg": @[@0x10161D, @0xFFFFFF], @"ink": @[@0xF2F5F7, @0x17212B], @"mut": @[@0xA3B0BC, @0x55636F],
            @"bar": @[@0x171B20, @0xF7F8FA], @"key": @[@0x282E35, @0xE6EAEE], @"line": @[@0x30373F, @0xD3DBE1],
            @"accent": @[@0x6FB1FF, @0x0A66D6], @"onAccent": @[@0x04203F, @0xFFFFFF],
        };
    });
    NSArray *pair = table[name];
    return [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *t) {
        unsigned v = [pair[t.userInterfaceStyle == UIUserInterfaceStyleDark ? 0 : 1] unsignedIntValue];
        return [UIColor colorWithRed:((v >> 16) & 255) / 255.0 green:((v >> 8) & 255) / 255.0 blue:(v & 255) / 255.0 alpha:1];
    }];
}

void HTPNToast(NSString *text, NSString *button, void (^action)(void)) {
    UIWindow *w = HTPNWindow();
    if (!w) return;
    static __weak UIView *current;
    [current removeFromSuperview];
    UIView *box = [UIView new];
    box.backgroundColor = HTPNColor(@"bar");
    box.layer.cornerRadius = 18;
    box.layer.borderWidth = 1;
    box.layer.borderColor = UIColor.separatorColor.CGColor;
    UILabel *label = [UILabel new];
    label.text = text;
    label.numberOfLines = 3;
    label.font = [UIFont systemFontOfSize:14];
    label.textColor = HTPNColor(@"ink");
    UIStackView *row = [[UIStackView alloc] initWithArrangedSubviews:@[label]];
    row.spacing = 12;
    row.alignment = UIStackViewAlignmentCenter;
    if (button) {
        __weak UIView *weakBox = box;
        UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem primaryAction:[UIAction actionWithTitle:button image:nil identifier:nil handler:^(UIAction *a) {
            [weakBox removeFromSuperview];
            if (action) action();
        }]];
        b.tintColor = HTPNColor(@"accent");
        b.titleLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];
        [b setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
        [b setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
        [row addArrangedSubview:b];
    }
    box.translatesAutoresizingMaskIntoConstraints = row.translatesAutoresizingMaskIntoConstraints = NO;
    [box addSubview:row];
    [w addSubview:box];
    [NSLayoutConstraint activateConstraints:@[
        [row.leadingAnchor constraintEqualToAnchor:box.leadingAnchor constant:16],
        [row.trailingAnchor constraintEqualToAnchor:box.trailingAnchor constant:-16],
        [row.topAnchor constraintEqualToAnchor:box.topAnchor constant:10],
        [row.bottomAnchor constraintEqualToAnchor:box.bottomAnchor constant:-10],
        [box.topAnchor constraintEqualToAnchor:w.safeAreaLayoutGuide.topAnchor constant:8],
        [box.centerXAnchor constraintEqualToAnchor:w.centerXAnchor],
        [box.widthAnchor constraintLessThanOrEqualToAnchor:w.widthAnchor constant:-32],
    ]];
    current = box;
    __weak UIView *weakBox = box;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)((button ? 6 : 2.5) * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [weakBox removeFromSuperview];
    });
}

void HTPNConfirm(NSString *title, NSString *message, NSString *button, void (^action)(void)) {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:title message:message preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:@"Hủy" style:UIAlertActionStyleCancel handler:nil]];
    [a addAction:[UIAlertAction actionWithTitle:button style:UIAlertActionStyleDestructive handler:^(UIAlertAction *x) { action(); }]];
    [HTPNTop() presentViewController:a animated:YES completion:nil];
}

void HTPNPrompt(NSString *title, NSString *placeholder, NSString *text, NSString *button, void (^done)(NSString *)) {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:title message:nil preferredStyle:UIAlertControllerStyleAlert];
    [a addTextFieldWithConfigurationHandler:^(UITextField *f) {
        f.placeholder = placeholder;
        f.text = text;
        f.clearButtonMode = UITextFieldViewModeWhileEditing;
        f.autocapitalizationType = UITextAutocapitalizationTypeNone;
        f.autocorrectionType = UITextAutocorrectionTypeNo;
    }];
    __weak UIAlertController *weakAlert = a;
    [a addAction:[UIAlertAction actionWithTitle:@"Hủy" style:UIAlertActionStyleCancel handler:nil]];
    [a addAction:[UIAlertAction actionWithTitle:button style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
        NSString *v = [weakAlert.textFields.firstObject.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        if (v.length) done(v);
    }]];
    [HTPNTop() presentViewController:a animated:YES completion:nil];
}

__attribute__((constructor)) static void HTPNInit(void) {
    @autoreleasepool {
        // Safari sập 3 lần liên tiếp ngay sau khi mở: bỏ qua tweak ở lần mở này.
        NSInteger crashes = [HTPNPrefs() integerForKey:@"unfinishedLaunches"];
        if (crashes >= 3) {
            [HTPNPrefs() setInteger:0 forKey:@"unfinishedLaunches"];
            NSLog(@"[SafariHTPN] tam tat sau %ld lan sap", (long)crashes);
            return;
        }
        [HTPNPrefs() setInteger:crashes + 1 forKey:@"unfinishedLaunches"];
        void (^healthy)(void) = ^{ [HTPNPrefs() setInteger:0 forKey:@"unfinishedLaunches"]; };
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 8 * NSEC_PER_SEC), dispatch_get_main_queue(), healthy);

        HTPNSwizzle(UIApplication.class, @selector(sendEvent:), ^id(IMP original) {
            return ^(UIApplication *self, UIEvent *event) {
                if (event.type == UIEventTypeTouches) lastTouch = event.timestamp;
                ((void (*)(id, SEL, UIEvent *))original)(self, @selector(sendEvent:), event);
            };
        });
        HTPNWebInstallHooks();
        HTPNInstallLayoutHooks();

        NSNotificationCenter *nc = NSNotificationCenter.defaultCenter;
        [nc addObserverForName:UISceneDidActivateNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *n) { HTPNPullShared(); HTPNDockAttach(); }];
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), NULL, SharedChanged, CFSTR("com.xxhtpnxx.safarihtpn.changed"), NULL, CFNotificationSuspensionBehaviorDeliverImmediately);
        [nc addObserverForName:UIApplicationDidEnterBackgroundNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *n) {
            healthy(); // tự thoát ra ngoài thì không tính là sập
            [HTPNDownloads.shared save];
        }];
    }
}

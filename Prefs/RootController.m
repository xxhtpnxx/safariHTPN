#import <UIKit/UIKit.h>

@interface PSSpecifier : NSObject
- (id)propertyForKey:(NSString *)key;
@end

@interface PSListController : UIViewController {
    NSMutableArray *_specifiers;
}
- (NSMutableArray *)loadSpecifiersFromPlistName:(NSString *)name target:(id)target;
@end

// Cùng tệp với SharedPath() trong Core.m. Mỗi khóa kèm thời điểm đổi, để Safari biết thay đổi nào mới hơn.
static NSString *const kShared = @"/var/jb/var/mobile/Library/Preferences/com.xxhtpnxx.safarihtpn.shared.plist";

@interface HTPNRootListController : PSListController
@end

@implementation HTPNRootListController
- (NSArray *)specifiers {
    if (!_specifiers) _specifiers = [self loadSpecifiersFromPlistName:@"Root" target:self];
    return _specifiers;
}
- (id)readPreferenceValue:(PSSpecifier *)s {
    NSDictionary *entry = [NSDictionary dictionaryWithContentsOfFile:kShared][[s propertyForKey:@"key"] ?: @""];
    return ([entry isKindOfClass:NSDictionary.class] ? entry[@"v"] : nil) ?: [s propertyForKey:@"default"];
}
- (void)setPreferenceValue:(id)value specifier:(PSSpecifier *)s {
    NSString *key = [s propertyForKey:@"key"];
    if (!key || !value) return;
    NSMutableDictionary *all = [NSMutableDictionary dictionaryWithContentsOfFile:kShared] ?: [NSMutableDictionary new];
    all[key] = @{@"v": value, @"t": @(NSDate.date.timeIntervalSince1970)};
    if (![all writeToFile:kShared atomically:YES]) {
        UIAlertController *a = [UIAlertController alertControllerWithTitle:@"Không lưu được cài đặt" message:kShared preferredStyle:UIAlertControllerStyleAlert];
        [a addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleDefault handler:nil]];
        [self presentViewController:a animated:YES completion:nil];
        return;
    }
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), CFSTR("com.xxhtpnxx.safarihtpn.changed"), NULL, NULL, YES);
}
@end

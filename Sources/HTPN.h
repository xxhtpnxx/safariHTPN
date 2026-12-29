#import <UIKit/UIKit.h>
#import <WebKit/WebKit.h>

#ifdef __cplusplus
extern "C" {
#endif

// Core.m
NSUserDefaults *HTPNPrefs(void);
BOOL HTPNFlag(NSString *key);
void HTPNSetFlag(NSString *key, BOOL on);
void HTPNSetValue(NSString *key, id value); // ghi cả cho app Cài đặt
void HTPNPullShared(void); // nhận thay đổi từ app Cài đặt
BOOL HTPNSharedReadable(void);
NSInteger HTPNPerRow(void);
NSInteger HTPNRowCount(void);
UIWindow *HTPNWindow(void);
UIViewController *HTPNTop(void);
void HTPNToast(NSString *text, NSString *button, void (^action)(void));
void HTPNConfirm(NSString *title, NSString *message, NSString *button, void (^action)(void));
void HTPNPrompt(NSString *title, NSString *placeholder, NSString *text, NSString *button, void (^done)(NSString *value));
/// Thay một method; `make` nhận IMP gốc và trả về block thay thế.
void HTPNSwizzle(Class cls, SEL sel, id (^make)(IMP original));
UIColor *HTPNColor(NSString *name);
NSTimeInterval HTPNSinceTouch(void);

// Web.mm
void HTPNWebInstallHooks(void);
WKWebView *HTPNActiveWebView(void);
void HTPNOpenInput(NSString *input);
NSURL *HTPNURLFromInput(NSString *input); // nil: là từ khóa tìm kiếm
void HTPNSearch(NSString *words);
void HTPNZoom(double by);
void HTPNToggleDark(void);
BOOL HTPNIsDark(WKWebView *web);
void HTPNTranslate(void);
NSArray<NSDictionary *> *HTPNMediaFor(WKWebView *web);
NSInteger HTPNBlockedCount(WKWebView *web, NSString *kind); // kind nil = tổng
void HTPNVideoScript(WKWebView *web, NSString *js);
NSMutableSet *HTPNAllowedHosts(void);
void HTPNSetHostAllowed(NSString *host, BOOL allowed);

// Tabs.m
NSArray *HTPNTabs(void);
id HTPNActiveTab(void);
NSString *HTPNTabTitle(id tab);
NSString *HTPNTabHost(id tab);
WKWebView *HTPNTabWebView(id tab);
BOOL HTPNSelectTab(id tab);
BOOL HTPNCloseTab(id tab);
void HTPNNewTab(void);
void HTPNReopenTab(void);
void HTPNStepTab(NSInteger step);
BOOL HTPNIsPrivate(void);
BOOL HTPNNativeTabsOpen(void);
/// Chạy lần lượt các lệnh của BrowserController tới khi `worked` đúng.
void HTPNBrowser(NSArray<NSString *> *commands, BOOL (^worked)(void), NSString *fail);
int HTPNBrowserFlag(NSString *name); // -1: không có
void HTPNHideNativeBars(BOOL hide);
void HTPNInstallLayoutHooks(void);
BOOL HTPNLoadInActiveTab(NSURL *url);
NSString *HTPNDiagnostics(void);
void HTPNShowNativeDownloads(void);

// Actions.m
NSArray<NSString *> *HTPNAllActions(void);
NSString *HTPNActionTitle(NSString *action);
NSString *HTPNActionSymbol(NSString *action);
NSArray<NSArray<NSString *> *> *HTPNRows(void); // 1 đến 3 hàng đang hiện
void HTPNSetRows(NSArray<NSArray<NSString *> *> *rows);
void HTPNRun(NSString *action);

// Panels.m
void HTPNShowBlock(void);
void HTPNShowMedia(void);
void HTPNShowDownloads(void);
void HTPNShowTabs(void);
void HTPNShowSettings(void);

// Overlay.m
void HTPNShowCustomize(void);
void HTPNEditAddress(void);
BOOL HTPNOverlayOpen(void);

// Folder.m
NSString *HTPNFolderName(void); // nil: chưa chọn
void HTPNPickFolder(void (^done)(void));
void HTPNForgetFolder(void);
/// Chuyển tệp vào thư mục đã chọn; trả về bookmark của tệp mới, nil nếu không được.
NSData *HTPNExport(NSString *path, NSString *folder);

// Dock.m
void HTPNDockAttach(void);
void HTPNDockReload(void);
/// Chiều cao phần đáy trang đang bị thanh che, 0 khi thanh ẩn.
CGFloat HTPNDockHeight(void);
CGFloat HTPNTopHeight(void); // dải tab phía trên, không tính thanh trạng thái

#ifdef __cplusplus
}
#endif

typedef NS_ENUM(NSInteger, HTPNState) { HTPNPaused, HTPNRunning, HTPNDone, HTPNFailed };

@interface HTPNItem : NSObject
@property (atomic, copy) NSString *name, *folder, *message;
@property (atomic, strong) NSURL *url;
@property (atomic) HTPNState state;
@property (atomic) long long total, received;
@property (atomic) double speed;
@property (atomic, copy) NSArray<NSNumber *> *fractions;
@property (nonatomic, readonly) NSString *path;
@property (atomic, copy) NSData *mark; // khác nil: tệp đã chuyển sang app Tệp
- (void)resume;
- (void)pause;
@end

@interface HTPNDownloads : NSObject
@property (nonatomic, readonly) NSArray<HTPNItem *> *items;
+ (instancetype)shared;
- (void)add:(NSURL *)url title:(NSString *)title web:(WKWebView *)web;
- (void)remove:(HTPNItem *)item;
- (NSInteger)activeCount;
- (void)save;
@end

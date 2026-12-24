// Tab là phần duy nhất phải dùng API riêng của Safari. Tên method đổi theo iOS, nên mỗi
// việc thử lần lượt vài tên và báo không hỗ trợ thay vì gọi bừa.
#import "HTPN.h"
#import <objc/runtime.h>
#import <sys/utsname.h>

static id Get(id obj, NSArray<NSString *> *names) {
    for (NSString *n in names) {
        SEL s = NSSelectorFromString(n);
        if (![obj respondsToSelector:s]) continue;
        NSMethodSignature *sig = [obj methodSignatureForSelector:s];
        if (sig.numberOfArguments != 2 || sig.methodReturnType[0] != '@') continue;
        id (*call)(id, SEL) = (id (*)(id, SEL))[obj methodForSelector:s];
        id v = call(obj, s);
        if (v) return v;
    }
    return nil;
}

/// Tham số đối tượng đầu tiên nhận `arg`; các tham số khác bằng 0/NO/nil.
static BOOL Call(id obj, NSArray<NSString *> *names, id arg) {
    for (NSString *n in names) {
        SEL s = NSSelectorFromString(n);
        if (![obj respondsToSelector:s]) continue;
        NSMethodSignature *sig = [obj methodSignatureForSelector:s];
        NSInvocation *inv = [NSInvocation invocationWithMethodSignature:sig];
        inv.selector = s;
        BOOL used = NO;
        for (NSUInteger i = 2; i < sig.numberOfArguments; i++) {
            const char *t = [sig getArgumentTypeAtIndex:i];
            if (t[0] == '@' && !used) {
                __unsafe_unretained id raw = arg;
                [inv setArgument:&raw atIndex:i];
                used = YES;
            } else {
                NSUInteger size = 0;
                NSGetSizeAndAlignment(t, &size, NULL);
                void *zero = calloc(1, MAX(size, 8));
                [inv setArgument:zero atIndex:i];
                free(zero);
            }
        }
        [inv invokeWithTarget:obj];
        return YES;
    }
    return NO;
}

static BOOL Interesting(NSString *type) {
    return [type containsString:@"Browser"] || [type containsString:@"Tab"];
}

/// Đi theo các ivar kiểu Browser*/Tab* từ root view controller để tìm đối tượng của Safari.
static id Find(NSString *name) {
    static NSMapTable *cache;
    if (!cache) cache = [NSMapTable strongToWeakObjectsMapTable];
    id c = [cache objectForKey:name];
    if (c) return c;
    Class target = NSClassFromString(name);
    UIWindow *w = HTPNWindow();
    if (!target || !w.rootViewController) return nil;
    NSMutableArray *queue = [NSMutableArray arrayWithObject:w.rootViewController];
    if (w.windowScene.delegate) [queue addObject:w.windowScene.delegate];
    if (UIApplication.sharedApplication.delegate) [queue addObject:UIApplication.sharedApplication.delegate];
    [queue addObject:UIApplication.sharedApplication];
    NSHashTable *seen = [NSHashTable hashTableWithOptions:NSPointerFunctionsObjectPointerPersonality];
    for (NSUInteger i = 0; i < queue.count && i < 300; i++) {
        id obj = queue[i];
        if ([seen containsObject:obj]) continue;
        [seen addObject:obj];
        if ([obj isKindOfClass:target]) { [cache setObject:obj forKey:name]; return obj; }
        if ([obj isKindOfClass:UIViewController.class]) [queue addObjectsFromArray:((UIViewController *)obj).childViewControllers];
        for (NSString *n in @[@"tabController", @"browserController"]) {
            id v = Get(obj, @[n]);
            if (v) [queue addObject:v];
        }
        for (Class k = object_getClass(obj); k && ![NSStringFromClass(k) hasPrefix:@"UI"] && ![NSStringFromClass(k) hasPrefix:@"NS"]; k = class_getSuperclass(k)) {
            unsigned count = 0;
            Ivar *ivars = class_copyIvarList(k, &count);
            for (unsigned j = 0; j < count; j++) {
                const char *t = ivar_getTypeEncoding(ivars[j]);
                if (!t || strncmp(t, "@\"", 2) || t[2] == '<' || !Interesting(@(t))) continue;
                id v = object_getIvar(obj, ivars[j]);
                if (v) [queue addObject:v];
            }
            free(ivars);
        }
    }
    return nil;
}

static id FindController(void) { return Find(@"TabController"); }

NSArray *HTPNTabs(void) {
    id v = Get(FindController(), @[@"currentTabDocuments", @"tabs", @"currentTabs", @"tabDocuments", @"allTabDocuments"]);
    if ([v isKindOfClass:NSOrderedSet.class]) v = [v array];
    return [v isKindOfClass:NSArray.class] ? [v copy] : @[];
}

id HTPNActiveTab(void) { return Get(FindController(), @[@"activeTab", @"activeTabDocument"]); }

WKWebView *HTPNTabWebView(id tab) {
    id v = Get(tab, @[@"webView"]) ?: Get(Get(tab, @[@"tabDocument"]), @[@"webView"]);
    return [v isKindOfClass:WKWebView.class] ? v : nil;
}

static NSURL *TabURL(id tab) {
    id v = HTPNTabWebView(tab).URL ?: Get(tab, @[@"URL", @"url", @"URLString", @"URLForSharing"]);
    if ([v isKindOfClass:NSString.class]) v = [NSURL URLWithString:v];
    return [v isKindOfClass:NSURL.class] ? v : nil;
}

NSString *HTPNTabHost(id tab) {
    NSString *h = TabURL(tab).host ?: @"";
    return [h hasPrefix:@"www."] ? [h substringFromIndex:4] : h;
}

NSString *HTPNTabTitle(id tab) {
    id v = Get(tab, @[@"title", @"tabTitle", @"titleForDisplay"]);
    if ([v isKindOfClass:NSString.class] && [v length]) return v;
    NSString *t = HTPNTabWebView(tab).title;
    if (t.length) return t;
    NSString *h = HTPNTabHost(tab);
    return h.length ? h : @"Tab mới";
}

BOOL HTPNSelectTab(id tab) {
    return tab && Call(FindController(), @[@"setActiveTab:", @"setActiveTab:animated:", @"setActiveTabDocument:animated:", @"setActiveTabDocument:"], tab);
}

BOOL HTPNCloseTab(id tab) {
    return tab && Call(FindController(), @[@"closeTab:", @"closeTab:animated:", @"closeTabDocument:animated:", @"closeTabDocument:"], tab);
}

/// Thử từng lệnh, chỉ chuyển sang lệnh sau khi lệnh trước không tạo ra tab nào.
static void TryNewTab(NSUInteger step, NSUInteger count, id active, BOOL blank) {
    NSArray *commands = @[@[@"BrowserController", @"openNewTab:"], @[@"BrowserController", @"createNewTab"],
                          @[@"BrowserController", @"newTabAlternativeKeyPressed"], @[@"TabController", @"insertNewBlankTabDocumentAnimated:"]];
    while (step < commands.count && !Call(Find(commands[step][0]), @[commands[step][1]], nil)) step++;
    if (step >= commands.count) {
        HTPNToast(@"Không mở được tab mới", @"Copy chẩn đoán", ^{ UIPasteboard.generalPasteboard.string = HTPNDiagnostics(); });
        return;
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 7 * NSEC_PER_SEC / 10), dispatch_get_main_queue(), ^{
        if (HTPNTabs().count > count || HTPNActiveTab() != active) { HTPNDockReload(); return; }
        if (blank) { HTPNToast(@"Bạn đang ở tab trống", nil, nil); return; } // Safari dùng lại tab trống sẵn có
        TryNewTab(step + 1, count, active, blank);
    });
}

void HTPNNewTab(void) { TryNewTab(0, HTPNTabs().count, HTPNActiveTab(), HTPNActiveWebView().URL.host == nil); }

BOOL HTPNLoadInActiveTab(NSURL *url) {
    return Call(HTPNActiveTab(), @[@"loadURL:userDriven:", @"loadURL:title:deferNavigationWhenNotActive:skipSyncableTabUpdates:"], url)
        || Call(Find(@"BrowserController"), @[@"loadURLInNewTab:inBackground:"], url);
}

static int Flag(id obj, NSString *name) {
    SEL s = NSSelectorFromString(name);
    if (![obj respondsToSelector:s]) return -1;
    NSMethodSignature *sig = [obj methodSignatureForSelector:s];
    if (sig.numberOfArguments != 2 || !strchr("Bc", sig.methodReturnType[0])) return -1;
    return ((BOOL (*)(id, SEL))[obj methodForSelector:s])(obj, s) ? 1 : 0;
}

int HTPNBrowserFlag(NSString *name) { return Flag(Find(@"BrowserController"), name); }
BOOL HTPNIsPrivate(void) { return HTPNBrowserFlag(@"isPrivateBrowsingEnabled") == 1; }
BOOL HTPNNativeTabsOpen(void) { return Flag(FindController(), @"isShowingTabView") == 1; }

static void TryBrowser(NSArray<NSString *> *names, NSUInteger i, BOOL (^worked)(void), NSString *fail) {
    while (i < names.count && !Call(Find(@"BrowserController"), @[names[i]], nil)) i++;
    if (i >= names.count) { HTPNToast(fail, nil, nil); return; }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 9 * NSEC_PER_SEC / 10), dispatch_get_main_queue(), ^{
        HTPNDockReload();
        if (worked && !worked()) TryBrowser(names, i + 1, worked, fail);
    });
}
void HTPNBrowser(NSArray<NSString *> *commands, BOOL (^worked)(void), NSString *fail) { TryBrowser(commands, 0, worked, fail); }

void HTPNReopenTab(void) {
    NSUInteger count = HTPNTabs().count;
    id active = HTPNActiveTab();
    HTPNBrowser(@[@"reopenLastClosedTabPressed"], ^BOOL{ return HTPNTabs().count > count || HTPNActiveTab() != active; }, @"Không có tab nào vừa đóng");
}

void HTPNStepTab(NSInteger step) {
    NSArray *tabs = HTPNTabs();
    id active = HTPNActiveTab();
    NSUInteger i = active ? [tabs indexOfObjectIdenticalTo:active] : NSNotFound;
    if (i == NSNotFound) return;
    NSInteger to = (NSInteger)i + step;
    if (to < 0 || to >= (NSInteger)tabs.count) return;
    [[UISelectionFeedbackGenerator new] selectionChanged];
    HTPNSelectTab(tabs[to]);
    HTPNDockReload();
}

/// Nút tải gốc của Safari đang có trên màn hình, nếu có.
static UIControl *NativeDownloadControl(UIView *v) {
    if ([v isKindOfClass:WKWebView.class] || [NSStringFromClass(v.class) hasPrefix:@"HTPN"]) return nil;
    if ([v isKindOfClass:UIControl.class]) {
        NSString *s = [NSString stringWithFormat:@"%@ %@", NSStringFromClass(v.class), v.accessibilityIdentifier ?: @""];
        if ([s rangeOfString:@"download" options:NSCaseInsensitiveSearch].length) return (UIControl *)v;
    }
    for (UIView *c in v.subviews) {
        UIControl *hit = NativeDownloadControl(c);
        if (hit) return hit;
    }
    return nil;
}

void HTPNShowNativeDownloads(void) {
    if (Call(Find(@"BrowserController"), @[@"presentDownloadsViewController", @"toggleDownloadsKeyPressed"], nil)) return;
    UIWindow *w = HTPNWindow();
    NSRegularExpression *ok = [NSRegularExpression regularExpressionWithPattern:@"^_?(show|present|toggle)Downloads(Popover|View|ViewController|UI|List)?(Animated)?(From\\w*)?:?$" options:0 error:nil];
    for (id obj in @[Find(@"BrowserController") ?: NSNull.null, w.rootViewController ?: NSNull.null]) {
        for (Class k = object_getClass(obj); k && ![NSStringFromClass(k) hasPrefix:@"UI"] && k != NSObject.class && obj != NSNull.null; k = class_getSuperclass(k)) {
            unsigned count = 0;
            Method *ms = class_copyMethodList(k, &count);
            NSString *hit = nil;
            for (unsigned i = 0; i < count && !hit; i++) {
                NSString *n = NSStringFromSelector(method_getName(ms[i]));
                if ([ok firstMatchInString:n options:0 range:NSMakeRange(0, n.length)]) hit = n;
            }
            free(ms);
            if (hit && Call(obj, @[hit], nil)) return;
        }
    }
    UIControl *button = NativeDownloadControl(w);
    if (button) { [button sendActionsForControlEvents:UIControlEventTouchUpInside]; return; }
    // Không gọi được danh sách gốc: mở app Tệp, nơi Safari lưu các tệp đã tải.
    [UIApplication.sharedApplication openURL:[NSURL URLWithString:@"shareddocuments://"] options:@{} completionHandler:^(BOOL opened) {
        if (!opened) HTPNToast(@"Không mở được danh sách tải của Safari", nil, nil);
    }];
}

/// Tên class và khung của các thanh, không kèm nội dung trang.
static void Bars(UIView *v, UIWindow *w, NSMutableString *out, int depth) {
    if (depth > 14 || [v isKindOfClass:WKWebView.class]) {
        if ([v isKindOfClass:WKWebView.class]) [out appendFormat:@"WEB %@ %@ inset %@\n", v.class, NSStringFromCGRect([v convertRect:v.bounds toView:w]), NSStringFromUIEdgeInsets(((WKWebView *)v).scrollView.contentInset)];
        return;
    }
    NSString *n = NSStringFromClass(v.class);
    if ([n hasPrefix:@"HTPN"]) return;
    if ([n rangeOfString:@"[Bb]ar|Capsule|Backdrop|Download" options:NSRegularExpressionSearch].length)
        [out appendFormat:@"%@ %@ a=%.1f%@\n", n, NSStringFromCGRect([v convertRect:v.bounds toView:w]), v.alpha, v.hidden ? @" hidden" : @""];
    for (UIView *c in v.subviews) Bars(c, w, out, depth + 1);
}

NSString *HTPNDiagnostics(void) {
    struct utsname u;
    uname(&u);
    NSMutableString *s = [NSMutableString stringWithFormat:@"SafariHTPN 0.4.1\niOS %@ (%s)\nroot: %@\nTabController: %@\nso tab: %lu\n",
        UIDevice.currentDevice.systemVersion, u.machine, NSStringFromClass(HTPNWindow().rootViewController.class),
        FindController() ? @"tim thay" : @"KHONG thay", (unsigned long)HTPNTabs().count];
    [s appendFormat:@"cai dat chung: %@\nthanh cao: %.0f, tren: %.0f\n", HTPNSharedReadable() ? @"doc duoc" : @"KHONG doc duoc", HTPNDockHeight(), HTPNTopHeight()];
    for (NSString *n in @[@"obscuredScrollViewInsetsForTabDocumentView:unobscuredSafeAreaInsets:", @"scrollIndicatorInsetsForTabDocumentView:", @"scrollViewContentInsetAdjustmentsForTabDocumentView:", @"maximumHeightObscuredByBottomToolbar"]) {
        Method m = class_getInstanceMethod(NSClassFromString(@"BrowserRootViewController"), NSSelectorFromString(n));
        [s appendFormat:@"%@ %s\n", n, m ? method_getTypeEncoding(m) : "-"];
    }
    [s appendString:@"\n== Cac thanh\n"];
    if (HTPNWindow()) Bars(HTPNWindow(), HTPNWindow(), s, 0);
    id tab = HTPNActiveTab();
    NSMutableArray *names = [@[@"TabController", @"BrowserController", @"BrowserRootViewController", @"_SFToolbar", @"SFCapsuleView"] mutableCopy];
    if (tab) [names addObject:NSStringFromClass([tab class])];
    for (NSString *name in names) {
        Class k = NSClassFromString(name);
        [s appendFormat:@"\n== %@%@\n", name, k ? @"" : @" (khong co)"];
        unsigned count = 0;
        Method *ms = k ? class_copyMethodList(k, &count) : NULL;
        NSMutableArray *list = [NSMutableArray new];
        for (unsigned i = 0; i < count; i++) {
            NSString *m = NSStringFromSelector(method_getName(ms[i]));
            if ([m rangeOfString:@"tab|toolbar|bookmark|history|private|reader|download" options:NSRegularExpressionSearch | NSCaseInsensitiveSearch].length) [list addObject:m];
        }
        free(ms);
        [list sortUsingSelector:@selector(compare:)];
        [s appendString:[list componentsJoinedByString:@"\n"]];
    }
    return s;
}

#import "HTPN.h"

static NSArray *Table(void) { // id, tên, SF Symbol
    static NSArray *t;
    if (!t) t = @[
        @[@"back", @"Quay lại", @"chevron.left"], @[@"forward", @"Tiếp", @"chevron.right"], @[@"share", @"Chia sẻ", @"square.and.arrow.up"],
        @[@"tabs", @"Tab", @"square.on.square"], @[@"close", @"Đóng tab", @"xmark.square"], @[@"block", @"Chặn", @"shield"],
        @[@"media", @"Media", @"play.rectangle"], @[@"downloads", @"Tải", @"arrow.down.to.line"], @[@"new", @"Tab mới", @"plus"],
        @[@"nativeDownloads", @"Tải Safari", @"arrow.down.circle"],
        @[@"desktop", @"Desktop", @"desktopcomputer"], @[@"refresh", @"Tải lại", @"arrow.clockwise"], @[@"paste", @"Dán và tìm", @"doc.on.clipboard"],
        @[@"find", @"Tìm chữ", @"magnifyingglass"], @[@"duplicates", @"Tab trùng", @"square.stack"], @[@"others", @"Tab khác", @"rectangle.stack.badge.minus"],
        @[@"js", @"Chèn JS", @"curlybraces"], @[@"sitedata", @"Xóa dữ liệu", @"trash"], @[@"copy", @"Copy link", @"link"],
        @[@"customize", @"Tùy chỉnh", @"slider.horizontal.3"],
    ];
    return t;
}

static NSArray *Entry(NSString *action) {
    for (NSArray *e in Table()) if ([e[0] isEqual:action]) return e;
    return nil;
}

NSArray<NSString *> *HTPNAllActions(void) { return [Table() valueForKey:@"firstObject"]; }
NSString *HTPNActionTitle(NSString *a) { return Entry(a)[1]; }
NSString *HTPNActionSymbol(NSString *a) { return Entry(a)[2]; }

NSArray<NSString *> *HTPNRow(NSInteger row) {
    NSArray *saved = [HTPNPrefs() stringArrayForKey:row ? @"row2" : @"row1"]
        ?: (row ? @[@"block", @"media", @"downloads", @"nativeDownloads", @"new"] : @[@"back", @"forward", @"share", @"tabs", @"close"]);
    NSMutableArray *out = [NSMutableArray new];
    for (NSString *a in saved) if (Entry(a) && out.count < 5) [out addObject:a];
    return out;
}

void HTPNSetRows(NSArray *first, NSArray *second) {
    [HTPNPrefs() setObject:first forKey:@"row1"];
    [HTPNPrefs() setObject:second forKey:@"row2"];
    HTPNDockReload();
}

static void Unsupported(void) {
    HTPNToast(@"Bản iOS này chưa hỗ trợ thao tác tab", @"Copy chẩn đoán", ^{ UIPasteboard.generalPasteboard.string = HTPNDiagnostics(); });
}

static void CloseMany(NSArray *tabs, NSString *empty) {
    if (!HTPNTabs().count) { Unsupported(); return; }
    if (!tabs.count) { HTPNToast(empty, nil, nil); return; }
    HTPNConfirm([NSString stringWithFormat:@"Đóng %lu tab?", (unsigned long)tabs.count], nil, @"Đóng", ^{
        for (id t in tabs) if (!HTPNCloseTab(t)) { Unsupported(); break; }
        HTPNDockReload();
    });
}

void HTPNRun(NSString *a) {
    WKWebView *web = HTPNActiveWebView();
    if ([a isEqual:@"tabs"]) { if (HTPNTabs().count) HTPNShowTabs(); else Unsupported(); return; }
    if ([a isEqual:@"new"]) { if (!HTPNNewTab()) Unsupported(); return; }
    if ([a isEqual:@"block"]) { HTPNShowBlock(); return; }
    if ([a isEqual:@"media"]) { HTPNShowMedia(); return; }
    if ([a isEqual:@"downloads"]) { HTPNShowDownloads(); return; }
    if ([a isEqual:@"nativeDownloads"]) { HTPNShowNativeDownloads(); return; }
    if ([a isEqual:@"customize"]) { HTPNShowCustomize(); return; }
    if ([a isEqual:@"close"]) { if (!HTPNCloseTab(HTPNActiveTab())) Unsupported(); return; }
    if ([a isEqual:@"others"]) {
        NSMutableArray *t = [HTPNTabs() mutableCopy];
        id active = HTPNActiveTab();
        if (!active) { Unsupported(); return; }
        [t removeObject:active];
        CloseMany(t, @"Không có tab nào khác");
        return;
    }
    if ([a isEqual:@"duplicates"]) {
        NSMutableArray *dup = [NSMutableArray new];
        id active = HTPNActiveTab();
        NSMutableSet *seen = [NSMutableSet new];
        // Tab đang xem luôn được giữ. Chỉ so được các tab đã nạp trang.
        NSString *activeURL = HTPNTabWebView(active).URL.absoluteString;
        if (activeURL) [seen addObject:activeURL];
        for (id t in HTPNTabs()) {
            NSString *u = HTPNTabWebView(t).URL.absoluteString;
            if (t == active || !u) continue;
            if ([seen containsObject:u]) [dup addObject:t]; else [seen addObject:u];
        }
        CloseMany(dup, @"Không có tab trùng");
        return;
    }
    if (!web) { HTPNToast(@"Chưa có trang nào đang mở", nil, nil); return; }
    if ([a isEqual:@"back"]) [web goBack];
    else if ([a isEqual:@"forward"]) [web goForward];
    else if ([a isEqual:@"refresh"]) [web reload];
    else if ([a isEqual:@"copy"]) { if (web.URL) { UIPasteboard.generalPasteboard.URL = web.URL; HTPNToast(@"Đã copy link", nil, nil); } }
    else if ([a isEqual:@"share"]) {
        if (!web.URL) return;
        UIActivityViewController *s = [[UIActivityViewController alloc] initWithActivityItems:@[web.URL] applicationActivities:nil];
        s.popoverPresentationController.sourceView = web;
        s.popoverPresentationController.sourceRect = CGRectMake(CGRectGetMidX(web.bounds), CGRectGetMaxY(web.bounds) - 60, 1, 1);
        [HTPNTop() presentViewController:s animated:YES completion:nil];
    } else if ([a isEqual:@"paste"]) {
        NSString *s = [UIPasteboard.generalPasteboard.string stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        if (s.length) HTPNOpenInput(s); else HTPNToast(@"Bộ nhớ tạm đang trống", nil, nil);
    } else if ([a isEqual:@"desktop"]) {
        BOOL on = web.customUserAgent.length > 0;
        web.customUserAgent = on ? nil : @"Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15";
        [web reload];
        HTPNToast(on ? @"Đang dùng bản di động" : @"Đang dùng bản desktop", nil, nil);
    } else if ([a isEqual:@"find"]) {
        HTPNPrompt(@"Tìm trong trang", @"Từ cần tìm", nil, @"Tìm", ^(NSString *v) {
            [web findString:v withConfiguration:[WKFindConfiguration new] completionHandler:^(WKFindResult *r) {
                if (!r.matchFound) HTPNToast(@"Không tìm thấy", nil, nil);
            }];
        });
    } else if ([a isEqual:@"js"]) {
        HTPNPrompt(@"Chạy JavaScript trên trang này", @"document.title", nil, @"Chạy", ^(NSString *v) {
            [web evaluateJavaScript:v completionHandler:^(id r, NSError *e) {
                HTPNToast(e ? (e.userInfo[@"WKJavaScriptExceptionMessage"] ?: e.localizedDescription) : (r ? [r description] : @"Đã chạy"), nil, nil);
            }];
        });
    } else if ([a isEqual:@"sitedata"]) {
        NSString *host = web.URL.host;
        if (!host) return;
        HTPNConfirm([NSString stringWithFormat:@"Xóa dữ liệu của %@?", host], @"Cookie và bộ nhớ đệm bị xóa, bạn sẽ bị đăng xuất khỏi trang này.", @"Xóa", ^{
            WKWebsiteDataStore *store = web.configuration.websiteDataStore;
            NSSet *types = WKWebsiteDataStore.allWebsiteDataTypes;
            [store fetchDataRecordsOfTypes:types completionHandler:^(NSArray<WKWebsiteDataRecord *> *records) {
                NSMutableArray *mine = [NSMutableArray new];
                for (WKWebsiteDataRecord *r in records)
                    if ([host isEqual:r.displayName] || [host hasSuffix:[@"." stringByAppendingString:r.displayName]]) [mine addObject:r];
                [store removeDataOfTypes:types forDataRecords:mine completionHandler:^{ [web reload]; HTPNToast(@"Đã xóa dữ liệu trang", nil, nil); }];
            }];
        });
    }
}

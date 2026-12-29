#import "HTPN.h"

static NSArray *Table(void) { // id, tên, SF Symbol
    static NSArray *t;
    if (!t) t = @[
        @[@"back", @"Quay lại", @"chevron.left"], @[@"forward", @"Tiếp", @"chevron.right"], @[@"share", @"Chia sẻ", @"square.and.arrow.up"],
        @[@"tabs", @"Tab", @"square.on.square"], @[@"close", @"Đóng tab", @"xmark.square"], @[@"block", @"Chặn", @"shield"],
        @[@"media", @"Media", @"play.rectangle"], @[@"downloads", @"Tải", @"arrow.down.to.line"], @[@"new", @"Tab mới", @"plus"],
        @[@"nativeDownloads", @"Tải Safari", @"arrow.down.circle"],
        @[@"reopen", @"Mở lại", @"arrow.uturn.backward"], @[@"history", @"Lịch sử", @"clock"], @[@"bookmarks", @"Dấu trang", @"book"],
        @[@"addBookmark", @"Lưu trang", @"bookmark"], @[@"reader", @"Reader", @"doc.plaintext"], @[@"private", @"Riêng tư", @"eyeglasses"],
        @[@"translate", @"Dịch", @"character.bubble"],
        @[@"desktop", @"Desktop", @"desktopcomputer"], @[@"refresh", @"Tải lại", @"arrow.clockwise"], @[@"paste", @"Dán và tìm", @"doc.on.clipboard"],
        @[@"find", @"Tìm chữ", @"magnifyingglass"], @[@"duplicates", @"Tab trùng", @"square.stack"], @[@"others", @"Tab khác", @"rectangle.stack.badge.minus"],
        @[@"js", @"Chèn JS", @"curlybraces"], @[@"sitedata", @"Xóa dữ liệu", @"trash"], @[@"copy", @"Copy link", @"link"],
        @[@"bigger", @"Chữ to", @"textformat.size.larger"], @[@"smaller", @"Chữ nhỏ", @"textformat.size.smaller"],
        @[@"top", @"Lên đầu", @"arrow.up.to.line"], @[@"dark", @"Nền tối", @"moon"],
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

/// Đã tự xếp nút ở bản cũ thì giữ nguyên thứ tự, chỉ thêm nút mới vào chỗ trống.
static void Upgrade(void) {
    NSUserDefaults *d = HTPNPrefs();
    if ([d boolForKey:@"rows05"]) return;
    NSArray *a = [d stringArrayForKey:@"row1"], *b = [d stringArrayForKey:@"row2"];
    if (a && b) {
        NSMutableArray *x = [a mutableCopy], *y = [b mutableCopy];
        if (![x containsObject:@"close"] && ![y containsObject:@"close"]) {
            NSUInteger tabs = [x indexOfObject:@"tabs"];
            [x insertObject:@"close" atIndex:tabs == NSNotFound ? x.count : tabs + 1];
        }
        for (NSString *n in @[@"new", @"private", @"reader", @"history", @"bookmarks", @"translate"]) {
            if ([d boolForKey:@"rows04"] || [x containsObject:n] || [y containsObject:n]) continue;
            if (x.count < 8) [x addObject:n]; else if (y.count < 8) [y addObject:n];
        }
        if (x.count > 8) { // nút cuối xuống hàng 2, hàng 2 đầy thì về bảng Chỉnh nút
            if (y.count < 8) [y addObject:x.lastObject];
            [x removeLastObject];
        }
        [d setObject:x forKey:@"row1"];
        [d setObject:y forKey:@"row2"];
        if ((NSInteger)MAX(x.count, y.count) > HTPNPerRow()) HTPNSetValue(@"perRow", @(MAX(x.count, y.count)));
    }
    [d setBool:YES forKey:@"rows05"];
}

NSArray<NSArray<NSString *> *> *HTPNRows(void) {
    Upgrade();
    NSArray *defaults = @[
        @[@"back", @"forward", @"share", @"tabs", @"new", @"close", @"private", @"reader"],
        @[@"block", @"media", @"downloads", @"nativeDownloads", @"history", @"bookmarks", @"translate", @"reopen"],
        @[@"desktop", @"refresh", @"find", @"copy", @"bigger", @"smaller", @"top", @"dark"],
    ];
    NSMutableArray *out = [NSMutableArray new];
    NSMutableSet *used = [NSMutableSet new]; // mỗi nút chỉ xuất hiện một lần
    for (NSInteger i = 0; i < HTPNRowCount(); i++) {
        NSArray *saved = [HTPNPrefs() stringArrayForKey:[NSString stringWithFormat:@"row%ld", (long)i + 1]] ?: defaults[i];
        NSMutableArray *row = [NSMutableArray new];
        for (NSString *n in saved) {
            if (!Entry(n) || [used containsObject:n] || (NSInteger)row.count >= HTPNPerRow()) continue;
            [used addObject:n];
            [row addObject:n];
        }
        [out addObject:row];
    }
    return out;
}

void HTPNSetRows(NSArray<NSArray<NSString *> *> *rows) {
    for (NSUInteger i = 0; i < rows.count; i++) [HTPNPrefs() setObject:[rows[i] copy] forKey:[NSString stringWithFormat:@"row%lu", (unsigned long)i + 1]];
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
    if ([a isEqual:@"new"]) { HTPNNewTab(); return; }
    if ([a isEqual:@"block"]) { HTPNShowBlock(); return; }
    if ([a isEqual:@"media"]) { HTPNShowMedia(); return; }
    if ([a isEqual:@"downloads"]) { HTPNShowDownloads(); return; }
    BOOL (^sheet)(void) = ^BOOL{ return HTPNWindow().rootViewController.presentedViewController != nil; };
    if ([a isEqual:@"reopen"]) { HTPNReopenTab(); return; }
    if ([a isEqual:@"history"]) { HTPNBrowser(@[@"showHistoryCollectionKeyPressed", @"showHistoryCollectionAlternativeKeyPressed", @"toggleBookmarksKeyPressed"], sheet, @"Không mở được lịch sử"); return; }
    if ([a isEqual:@"bookmarks"]) { HTPNBrowser(@[@"showBookmarksCollectionKeyPressed", @"toggleBookmarksKeyPressed", @"toggleBookmarksPresentation"], sheet, @"Không mở được dấu trang"); return; }
    if ([a isEqual:@"private"]) {
        BOOL was = HTPNIsPrivate();
        HTPNBrowser(@[@"togglePrivateBrowsingEnabled"], ^BOOL{
            if (HTPNIsPrivate() == was) return NO;
            HTPNToast(was ? @"Đã về chế độ thường" : @"Đang duyệt riêng tư", nil, nil);
            return YES;
        }, @"Không đổi được chế độ riêng tư");
        return;
    }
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
    if ([a isEqual:@"translate"]) { HTPNTranslate(); return; }
    if ([a isEqual:@"addBookmark"]) { HTPNBrowser(@[@"addBookmarkForCurrentTab", @"addToBookmarks:"], sheet, @"Không lưu được trang"); return; }
    if ([a isEqual:@"reader"]) {
        if (HTPNBrowserFlag(@"isReaderAvailable") == 0 && HTPNBrowserFlag(@"isShowingReader") != 1) { HTPNToast(@"Trang này không có chế độ Reader", nil, nil); return; }
        int was = HTPNBrowserFlag(@"isShowingReader");
        HTPNBrowser(@[@"toggleReaderMode", @"toggleReaderKeyPressed", @"toggleShowingReaderForUserAction"], ^BOOL{ return was < 0 || HTPNBrowserFlag(@"isShowingReader") != was; }, @"Không bật được Reader");
        return;
    }
    if ([a isEqual:@"bigger"]) { HTPNZoom(0.1); return; }
    if ([a isEqual:@"smaller"]) { HTPNZoom(-0.1); return; }
    if ([a isEqual:@"dark"]) { HTPNToggleDark(); return; }
    if ([a isEqual:@"top"]) {
        UIScrollView *s = web.scrollView;
        [s setContentOffset:CGPointMake(s.contentOffset.x, -s.adjustedContentInset.top) animated:!UIAccessibilityIsReduceMotionEnabled()];
        return;
    }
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

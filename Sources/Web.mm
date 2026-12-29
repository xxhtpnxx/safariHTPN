#import "HTPN.h"
#import <objc/runtime.h>

// Chạy trong content world riêng, trang web không nhìn thấy và không gọi được.
static NSString *const kScript = @(R"JS(
(async () => {
  const post = m => webkit.messageHandlers.htpn.postMessage(m).catch(() => null);
  const top = window === window.top;
  if (top) post({t: 'start'});
  const cfg = (await post({t: 'cfg'})) || {};

  // ---- Bắt media ----
  const found = new Map();
  const ext = /\.(mp4|m4v|mov|webm|mp3|m4a|aac|wav|flac|ogg|m3u8)(?=$|[?#])/i;
  let timer = 0;
  const flush = () => {
    clearTimeout(timer);
    timer = setTimeout(() => post({t: 'media', items: [...found.values()].slice(0, 60)}), 400);
  };
  const add = (url, kind, extra) => {
    if (!/^https?:/i.test(url)) return;
    const old = found.get(url);
    if (old && (!extra || !extra.drm || old.drm)) return;
    found.set(url, Object.assign({url, kind, title: document.title || location.hostname}, old, extra));
    flush();
  };
  const fromUrl = url => {
    const m = ext.exec(url);
    if (!m) return;
    const e = m[1].toLowerCase();
    add(url, e === 'm3u8' ? 'hls' : /mp3|m4a|aac|wav|flac|ogg/.test(e) ? 'audio' : 'video');
  };
  const scanMedia = () => {
    for (const el of document.querySelectorAll('video,audio')) {
      const kind = el.tagName.toLowerCase();
      const drm = !!el.mediaKeys || !!el.webkitKeys;
      for (const u of [el.currentSrc, el.src, ...[...el.querySelectorAll('source')].map(s => s.src)])
        if (u) add(u, /\.m3u8(?=$|[?#])/i.test(u) ? 'hls' : kind, {drm, size: el.videoHeight ? el.videoHeight + 'p' : ''});
    }
  };
  const drmSeen = e => {
    const el = e.target;
    if (el && el.currentSrc) add(el.currentSrc, 'video', {drm: true});
    post({t: 'drm'});
  };
  document.addEventListener('encrypted', drmSeen, true);
  document.addEventListener('webkitneedkey', drmSeen, true);
  document.addEventListener('loadedmetadata', scanMedia, true);
  try {
    new PerformanceObserver(l => l.getEntries().forEach(e => fromUrl(e.name))).observe({type: 'resource', buffered: true});
  } catch (e) {}

  // ---- Chặn phiền ----
  const counted = new WeakSet();
  const hide = (el, kind) => {
    if (!el || counted.has(el) || el === document.body || el === document.documentElement) return;
    counted.add(el);
    el.style.setProperty('display', 'none', 'important');
    post({t: 'blocked', kind});
  };
  const unlock = () => {
    for (const el of [document.documentElement, document.body])
      if (el && getComputedStyle(el).overflowY === 'hidden') el.style.setProperty('overflow', 'auto', 'important');
  };
  const reject = '#onetrust-reject-all-handler,#CybotCookiebotDialogBodyButtonDecline,#didomi-notice-disagree-button,' +
    '.fc-cta-do-not-consent,[data-testid="uc-deny-all-button"],.cky-btn-reject,.cmplz-deny,#axeptio_btn_dismiss,.cc-deny';
  const cookieBox = '#onetrust-consent-sdk,#CybotCookiebotDialog,#CybotCookiebotDialogBodyUnderlay,#didomi-host,.fc-consent-root,' +
    '#usercentrics-root,.cky-consent-container,.cky-overlay,#cmplz-cookiebanner-container,.cc-window,#cookie-law-info-bar,#cookie-notice';
  const appBox = '.smartbanner,#smartbanner,.smart-banner,.smart-app-banner,#branch-banner-iframe,.branch-journeys-top';
  const appText = /(mở (trong|bằng|trên) (app|ứng dụng)|(open|view|continue|use|get) (in |on |the |it in the |in the )?app\b)/i;
  const clicked = new WeakSet();
  const scanBlock = () => {
    if (cfg.cookie) {
      for (const b of document.querySelectorAll(reject)) if (!clicked.has(b)) { clicked.add(b); b.click(); }
      let hit = false;
      for (const el of document.querySelectorAll(cookieBox))
        if (!counted.has(el) && el.getClientRects().length) { hide(el, 'cookie'); hit = true; }
      if (hit) unlock();
    }
    if (cfg.app) {
      document.querySelectorAll('meta[name="apple-itunes-app"]').forEach(m => { m.remove(); post({t: 'blocked', kind: 'app'}); });
      document.querySelectorAll(appBox).forEach(el => hide(el, 'app'));
      for (const b of document.querySelectorAll('a,button,[role="button"]')) {
        const s = (b.textContent || '').trim();
        if (!s || s.length > 60 || !appText.test(s)) continue;
        for (let p = b; p && p !== document.body; p = p.parentElement) {
          if (!/^(fixed|sticky)$/.test(getComputedStyle(p).position)) continue;
          // Chỉ ẩn khối chỉ có lời mời mở app, không ẩn header chứa menu và nội dung.
          if ((p.innerText || '').length < 300 && !p.querySelector('nav,input,video')) { hide(p, 'app'); unlock(); }
          break;
        }
      }
    }
  };

  let pending = false;
  const scan = () => {
    if (pending) return;
    pending = true;
    setTimeout(() => { pending = false; scanMedia(); if (!cfg.allowed) scanBlock(); }, 350);
  };
  const go = () => {
    scan();
    new MutationObserver(scan).observe(document.documentElement, {childList: true, subtree: true});
  };
  if (document.documentElement) go(); else document.addEventListener('DOMContentLoaded', go);
})();
)JS");

static WKContentWorld *World(void) { return [WKContentWorld worldWithName:@"SafariHTPN"]; }

static NSString *DarkScript(BOOL on);

@interface HTPNPage : NSObject // trạng thái của trang đang mở trong một web view
@property (nonatomic, strong) NSMutableDictionary<NSString *, NSDictionary *> *media;
@property (nonatomic, strong) NSMutableArray<NSString *> *order;
@property (nonatomic, strong) NSCountedSet<NSString *> *blocked;
@property (nonatomic, strong) NSMutableDictionary<NSString *, WKFrameInfo *> *frames;
@property (nonatomic) BOOL drm;
- (void)reset;
@end
@implementation HTPNPage
- (instancetype)init { if ((self = [super init])) [self reset]; return self; }
- (void)reset {
    _media = [NSMutableDictionary new];
    _order = [NSMutableArray new];
    _blocked = [NSCountedSet new];
    _frames = [NSMutableDictionary new];
    _drm = NO;
}
@end

static HTPNPage *PageFor(WKWebView *web) {
    static char key;
    if (!web) return nil;
    HTPNPage *p = objc_getAssociatedObject(web, &key);
    if (!p) objc_setAssociatedObject(web, &key, p = [HTPNPage new], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    return p;
}

NSMutableSet *HTPNAllowedHosts(void) { return [NSMutableSet setWithArray:[HTPNPrefs() stringArrayForKey:@"allowed"] ?: @[]]; }
void HTPNSetHostAllowed(NSString *host, BOOL allowed) {
    if (!host.length) return;
    NSMutableSet *s = HTPNAllowedHosts();
    if (allowed) [s addObject:host]; else [s removeObject:host];
    [HTPNPrefs() setObject:s.allObjects forKey:@"allowed"];
}

@interface HTPNBridge : NSObject <WKScriptMessageHandlerWithReply>
@end
@implementation HTPNBridge
- (void)userContentController:(WKUserContentController *)c didReceiveScriptMessage:(WKScriptMessage *)m replyHandler:(void (^)(id, NSString *))reply {
    NSDictionary *b = [m.body isKindOfClass:NSDictionary.class] ? m.body : @{};
    NSString *type = b[@"t"];
    HTPNPage *page = PageFor(m.webView);
    if ([type isEqual:@"cfg"]) {
        if (m.frameInfo.isMainFrame && HTPNIsDark(m.webView)) [m.webView evaluateJavaScript:DarkScript(YES) inFrame:nil inContentWorld:World() completionHandler:nil];
        NSString *host = m.webView.URL.host ?: @"";
        reply(@{@"app": @(HTPNFlag(@"blockApp")), @"cookie": @(HTPNFlag(@"blockCookie")), @"allowed": @([HTPNAllowedHosts() containsObject:host])}, nil);
        return;
    }
    if ([type isEqual:@"start"] && m.frameInfo.isMainFrame) {
        [page reset];
    } else if ([type isEqual:@"drm"]) {
        page.drm = YES;
    } else if ([type isEqual:@"blocked"] && [b[@"kind"] isKindOfClass:NSString.class]) {
        [page.blocked addObject:b[@"kind"]];
    } else if ([type isEqual:@"media"] && [b[@"items"] isKindOfClass:NSArray.class]) {
        for (NSDictionary *item in b[@"items"]) {
            NSString *url = [item isKindOfClass:NSDictionary.class] ? item[@"url"] : nil;
            if (![url isKindOfClass:NSString.class] || page.order.count >= 200) continue;
            if (!page.media[url]) [page.order addObject:url];
            page.media[url] = item;
        }
        // Mỗi khung (iframe) có video được nhớ lại để chỉnh tốc độ và bật PiP.
        page.frames[m.frameInfo.request.URL.absoluteString ?: @""] = m.frameInfo;
    }
    reply(nil, nil);
    HTPNDockReload();
}
@end

NSArray<NSDictionary *> *HTPNMediaFor(WKWebView *web) {
    HTPNPage *p = PageFor(web);
    NSMutableArray *out = [NSMutableArray new];
    for (NSString *u in p.order) {
        NSMutableDictionary *d = [p.media[u] mutableCopy];
        if (p.drm && [d[@"kind"] isEqual:@"hls"]) d[@"drm"] = @YES;
        [out addObject:d];
    }
    return out;
}

NSInteger HTPNBlockedCount(WKWebView *web, NSString *kind) {
    NSCountedSet *s = PageFor(web).blocked;
    if (kind) return [s countForObject:kind];
    NSInteger n = 0;
    for (NSString *k in s) n += [s countForObject:k];
    return n;
}

void HTPNVideoScript(WKWebView *web, NSString *js) {
    [web evaluateJavaScript:js inFrame:nil inContentWorld:World() completionHandler:nil];
    for (WKFrameInfo *f in PageFor(web).frames.allValues)
        if (!f.isMainFrame) [web evaluateJavaScript:js inFrame:f inContentWorld:World() completionHandler:nil];
}

static void FindWeb(UIView *v, UIWindow *w, WKWebView *__strong *best, CGFloat *area) {
    if (v.hidden || v.alpha < 0.05) return;
    if ([v isKindOfClass:WKWebView.class]) {
        CGRect r = CGRectIntersection([v convertRect:v.bounds toView:w], w.bounds);
        CGFloat a = CGRectIsNull(r) ? 0 : r.size.width * r.size.height;
        if (a > *area) { *area = a; *best = (WKWebView *)v; }
        return;
    }
    for (UIView *s in v.subviews) FindWeb(s, w, best, area);
}

WKWebView *HTPNActiveWebView(void) {
    UIWindow *w = HTPNWindow();
    WKWebView *best = nil;
    CGFloat area = 0;
    if (w) FindWeb(w, w, &best, &area);
    return best;
}

static NSURL *Lenient(NSString *s) { // cho phép dấu tiếng Việt trong đường dẫn
    NSURL *u = [NSURL URLWithString:s];
    if (u) return u;
    NSMutableCharacterSet *ok = [NSMutableCharacterSet characterSetWithRange:NSMakeRange(33, 94)];
    [ok removeCharactersInString:@"\"<>\\^`{|}"];
    return [NSURL URLWithString:[s stringByAddingPercentEncodingWithAllowedCharacters:ok]];
}

NSURL *HTPNURLFromInput(NSString *input) {
    NSString *lower = input.lowercaseString;
    NSRange (^match)(NSString *) = ^NSRange(NSString *p) { return [lower rangeOfString:p options:NSRegularExpressionSearch]; };
    if (match(@"^https?://[^\\s/]+").length) return Lenient(input);
    if (match(@"^[^\\s/?#@]+\\.[a-z]{2,}(:[0-9]+)?([/?#].*)?$").length) return Lenient([@"https://" stringByAppendingString:input]);
    if (match(@"^(localhost|[0-9]{1,3}(\\.[0-9]{1,3}){3})(:[0-9]+)?([/?#].*)?$").length) return Lenient([@"http://" stringByAppendingString:input]);
    return nil;
}

static void OpenURL(NSURL *url) {
    WKWebView *web = HTPNActiveWebView();
    if (!url) { HTPNToast(@"Địa chỉ không hợp lệ", nil, nil); return; }
    // Tab trống đang hiện trang bắt đầu, phải để Safari tự chuyển sang trang web.
    if (web.URL.host) [web loadRequest:[NSURLRequest requestWithURL:url]];
    else if (HTPNLoadInActiveTab(url)) return;
    else if (web) [web loadRequest:[NSURLRequest requestWithURL:url]];
    else HTPNToast(@"Chưa có trang nào đang mở", nil, nil);
}

void HTPNSearch(NSString *words) {
    NSURLComponents *c = [NSURLComponents componentsWithString:@"https://www.google.com/search"];
    c.queryItems = @[[NSURLQueryItem queryItemWithName:@"q" value:words]];
    // URLComponents giữ nguyên dấu +, còn máy chủ hiểu + là khoảng trắng.
    c.percentEncodedQuery = [c.percentEncodedQuery stringByReplacingOccurrencesOfString:@"+" withString:@"%2B"];
    OpenURL(c.URL);
}

void HTPNOpenInput(NSString *input) {
    NSURL *url = HTPNURLFromInput(input);
    if (url) OpenURL(url); else HTPNSearch(input);
}

// ---- Cỡ chữ, nền tối ----

void HTPNZoom(double by) {
    WKWebView *web = HTPNActiveWebView();
    double z = MIN(3, MAX(0.5, round((web.pageZoom + by) * 10) / 10));
    web.pageZoom = z;
    HTPNToast([NSString stringWithFormat:@"Cỡ trang %.0f%%", z * 100], nil, nil);
}

static char kDark;
BOOL HTPNIsDark(WKWebView *web) {
    if (!web) return NO;
    NSNumber *own = objc_getAssociatedObject(web, &kDark); // tab riêng tư chỉ nhớ trong bộ nhớ
    if (own) return own.boolValue;
    NSString *host = web.URL.host;
    return host && [[HTPNPrefs() stringArrayForKey:@"darkHosts"] containsObject:host];
}

static NSString *DarkScript(BOOL on) {
    return [NSString stringWithFormat:@"(() => { let s = document.getElementById('safarihtpn-dark'); if (s) s.remove(); if (!%@) return; s = document.createElement('style'); s.id = 'safarihtpn-dark';"
        "s.textContent = 'html{filter:invert(.92) hue-rotate(180deg)!important;background:#fff!important}img,video,picture,canvas,iframe,embed,object{filter:invert(1) hue-rotate(180deg)!important}picture img{filter:none!important}';"
        "document.documentElement.appendChild(s); })(); null", on ? @"true" : @"false"];
}

void HTPNToggleDark(void) {
    WKWebView *web = HTPNActiveWebView();
    NSString *host = web.URL.host;
    if (!host) return;
    BOOL on = !HTPNIsDark(web);
    if (HTPNIsPrivate() || !web.configuration.websiteDataStore.isPersistent) objc_setAssociatedObject(web, &kDark, @(on), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    else {
        NSMutableSet *s = [NSMutableSet setWithArray:[HTPNPrefs() stringArrayForKey:@"darkHosts"] ?: @[]];
        if (on) [s addObject:host]; else [s removeObject:host];
        [HTPNPrefs() setObject:s.allObjects forKey:@"darkHosts"];
    }
    [web evaluateJavaScript:DarkScript(on) inFrame:nil inContentWorld:World() completionHandler:nil];
    HTPNToast(on ? @"Đã bật nền tối cho trang này" : @"Đã tắt nền tối", nil, nil);
    HTPNDockReload();
}

// ---- Dịch trang ----

/// a-b.com qua Google Dịch thành a--b-com.translate.goog, đây là chiều ngược lại.
static NSURL *Untranslated(NSURL *url) {
    NSString *suffix = @".translate.goog", *host = url.host.lowercaseString;
    if (![host hasSuffix:suffix]) return nil;
    NSString *h = [host substringToIndex:host.length - suffix.length];
    h = [h stringByReplacingOccurrencesOfString:@"--" withString:@"/"];
    h = [[h stringByReplacingOccurrencesOfString:@"-" withString:@"."] stringByReplacingOccurrencesOfString:@"/" withString:@"-"];
    NSURLComponents *c = [NSURLComponents componentsWithURL:url resolvingAgainstBaseURL:NO];
    NSMutableArray *keep = [NSMutableArray new];
    for (NSURLQueryItem *q in c.percentEncodedQueryItems) {
        if ([q.name isEqual:@"_x_tr_sch"] && [q.value isEqual:@"http"]) c.scheme = @"http";
        if (![q.name hasPrefix:@"_x_tr_"]) [keep addObject:q];
    }
    c.host = h;
    c.percentEncodedQueryItems = keep.count ? keep : nil;
    return c.URL;
}

void HTPNTranslate(void) {
    WKWebView *web = HTPNActiveWebView();
    NSURL *url = web.URL, *back = Untranslated(url);
    if (back) { [web loadRequest:[NSURLRequest requestWithURL:back]]; return; }
    NSString *host = url.host.lowercaseString;
    BOOL local = ![host containsString:@"."] || [host hasSuffix:@".local"] || [host rangeOfString:@"^[0-9.]+$|:" options:NSRegularExpressionSearch].length;
    if (![url.scheme.lowercaseString hasPrefix:@"http"] || local) { HTPNToast(@"Trang này không dịch được", nil, nil); return; }
    void (^go)(void) = ^{
        NSURLComponents *c = [NSURLComponents componentsWithString:@"https://translate.google.com/translate"];
        NSMutableCharacterSet *plain = [NSMutableCharacterSet alphanumericCharacterSet];
        [plain formIntersectionWithCharacterSet:[NSCharacterSet characterSetWithRange:NSMakeRange(0, 128)]];
        [plain addCharactersInString:@"-._~"];
        NSString *to = [HTPNPrefs() stringForKey:@"translateTo"] ?: @"vi";
        c.percentEncodedQuery = [NSString stringWithFormat:@"sl=auto&tl=%@&u=%@", [to stringByAddingPercentEncodingWithAllowedCharacters:plain], [url.absoluteString stringByAddingPercentEncodingWithAllowedCharacters:plain]];
        [web loadRequest:[NSURLRequest requestWithURL:c.URL]];
        HTPNToast(@"Đang dịch. Bấm Dịch lần nữa để về bản gốc", nil, nil);
    };
    if ([HTPNPrefs() boolForKey:@"translateAsked"]) { go(); return; }
    HTPNConfirm(@"Dịch bằng Google?", @"Địa chỉ trang này, kể cả phần sau dấu ?, được gửi cho Google Dịch. Trang cần đăng nhập thường không dịch được.", @"Dịch", ^{
        [HTPNPrefs() setBool:YES forKey:@"translateAsked"];
        go();
    });
}

// ---- Chặn tự chuyển hướng ----

static NSString *Site(NSString *host) {
    NSArray *p = [host.lowercaseString componentsSeparatedByString:@"."];
    if (p.count <= 2) return host.lowercaseString ?: @"";
    // com.vn, co.uk...: giữ 3 phần cuối.
    NSString *second = p[p.count - 2];
    NSUInteger keep = ([p.lastObject length] == 2 && second.length <= 3) ? 3 : 2;
    return [[p subarrayWithRange:NSMakeRange(p.count - keep, keep)] componentsJoinedByString:@"."];
}

static BOOL ShouldBlock(WKWebView *web, WKNavigationAction *action) {
    NSURL *to = action.request.URL, *from = web.URL;
    if (!HTPNFlag(@"blockRedirect") || !from.host || !to || HTPNSinceTouch() < 2) return NO;
    if (action.navigationType != WKNavigationTypeOther || [HTPNAllowedHosts() containsObject:from.host]) return NO;
    NSString *scheme = to.scheme.lowercaseString;
    if (![@[@"http", @"https", @"about", @"data", @"blob", @"javascript", @"file"] containsObject:scheme]) return YES; // tự mở app
    if (![scheme hasPrefix:@"http"] || !action.targetFrame.isMainFrame) return NO;
    // Đang tải nghĩa là trang do người dùng mở, hoặc chuỗi chuyển hướng đăng nhập: cho qua.
    return !web.isLoading && ![Site(from.host) isEqual:Site(to.host)];
}

static void Blocked(WKWebView *web, NSURL *url) {
    [PageFor(web).blocked addObject:@"redirect"];
    HTPNDockReload();
    BOOL isWeb = [url.scheme.lowercaseString hasPrefix:@"http"];
    __weak WKWebView *weakWeb = web;
    HTPNToast([NSString stringWithFormat:@"Đã chặn chuyển tới %@", isWeb ? url.host : @"ứng dụng khác"], @"Mở", ^{
        if (isWeb) [weakWeb loadRequest:[NSURLRequest requestWithURL:url]];
        else [UIApplication.sharedApplication openURL:url options:@{} completionHandler:nil];
    });
}

static void HookDelegate(id delegate) {
    static NSMutableSet *done;
    if (!done) done = [NSMutableSet new];
    Class cls = object_getClass(delegate);
    if (!cls || [done containsObject:NSStringFromClass(cls)]) return;
    // Lớp cha đã hook rồi thì hook thêm sẽ hỏi hai lần.
    for (Class c = class_getSuperclass(cls); c; c = class_getSuperclass(c)) if ([done containsObject:NSStringFromClass(c)]) return;
    [done addObject:NSStringFromClass(cls)];

    SEL plain = @selector(webView:decidePolicyForNavigationAction:decisionHandler:);
    HTPNSwizzle(cls, plain, ^id(IMP original) {
        return ^(id self, WKWebView *web, WKNavigationAction *action, void (^decide)(WKNavigationActionPolicy)) {
            if (ShouldBlock(web, action)) { decide(WKNavigationActionPolicyCancel); Blocked(web, action.request.URL); return; }
            ((void (*)(id, SEL, id, id, id))original)(self, plain, web, action, decide);
        };
    });
    SEL prefs = @selector(webView:decidePolicyForNavigationAction:preferences:decisionHandler:);
    HTPNSwizzle(cls, prefs, ^id(IMP original) {
        return ^(id self, WKWebView *web, WKNavigationAction *action, WKWebpagePreferences *p, void (^decide)(WKNavigationActionPolicy, WKWebpagePreferences *)) {
            if (ShouldBlock(web, action)) { decide(WKNavigationActionPolicyCancel, p); Blocked(web, action.request.URL); return; }
            ((void (*)(id, SEL, id, id, id, id))original)(self, prefs, web, action, p, decide);
        };
    });
}

static void Prepare(WKWebView *web) {
    static char key;
    WKUserContentController *c = web.configuration.userContentController;
    if (!c || objc_getAssociatedObject(c, &key)) return;
    objc_setAssociatedObject(c, &key, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    static HTPNBridge *bridge;
    if (!bridge) bridge = [HTPNBridge new];
    [c addScriptMessageHandlerWithReply:bridge contentWorld:World() name:@"htpn"];
    [c addUserScript:[[WKUserScript alloc] initWithSource:kScript injectionTime:WKUserScriptInjectionTimeAtDocumentStart forMainFrameOnly:NO inContentWorld:World()]];
}

void HTPNWebInstallHooks(void) {
    // setNavigationDelegate: được gọi ngay sau khi tạo web view, trước khi tải trang.
    HTPNSwizzle(WKWebView.class, @selector(setNavigationDelegate:), ^id(IMP original) {
        return ^(WKWebView *self, id delegate) {
            Prepare(self);
            if (delegate) HookDelegate(delegate);
            ((void (*)(id, SEL, id))original)(self, @selector(setNavigationDelegate:), delegate);
        };
    });
    HTPNSwizzle(WKWebView.class, @selector(didMoveToWindow), ^id(IMP original) {
        return ^(WKWebView *self) {
            Prepare(self);
            ((void (*)(id, SEL))original)(self, @selector(didMoveToWindow));
        };
    });
}

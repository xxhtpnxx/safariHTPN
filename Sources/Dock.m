#import "HTPN.h"
#import <objc/runtime.h>

@interface HTPNKey : UIControl
@property (nonatomic, copy) NSString *action;
@property (nonatomic) BOOL iconOnly, small, lit;
@property (nonatomic, strong) UIImageView *icon;
@property (nonatomic, strong) UILabel *label, *badge;
@end

@implementation HTPNKey
- (instancetype)initWithAction:(NSString *)action {
    if (!(self = [super initWithFrame:CGRectZero])) return nil;
    _action = action;
    UIImageSymbolConfiguration *c = [UIImageSymbolConfiguration configurationWithPointSize:19 weight:UIImageSymbolWeightRegular];
    _icon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:HTPNActionSymbol(action) withConfiguration:c] ?: [UIImage systemImageNamed:@"circle"]];
    _icon.contentMode = UIViewContentModeCenter;
    _icon.tintColor = HTPNColor(@"accent");
    _label = [UILabel new];
    _label.text = HTPNActionTitle(action);
    _label.font = [UIFont systemFontOfSize:12];
    _label.textColor = HTPNColor(@"ink");
    _label.textAlignment = NSTextAlignmentCenter;
    _label.adjustsFontSizeToFitWidth = YES;
    _label.minimumScaleFactor = 0.8;
    _badge = [UILabel new];
    _badge.font = [UIFont systemFontOfSize:11 weight:UIFontWeightBold];
    _badge.textAlignment = NSTextAlignmentCenter;
    _badge.backgroundColor = HTPNColor(@"accent");
    _badge.textColor = HTPNColor(@"onAccent");
    _badge.layer.cornerRadius = 8;
    _badge.clipsToBounds = YES;
    _badge.hidden = YES;
    for (UIView *v in @[_icon, _label, _badge]) [self addSubview:v];
    self.isAccessibilityElement = YES;
    self.accessibilityTraits = UIAccessibilityTraitButton;
    self.accessibilityLabel = _label.text;
    return self;
}
- (void)setSmall:(BOOL)s {
    _small = s;
    UIImageSymbolConfiguration *c = [UIImageSymbolConfiguration configurationWithPointSize:s ? 15 : 18 weight:UIImageSymbolWeightRegular];
    _icon.image = [UIImage systemImageNamed:HTPNActionSymbol(_action) withConfiguration:c] ?: [UIImage systemImageNamed:@"circle" withConfiguration:c];
    _label.font = [UIFont systemFontOfSize:s ? 9 : 11];
}
- (void)setLit:(BOOL)on { // chức năng đang bật
    if (_lit == on) return;
    _lit = on;
    self.backgroundColor = on ? HTPNColor(@"accent") : UIColor.clearColor;
    _icon.tintColor = HTPNColor(on ? @"onAccent" : @"accent");
    _label.textColor = HTPNColor(on ? @"onAccent" : @"ink");
    self.layer.cornerRadius = 10;
    self.accessibilityTraits = UIAccessibilityTraitButton | (on ? UIAccessibilityTraitSelected : 0);
}
- (void)setCount:(NSInteger)n {
    _badge.hidden = n <= 0;
    _badge.text = n > 99 ? @"99+" : @(n).stringValue;
    self.accessibilityValue = n > 0 ? _badge.text : nil;
    [self setNeedsLayout];
}
- (void)setHighlighted:(BOOL)h { [super setHighlighted:h]; self.alpha = h ? 0.5 : 1; }
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.bounds.size.width;
    _icon.frame = _iconOnly ? self.bounds : _small ? CGRectMake(0, 2, w, 19) : CGRectMake(0, 3, w, 24);
    _label.frame = _small ? CGRectMake(1, 21, w - 2, 12) : CGRectMake(2, 28, w - 4, 14);
    _label.hidden = _iconOnly;
    _badge.frame = CGRectMake(w / 2 + 5, 0, MAX(16, [_badge sizeThatFits:CGSizeMake(60, 16)].width + 8), 16);
}
@end

@interface HTPNTabKey : UIControl
@property (nonatomic, strong) UILabel *tile, *title;
@property (nonatomic, strong) UIButton *close;
@property (nonatomic, strong) UIView *line; // vạch ngăn bên trái
@end

@implementation HTPNTabKey
- (instancetype)initWithTitle:(NSString *)title host:(NSString *)host active:(BOOL)on {
    if (!(self = [super initWithFrame:CGRectZero])) return nil;
    static const unsigned colors[] = {0x1F6F8F, 0xB23A48, 0x5B4B9A, 0x2F7D4F, 0xA0520F, 0x2563A8, 0x7A4A24, 0x8A3F7C};
    unsigned hash = 5381; // cùng một trang luôn ra cùng một màu
    for (NSUInteger i = 0; i < host.length; i++) hash = hash * 33 + [host characterAtIndex:i];
    unsigned c = host.length ? colors[hash % 8] : 0x5A6672;
    _tile = [UILabel new];
    _tile.text = host.length ? [host substringToIndex:1].uppercaseString : @"+";
    _tile.font = [UIFont systemFontOfSize:10 weight:UIFontWeightBold];
    _tile.textAlignment = NSTextAlignmentCenter;
    _tile.textColor = UIColor.whiteColor;
    _tile.backgroundColor = [UIColor colorWithRed:((c >> 16) & 255) / 255.0 green:((c >> 8) & 255) / 255.0 blue:(c & 255) / 255.0 alpha:1];
    _tile.layer.cornerRadius = 5;
    _tile.clipsToBounds = YES;
    _title = [UILabel new];
    _title.text = title;
    _title.font = [UIFont systemFontOfSize:12 weight:on ? UIFontWeightSemibold : UIFontWeightRegular];
    _title.textColor = HTPNColor(on ? @"ink" : @"mut");
    _line = [UIView new];
    _line.backgroundColor = HTPNColor(@"mut");
    _line.alpha = 0.4;
    _line.hidden = YES;
    for (UIView *v in @[_tile, _title, _line]) [self addSubview:v];
    if (on) {
        self.backgroundColor = HTPNColor(@"bg");
        self.layer.cornerRadius = 8;
        self.layer.shadowOpacity = 0.18;
        self.layer.shadowRadius = 2;
        self.layer.shadowOffset = CGSizeMake(0, 1);
        _close = [UIButton buttonWithType:UIButtonTypeSystem];
        [_close setImage:[UIImage systemImageNamed:@"xmark" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:11 weight:UIImageSymbolWeightSemibold]] forState:UIControlStateNormal];
        _close.tintColor = HTPNColor(@"mut");
        _close.accessibilityLabel = @"Đóng tab";
        [self addSubview:_close];
        self.accessibilityElements = @[_title, _close];
    } else {
        self.isAccessibilityElement = YES;
        self.accessibilityTraits = UIAccessibilityTraitButton;
        self.accessibilityLabel = title;
    }
    return self;
}
- (void)setHighlighted:(BOOL)h { [super setHighlighted:h]; self.alpha = h ? 0.5 : 1; }
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.bounds.size.width, h = self.bounds.size.height, end = _close ? 32 : 6;
    _tile.frame = CGRectMake(7, (h - 16) / 2, 16, 16);
    _title.frame = CGRectMake(28, 0, MAX(0, w - 28 - end), h);
    _close.frame = CGRectMake(w - 34, 0, 34, h);
    _line.frame = CGRectMake(0, 6, 1, h - 12);
}
@end

@interface HTPNTopBar : UIView // nền dải tab, phủ cả vùng thanh trạng thái
@end
@implementation HTPNTopBar
@end

@interface HTPNDock : UIView
@property (nonatomic, strong) UIScrollView *strip;
@property (nonatomic, strong) UIView *tray; // khung bo góc chứa dải tab và nút +
@property (nonatomic, strong) UIButton *address, *reload, *plus;
@property (nonatomic, weak) id shownTab;
@property (nonatomic, strong) UIView *edge;
@property (nonatomic, strong) HTPNTopBar *top;
@property (nonatomic, strong) NSMutableArray<HTPNKey *> *keys;
@property (nonatomic, strong) NSArray *rows, *tabs;
@property (nonatomic, copy) NSString *stripState;
@property (nonatomic) BOOL collapsed;
@property (nonatomic) CGFloat keyboard, toldHeight, toldTop;
@property (nonatomic, strong) NSTimer *timer;
@end

static __weak HTPNDock *dock;
static const CGFloat kPad = 5, kGap = 3, kAddress = 34, kStrip = 30, kPlus = 40, kMini = 22, kSide = 8;
static BOOL Small(void) { return HTPNPerRow() > 5; }
static CGFloat KeyHeight(void) { return HTPNFlag(@"iconsOnly") ? (Small() ? 32 : 40) : (Small() ? 35 : 46); }

@implementation HTPNDock

- (instancetype)init {
    if (!(self = [super initWithFrame:CGRectZero])) return nil;
    self.backgroundColor = HTPNColor(@"bar");
    self.clipsToBounds = YES;
    _edge = [UIView new];
    _edge.backgroundColor = HTPNColor(@"line");
    [self addSubview:_edge];
    _keys = [NSMutableArray new];

    _strip = [UIScrollView new];
    _strip.showsHorizontalScrollIndicator = NO;
    _strip.clipsToBounds = YES;
    _strip.layer.cornerRadius = 8;
    _tray = [UIView new];
    _tray.backgroundColor = HTPNColor(@"key");
    _tray.layer.cornerRadius = 11;
    _plus = [UIButton buttonWithType:UIButtonTypeSystem];
    [_plus setImage:[UIImage systemImageNamed:@"plus" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:18 weight:UIImageSymbolWeightMedium]] forState:UIControlStateNormal];
    _plus.tintColor = HTPNColor(@"accent");
    _plus.accessibilityLabel = @"Tab mới";
    [_plus addTarget:self action:@selector(tapPlus) forControlEvents:UIControlEventTouchUpInside];
    [_plus addGestureRecognizer:[[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(holdPlus:)]];
    _plus.accessibilityHint = @"Giữ để mở lại tab vừa đóng";
    [_tray addSubview:_strip];
    [_tray addSubview:_plus];
    _top = [HTPNTopBar new];
    _top.backgroundColor = HTPNColor(@"bar");
    _top.hidden = YES;
    [_top addSubview:_tray];

    _address = [UIButton buttonWithType:UIButtonTypeSystem];
    _address.layer.cornerRadius = 10;
    _address.tintColor = HTPNColor(@"ink");
    _address.titleLabel.lineBreakMode = NSLineBreakByTruncatingMiddle;
    [_address addTarget:self action:@selector(tapAddress) forControlEvents:UIControlEventTouchUpInside];
    [self addSubview:_address];
    // Vuốt trên ô địa chỉ: ngang để đổi tab, lên để mở lưới tab.
    for (NSNumber *d in @[@(UISwipeGestureRecognizerDirectionLeft), @(UISwipeGestureRecognizerDirectionRight), @(UISwipeGestureRecognizerDirectionUp)]) {
        UISwipeGestureRecognizer *g = [[UISwipeGestureRecognizer alloc] initWithTarget:self action:@selector(swipe:)];
        g.direction = d.unsignedIntegerValue;
        [_address addGestureRecognizer:g];
    }

    _reload = [UIButton buttonWithType:UIButtonTypeSystem];
    [_reload setImage:[UIImage systemImageNamed:@"arrow.clockwise"] forState:UIControlStateNormal];
    _reload.tintColor = HTPNColor(@"ink");
    _reload.accessibilityLabel = @"Tải lại";
    [_reload addTarget:self action:@selector(tapReload) forControlEvents:UIControlEventTouchUpInside];
    [self addSubview:_reload];

    // Giữ nút + hoặc nút Tab mới có việc riêng, không mở phần tùy chỉnh.
    UILongPressGestureRecognizer *hold = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(hold:)];
    [self addGestureRecognizer:hold];
    NSNotificationCenter *nc = NSNotificationCenter.defaultCenter;
    [nc addObserver:self selector:@selector(keyboard:) name:UIKeyboardWillChangeFrameNotification object:nil];
    return self;
}

- (void)didMoveToSuperview {
    [super didMoveToSuperview];
    if (self.superview) [self.superview insertSubview:_top belowSubview:self]; else [_top removeFromSuperview];
}

- (void)didMoveToWindow {
    [super didMoveToWindow];
    [_timer invalidate];
    _timer = nil;
    if (!self.window) return;
    __weak HTPNDock *weakSelf = self;
    _timer = [NSTimer scheduledTimerWithTimeInterval:1 repeats:YES block:^(NSTimer *t) { [weakSelf refresh]; }];
}

- (void)hold:(UIGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateBegan) return;
    for (HTPNKey *k in _keys)
        if ([k.action isEqual:@"new"] && !_collapsed && CGRectContainsPoint(k.frame, [g locationInView:self])) { HTPNReopenTab(); return; }
    HTPNShowCustomize();
}
- (void)tapReload { HTPNRun(@"refresh"); }
- (void)tapKey:(HTPNKey *)k {
    [[UISelectionFeedbackGenerator new] selectionChanged];
    HTPNRun(k.action);
}
- (void)tapAddress {
    if (_collapsed) { self.collapsed = NO; return; }
    HTPNEditAddress();
}
- (void)holdPlus:(UIGestureRecognizer *)g { if (g.state == UIGestureRecognizerStateBegan) HTPNReopenTab(); }
- (void)swipe:(UISwipeGestureRecognizer *)g {
    if (g.direction == UISwipeGestureRecognizerDirectionUp) HTPNRun(@"tabs");
    else HTPNStepTab(g.direction == UISwipeGestureRecognizerDirectionLeft ? 1 : -1);
}
- (void)tapPlus { HTPNRun(@"new"); }
- (void)tapClose { HTPNRun(@"close"); HTPNDockReload(); }
- (void)tapTab:(UIControl *)b {
    if (b.tag < (NSInteger)_tabs.count) { HTPNSelectTab(_tabs[b.tag]); [self refresh]; }
}

- (void)keyboard:(NSNotification *)n {
    CGRect r = [n.userInfo[UIKeyboardFrameEndUserInfoKey] CGRectValue];
    self.keyboard = MAX(0, UIScreen.mainScreen.bounds.size.height - r.origin.y);
    [self refresh];
}

- (void)setCollapsed:(BOOL)c {
    if (_collapsed == c) return;
    _collapsed = c;
    [UIView animateWithDuration:UIAccessibilityIsReduceMotionEnabled() ? 0 : 0.22 animations:^{ [self place]; [self layoutIfNeeded]; }];
}

- (void)pan:(UIPanGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateChanged) return;
    // Kéo chậm cũng thu lại, để thanh không che phần cuối trang.
    CGFloat v = [g velocityInView:g.view].y, d = [g translationInView:g.view].y;
    if (v < -250 || (v < -40 && d < -14)) self.collapsed = YES;
    else if (v > 250 || (v > 40 && d > 14)) self.collapsed = NO;
}

- (BOOL)showsStrip { return !_collapsed && HTPNFlag(@"strip") && _tabs.count > 1; }

- (void)refresh {
    WKWebView *web = HTPNActiveWebView();
    BOOL on = HTPNFlag(@"dock");
    HTPNHideNativeBars(on && !HTPNNativeTabsOpen());
    BOOL overlay = HTPNOverlayOpen(); // lớp phủ của tweak nằm trên thanh, trang bên dưới giữ nguyên
    self.hidden = !on || (self.keyboard > 80 && !overlay) || HTPNNativeTabsOpen();
    if (self.hidden) { _top.hidden = YES; [self tellSafari]; return; }
    if (!overlay && self.superview.subviews.lastObject != self) { [self.superview bringSubviewToFront:_top]; [self.superview bringSubviewToFront:self]; }

    static char key;
    if (web && !objc_getAssociatedObject(web, &key)) {
        objc_setAssociatedObject(web, &key, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [web.scrollView.panGestureRecognizer addTarget:self action:@selector(pan:)];
    }

    NSString *host = web.URL.host ?: @"Tìm hoặc nhập địa chỉ";
    if ([host hasPrefix:@"www."]) host = [host substringFromIndex:4];
    if (![[_address titleForState:UIControlStateNormal] isEqual:host]) [_address setTitle:host forState:UIControlStateNormal];
    _address.accessibilityLabel = [@"Địa chỉ, " stringByAppendingString:host];

    NSArray *rows = HTPNRows();
    if (![rows isEqual:_rows]) {
        _rows = rows;
        [_keys makeObjectsPerformSelector:@selector(removeFromSuperview)];
        [_keys removeAllObjects];
        for (NSArray *r in rows) for (NSString *a in r) {
            HTPNKey *k = [[HTPNKey alloc] initWithAction:a];
            [k addTarget:self action:@selector(tapKey:) forControlEvents:UIControlEventTouchUpInside];
            [self addSubview:k];
            [_keys addObject:k];
        }
    }
    _tabs = HTPNTabs();
    BOOL icons = HTPNFlag(@"iconsOnly"), small = Small();
    for (HTPNKey *k in _keys) {
        if (k.iconOnly != icons) { k.iconOnly = icons; [k setNeedsLayout]; }
        if (k.small != small) { k.small = small; [k setNeedsLayout]; }
        if ([k.action isEqual:@"private"]) k.lit = HTPNIsPrivate();
        if ([k.action isEqual:@"dark"]) k.lit = HTPNIsDark(web);
        if ([k.action isEqual:@"desktop"]) k.lit = web.customUserAgent.length > 0;
        if ([k.action isEqual:@"block"]) [k setCount:HTPNBlockedCount(web, nil)];
        else if ([k.action isEqual:@"media"]) [k setCount:HTPNMediaFor(web).count];
        else if ([k.action isEqual:@"downloads"]) [k setCount:HTPNDownloads.shared.activeCount];
        else if ([k.action isEqual:@"tabs"]) [k setCount:_tabs.count];
    }
    if (self.showsStrip) [self buildStrip];
    [self place];
}

- (void)buildStrip {
    CGFloat room = _strip.bounds.size.width, h = _strip.bounds.size.height;
    NSUInteger n = _tabs.count;
    if (room <= 0 || !n) return;
    id active = HTPNActiveTab();
    NSMutableString *state = [NSMutableString stringWithFormat:@"%.0f|", room];
    for (id t in _tabs) [state appendFormat:@"%p%@%@|", t, t == active ? @"*" : @"", HTPNTabTitle(t)];
    if ([state isEqual:_stripState]) return;
    _stripState = state;
    [_strip.subviews makeObjectsPerformSelector:@selector(removeFromSuperview)];
    // Ít tab thì giãn cho kín khung, nhiều tab thì giữ cỡ dễ đọc và vuốt ngang.
    CGFloat small = 92, large = 136, total = small * (n - 1) + large, x = 0;
    if (total < room) { small *= room / total; large *= room / total; }
    CGRect activeFrame = CGRectZero;
    BOOL previousActive = YES;
    for (NSUInteger i = 0; i < n; i++) {
        BOOL on = _tabs[i] == active;
        HTPNTabKey *k = [[HTPNTabKey alloc] initWithTitle:HTPNTabTitle(_tabs[i]) host:HTPNTabHost(_tabs[i]) active:on];
        k.tag = i;
        k.line.hidden = on || previousActive;
        previousActive = on;
        if (!on) [k addTarget:self action:@selector(tapTab:) forControlEvents:UIControlEventTouchUpInside];
        [k.close addTarget:self action:@selector(tapClose) forControlEvents:UIControlEventTouchUpInside];
        k.frame = CGRectMake(x, 0, on ? large : small, h);
        if (on) activeFrame = k.frame;
        x = CGRectGetMaxX(k.frame);
        [_strip addSubview:k];
    }
    _strip.contentSize = CGSizeMake(x, h);
    if (_shownTab != active) { // chỉ tự cuộn khi đổi tab, để không giật lúc đang vuốt
        _shownTab = active;
        [_strip scrollRectToVisible:CGRectIntersection(CGRectInset(activeFrame, -46, 0), CGRectMake(0, 0, x, h)) animated:NO];
    }
}

/// Chiều cao đổi thì bảo Safari tính lại lề của trang.
- (void)tellSafari {
    CGFloat h = HTPNDockHeight();
    CGFloat t = HTPNTopHeight();
    if (h == _toldHeight && t == _toldTop) return;
    _toldHeight = h;
    _toldTop = t;
    UIView *root = self.superview;
    [root setNeedsLayout];
    for (UIView *v = HTPNActiveWebView(); v && v != root; v = v.superview) [v setNeedsLayout];
}

- (void)place { // rộng hết màn hình, sát đáy
    UIView *w = self.superview;
    if (!w) return;
    CGFloat safe = w.safeAreaInsets.bottom, height;
    if (_collapsed) height = kMini + MAX(safe - 14, 0);
    else {
        height = kPad;
        if (HTPNFlag(@"address")) height += kAddress + kGap;
        for (NSArray *r in _rows) if (r.count) height += KeyHeight();
        height += MAX(safe - 12, 3);
    }
    self.frame = CGRectMake(0, w.bounds.size.height - height, w.bounds.size.width, height);
    _top.hidden = !self.showsStrip;
    if (!_top.hidden) {
        CGFloat x = w.safeAreaInsets.left + kSide, wide = w.bounds.size.width - x - w.safeAreaInsets.right - kSide;
        _top.frame = CGRectMake(0, 0, w.bounds.size.width, w.safeAreaInsets.top + kStrip + 4);
        _tray.frame = CGRectMake(x, w.safeAreaInsets.top, wide, kStrip);
        _plus.frame = CGRectMake(wide - kPlus, 0, kPlus, kStrip);
        CGRect strip = CGRectMake(3, 3, wide - kPlus - 3, kStrip - 6);
        if (!CGRectEqualToRect(_strip.frame, strip)) { _strip.frame = strip; [self buildStrip]; }
    }
    [self setNeedsLayout];
    [self tellSafari];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    UIEdgeInsets safe = self.superview.safeAreaInsets;
    CGFloat left = safe.left + kSide, w = self.bounds.size.width - safe.left - safe.right - kSide * 2, y = kPad;
    _edge.frame = CGRectMake(0, 0, self.bounds.size.width, 1 / UIScreen.mainScreen.scale);
    _address.titleLabel.font = [UIFont systemFontOfSize:_collapsed ? 12 : 15 weight:UIFontWeightMedium];
    _address.backgroundColor = _collapsed ? UIColor.clearColor : HTPNColor(@"key");
    if (_collapsed) {
        _reload.hidden = YES;
        _address.hidden = NO;
        _address.frame = CGRectMake(left, 1, w, kMini);
        for (HTPNKey *k in _keys) k.alpha = 0;
        return;
    }
    _address.hidden = _reload.hidden = !HTPNFlag(@"address");
    if (!_address.hidden) {
        _address.frame = CGRectMake(left, y, w, kAddress);
        _address.titleEdgeInsets = UIEdgeInsetsMake(0, 40, 0, 40);
        _reload.frame = CGRectMake(left + w - 44, y, 44, kAddress);
        y += kAddress + kGap;
    }
    NSUInteger n = 0;
    CGFloat kw = w / HTPNPerRow();
    for (NSArray *row in _rows) {
        if (!row.count) continue;
        // Hàng thiếu nút thì các nút còn lại nằm giữa.
        CGFloat x = left + (w - row.count * kw) / 2;
        for (NSUInteger i = 0; i < row.count && n < _keys.count; i++, n++) {
            _keys[n].alpha = 1;
            _keys[n].frame = CGRectMake(x, y, kw, KeyHeight());
            x += kw;
        }
        y += KeyHeight();
    }
}
@end

void HTPNDockAttach(void) {
    UIWindow *w = HTPNWindow();
    if (!w) return;
    HTPNDock *d = dock;
    // Nằm trong khung của Safari chứ không nổi trên cửa sổ, nên các bảng của Safari mở ra sẽ phủ lên như thanh gốc.
    UIView *host = w.rootViewController.view;
    if (d.superview != host) {
        [d removeFromSuperview];
        d = [HTPNDock new];
        d.autoresizingMask = UIViewAutoresizingFlexibleTopMargin | UIViewAutoresizingFlexibleWidth;
        [host addSubview:d];
        dock = d;
    }
    [d refresh];
}

void HTPNDockReload(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        static BOOL waiting; // gộp nhiều tin nhắn dồn dập từ trang web
        if (waiting) return;
        waiting = YES;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC / 5), dispatch_get_main_queue(), ^{ waiting = NO; [dock refresh]; });
    });
}

CGFloat HTPNDockHeight(void) {
    HTPNDock *d = dock;
    return !d.window || d.hidden ? 0 : d.bounds.size.height;
}

CGFloat HTPNTopHeight(void) {
    HTPNDock *d = dock;
    return !d.window || d.hidden || d.top.hidden ? 0 : kStrip + 4;
}

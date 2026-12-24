#import "HTPN.h"
#import <objc/runtime.h>

@interface HTPNKey : UIControl
@property (nonatomic, copy) NSString *action;
@property (nonatomic) BOOL iconOnly;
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
    _icon.frame = _iconOnly ? self.bounds : CGRectMake(0, 4, w, 26);
    _label.frame = CGRectMake(2, 31, w - 4, 15);
    _label.hidden = _iconOnly;
    _badge.frame = CGRectMake(w / 2 + 6, 2, MAX(16, [_badge sizeThatFits:CGSizeMake(60, 16)].width + 8), 16);
}
@end

@interface HTPNDock : UIView
@property (nonatomic, strong) UIScrollView *strip;
@property (nonatomic, strong) UIButton *address, *reload;
@property (nonatomic, strong) UIView *edge;
@property (nonatomic, strong) NSMutableArray<HTPNKey *> *keys;
@property (nonatomic, strong) NSArray *rows, *tabs;
@property (nonatomic, copy) NSString *stripState;
@property (nonatomic) BOOL collapsed;
@property (nonatomic) CGFloat keyboard;
@property (nonatomic, strong) NSTimer *timer;
@end

static __weak HTPNDock *dock;
static const CGFloat kPad = 8, kGap = 4, kAddress = 42, kStrip = 36, kMini = 32;
static CGFloat KeyHeight(void) { return HTPNFlag(@"iconsOnly") ? 44 : 50; }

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
    _strip.layer.cornerRadius = 10;
    [self addSubview:_strip];

    _address = [UIButton buttonWithType:UIButtonTypeSystem];
    _address.layer.cornerRadius = 12;
    _address.tintColor = HTPNColor(@"ink");
    _address.titleLabel.lineBreakMode = NSLineBreakByTruncatingMiddle;
    [_address addTarget:self action:@selector(tapAddress) forControlEvents:UIControlEventTouchUpInside];
    [self addSubview:_address];

    _reload = [UIButton buttonWithType:UIButtonTypeSystem];
    [_reload setImage:[UIImage systemImageNamed:@"arrow.clockwise"] forState:UIControlStateNormal];
    _reload.tintColor = HTPNColor(@"ink");
    _reload.accessibilityLabel = @"Tải lại";
    [_reload addTarget:self action:@selector(tapReload) forControlEvents:UIControlEventTouchUpInside];
    [self addSubview:_reload];

    UILongPressGestureRecognizer *hold = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(hold:)];
    [self addGestureRecognizer:hold];
    NSNotificationCenter *nc = NSNotificationCenter.defaultCenter;
    [nc addObserver:self selector:@selector(keyboard:) name:UIKeyboardWillChangeFrameNotification object:nil];
    return self;
}

- (void)didMoveToWindow {
    [super didMoveToWindow];
    [_timer invalidate];
    _timer = nil;
    if (!self.window) return;
    __weak HTPNDock *weakSelf = self;
    _timer = [NSTimer scheduledTimerWithTimeInterval:1 repeats:YES block:^(NSTimer *t) { [weakSelf refresh]; }];
}

- (void)hold:(UIGestureRecognizer *)g { if (g.state == UIGestureRecognizerStateBegan) HTPNShowCustomize(); }
- (void)tapReload { HTPNRun(@"refresh"); }
- (void)tapKey:(HTPNKey *)k {
    [[UISelectionFeedbackGenerator new] selectionChanged];
    HTPNRun(k.action);
}
- (void)tapAddress {
    if (_collapsed) { self.collapsed = NO; return; }
    HTPNPrompt(@"Tìm hoặc nhập địa chỉ", @"Địa chỉ trang web", HTPNActiveWebView().URL.absoluteString, @"Đi", ^(NSString *v) { HTPNOpenInput(v); });
}
- (void)tapTab:(UIButton *)b {
    if (b.tag < (NSInteger)_tabs.count) { HTPNSelectTab(_tabs[b.tag]); [self refresh]; }
}

- (void)keyboard:(NSNotification *)n {
    CGRect r = [n.userInfo[UIKeyboardFrameEndUserInfoKey] CGRectValue];
    self.keyboard = MAX(0, UIScreen.mainScreen.bounds.size.height - r.origin.y);
    self.hidden = self.keyboard > 80 || !HTPNFlag(@"dock");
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
    self.hidden = !HTPNFlag(@"dock") || self.keyboard > 80;
    if (self.hidden) return;

    static char key;
    if (web && !objc_getAssociatedObject(web, &key)) {
        objc_setAssociatedObject(web, &key, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [web.scrollView.panGestureRecognizer addTarget:self action:@selector(pan:)];
    }

    NSString *host = web.URL.host ?: @"Tìm hoặc nhập địa chỉ";
    if ([host hasPrefix:@"www."]) host = [host substringFromIndex:4];
    if (![[_address titleForState:UIControlStateNormal] isEqual:host]) [_address setTitle:host forState:UIControlStateNormal];
    _address.accessibilityLabel = [@"Địa chỉ, " stringByAppendingString:host];

    NSArray *rows = @[HTPNRow(0), HTPNRow(1)];
    if (![rows isEqual:_rows]) {
        _rows = rows;
        [_keys makeObjectsPerformSelector:@selector(removeFromSuperview)];
        [_keys removeAllObjects];
        for (NSInteger r = 0; r < 2; r++) for (NSString *a in rows[r]) {
            HTPNKey *k = [[HTPNKey alloc] initWithAction:a];
            [k addTarget:self action:@selector(tapKey:) forControlEvents:UIControlEventTouchUpInside];
            [self addSubview:k];
            [_keys addObject:k];
        }
    }
    _tabs = HTPNTabs();
    BOOL icons = HTPNFlag(@"iconsOnly");
    for (HTPNKey *k in _keys) {
        if (k.iconOnly != icons) { k.iconOnly = icons; [k setNeedsLayout]; }
        if ([k.action isEqual:@"block"]) [k setCount:HTPNBlockedCount(web, nil)];
        else if ([k.action isEqual:@"media"]) [k setCount:HTPNMediaFor(web).count];
        else if ([k.action isEqual:@"downloads"]) [k setCount:HTPNDownloads.shared.activeCount];
        else if ([k.action isEqual:@"tabs"]) [k setCount:_tabs.count];
    }
    if (self.showsStrip) [self buildStrip];
    [self place];
}

- (void)buildStrip {
    id active = HTPNActiveTab();
    NSMutableString *state = [NSMutableString new];
    for (id t in _tabs) [state appendFormat:@"%p%@%@|", t, t == active ? @"*" : @"", t == active ? HTPNTabTitle(t) : HTPNTabHost(t)];
    if ([state isEqual:_stripState]) return;
    _stripState = state;
    [_strip.subviews makeObjectsPerformSelector:@selector(removeFromSuperview)];
    CGFloat x = 0;
    CGRect activeFrame = CGRectZero;
    for (NSUInteger i = 0; i < _tabs.count; i++) {
        BOOL on = _tabs[i] == active;
        NSString *title = HTPNTabTitle(_tabs[i]), *host = HTPNTabHost(_tabs[i]);
        NSString *letter = host.length ? [host substringToIndex:1].uppercaseString : @"•";
        UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
        b.tag = i;
        [b setTitle:on ? title : letter forState:UIControlStateNormal];
        b.titleLabel.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold];
        b.titleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        b.tintColor = on ? HTPNColor(@"onAccent") : HTPNColor(@"ink");
        b.backgroundColor = on ? HTPNColor(@"accent") : HTPNColor(@"key");
        b.layer.cornerRadius = 10;
        b.accessibilityLabel = title;
        [b addTarget:self action:@selector(tapTab:) forControlEvents:UIControlEventTouchUpInside];
        CGFloat w = on ? MIN(170, MAX(80, [b sizeThatFits:CGSizeMake(170, kStrip)].width + 24)) : 44;
        b.frame = CGRectMake(x, 0, w, kStrip);
        if (on) activeFrame = b.frame;
        x += w + kGap;
        [_strip addSubview:b];
    }
    _strip.contentSize = CGSizeMake(MAX(0, x - kGap), kStrip);
    [_strip scrollRectToVisible:CGRectInset(activeFrame, -50, 0) animated:NO];
}

- (void)place { // rộng hết màn hình, sát đáy
    UIView *w = self.superview;
    if (!w) return;
    CGFloat safe = w.safeAreaInsets.bottom, height;
    if (_collapsed) height = kMini + MAX(safe - 6, 0);
    else {
        height = kPad;
        if (self.showsStrip) height += kStrip + kGap;
        if (HTPNFlag(@"address")) height += kAddress + kGap;
        for (NSArray *r in _rows) if (r.count) height += KeyHeight();
        height += MAX(safe - 8, 4);
    }
    self.frame = CGRectMake(0, w.bounds.size.height - height, w.bounds.size.width, height);
    [self setNeedsLayout];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    UIEdgeInsets safe = self.superview.safeAreaInsets;
    CGFloat left = safe.left + kPad, w = self.bounds.size.width - safe.left - safe.right - kPad * 2, y = kPad;
    _edge.frame = CGRectMake(0, 0, self.bounds.size.width, 1 / UIScreen.mainScreen.scale);
    _address.titleLabel.font = [UIFont systemFontOfSize:_collapsed ? 13 : 16 weight:UIFontWeightMedium];
    _address.backgroundColor = _collapsed ? UIColor.clearColor : HTPNColor(@"key");
    if (_collapsed) {
        _strip.hidden = _reload.hidden = YES;
        _address.hidden = NO;
        _address.frame = CGRectMake(left, 1, w, kMini);
        for (HTPNKey *k in _keys) k.alpha = 0;
        return;
    }
    _strip.hidden = !self.showsStrip;
    if (!_strip.hidden) { _strip.frame = CGRectMake(left, y, w, kStrip); y += kStrip + kGap; }
    _address.hidden = _reload.hidden = !HTPNFlag(@"address");
    if (!_address.hidden) {
        _address.frame = CGRectMake(left, y, w, kAddress);
        _address.titleEdgeInsets = UIEdgeInsetsMake(0, 40, 0, 40);
        _reload.frame = CGRectMake(left + w - 44, y, 44, kAddress);
        y += kAddress + kGap;
    }
    NSUInteger n = 0;
    CGFloat kw = w / 5;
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
    if (d.superview != w) {
        [d removeFromSuperview];
        d = [HTPNDock new];
        d.autoresizingMask = UIViewAutoresizingFlexibleTopMargin | UIViewAutoresizingFlexibleWidth;
        [w addSubview:d];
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

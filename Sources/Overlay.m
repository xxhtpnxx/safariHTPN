// Hai lớp phủ nằm trong khung Safari: nhập địa chỉ ngay trên thanh, và chỉnh nút tại chỗ.
#import "HTPN.h"

static __weak UIView *current; // chỉ có một lớp phủ tại một thời điểm
BOOL HTPNOverlayOpen(void) { return current.window != nil; }

static UIView *Host(void) { return HTPNWindow().rootViewController.viewIfLoaded; }

static void Open(UIView *v) {
    UIView *host = Host();
    [current removeFromSuperview];
    v.frame = host.bounds;
    v.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [host addSubview:v];
    current = v;
}

static UIButton *TextButton(NSString *title, id target, SEL action) {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    [b setTitle:title forState:UIControlStateNormal];
    b.tintColor = HTPNColor(@"accent");
    b.titleLabel.font = [UIFont systemFontOfSize:16 weight:UIFontWeightSemibold];
    [b addTarget:target action:action forControlEvents:UIControlEventTouchUpInside];
    return b;
}

static NSTimeInterval Motion(void) { return UIAccessibilityIsReduceMotionEnabled() ? 0 : 0.22; }

#pragma mark - Nhập địa chỉ

@interface HTPNSuggestion : UIControl
@property (nonatomic, copy) void (^run)(void);
@end
@implementation HTPNSuggestion { UIImageView *_icon; UILabel *_title, *_note; }
- (instancetype)initWithSymbol:(NSString *)symbol title:(NSString *)title note:(NSString *)note run:(void (^)(void))run {
    if (!(self = [super initWithFrame:CGRectZero])) return nil;
    _run = run;
    _icon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:symbol]];
    _icon.tintColor = HTPNColor(@"accent");
    _icon.contentMode = UIViewContentModeScaleAspectFit;
    _title = [UILabel new];
    _title.text = title;
    _title.font = [UIFont systemFontOfSize:16];
    _title.textColor = HTPNColor(@"ink");
    _note = [UILabel new];
    _note.text = note;
    _note.font = [UIFont systemFontOfSize:13];
    _note.textColor = HTPNColor(@"mut");
    for (UIView *v in @[_icon, _title, _note]) [self addSubview:v];
    self.isAccessibilityElement = YES;
    self.accessibilityTraits = UIAccessibilityTraitButton;
    self.accessibilityLabel = note.length ? [NSString stringWithFormat:@"%@, %@", title, note] : title;
    return self;
}
- (void)setHighlighted:(BOOL)h { [super setHighlighted:h]; self.backgroundColor = h ? HTPNColor(@"key") : UIColor.clearColor; }
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.bounds.size.width, h = self.bounds.size.height, n = ceil([_note sizeThatFits:CGSizeMake(140, h)].width);
    _icon.frame = CGRectMake(16, (h - 20) / 2, 20, 20);
    _note.frame = CGRectMake(w - 16 - n, 0, n, h);
    _title.frame = CGRectMake(50, 0, MAX(0, w - 66 - n - 10), h);
}
@end

@interface HTPNAddressEditor : UIView <UITextFieldDelegate>
@end
@implementation HTPNAddressEditor {
    UIView *_dim, *_panel;
    UITextField *_field;
    UIButton *_cancel;
    NSMutableArray<HTPNSuggestion *> *_rows;
    NSString *_original;
    NSArray<NSString *> *_google;
    CGFloat _keyboard;
    NSUInteger _ask;
    NSURLSession *_session;
}

- (instancetype)init {
    if (!(self = [super initWithFrame:CGRectZero])) return nil;
    _rows = [NSMutableArray new];
    _dim = [UIView new];
    _dim.backgroundColor = [UIColor colorWithWhite:0 alpha:0.45];
    [_dim addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(close)]];
    _panel = [UIView new];
    _panel.backgroundColor = HTPNColor(@"bar");
    _original = HTPNActiveWebView().URL.absoluteString ?: @"";
    if ([_original hasPrefix:@"about:"]) _original = @"";
    _field = [UITextField new];
    _field.text = _original;
    _field.placeholder = @"Tìm hoặc nhập địa chỉ";
    _field.accessibilityLabel = @"Địa chỉ";
    _field.font = [UIFont systemFontOfSize:16];
    _field.textColor = HTPNColor(@"ink");
    _field.tintColor = HTPNColor(@"accent");
    _field.backgroundColor = HTPNColor(@"key");
    _field.layer.cornerRadius = 11;
    _field.layer.borderWidth = 2;
    _field.leftView = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 12, 1)];
    _field.leftViewMode = UITextFieldViewModeAlways;
    _field.clearButtonMode = UITextFieldViewModeWhileEditing;
    _field.keyboardType = UIKeyboardTypeWebSearch;
    _field.returnKeyType = UIReturnKeyGo;
    _field.enablesReturnKeyAutomatically = YES;
    _field.autocapitalizationType = UITextAutocapitalizationTypeNone;
    _field.autocorrectionType = UITextAutocorrectionTypeNo;
    _field.spellCheckingType = UITextSpellCheckingTypeNo;
    _field.delegate = self;
    [_field addTarget:self action:@selector(changed) forControlEvents:UIControlEventEditingChanged];
    _cancel = TextButton(@"Hủy", self, @selector(close));
    [_panel addSubview:_field];
    [_panel addSubview:_cancel];
    [self addSubview:_dim];
    [self addSubview:_panel];
    self.accessibilityViewIsModal = YES;
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(keyboard:) name:UIKeyboardWillChangeFrameNotification object:nil];
    [self rebuild];
    return self;
}

- (void)dealloc { [_session invalidateAndCancel]; }

- (void)begin {
    [_field becomeFirstResponder];
    dispatch_async(dispatch_get_main_queue(), ^{ [self->_field selectAll:nil]; });
}

- (void)close {
    _ask++;
    [_field resignFirstResponder];
    [self removeFromSuperview];
    HTPNDockReload();
}

- (void)open:(NSString *)input {
    NSString *s = [input stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (!s.length) return;
    BOOL same = [s isEqual:_original];
    [self close];
    if (same) HTPNRun(@"refresh"); else HTPNOpenInput(s);
}

- (BOOL)textFieldShouldReturn:(UITextField *)f { [self open:f.text]; return NO; }

- (void)changed {
    _google = nil;
    [self rebuild];
    NSUInteger ask = ++_ask;
    NSString *q = [_field.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    // Chỉ gửi chữ đang gõ khi người dùng đã bật, không gửi ở chế độ riêng tư và không gửi địa chỉ trang.
    if (!HTPNFlag(@"googleSuggest") || HTPNIsPrivate() || q.length < 2 || q.length > 80 || [q containsString:@"://"] || HTPNURLFromInput(q)) return;
    __weak HTPNAddressEditor *weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC / 4), dispatch_get_main_queue(), ^{ [weakSelf fetch:q ask:ask]; });
}

- (void)fetch:(NSString *)q ask:(NSUInteger)ask {
    if (ask != _ask) return;
    if (!_session) {
        NSURLSessionConfiguration *c = NSURLSessionConfiguration.ephemeralSessionConfiguration;
        c.HTTPShouldSetCookies = NO;
        c.timeoutIntervalForRequest = 5;
        _session = [NSURLSession sessionWithConfiguration:c];
    }
    NSURLComponents *c = [NSURLComponents componentsWithString:@"https://suggestqueries.google.com/complete/search"];
    c.queryItems = @[[NSURLQueryItem queryItemWithName:@"client" value:@"firefox"], [NSURLQueryItem queryItemWithName:@"hl" value:@"vi"],
                     [NSURLQueryItem queryItemWithName:@"oe" value:@"utf-8"], [NSURLQueryItem queryItemWithName:@"q" value:q]];
    c.percentEncodedQuery = [c.percentEncodedQuery stringByReplacingOccurrencesOfString:@"+" withString:@"%2B"];
    __weak HTPNAddressEditor *weakSelf = self;
    [[_session dataTaskWithURL:c.URL completionHandler:^(NSData *data, NSURLResponse *r, NSError *e) {
        id json = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
        NSArray *list = [json isKindOfClass:NSArray.class] && [json count] > 1 ? json[1] : nil;
        if (![list isKindOfClass:NSArray.class]) return;
        NSMutableArray *out = [NSMutableArray new];
        for (id s in list) if ([s isKindOfClass:NSString.class] && ![s isEqual:q] && out.count < 4) [out addObject:s];
        dispatch_async(dispatch_get_main_queue(), ^{ [weakSelf show:out ask:ask]; });
    }] resume];
}

- (void)show:(NSArray *)list ask:(NSUInteger)ask {
    if (ask != _ask) return;
    _google = list;
    [self rebuild];
}

- (void)add:(NSString *)symbol title:(NSString *)title note:(NSString *)note run:(void (^)(void))run {
    HTPNSuggestion *s = [[HTPNSuggestion alloc] initWithSymbol:symbol title:title note:note run:run];
    [s addTarget:self action:@selector(tap:) forControlEvents:UIControlEventTouchUpInside];
    [_panel addSubview:s];
    [_rows addObject:s];
}
- (void)tap:(HTPNSuggestion *)s { if (s.run) s.run(); }

- (void)rebuild { // dòng cuối danh sách nằm sát ô nhập nhất
    [_rows makeObjectsPerformSelector:@selector(removeFromSuperview)];
    [_rows removeAllObjects];
    __weak HTPNAddressEditor *weakSelf = self;
    NSString *q = [_field.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (!q.length || [q isEqual:_original]) {
        // hasStrings không đọc nội dung, chỉ đọc khi người dùng chạm vào dòng này.
        if (UIPasteboard.generalPasteboard.hasStrings || UIPasteboard.generalPasteboard.hasURLs)
            [self add:@"doc.on.clipboard" title:@"Dán và mở" note:@"Bộ nhớ tạm" run:^{
                [weakSelf open:UIPasteboard.generalPasteboard.string ?: UIPasteboard.generalPasteboard.URL.absoluteString ?: @""];
            }];
        if (_original.length) {
            NSString *link = _original;
            [self add:@"link" title:@"Copy địa chỉ trang này" note:nil run:^{
                UIPasteboard.generalPasteboard.string = link;
                [weakSelf close];
                HTPNToast(@"Đã copy link", nil, nil);
            }];
        }
    } else {
        id active = HTPNActiveTab();
        NSUInteger found = 0;
        for (id t in HTPNTabs()) {
            NSString *title = HTPNTabTitle(t), *all = [NSString stringWithFormat:@"%@ %@", title, HTPNTabHost(t)];
            if (t == active || found >= 3 || ![all rangeOfString:q options:NSCaseInsensitiveSearch | NSDiacriticInsensitiveSearch].length) continue;
            found++;
            [self add:@"square.on.square" title:title note:@"Tab đang mở" run:^{ [weakSelf close]; HTPNSelectTab(t); HTPNDockReload(); }];
        }
        for (NSString *g in _google) [self add:@"magnifyingglass" title:g note:@"Tìm Google" run:^{ [weakSelf search:g]; }];
        BOOL url = HTPNURLFromInput(q) != nil;
        [self add:url ? @"globe" : @"magnifyingglass" title:q note:url ? @"Mở trang" : @"Tìm Google" run:^{ [weakSelf open:q]; }];
    }
    [self setNeedsLayout];
}

- (void)search:(NSString *)q { [self close]; HTPNSearch(q); }

- (void)keyboard:(NSNotification *)n {
    if (!self.window) return;
    CGRect r = [self convertRect:[n.userInfo[UIKeyboardFrameEndUserInfoKey] CGRectValue] fromCoordinateSpace:self.window.screen.coordinateSpace];
    _keyboard = MAX(0, self.bounds.size.height - CGRectGetMinY(r));
    NSTimeInterval d = [n.userInfo[UIKeyboardAnimationDurationUserInfoKey] doubleValue];
    UIViewAnimationOptions curve = [n.userInfo[UIKeyboardAnimationCurveUserInfoKey] unsignedIntegerValue] << 16;
    [self setNeedsLayout];
    [UIView animateWithDuration:d delay:0 options:curve animations:^{ [self layoutIfNeeded]; } completion:nil];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.bounds.size.width, h = self.bounds.size.height, l = self.safeAreaInsets.left, r = self.safeAreaInsets.right;
    CGFloat below = MAX(_keyboard, self.safeAreaInsets.bottom), room = h - below - self.safeAreaInsets.top - 60;
    _dim.frame = self.bounds;
    // Màn hình thấp (xoay ngang) thì bớt dòng trên cùng, giữ các dòng sát ô nhập.
    NSInteger fit = MAX(0, MIN((NSInteger)_rows.count, (NSInteger)(room / 46))), skip = (NSInteger)_rows.count - fit;
    CGFloat height = fit * 46 + 54;
    // Nền kéo dài xuống sau bàn phím để không hở mép khi bàn phím chạy.
    _panel.frame = CGRectMake(0, h - below - height, w, height + below);
    for (NSInteger i = 0; i < (NSInteger)_rows.count; i++) {
        _rows[i].hidden = i < skip;
        _rows[i].frame = CGRectMake(l, (i - skip) * 46, w - l - r, 46);
    }
    _field.frame = CGRectMake(l + 8, fit * 46 + 7, w - l - r - 8 - 62, 40);
    _cancel.frame = CGRectMake(w - r - 58, fit * 46 + 7, 54, 40);
    _field.layer.borderColor = [HTPNColor(@"accent") resolvedColorWithTraitCollection:self.traitCollection].CGColor;
}
@end

void HTPNEditAddress(void) {
    if (!Host()) return;
    HTPNAddressEditor *e = [HTPNAddressEditor new];
    Open(e);
    [e layoutIfNeeded];
    [e begin];
}

#pragma mark - Chỉnh nút

@interface HTPNTile : UIControl
@property (nonatomic, copy) NSString *action;
@property (nonatomic) BOOL used; // đang nằm trên thanh
@end
@implementation HTPNTile { UIImageView *_icon; UILabel *_name, *_mark; }
- (instancetype)initWithAction:(NSString *)a {
    if (!(self = [super initWithFrame:CGRectZero])) return nil;
    _action = a;
    self.backgroundColor = HTPNColor(@"key");
    self.layer.cornerRadius = 11;
    UIImageSymbolConfiguration *c = [UIImageSymbolConfiguration configurationWithPointSize:16 weight:UIImageSymbolWeightRegular];
    _icon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:HTPNActionSymbol(a) withConfiguration:c] ?: [UIImage systemImageNamed:@"circle" withConfiguration:c]];
    _icon.contentMode = UIViewContentModeCenter;
    _icon.tintColor = HTPNColor(@"accent");
    _name = [UILabel new];
    _name.text = HTPNActionTitle(a);
    _name.font = [UIFont systemFontOfSize:10];
    _name.textAlignment = NSTextAlignmentCenter;
    _name.adjustsFontSizeToFitWidth = YES;
    _name.minimumScaleFactor = 0.75;
    _name.textColor = HTPNColor(@"ink");
    _mark = [UILabel new];
    _mark.font = [UIFont systemFontOfSize:14 weight:UIFontWeightBold];
    _mark.textAlignment = NSTextAlignmentCenter;
    _mark.textColor = UIColor.whiteColor;
    _mark.layer.cornerRadius = 8;
    _mark.clipsToBounds = YES;
    for (UIView *v in @[_icon, _name, _mark]) { v.userInteractionEnabled = NO; [self addSubview:v]; }
    self.isAccessibilityElement = YES;
    self.accessibilityTraits = UIAccessibilityTraitButton;
    return self;
}
- (void)setUsed:(BOOL)u {
    _used = u;
    _mark.text = u ? @"−" : @"+";
    _mark.backgroundColor = u ? [UIColor colorWithRed:0.80 green:0.22 blue:0.18 alpha:1] : [UIColor colorWithRed:0.12 green:0.50 blue:0.27 alpha:1];
    self.accessibilityLabel = [NSString stringWithFormat:@"%@ %@", u ? @"Bỏ" : @"Thêm", _name.text];
}
- (void)jiggle:(BOOL)on {
    [self.layer removeAnimationForKey:@"jiggle"];
    if (!on || UIAccessibilityIsReduceMotionEnabled()) return;
    CABasicAnimation *a = [CABasicAnimation animationWithKeyPath:@"transform.rotation.z"];
    a.fromValue = @(-0.022);
    a.toValue = @(0.022);
    a.duration = 0.13 + (_action.hash % 5) * 0.008; // lệch nhịp nhau cho tự nhiên
    a.autoreverses = YES;
    a.repeatCount = HUGE_VALF;
    [self.layer addAnimation:a forKey:@"jiggle"];
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.bounds.size.width, h = self.bounds.size.height;
    _icon.frame = CGRectMake(0, h / 2 - 19, w, 22);
    _name.frame = CGRectMake(2, h / 2 + 5, w - 4, 13);
    _mark.frame = CGRectMake(w - 13, -4, 16, 16);
}
@end

@interface HTPNStep : UIView // nhãn, −, số, +
@property (nonatomic, copy) void (^change)(NSInteger by);
@end
@implementation HTPNStep { UILabel *_title, *_value; UIButton *_less, *_more; }
- (instancetype)initWithTitle:(NSString *)t {
    if (!(self = [super initWithFrame:CGRectZero])) return nil;
    self.backgroundColor = HTPNColor(@"key");
    self.layer.cornerRadius = 12;
    _title = [UILabel new];
    _title.text = t;
    _title.font = [UIFont systemFontOfSize:14];
    _title.adjustsFontSizeToFitWidth = YES;
    _title.textColor = HTPNColor(@"ink");
    _value = [UILabel new];
    _value.font = [UIFont systemFontOfSize:16 weight:UIFontWeightSemibold];
    _value.textAlignment = NSTextAlignmentCenter;
    _value.textColor = HTPNColor(@"ink");
    _less = [self button:@"minus" label:[@"Giảm " stringByAppendingString:t.lowercaseString] by:-1];
    _more = [self button:@"plus" label:[@"Tăng " stringByAppendingString:t.lowercaseString] by:1];
    for (UIView *v in @[_title, _value, _less, _more]) [self addSubview:v];
    return self;
}
- (UIButton *)button:(NSString *)symbol label:(NSString *)label by:(NSInteger)by {
    __weak HTPNStep *weakSelf = self;
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem primaryAction:[UIAction actionWithTitle:@"" image:[UIImage systemImageNamed:symbol] identifier:nil handler:^(UIAction *a) {
        if (weakSelf.change) weakSelf.change(by);
    }]];
    b.tintColor = HTPNColor(@"accent");
    b.accessibilityLabel = label;
    return b;
}
- (void)show:(NSInteger)v min:(NSInteger)min max:(NSInteger)max {
    _value.text = @(v).stringValue;
    _less.enabled = v > min;
    _more.enabled = v < max;
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.bounds.size.width, h = self.bounds.size.height;
    _more.frame = CGRectMake(w - 42, 0, 42, h);
    _value.frame = CGRectMake(w - 62, 0, 20, h);
    _less.frame = CGRectMake(w - 104, 0, 42, h);
    _title.frame = CGRectMake(11, 0, MAX(0, w - 117), h);
}
@end

@interface HTPNButtonEditor : UIView <UIGestureRecognizerDelegate>
@end
@implementation HTPNButtonEditor {
    UIView *_dim, *_sheet;
    UIScrollView *_scroll; // các nút chưa dùng
    UILabel *_heading;
    UIButton *_done, *_settings;
    HTPNStep *_rowStep, *_columnStep;
    NSArray<UIView *> *_slots; // khung của từng hàng, để thấy được cả hàng trống
    NSDictionary<NSString *, HTPNTile *> *_tiles;
    NSMutableArray<NSMutableArray<NSString *> *> *_rows;
    NSMutableArray<NSString *> *_pool;
    NSArray *_baseRows, *_basePool; // trạng thái lúc bắt đầu kéo, đã bỏ nút đang kéo
    NSArray *_undoRows, *_undoPool;
    HTPNTile *_held;
    CGPoint _grab;
}

static const CGFloat kTile = 44, kTileGap = 5;

- (instancetype)init {
    if (!(self = [super initWithFrame:CGRectZero])) return nil;
    _dim = [UIView new];
    _dim.backgroundColor = [UIColor colorWithWhite:0 alpha:0.45];
    [_dim addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(close)]];
    _sheet = [UIView new];
    _sheet.backgroundColor = HTPNColor(@"bar");
    _sheet.layer.cornerRadius = 18;
    _sheet.layer.maskedCorners = kCALayerMinXMinYCorner | kCALayerMaxXMinYCorner;
    _heading = [UILabel new];
    _heading.text = @"Chỉnh nút";
    _heading.font = [UIFont systemFontOfSize:17 weight:UIFontWeightBold];
    _heading.textColor = HTPNColor(@"ink");
    _done = TextButton(@"Xong", self, @selector(close));
    _settings = TextButton(@"Cài đặt", self, @selector(settings));
    _scroll = [UIScrollView new];
    _scroll.clipsToBounds = NO; // dấu + nhô ra ngoài mép
    _rowStep = [[HTPNStep alloc] initWithTitle:@"Số hàng"];
    _columnStep = [[HTPNStep alloc] initWithTitle:@"Nút mỗi hàng"];
    __weak HTPNButtonEditor *weakSelf = self;
    _rowStep.change = ^(NSInteger by) { [weakSelf addRow:by > 0]; };
    _columnStep.change = ^(NSInteger by) { [weakSelf setColumns:HTPNPerRow() + by]; };
    [self addSubview:_dim];
    [self addSubview:_sheet];
    for (UIView *v in @[_scroll, _heading, _done, _settings, _rowStep, _columnStep]) [_sheet addSubview:v];
    NSMutableArray *slots = [NSMutableArray new];
    for (int i = 0; i < 3; i++) {
        UIView *s = [UIView new];
        s.layer.cornerRadius = 12;
        s.layer.borderWidth = 1;
        s.userInteractionEnabled = NO;
        [_sheet addSubview:s];
        [slots addObject:s];
    }
    _slots = slots;

    _rows = [NSMutableArray new];
    _pool = [HTPNAllActions() mutableCopy];
    for (NSArray *r in HTPNRows()) { [_rows addObject:[r mutableCopy]]; [_pool removeObjectsInArray:r]; }
    NSMutableDictionary *tiles = [NSMutableDictionary new];
    for (NSString *a in HTPNAllActions()) {
        HTPNTile *t = [[HTPNTile alloc] initWithAction:a];
        [t addTarget:self action:@selector(tap:) forControlEvents:UIControlEventTouchUpInside];
        tiles[a] = t;
    }
    _tiles = tiles;
    // Cử chỉ gắn vào bảng, không gắn vào từng nút: nút đổi chỗ chứa giữa lúc kéo thì cử chỉ không bị ngắt.
    UILongPressGestureRecognizer *g = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(drag:)];
    g.minimumPressDuration = 0.18;
    g.delegate = self;
    [_sheet addGestureRecognizer:g];
    self.accessibilityViewIsModal = YES;
    return self;
}

- (void)didMoveToWindow {
    [super didMoveToWindow];
    if (self.window) [self arrange:NO];
}

- (void)close {
    [self commit];
    [self removeFromSuperview];
    HTPNDockReload();
}
- (void)settings { [self commit]; [self removeFromSuperview]; HTPNDockReload(); HTPNShowSettings(); }
- (void)commit { HTPNSetRows(_rows); }

/// Hàng quá số nút cho phép thì nút cuối về lại bảng.
- (void)trim {
    for (NSMutableArray *r in _rows) while ((NSInteger)r.count > HTPNPerRow()) {
        NSString *last = r.lastObject;
        if ([last isEqual:_held.action] && r.count > 1) last = r[r.count - 2];
        [r removeObject:last];
        [_pool insertObject:last atIndex:0];
    }
}

- (void)addRow:(BOOL)more {
    if (more && _rows.count < 3) [_rows addObject:[NSMutableArray new]];
    else if (!more && _rows.count > 1) {
        [_pool insertObjects:_rows.lastObject atIndexes:[NSIndexSet indexSetWithIndexesInRange:NSMakeRange(0, _rows.lastObject.count)]];
        [_rows removeLastObject];
    }
    HTPNSetValue(@"rowCount", @(_rows.count));
    [self commit];
    [self arrange:YES];
}

- (void)setColumns:(NSInteger)n {
    HTPNSetValue(@"perRow", @(MIN(8, MAX(5, n))));
    [self trim];
    [self commit];
    [self arrange:YES];
}

- (void)tap:(HTPNTile *)t {
    NSString *a = t.action;
    if (t.used) {
        for (NSMutableArray *r in _rows) [r removeObject:a];
        [_pool insertObject:a atIndex:0];
    } else {
        NSMutableArray *room = nil;
        for (NSMutableArray *r in _rows) if (!room && (NSInteger)r.count < HTPNPerRow()) room = r;
        if (!room) { HTPNToast(@"Các hàng đã đầy. Bỏ bớt một nút hoặc tăng số hàng", nil, nil); return; }
        [_pool removeObject:a];
        [room addObject:a];
    }
    [[UISelectionFeedbackGenerator new] selectionChanged];
    [self commit];
    [self arrange:YES];
}

static NSArray *Copy(NSArray *rows) {
    NSMutableArray *o = [NSMutableArray new];
    for (NSArray *r in rows) [o addObject:[r copy]];
    return o;
}

- (void)load:(NSArray *)rows pool:(NSArray *)pool {
    [_rows removeAllObjects];
    for (NSArray *r in rows) [_rows addObject:[r mutableCopy]];
    _pool = [pool mutableCopy];
}

- (HTPNTile *)tileAt:(CGPoint)p {
    UIView *v = [_sheet hitTest:p withEvent:nil];
    while (v && ![v isKindOfClass:HTPNTile.class]) v = v.superview;
    return (HTPNTile *)v;
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)g shouldReceiveTouch:(UITouch *)touch { return [self tileAt:[touch locationInView:_sheet]] != nil; }

- (void)drag:(UILongPressGestureRecognizer *)g {
    CGPoint p = [g locationInView:_sheet];
    HTPNTile *t = g.state == UIGestureRecognizerStateBegan ? [self tileAt:p] : _held;
    if (!t) return;
    if (g.state == UIGestureRecognizerStateBegan) {
        _undoRows = Copy(_rows);
        _undoPool = [_pool copy];
        _held = t;
        CGPoint c = [t.superview convertPoint:t.center toView:_sheet];
        [_sheet addSubview:t];
        t.center = c;
        _grab = CGPointMake(c.x - p.x, c.y - p.y);
        [t jiggle:NO];
        for (NSMutableArray *r in _rows) [r removeObject:t.action];
        [_pool removeObject:t.action];
        _baseRows = Copy(_rows);
        _basePool = [_pool copy];
        [[UIImpactFeedbackGenerator new] impactOccurred];
        [UIView animateWithDuration:Motion() animations:^{ t.transform = CGAffineTransformMakeScale(1.18, 1.18); t.alpha = 0.92; }];
    }
    t.center = CGPointMake(p.x + _grab.x, p.y + _grab.y);

    BOOL cancelled = g.state == UIGestureRecognizerStateCancelled || g.state == UIGestureRecognizerStateFailed;
    if (cancelled) [self load:_undoRows pool:_undoPool];
    else {
        // Luôn tính từ trạng thái gốc, nên kéo lướt qua một hàng không làm rơi nút của hàng đó.
        [self load:_baseRows pool:_basePool];
        NSInteger row = -1;
        for (NSInteger i = 0; i < (NSInteger)_rows.count; i++)
            if (CGRectContainsPoint(CGRectInset(_slots[i].frame, -20, -kTileGap / 2), t.center)) row = i;
        if (row >= 0) {
            NSMutableArray *r = _rows[row];
            CGRect f = _slots[row].frame;
            CGFloat w = f.size.width / HTPNPerRow();
            NSInteger n = MIN((NSInteger)r.count + 1, HTPNPerRow());
            CGFloat start = f.origin.x + (f.size.width - n * w) / 2;
            NSInteger at = (NSInteger)floor((t.center.x - start) / w);
            [r insertObject:t.action atIndex:MIN((NSInteger)r.count, MAX(0, MIN(n - 1, at)))];
            [self trim];
        } else [_pool insertObject:t.action atIndex:0];
    }
    if (g.state == UIGestureRecognizerStateBegan || g.state == UIGestureRecognizerStateChanged) { [self arrange:YES]; return; }
    _held = nil;
    [UIView animateWithDuration:Motion() animations:^{ t.transform = CGAffineTransformIdentity; t.alpha = 1; }];
    [self commit];
    [self arrange:YES];
}

- (void)layoutSubviews { [super layoutSubviews]; if (!_held) [self arrange:NO]; }

- (void)arrange:(BOOL)animated {
    [_rowStep show:_rows.count min:1 max:3];
    [_columnStep show:HTPNPerRow() min:5 max:8];
    [UIView animateWithDuration:animated ? Motion() : 0 delay:0 options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction animations:^{ [self positions]; } completion:nil];
}

- (void)put:(NSString *)a in:(UIView *)parent frame:(CGRect)f used:(BOOL)used {
    HTPNTile *t = _tiles[a];
    if (t == _held) return;
    if (t.superview != parent) {
        CGPoint c = t.superview ? [t.superview convertPoint:t.center toView:parent] : CGPointMake(CGRectGetMidX(f), CGRectGetMidY(f));
        [parent addSubview:t];
        [UIView performWithoutAnimation:^{ t.center = c; if (t.bounds.size.width == 0) t.bounds = CGRectMake(0, 0, f.size.width, f.size.height); }];
        [t jiggle:used];
    } else if (t.used != used || (used && ![t.layer animationForKey:@"jiggle"])) [t jiggle:used];
    t.used = used;
    t.bounds = CGRectMake(0, 0, f.size.width, f.size.height);
    t.center = CGPointMake(CGRectGetMidX(f), CGRectGetMidY(f));
}

- (void)positions {
    UIEdgeInsets safe = self.safeAreaInsets;
    CGFloat w = self.bounds.size.width, h = self.bounds.size.height, l = safe.left + 10, wide = w - l - safe.right - 10;
    if (wide <= 0) return;
    _dim.frame = self.bounds;
    NSInteger columns = MAX(6, (NSInteger)(wide / 66)), lines = ((NSInteger)_pool.count + columns - 1) / columns;
    CGFloat bottom = MAX(safe.bottom - 8, 8), rows = _rows.count * (kTile + kTileGap);
    CGFloat fixed = 50 + 10 + 42 + 12 + rows + bottom, grid = lines * 57.0;
    CGFloat shown = MAX(57, MIN(grid, h - safe.top - 20 - fixed)), height = fixed + shown;
    _sheet.frame = CGRectMake(0, h - height, w, height);
    _heading.frame = CGRectMake(l + 4, 6, 120, 40);
    _done.frame = CGRectMake(w - safe.right - 70, 4, 64, 44);
    _settings.frame = CGRectMake(w - safe.right - 150, 4, 78, 44);

    _scroll.frame = CGRectMake(l, 50, wide, shown);
    _scroll.contentSize = CGSizeMake(wide, grid);
    _scroll.scrollEnabled = grid > shown + 1;
    _scroll.clipsToBounds = _scroll.scrollEnabled;
    CGFloat cw = wide / columns;
    for (NSInteger i = 0; i < (NSInteger)_pool.count; i++)
        [self put:_pool[i] in:_scroll frame:CGRectMake((i % columns) * cw + 3, (i / columns) * 57 + 5, cw - 6, 48) used:NO];

    CGFloat y = 50 + shown + 10, half = (wide - 8) / 2;
    _rowStep.frame = CGRectMake(l, y, half - 14, 42);
    _columnStep.frame = CGRectMake(l + half - 6, y, half + 14, 42);
    y += 42 + 12;
    CGFloat rw = wide / HTPNPerRow();
    for (NSInteger r = 0; r < 3; r++) {
        UIView *slot = _slots[r];
        slot.alpha = r < (NSInteger)_rows.count ? 1 : 0;
        if (r >= (NSInteger)_rows.count) continue;
        slot.frame = CGRectMake(l, y, wide, kTile);
        slot.layer.borderColor = [HTPNColor(@"line") resolvedColorWithTraitCollection:self.traitCollection].CGColor;
        NSArray *row = _rows[r];
        CGFloat x = l + (wide - row.count * rw) / 2;
        for (NSString *a in row) {
            [self put:a in:_sheet frame:CGRectMake(x + 2, y, rw - 4, kTile) used:YES];
            x += rw;
        }
        y += kTile + kTileGap;
    }
    if (_held) [_sheet bringSubviewToFront:_held];
}
@end

void HTPNShowCustomize(void) {
    if (Host()) Open([HTPNButtonEditor new]);
}

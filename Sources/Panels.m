#import "HTPN.h"

static void Present(UIViewController *vc, BOOL half) {
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:vc];
    nav.view.tintColor = HTPNColor(@"accent");
    __weak UIViewController *weakVC = vc;
    vc.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc] initWithPrimaryAction:[UIAction actionWithTitle:@"Xong" image:nil identifier:nil handler:^(UIAction *a) {
        [weakVC dismissViewControllerAnimated:YES completion:nil];
    }]];
    if (@available(iOS 15.0, *)) if (half) {
        nav.sheetPresentationController.detents = @[UISheetPresentationControllerDetent.mediumDetent, UISheetPresentationControllerDetent.largeDetent];
        nav.sheetPresentationController.prefersGrabberVisible = YES;
    }
    [HTPNTop() presentViewController:nav animated:YES completion:nil];
}

static NSString *Bytes(long long n) { return [NSByteCountFormatter stringFromByteCount:n countStyle:NSByteCountFormatterCountStyleFile]; }

#pragma mark - Bảng danh sách dùng chung

@interface HTPNLine : NSObject
@property (nonatomic, copy) NSString *title, *detail, *symbol, *button;
@property (nonatomic, copy) NSArray<NSNumber *> *bars;
@property (nonatomic, strong) NSNumber *on; // khác nil: có công tắc
@property (nonatomic, copy) void (^tap)(UIView *source);
@property (nonatomic, copy) void (^toggle)(BOOL on);
@property (nonatomic, copy) void (^remove)(void);
@end
@implementation HTPNLine
+ (instancetype)title:(NSString *)t detail:(NSString *)d symbol:(NSString *)s {
    HTPNLine *l = [self new];
    l.title = t; l.detail = d; l.symbol = s;
    return l;
}
@end

@interface HTPNBars : UIView
@property (nonatomic, copy) NSArray<NSNumber *> *values;
@end
@implementation HTPNBars
- (void)drawRect:(CGRect)r {
    NSUInteger n = _values.count;
    if (!n) return;
    CGFloat gap = 3, w = (r.size.width - gap * (n - 1)) / n;
    for (NSUInteger i = 0; i < n; i++) {
        CGRect b = CGRectMake(i * (w + gap), 0, w, r.size.height);
        [HTPNColor(@"line") setFill];
        UIRectFill(b);
        b.size.width *= _values[i].doubleValue;
        [HTPNColor(@"accent") setFill];
        UIRectFill(b);
    }
}
@end

@interface HTPNCell : UITableViewCell
@property (nonatomic, strong) HTPNLine *line;
@property (nonatomic, strong) UILabel *head, *sub;
@property (nonatomic, strong) HTPNBars *bars;
@end
@implementation HTPNCell
- (instancetype)initWithStyle:(UITableViewCellStyle)s reuseIdentifier:(NSString *)r {
    if (!(self = [super initWithStyle:s reuseIdentifier:r])) return nil;
    self.backgroundColor = HTPNColor(@"bar");
    _head = [UILabel new]; _sub = [UILabel new]; _bars = [HTPNBars new];
    _head.font = [UIFont systemFontOfSize:16 weight:UIFontWeightSemibold];
    _head.textColor = HTPNColor(@"ink");
    _head.numberOfLines = 2;
    _sub.font = [UIFont systemFontOfSize:13];
    _sub.textColor = HTPNColor(@"mut");
    _sub.numberOfLines = 0;
    _bars.backgroundColor = UIColor.clearColor;
    _bars.contentMode = UIViewContentModeRedraw;
    UIStackView *v = [[UIStackView alloc] initWithArrangedSubviews:@[_head, _bars, _sub]];
    v.axis = UILayoutConstraintAxisVertical;
    v.spacing = 5;
    v.translatesAutoresizingMaskIntoConstraints = NO;
    [self.contentView addSubview:v];
    UIView *c = self.contentView;
    NSLayoutConstraint *bottom = [v.bottomAnchor constraintEqualToAnchor:c.bottomAnchor constant:-11];
    bottom.priority = 999;
    [NSLayoutConstraint activateConstraints:@[
        [v.leadingAnchor constraintEqualToAnchor:c.leadingAnchor constant:16], [v.trailingAnchor constraintEqualToAnchor:c.trailingAnchor constant:-8],
        [v.topAnchor constraintEqualToAnchor:c.topAnchor constant:11], bottom, [_bars.heightAnchor constraintEqualToConstant:8],
    ]];
    return self;
}
- (void)setLine:(HTPNLine *)l {
    _line = l;
    _head.text = l.title;
    _sub.text = l.detail;
    _sub.hidden = !l.detail.length;
    _bars.hidden = !l.bars.count;
    _bars.values = l.bars;
    [_bars setNeedsDisplay];
    self.selectionStyle = l.tap && !l.button ? UITableViewCellSelectionStyleDefault : UITableViewCellSelectionStyleNone;
    self.accessoryView = nil;
    __weak HTPNCell *weakSelf = self;
    if (l.on) {
        UISwitch *s = [UISwitch new];
        s.on = l.on.boolValue;
        s.onTintColor = HTPNColor(@"accent");
        s.accessibilityLabel = l.title;
        [s addAction:[UIAction actionWithHandler:^(UIAction *a) { if (weakSelf.line.toggle) weakSelf.line.toggle(((UISwitch *)a.sender).on); }] forControlEvents:UIControlEventValueChanged];
        self.accessoryView = s;
    } else if (l.button) {
        UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem primaryAction:[UIAction actionWithTitle:l.button image:nil identifier:nil handler:^(UIAction *a) {
            if (weakSelf.line.tap) weakSelf.line.tap(a.sender);
        }]];
        b.titleLabel.font = [UIFont systemFontOfSize:14 weight:UIFontWeightSemibold];
        b.backgroundColor = HTPNColor(@"accent");
        b.tintColor = HTPNColor(@"onAccent");
        b.layer.cornerRadius = 10;
        CGFloat w = [b sizeThatFits:CGSizeMake(140, 44)].width + 24;
        b.frame = CGRectMake(0, 0, MAX(60, w), 40);
        self.accessoryView = b;
    }
}
@end

@interface HTPNList : UITableViewController
@property (nonatomic, copy) NSArray<NSArray<HTPNLine *> *> *(^build)(void);
@property (nonatomic, copy) NSArray<NSString *> *headers;
@property (nonatomic, copy) NSString *empty;
@property (nonatomic) BOOL live; // tự làm mới mỗi nửa giây
@property (nonatomic, strong) NSArray<NSArray<HTPNLine *> *> *data;
@property (nonatomic, strong) NSTimer *timer;
@end
@implementation HTPNList
- (instancetype)initWithTitle:(NSString *)t {
    if ((self = [super initWithStyle:UITableViewStyleInsetGrouped])) self.title = t;
    return self;
}
- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = HTPNColor(@"bg");
    [self.tableView registerClass:HTPNCell.class forCellReuseIdentifier:@"c"];
    [self reload];
}
- (void)viewWillAppear:(BOOL)a {
    [super viewWillAppear:a];
    if (!_live) return;
    __weak HTPNList *weakSelf = self;
    _timer = [NSTimer scheduledTimerWithTimeInterval:0.5 repeats:YES block:^(NSTimer *t) { [weakSelf tick]; }];
}
- (void)viewDidDisappear:(BOOL)a { [super viewDidDisappear:a]; [_timer invalidate]; _timer = nil; }
- (void)tick {
    NSArray *fresh = _build();
    BOOL same = fresh.count == _data.count;
    for (NSUInteger i = 0; same && i < fresh.count; i++) same = [fresh[i] count] == _data[i].count;
    if (!same) { if (!self.tableView.isEditing) [self reload]; return; }
    _data = fresh;
    // Chỉ cập nhật ô đang hiện, để không mất thao tác vuốt hay chạm.
    for (HTPNCell *c in self.tableView.visibleCells) {
        NSIndexPath *p = [self.tableView indexPathForCell:c];
        if (!p) continue;
        HTPNLine *n = _data[p.section][p.row];
        BOOL sameButton = n.button == c.line.button || [n.button isEqual:c.line.button];
        if (sameButton && !n.on) {
            UIView *keep = c.accessoryView;
            c.line = n;
            c.accessoryView = keep;
        } else c.line = n;
    }
}
- (void)reload {
    _data = _build();
    NSUInteger n = 0;
    for (NSArray *s in _data) n += s.count;
    UILabel *l = nil;
    if (!n) {
        l = [UILabel new];
        l.text = _empty;
        l.numberOfLines = 0;
        l.textAlignment = NSTextAlignmentCenter;
        l.textColor = HTPNColor(@"mut");
    }
    self.tableView.backgroundView = l;
    [self.tableView reloadData];
}
- (NSInteger)numberOfSectionsInTableView:(UITableView *)t { return _data.count; }
- (NSInteger)tableView:(UITableView *)t numberOfRowsInSection:(NSInteger)s { return _data[s].count; }
- (NSString *)tableView:(UITableView *)t titleForHeaderInSection:(NSInteger)s { return s < (NSInteger)_headers.count && _data[s].count ? _headers[s] : nil; }
- (UITableViewCell *)tableView:(UITableView *)t cellForRowAtIndexPath:(NSIndexPath *)p {
    HTPNCell *c = [t dequeueReusableCellWithIdentifier:@"c" forIndexPath:p];
    c.line = _data[p.section][p.row];
    return c;
}
- (void)tableView:(UITableView *)t didSelectRowAtIndexPath:(NSIndexPath *)p {
    [t deselectRowAtIndexPath:p animated:YES];
    HTPNLine *l = _data[p.section][p.row];
    if (l.tap && !l.button) l.tap([t cellForRowAtIndexPath:p]);
}
- (UISwipeActionsConfiguration *)tableView:(UITableView *)t trailingSwipeActionsConfigurationForRowAtIndexPath:(NSIndexPath *)p {
    HTPNLine *l = _data[p.section][p.row];
    if (!l.remove) return [UISwipeActionsConfiguration configurationWithActions:@[]];
    UIContextualAction *a = [UIContextualAction contextualActionWithStyle:UIContextualActionStyleNormal title:@"Xóa" handler:^(UIContextualAction *x, UIView *v, void (^done)(BOOL)) {
        done(YES);
        l.remove();
    }];
    a.backgroundColor = UIColor.systemRedColor;
    return [UISwipeActionsConfiguration configurationWithActions:@[a]];
}
@end

static void Choose(UIView *source, NSString *title, NSArray<NSString *> *names, void (^pick)(NSUInteger)) {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:title message:nil preferredStyle:UIAlertControllerStyleActionSheet];
    [names enumerateObjectsUsingBlock:^(NSString *n, NSUInteger i, BOOL *stop) {
        [a addAction:[UIAlertAction actionWithTitle:n style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) { pick(i); }]];
    }];
    [a addAction:[UIAlertAction actionWithTitle:@"Hủy" style:UIAlertActionStyleCancel handler:nil]];
    a.popoverPresentationController.sourceView = source;
    a.popoverPresentationController.sourceRect = source.bounds;
    [HTPNTop() presentViewController:a animated:YES completion:nil];
}

#pragma mark - Chặn phiền

void HTPNShowBlock(void) {
    WKWebView *web = HTPNActiveWebView();
    NSString *host = web.URL.host;
    HTPNList *list = [[HTPNList alloc] initWithTitle:@"Chặn phiền trên trang này"];
    list.build = ^NSArray *{
        NSMutableArray *rows = [NSMutableArray new];
        for (NSArray *r in @[@[@"Popup “Mở trong app”", @"blockApp", @"app"], @[@"Tự chuyển hướng", @"blockRedirect", @"redirect"], @[@"Banner cookie", @"blockCookie", @"cookie"]]) {
            NSString *key = r[1];
            HTPNLine *l = [HTPNLine title:r[0] detail:[NSString stringWithFormat:@"Đã chặn %ld", (long)HTPNBlockedCount(web, r[2])] symbol:nil];
            l.on = @(HTPNFlag(key));
            l.toggle = ^(BOOL on) { HTPNSetFlag(key, on); };
            [rows addObject:l];
        }
        if (!host) return @[rows];
        HTPNLine *allow = [HTPNLine title:@"Tắt chặn cho trang này" detail:host symbol:nil];
        allow.on = @([HTPNAllowedHosts() containsObject:host]);
        allow.toggle = ^(BOOL on) { HTPNSetHostAllowed(host, on); };
        HTPNLine *again = [HTPNLine title:@"Tải lại trang để áp dụng" detail:nil symbol:nil];
        __weak WKWebView *weakWeb = web;
        again.tap = ^(UIView *s) { [weakWeb reload]; [HTPNTop() dismissViewControllerAnimated:YES completion:nil]; };
        return @[rows, @[allow, again]];
    };
    Present(list, YES);
}

#pragma mark - Media

void HTPNShowMedia(void) {
    WKWebView *web = HTPNActiveWebView();
    HTPNList *list = [[HTPNList alloc] initWithTitle:@"Media tìm thấy"];
    list.empty = @"Chưa thấy media nào.\nThử bấm phát video trước.";
    list.build = ^NSArray *{
        NSMutableArray *rows = [NSMutableArray new];
        for (NSDictionary *m in HTPNMediaFor(web)) {
            NSURL *url = [NSURL URLWithString:m[@"url"]];
            if (!url) continue;
            NSString *kind = m[@"kind"], *size = [m[@"size"] length] ? [@", " stringByAppendingString:m[@"size"]] : @"";
            BOOL drm = [m[@"drm"] boolValue], hls = [kind isEqual:@"hls"];
            NSString *what = [kind isEqual:@"audio"] ? @"Âm thanh" : hls ? @"Luồng HLS" : @"Video";
            HTPNLine *l = [HTPNLine title:url.lastPathComponent.length > 1 ? url.lastPathComponent : m[@"title"]
                                   detail:[NSString stringWithFormat:@"%@%@, %@%@", what, size, url.host, drm ? @"\nCó DRM, không hỗ trợ tải" : hls ? @"\nChưa hỗ trợ tải HLS" : @""] symbol:nil];
            if (!drm) {
                l.button = hls ? @"Copy link" : @"Tải";
                l.tap = ^(UIView *s) {
                    if (hls) { UIPasteboard.generalPasteboard.URL = url; HTPNToast(@"Đã copy link", nil, nil); }
                    else [HTPNDownloads.shared add:url title:m[@"title"] web:web];
                };
            }
            [rows addObject:l];
        }
        HTPNLine *speed = [HTPNLine title:@"Tốc độ phát" detail:@"Áp dụng cho video đang có trên trang" symbol:nil];
        speed.tap = ^(UIView *s) {
            NSArray *v = @[@"0.5", @"1", @"1.25", @"1.5", @"2", @"3"];
            Choose(s, @"Tốc độ phát", [v valueForKeyPath:@"description"], ^(NSUInteger i) {
                HTPNVideoScript(web, [NSString stringWithFormat:@"document.querySelectorAll('video,audio').forEach(v => { v.defaultPlaybackRate = v.playbackRate = %@; }); null", v[i]]);
            });
        };
        HTPNLine *pip = [HTPNLine title:@"Cửa sổ nổi (PiP)" detail:@"Video tiếp tục phát khi ra ngoài Safari" symbol:nil];
        pip.tap = ^(UIView *s) {
            HTPNVideoScript(web, @"(() => { const v = [...document.querySelectorAll('video')].sort((a, b) => b.clientWidth * b.clientHeight - a.clientWidth * a.clientHeight)[0];"
                "if (v && v.webkitSupportsPresentationMode && v.webkitSupportsPresentationMode('picture-in-picture')) v.webkitSetPresentationMode('picture-in-picture'); })(); null");
            [HTPNTop() dismissViewControllerAnimated:YES completion:nil];
        };
        return rows.count ? @[rows, @[speed, pip]] : @[rows];
    };
    Present(list, YES);
}

#pragma mark - Trình tải

static void ShareFile(HTPNItem *i, UIView *source) {
    NSURL *url = [NSURL fileURLWithPath:i.path];
    if (i.mark) {
        BOOL stale = NO;
        url = [NSURL URLByResolvingBookmarkData:i.mark options:0 relativeToURL:nil bookmarkDataIsStale:&stale error:nil];
    }
    BOOL scoped = i.mark && [url startAccessingSecurityScopedResource];
    if (!url || ![NSFileManager.defaultManager fileExistsAtPath:url.path]) {
        if (scoped) [url stopAccessingSecurityScopedResource];
        HTPNToast(@"Không thấy tệp, có thể tệp đã bị xóa hoặc chuyển chỗ", nil, nil);
        return;
    }
    UIActivityViewController *s = [[UIActivityViewController alloc] initWithActivityItems:@[url] applicationActivities:nil];
    if (scoped) s.completionWithItemsHandler = ^(UIActivityType t, BOOL ok, NSArray *items, NSError *e) { [url stopAccessingSecurityScopedResource]; };
    s.popoverPresentationController.sourceView = source;
    s.popoverPresentationController.sourceRect = source.bounds;
    [HTPNTop() presentViewController:s animated:YES completion:nil];
}

void HTPNShowDownloads(void) {
    HTPNList *list = [[HTPNList alloc] initWithTitle:@"Trình tải"];
    list.empty = @"Chưa có tệp nào.";
    list.live = YES;
    list.build = ^NSArray *{
        NSMutableArray *active = [NSMutableArray new], *done = [NSMutableArray new];
        for (HTPNItem *i in HTPNDownloads.shared.items) {
            HTPNLine *l = [HTPNLine title:i.name.length ? i.name : i.url.lastPathComponent detail:nil symbol:nil];
            NSString *sizes = i.total > 0 ? [NSString stringWithFormat:@"%@ / %@", Bytes(i.received), Bytes(i.total)] : Bytes(i.received);
            if (i.state == HTPNDone) {
                l.detail = [NSString stringWithFormat:@"%@, %@ %@", Bytes(i.total), i.mark ? @"trong app Tệp, mục" : @"thư mục", i.folder];
                l.button = @"Mở";
                l.tap = ^(UIView *s) { ShareFile(i, s); };
            } else if (i.state == HTPNRunning) {
                NSString *eta = i.speed > 0 && i.total > 0 ? [NSString stringWithFormat:@", còn %.0f giây", (i.total - i.received) / i.speed] : @"";
                l.detail = i.message ?: [NSString stringWithFormat:@"%@, %lu luồng, %@/s%@", sizes, (unsigned long)MAX(1, i.fractions.count), Bytes((long long)i.speed), eta];
                l.bars = i.fractions;
                l.button = @"Dừng";
                l.tap = ^(UIView *s) { [i pause]; };
            } else {
                l.detail = [NSString stringWithFormat:@"%@\n%@", sizes, i.message ?: @"Đã dừng"];
                l.bars = i.fractions;
                l.button = @"Tiếp tục";
                l.tap = ^(UIView *s) { [i resume]; };
            }
            l.remove = ^{
                if (i.mark) {
                    HTPNConfirm(@"Bỏ khỏi danh sách?", @"Tệp vẫn còn trong app Tệp.", @"Bỏ", ^{ [HTPNDownloads.shared remove:i]; });
                    return;
                }
                HTPNConfirm(@"Xóa tệp này?", @"Tệp trong trình tải bị xóa và không khôi phục được.", @"Xóa", ^{ [HTPNDownloads.shared remove:i]; });
            };
            [(i.state == HTPNDone ? done : active) addObject:l];
        }
        return @[active, done];
    };
    list.headers = @[@"Đang tải", @"Đã xong"];
    list.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithPrimaryAction:[UIAction actionWithTitle:@"Thêm link" image:nil identifier:nil handler:^(UIAction *a) {
        HTPNPrompt(@"Tải từ link", @"https://", nil, @"Tải", ^(NSString *v) {
            NSURL *u = [NSURL URLWithString:v];
            if (u) [HTPNDownloads.shared add:u title:nil web:HTPNActiveWebView()];
            else HTPNToast(@"Link không hợp lệ", nil, nil);
        });
    }]];
    Present(list, YES);
}

#pragma mark - Lưới tab

@interface HTPNTabCell : UICollectionViewCell
@property (nonatomic, strong) UILabel *name, *letter;
@property (nonatomic, strong) UIImageView *shot;
@property (nonatomic, strong) UIButton *close;
@property (nonatomic, copy) void (^onClose)(void);
@property (nonatomic, weak) id tab;
@end
@implementation HTPNTabCell
- (instancetype)initWithFrame:(CGRect)f {
    if (!(self = [super initWithFrame:f])) return nil;
    UIView *c = self.contentView;
    c.backgroundColor = HTPNColor(@"bar");
    c.layer.cornerRadius = 15;
    c.layer.borderWidth = 2;
    c.clipsToBounds = YES;
    _name = [UILabel new];
    _name.font = [UIFont systemFontOfSize:12.5 weight:UIFontWeightSemibold];
    _name.textColor = HTPNColor(@"ink");
    _shot = [UIImageView new];
    _shot.contentMode = UIViewContentModeScaleAspectFill;
    _shot.clipsToBounds = YES;
    _shot.backgroundColor = HTPNColor(@"key");
    _letter = [UILabel new];
    _letter.font = [UIFont systemFontOfSize:34 weight:UIFontWeightBold];
    _letter.textColor = HTPNColor(@"mut");
    _letter.textAlignment = NSTextAlignmentCenter;
    __weak HTPNTabCell *weakSelf = self;
    _close = [UIButton buttonWithType:UIButtonTypeSystem primaryAction:[UIAction actionWithTitle:@"" image:[UIImage systemImageNamed:@"xmark.circle.fill"] identifier:nil handler:^(UIAction *a) {
        if (weakSelf.onClose) weakSelf.onClose();
    }]];
    _close.tintColor = HTPNColor(@"ink");
    _close.accessibilityLabel = @"Đóng tab";
    for (UIView *v in @[_name, _shot, _letter, _close]) [c addSubview:v];
    return self;
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGSize s = self.contentView.bounds.size;
    _name.frame = CGRectMake(9, 0, s.width - 18, 32);
    _shot.frame = _letter.frame = CGRectMake(0, 32, s.width, s.height - 32);
    _close.frame = CGRectMake(s.width - 42, 30, 42, 42);
}
@end

@interface HTPNTabGrid : UICollectionViewController
@property (nonatomic, strong) NSArray *tabs;
@end
@implementation HTPNTabGrid
- (void)viewDidLoad {
    [super viewDidLoad];
    self.collectionView.backgroundColor = HTPNColor(@"bg");
    [self.collectionView registerClass:HTPNTabCell.class forCellWithReuseIdentifier:@"t"];
    UIBarButtonItem *space = [[UIBarButtonItem alloc] initWithBarButtonSystemItem:UIBarButtonSystemItemFlexibleSpace target:nil action:nil];
    self.toolbarItems = @[
        [[UIBarButtonItem alloc] initWithTitle:@"Đóng tab trùng" style:UIBarButtonItemStylePlain target:self action:@selector(duplicates)], space,
        [[UIBarButtonItem alloc] initWithTitle:@"Tab mới" style:UIBarButtonItemStylePlain target:self action:@selector(add)],
    ];
    self.navigationController.toolbarHidden = NO;
    [self load];
}
- (void)load {
    _tabs = HTPNTabs();
    self.title = [NSString stringWithFormat:@"%lu tab", (unsigned long)_tabs.count];
    [self.collectionView reloadData];
}
- (void)leave:(NSString *)action { [self dismissViewControllerAnimated:YES completion:^{ HTPNRun(action); }]; }
- (void)duplicates { [self leave:@"duplicates"]; }
- (void)add { [self leave:@"new"]; }
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    UICollectionViewFlowLayout *l = (id)self.collectionViewLayout;
    CGFloat w = self.collectionView.bounds.size.width - 28;
    NSInteger columns = MAX(3, (NSInteger)(w / 180));
    CGFloat side = floor((w - 9 * (columns - 1)) / columns);
    if (side > 0 && l.itemSize.width != side) l.itemSize = CGSizeMake(side, side * 1.25);
}
- (NSInteger)collectionView:(UICollectionView *)v numberOfItemsInSection:(NSInteger)s { return _tabs.count; }
- (UICollectionViewCell *)collectionView:(UICollectionView *)v cellForItemAtIndexPath:(NSIndexPath *)p {
    HTPNTabCell *c = [v dequeueReusableCellWithReuseIdentifier:@"t" forIndexPath:p];
    id tab = _tabs[p.item];
    NSString *host = HTPNTabHost(tab);
    c.tab = tab;
    c.name.text = HTPNTabTitle(tab);
    c.letter.text = host.length ? [host substringToIndex:1].uppercaseString : @"•";
    c.shot.image = nil;
    c.letter.hidden = NO;
    c.contentView.layer.borderColor = [(tab == HTPNActiveTab() ? HTPNColor(@"accent") : HTPNColor(@"line")) resolvedColorWithTraitCollection:self.traitCollection].CGColor;
    __weak HTPNTabGrid *weakSelf = self;
    __weak HTPNTabCell *weakCell = c;
    c.onClose = ^{
        if (HTPNCloseTab(tab)) dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC / 4), dispatch_get_main_queue(), ^{ [weakSelf load]; });
        else HTPNToast(@"Không đóng được tab trên bản iOS này", nil, nil);
    };
    WKWebView *web = HTPNTabWebView(tab); // tab đang ngủ không có web view: hiện chữ cái đầu
    if (web.URL && web.bounds.size.width > 0) {
        WKSnapshotConfiguration *cfg = [WKSnapshotConfiguration new];
        cfg.snapshotWidth = @240;
        cfg.afterScreenUpdates = NO;
        [web takeSnapshotWithConfiguration:cfg completionHandler:^(UIImage *image, NSError *e) {
            if (!image || weakCell.tab != tab) return;
            weakCell.shot.image = image;
            weakCell.letter.hidden = YES;
        }];
    }
    return c;
}
- (void)collectionView:(UICollectionView *)v didSelectItemAtIndexPath:(NSIndexPath *)p {
    id tab = _tabs[p.item];
    [self dismissViewControllerAnimated:YES completion:^{
        if (!HTPNSelectTab(tab)) HTPNToast(@"Không chuyển được tab trên bản iOS này", nil, nil);
        HTPNDockReload();
    }];
}
@end

static UICollectionViewFlowLayout *Layout(void) {
    UICollectionViewFlowLayout *l = [UICollectionViewFlowLayout new];
    l.minimumInteritemSpacing = 9;
    l.minimumLineSpacing = 12;
    l.sectionInset = UIEdgeInsetsMake(14, 14, 14, 14);
    return l;
}

void HTPNShowTabs(void) { Present([[HTPNTabGrid alloc] initWithCollectionViewLayout:Layout()], NO); }

#pragma mark - Tùy chỉnh nút

@interface HTPNPickCell : UICollectionViewCell
@property (nonatomic, strong) UIImageView *icon, *mark;
@property (nonatomic, strong) UILabel *name;
@end
@implementation HTPNPickCell
- (instancetype)initWithFrame:(CGRect)f {
    if (!(self = [super initWithFrame:f])) return nil;
    self.contentView.backgroundColor = HTPNColor(@"key");
    self.contentView.layer.cornerRadius = 16;
    _icon = [UIImageView new];
    _icon.contentMode = UIViewContentModeCenter;
    _icon.tintColor = HTPNColor(@"ink");
    _name = [UILabel new];
    _name.font = [UIFont systemFontOfSize:12];
    _name.adjustsFontSizeToFitWidth = YES;
    _name.minimumScaleFactor = 0.7;
    _name.textColor = HTPNColor(@"ink");
    _name.textAlignment = NSTextAlignmentCenter;
    _mark = [UIImageView new];
    _mark.tintColor = HTPNColor(@"accent");
    for (UIView *v in @[_icon, _name, _mark]) [self.contentView addSubview:v];
    self.isAccessibilityElement = YES;
    self.accessibilityTraits = UIAccessibilityTraitButton;
    return self;
}
- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = self.contentView.bounds.size.width;
    _icon.frame = CGRectMake(0, 9, w, 24);
    _name.frame = CGRectMake(3, 37, w - 6, 16);
    _mark.frame = CGRectMake(w - 17, -3, 20, 20);
}
@end

@interface HTPNPicker : UICollectionViewController
@property (nonatomic, strong) NSArray<NSMutableArray<NSString *> *> *groups; // hàng 1, hàng 2, còn lại
@end
@implementation HTPNPicker
- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = @"Tùy chỉnh thanh dưới";
    self.collectionView.backgroundColor = HTPNColor(@"bg");
    self.installsStandardGestureForInteractiveMovement = YES;
    [self.collectionView registerClass:HTPNPickCell.class forCellWithReuseIdentifier:@"p"];
    [self.collectionView registerClass:UICollectionReusableView.class forSupplementaryViewOfKind:UICollectionElementKindSectionHeader withReuseIdentifier:@"h"];
    NSMutableArray *a = [HTPNRow(0) mutableCopy], *b = [HTPNRow(1) mutableCopy], *rest = [HTPNAllActions() mutableCopy];
    [rest removeObjectsInArray:a];
    [rest removeObjectsInArray:b];
    _groups = @[a, b, rest];
    self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc] initWithTitle:@"Cài đặt" style:UIBarButtonItemStylePlain target:self action:@selector(settings)];
}
- (void)viewWillAppear:(BOOL)animated { // số nút mỗi hàng có thể vừa đổi trong Cài đặt
    [super viewWillAppear:animated];
    [self commit];
}
- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    UICollectionViewFlowLayout *l = (id)self.collectionViewLayout;
    l.minimumInteritemSpacing = 6;
    CGFloat w = floor((self.collectionView.bounds.size.width - 28 - 6 * (HTPNPerRow() - 1)) / HTPNPerRow());
    if (w > 0 && l.itemSize.width != w) { l.itemSize = CGSizeMake(w, 60); l.headerReferenceSize = CGSizeMake(100, 34); }
}
- (void)settings {
    HTPNList *list = [[HTPNList alloc] initWithTitle:@"Cài đặt"];
    __weak HTPNList *weakList = list;
    list.build = ^NSArray *{
        NSMutableArray *rows = [NSMutableArray new];
        for (NSArray *r in @[@[@"Thanh địa chỉ trong dock", @"address"], @[@"Chỉ hiện icon", @"iconsOnly"], @[@"Dải tab", @"strip"]]) {
            HTPNLine *l = [HTPNLine title:r[0] detail:nil symbol:nil];
            NSString *key = r[1];
            l.on = @(HTPNFlag(key));
            l.toggle = ^(BOOL on) { HTPNSetFlag(key, on); HTPNDockReload(); };
            [rows addObject:l];
        }
        HTPNLine *per = [HTPNLine title:@"Số nút mỗi hàng" detail:@(HTPNPerRow()).stringValue symbol:nil];
        per.tap = ^(UIView *s) {
            Choose(s, @"Số nút mỗi hàng", @[@"5", @"6", @"7", @"8"], ^(NSUInteger i) { HTPNSetValue(@"perRow", @(i + 5)); HTPNDockReload(); [weakList reload]; });
        };
        [rows addObject:per];
        NSArray *codes = @[@"vi", @"en", @"zh-CN", @"zh-TW", @"ja", @"ko", @"fr"];
        NSArray *names = @[@"Tiếng Việt", @"Tiếng Anh", @"Tiếng Trung giản thể", @"Tiếng Trung phồn thể", @"Tiếng Nhật", @"Tiếng Hàn", @"Tiếng Pháp"];
        NSUInteger now = [codes indexOfObject:[HTPNPrefs() stringForKey:@"translateTo"] ?: @"vi"];
        HTPNLine *lang = [HTPNLine title:@"Dịch trang sang" detail:now == NSNotFound ? nil : names[now] symbol:nil];
        lang.tap = ^(UIView *s) { Choose(s, @"Dịch trang sang", names, ^(NSUInteger i) { HTPNSetValue(@"translateTo", codes[i]); [weakList reload]; }); };
        [rows addObject:lang];
        HTPNLine *d = [HTPNLine title:@"Copy chẩn đoán" detail:@"Phiên bản iOS và tên method của Safari, không có lịch sử duyệt web" symbol:nil];
        d.tap = ^(UIView *s) { UIPasteboard.generalPasteboard.string = HTPNDiagnostics(); HTPNToast(@"Đã copy chẩn đoán", nil, nil); };
        NSString *folder = HTPNFolderName();
        HTPNLine *place = [HTPNLine title:@"Nơi lưu tệp tải" detail:folder ?: @"Trong trình tải. Chạm để chọn thư mục trong app Tệp" symbol:nil];
        place.tap = ^(UIView *s) { HTPNPickFolder(^{ [weakList reload]; }); };
        NSMutableArray *saving = [@[place] mutableCopy];
        if (folder) {
            HTPNLine *reset = [HTPNLine title:@"Lưu lại trong trình tải" detail:@"Bỏ thư mục đã chọn, tệp đã lưu vẫn còn" symbol:nil];
            reset.tap = ^(UIView *s) { HTPNForgetFolder(); [weakList reload]; };
            [saving addObject:reset];
        }
        return @[rows, saving, @[d]];
    };
    [self.navigationController pushViewController:list animated:YES];
}
- (void)commit {
    // Hàng quá số nút cho phép thì nút cuối về lại danh sách bên dưới.
    for (int i = 0; i < 2; i++) while ((NSInteger)_groups[i].count > HTPNPerRow()) {
        [_groups[2] insertObject:_groups[i].lastObject atIndex:0];
        [_groups[i] removeLastObject];
    }
    HTPNSetRows([_groups[0] copy], [_groups[1] copy]);
    dispatch_async(dispatch_get_main_queue(), ^{ [self.collectionView reloadData]; });
}
- (NSInteger)numberOfSectionsInCollectionView:(UICollectionView *)v { return 3; }
- (NSInteger)collectionView:(UICollectionView *)v numberOfItemsInSection:(NSInteger)s { return _groups[s].count; }
- (UICollectionViewCell *)collectionView:(UICollectionView *)v cellForItemAtIndexPath:(NSIndexPath *)p {
    HTPNPickCell *c = [v dequeueReusableCellWithReuseIdentifier:@"p" forIndexPath:p];
    NSString *a = _groups[p.section][p.item];
    c.icon.image = [UIImage systemImageNamed:HTPNActionSymbol(a)] ?: [UIImage systemImageNamed:@"circle"];
    c.name.text = HTPNActionTitle(a);
    c.mark.image = [UIImage systemImageNamed:p.section < 2 ? @"minus.circle.fill" : @"plus.circle.fill"];
    c.accessibilityLabel = [NSString stringWithFormat:@"%@ %@", p.section < 2 ? @"Bỏ" : @"Thêm", c.name.text];
    return c;
}
- (UICollectionReusableView *)collectionView:(UICollectionView *)v viewForSupplementaryElementOfKind:(NSString *)k atIndexPath:(NSIndexPath *)p {
    UICollectionReusableView *h = [v dequeueReusableSupplementaryViewOfKind:k withReuseIdentifier:@"h" forIndexPath:p];
    UILabel *l = (UILabel *)[h viewWithTag:7];
    if (!l) {
        l = [[UILabel alloc] initWithFrame:CGRectMake(18, 10, 340, 22)];
        l.tag = 7;
        l.font = [UIFont systemFontOfSize:14 weight:UIFontWeightSemibold];
        l.textColor = HTPNColor(@"ink");
        [h addSubview:l];
    }
    l.text = p.section == 2 ? @"Chạm hoặc giữ và kéo lên để thêm" : [NSString stringWithFormat:@"Hàng %ld: %lu/%ld", (long)p.section + 1, (unsigned long)_groups[p.section].count, (long)HTPNPerRow()];
    return h;
}
- (BOOL)collectionView:(UICollectionView *)v canMoveItemAtIndexPath:(NSIndexPath *)p { return YES; }
- (void)collectionView:(UICollectionView *)v moveItemAtIndexPath:(NSIndexPath *)from toIndexPath:(NSIndexPath *)to {
    NSString *a = _groups[from.section][from.item];
    [_groups[from.section] removeObjectAtIndex:from.item];
    [_groups[to.section] insertObject:a atIndex:MIN((NSUInteger)to.item, _groups[to.section].count)];
    [self commit];
}
- (void)collectionView:(UICollectionView *)v didSelectItemAtIndexPath:(NSIndexPath *)p {
    NSString *a = _groups[p.section][p.item];
    NSInteger to = 2;
    if (p.section == 2) {
        to = (NSInteger)_groups[0].count < HTPNPerRow() ? 0 : (NSInteger)_groups[1].count < HTPNPerRow() ? 1 : -1;
        if (to < 0) { HTPNToast(@"Hai hàng đã đầy, bỏ bớt một nút trước", nil, nil); return; }
    }
    [_groups[p.section] removeObjectAtIndex:p.item];
    if (to == 2) [_groups[2] insertObject:a atIndex:0]; else [_groups[to] addObject:a];
    [self commit];
}
@end

void HTPNShowCustomize(void) { Present([[HTPNPicker alloc] initWithCollectionViewLayout:Layout()], NO); }

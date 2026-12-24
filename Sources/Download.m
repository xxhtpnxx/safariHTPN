#import "HTPN.h"
#import <fcntl.h>
#import <unistd.h>

static const int kParts = 8;
static const long long kMinPart = 1 << 20; // tệp nhỏ thì chia ít luồng hơn

static NSString *Root(void) {
    return [NSHomeDirectory() stringByAppendingPathComponent:@"Library/SafariHTPN/Downloads"];
}

static NSOperationQueue *Queue(void) { // mọi thay đổi trạng thái tải chạy tuần tự ở đây
    static NSOperationQueue *q;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ q = [NSOperationQueue new]; q.maxConcurrentOperationCount = 1; });
    return q;
}

static NSString *FolderFor(NSString *name) {
    NSString *e = name.pathExtension.lowercaseString;
    if ([@[@"mp4", @"m4v", @"mov", @"webm", @"mkv"] containsObject:e]) return @"Video";
    if ([@[@"mp3", @"m4a", @"aac", @"wav", @"flac", @"ogg"] containsObject:e]) return @"Nhạc";
    if ([@[@"pdf", @"doc", @"docx", @"xls", @"xlsx", @"ppt", @"pptx", @"txt", @"epub"] containsObject:e]) return @"Tài liệu";
    return @"Khác";
}

static NSString *SafeName(NSString *name) {
    NSMutableCharacterSet *bad = [NSMutableCharacterSet characterSetWithCharactersInString:@"/\\:"];
    [bad formUnionWithCharacterSet:NSCharacterSet.controlCharacterSet];
    NSString *s = [[name componentsSeparatedByCharactersInSet:bad] componentsJoinedByString:@" "];
    s = [s stringByTrimmingCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@" ."]];
    if (s.length > 80) {
        NSString *e = s.pathExtension;
        NSRange cut = [s rangeOfComposedCharacterSequencesForRange:NSMakeRange(0, 70)];
        s = [s substringWithRange:cut];
        if (e.length && e.length < 8) s = [s stringByAppendingPathExtension:e];
    }
    return s.length ? s : @"tai-xuong";
}

@interface HTPNItem () <NSURLSessionDataDelegate>
@property (nonatomic, copy) NSString *identifier, *referer, *agent, *validator;
@property (nonatomic, strong) NSMutableArray<NSMutableDictionary *> *parts; // s: đầu, e: cuối, d: đã nhận
@property (nonatomic) BOOL ranged, ephemeral, named;
@property (nonatomic, strong) NSURLSession *session;
@property (nonatomic, strong) WKWebsiteDataStore *store;
@property (nonatomic) int fd;
@property (nonatomic) NSInteger attempts;
@property (nonatomic) NSTimeInterval tick;
@property (nonatomic) long long tickBytes;
@property (nonatomic, readonly) NSString *partial;
- (instancetype)initWithPlist:(NSDictionary *)p;
- (NSDictionary *)plist;
- (NSMutableURLRequest *)request;
- (void)publish:(BOOL)force;
- (void)probe;
- (void)plan:(NSHTTPURLResponse *)h;
- (void)startPart:(NSUInteger)i;
- (void)closeSession;
- (void)fail:(NSString *)why;
- (void)finishIfComplete;
@end

@implementation HTPNItem

- (instancetype)init {
    if ((self = [super init])) { _fd = -1; _identifier = NSUUID.UUID.UUIDString; _fractions = @[]; }
    return self;
}

- (NSString *)partial { return [Root() stringByAppendingPathComponent:[self.identifier stringByAppendingString:@".part"]]; }
- (NSString *)path { return [[Root() stringByAppendingPathComponent:self.folder ?: @"Khác"] stringByAppendingPathComponent:self.name]; }

- (NSDictionary *)plist {
    return @{@"id": self.identifier, @"url": self.url.absoluteString, @"name": self.name, @"folder": self.folder ?: @"Khác",
             @"state": @(self.state), @"total": @(self.total), @"received": @(self.received), @"referer": self.referer ?: @"", @"agent": self.agent ?: @"",
             @"validator": self.validator ?: @"", @"ranged": @(self.ranged), @"named": @(self.named),
             @"mark": self.mark ?: NSData.data, @"parts": [[NSArray alloc] initWithArray:self.parts ?: @[] copyItems:YES]};
}

- (instancetype)initWithPlist:(NSDictionary *)p {
    if (!(self = [self init])) return nil;
    _identifier = p[@"id"]; _url = [NSURL URLWithString:p[@"url"]]; _name = p[@"name"]; _folder = p[@"folder"];
    _total = [p[@"total"] longLongValue]; _received = [p[@"received"] longLongValue];
    _referer = p[@"referer"]; _agent = p[@"agent"]; _validator = p[@"validator"];
    _ranged = [p[@"ranged"] boolValue]; _named = [p[@"named"] boolValue];
    _state = [p[@"state"] integerValue] == HTPNRunning ? HTPNPaused : [p[@"state"] integerValue];
    if ([p[@"mark"] length]) _mark = p[@"mark"];
    if ([p[@"parts"] count]) {
        _parts = [NSMutableArray new];
        for (NSDictionary *d in p[@"parts"]) [_parts addObject:[d mutableCopy]];
    }
    [self publish:YES];
    return self;
}

- (void)publish:(BOOL)force {
    NSTimeInterval now = NSProcessInfo.processInfo.systemUptime;
    if (!force && now - _tick < 0.5) return;
    long long sum = 0;
    NSMutableArray *f = [NSMutableArray new];
    for (NSDictionary *p in _parts) {
        long long d = [p[@"d"] longLongValue], len = [p[@"e"] longLongValue] - [p[@"s"] longLongValue] + 1;
        sum += d;
        [f addObject:@(len > 0 ? MIN(1.0, (double)d / len) : 0)];
    }
    if (_parts) self.received = sum;
    if (_tick > 0 && now > _tick && !force) self.speed = MAX(0, (sum - _tickBytes) / (now - _tick));
    _tick = now;
    _tickBytes = sum;
    self.fractions = f;
}

- (void)resume {
    if (self.state == HTPNRunning || self.state == HTPNDone) return;
    self.state = HTPNRunning;
    self.message = nil;
    self.attempts = 0;
    // Cookie chỉ nằm trong phiên tải này, không lưu xuống đĩa.
    [(self.store ?: WKWebsiteDataStore.defaultDataStore).httpCookieStore getAllCookies:^(NSArray<NSHTTPCookie *> *cookies) {
        [Queue() addOperationWithBlock:^{ [self beginWithCookies:cookies]; }];
    }];
}

- (void)beginWithCookies:(NSArray *)cookies {
    if (self.state != HTPNRunning || _session) return;
    [NSFileManager.defaultManager createDirectoryAtPath:Root() withIntermediateDirectories:YES attributes:nil error:nil];
    if (_parts && ![NSFileManager.defaultManager fileExistsAtPath:self.partial]) _parts = nil;
    _fd = open(self.partial.fileSystemRepresentation, O_RDWR | O_CREAT, 0644);
    if (_fd < 0) { [self fail:@"Không ghi được vào bộ nhớ"]; return; }
    NSURLSessionConfiguration *c = NSURLSessionConfiguration.ephemeralSessionConfiguration;
    c.HTTPMaximumConnectionsPerHost = kParts;
    c.waitsForConnectivity = YES;
    c.timeoutIntervalForRequest = 30;
    c.URLCache = nil;
    for (NSHTTPCookie *k in cookies) [c.HTTPCookieStorage setCookie:k];
    _session = [NSURLSession sessionWithConfiguration:c delegate:self delegateQueue:Queue()];
    if (_parts) for (NSUInteger i = 0; i < _parts.count; i++) [self startPart:i];
    else [self probe];
    [self finishIfComplete];
}

- (NSMutableURLRequest *)request {
    NSMutableURLRequest *r = [NSMutableURLRequest requestWithURL:self.url];
    if (_referer.length) [r setValue:_referer forHTTPHeaderField:@"Referer"];
    if (_agent.length) [r setValue:_agent forHTTPHeaderField:@"User-Agent"];
    [r setValue:@"identity" forHTTPHeaderField:@"Accept-Encoding"];
    return r;
}

- (void)probe { // hỏi 1 byte để biết máy chủ có cho tải nhiều luồng không
    NSMutableURLRequest *r = self.request;
    [r setValue:@"bytes=0-0" forHTTPHeaderField:@"Range"];
    NSURLSessionDataTask *t = [_session dataTaskWithRequest:r];
    t.taskDescription = @"probe";
    [t resume];
}

- (BOOL)partDone:(NSDictionary *)p {
    if (p[@"done"]) return YES;
    long long e = [p[@"e"] longLongValue];
    return e >= 0 && [p[@"d"] longLongValue] >= e - [p[@"s"] longLongValue] + 1;
}

- (void)startPart:(NSUInteger)i {
    NSMutableDictionary *p = _parts[i];
    if ([self partDone:p]) return;
    NSMutableURLRequest *r = self.request;
    if (_ranged) {
        long long from = [p[@"s"] longLongValue] + [p[@"d"] longLongValue];
        [r setValue:[NSString stringWithFormat:@"bytes=%lld-%lld", from, [p[@"e"] longLongValue]] forHTTPHeaderField:@"Range"];
        if (_validator.length) [r setValue:_validator forHTTPHeaderField:@"If-Range"];
    } else {
        p[@"d"] = @0;
        ftruncate(_fd, 0);
    }
    NSURLSessionDataTask *t = [_session dataTaskWithRequest:r];
    t.taskDescription = [NSString stringWithFormat:@"%lu", (unsigned long)i];
    [t resume];
}

- (void)closeSession {
    [_session invalidateAndCancel];
    _session = nil;
    if (_fd >= 0) close(_fd);
    _fd = -1;
    self.speed = 0;
    [self publish:YES];
}

- (void)pause {
    [Queue() addOperationWithBlock:^{
        if (self.state != HTPNRunning) return;
        self.state = HTPNPaused;
        self.message = @"Đã dừng";
        [self closeSession];
        [HTPNDownloads.shared save];
    }];
}

- (void)fail:(NSString *)why {
    self.state = HTPNFailed;
    self.message = why;
    [self closeSession];
    [HTPNDownloads.shared save];
}

- (void)URLSession:(NSURLSession *)s dataTask:(NSURLSessionDataTask *)t didReceiveResponse:(NSURLResponse *)response completionHandler:(void (^)(NSURLSessionResponseDisposition))done {
    NSHTTPURLResponse *h = [response isKindOfClass:NSHTTPURLResponse.class] ? (id)response : nil;
    if (s != _session || !h) { done(NSURLSessionResponseCancel); return; }
    if ([t.taskDescription isEqual:@"probe"]) {
        done(NSURLSessionResponseCancel);
        [self plan:h];
        return;
    }
    if (h.statusCode == (_ranged ? 206 : 200)) { done(NSURLSessionResponseAllow); return; }
    done(NSURLSessionResponseCancel);
    if (_ranged && h.statusCode == 200) { // tệp trên máy chủ đã đổi, phần cũ không ghép được
        [self fail:@"Tệp gốc đã thay đổi, bấm tiếp tục để tải lại từ đầu"];
        _parts = nil;
        self.received = 0;
        self.fractions = @[];
    } else [self fail:[NSString stringWithFormat:@"Máy chủ báo lỗi %ld", (long)h.statusCode]];
}

- (void)plan:(NSHTTPURLResponse *)h {
    if (h.statusCode != 206 && h.statusCode != 200) { [self fail:[NSString stringWithFormat:@"Máy chủ báo lỗi %ld", (long)h.statusCode]]; return; }
    long long total = h.statusCode == 200 ? h.expectedContentLength : [[[h valueForHTTPHeaderField:@"Content-Range"] componentsSeparatedByString:@"/"].lastObject longLongValue];
    _ranged = h.statusCode == 206 && total > 0;
    self.total = MAX(0, total);
    NSString *etag = [h valueForHTTPHeaderField:@"ETag"];
    _validator = etag.length && ![etag hasPrefix:@"W/"] ? etag : [h valueForHTTPHeaderField:@"Last-Modified"];
    if (!_named) {
        NSString *suggested = h.suggestedFilename ?: self.url.lastPathComponent;
        NSString *e = suggested.pathExtension;
        NSString *base = self.name.length ? self.name : suggested.stringByDeletingPathExtension;
        self.name = SafeName(e.length ? [base stringByAppendingPathExtension:e] : base);
        self.folder = FolderFor(self.name);
        _named = YES;
    }
    _parts = [NSMutableArray new];
    if (_ranged) {
        long long n = MAX(1, MIN(kParts, total / kMinPart)), size = total / n;
        for (long long i = 0; i < n; i++)
            [_parts addObject:[@{@"s": @(i * size), @"e": @(i == n - 1 ? total - 1 : (i + 1) * size - 1), @"d": @0} mutableCopy]];
        ftruncate(_fd, total);
    } else [_parts addObject:[@{@"s": @0, @"e": @(total > 0 ? total - 1 : -1), @"d": @0} mutableCopy]];
    for (NSUInteger i = 0; i < _parts.count; i++) [self startPart:i];
    [HTPNDownloads.shared save];
}

- (void)URLSession:(NSURLSession *)s dataTask:(NSURLSessionDataTask *)t didReceiveData:(NSData *)data {
    if (s != _session || [t.taskDescription isEqual:@"probe"]) return;
    NSMutableDictionary *p = _parts[t.taskDescription.integerValue];
    __block off_t at = [p[@"s"] longLongValue] + [p[@"d"] longLongValue];
    if (_ranged && at + (long long)data.length > [p[@"e"] longLongValue] + 1) { [self fail:@"Máy chủ trả sai dữ liệu"]; return; }
    int fd = _fd;
    __block BOOL ok = YES;
    [data enumerateByteRangesUsingBlock:^(const void *bytes, NSRange r, BOOL *stop) {
        size_t left = r.length;
        const char *b = bytes;
        while (left) {
            ssize_t n = pwrite(fd, b, left, at);
            if (n <= 0) { ok = NO; *stop = YES; return; }
            b += n; at += n; left -= n;
        }
    }];
    if (!ok) { [self fail:@"Hết dung lượng trống"]; return; }
    p[@"d"] = @([p[@"d"] longLongValue] + (long long)data.length);
    self.attempts = 0;
    [self publish:NO];
}

- (void)URLSession:(NSURLSession *)s task:(NSURLSessionTask *)t didCompleteWithError:(NSError *)error {
    if (s != _session) return;
    BOOL probe = [t.taskDescription isEqual:@"probe"];
    if (probe && error.code == NSURLErrorCancelled) return;
    NSUInteger i = probe ? 0 : t.taskDescription.integerValue;
    if (!probe) {
        NSMutableDictionary *p = _parts[i];
        if (!error && [p[@"e"] longLongValue] < 0) p[@"done"] = @YES; // không biết trước độ dài
        if ([self partDone:p]) { [self finishIfComplete]; return; }
    }
    if (++self.attempts > 24) { [self fail:@"Mất mạng, bấm tiếp tục để tải tiếp"]; return; }
    self.message = @"Mất kết nối, đang thử lại";
    NSURLSession *mine = _session;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 3 * NSEC_PER_SEC), dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        [Queue() addOperationWithBlock:^{
            if (self.session != mine || self.state != HTPNRunning) return;
            self.message = nil;
            if (probe) [self probe]; else [self startPart:i];
        }];
    });
}

- (void)finishIfComplete {
    if (!_parts || self.state != HTPNRunning) return;
    for (NSDictionary *p in _parts) if (![self partDone:p]) return;
    [self closeSession];
    NSFileManager *fm = NSFileManager.defaultManager;
    [fm createDirectoryAtPath:self.path.stringByDeletingLastPathComponent withIntermediateDirectories:YES attributes:nil error:nil];
    NSString *base = self.name.stringByDeletingPathExtension, *e = self.name.pathExtension;
    for (int n = 2; [fm fileExistsAtPath:self.path]; n++) {
        NSString *next = [NSString stringWithFormat:@"%@ %d", base, n];
        self.name = e.length ? [next stringByAppendingPathExtension:e] : next;
    }
    if (![fm moveItemAtPath:self.partial toPath:self.path error:nil]) { [self fail:@"Không lưu được tệp"]; return; }
    if (!self.total) self.total = self.received;
    BOOL wanted = HTPNFolderName() != nil;
    if (wanted) self.mark = HTPNExport(self.path, self.folder);
    self.state = HTPNDone;
    self.message = nil;
    [HTPNDownloads.shared save];
    NSString *name = self.name;
    if (wanted && !self.mark) name = [name stringByAppendingString:@". Không ghi được vào thư mục đã chọn nên tệp vẫn ở trong trình tải"];
    dispatch_async(dispatch_get_main_queue(), ^{ HTPNToast([@"Đã tải xong " stringByAppendingString:name], @"Xem", ^{ HTPNShowDownloads(); }); });
}

@end

@implementation HTPNDownloads { NSMutableArray<HTPNItem *> *_items; }

+ (instancetype)shared {
    static HTPNDownloads *d;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ d = [HTPNDownloads new]; });
    return d;
}

- (NSString *)file { return [Root() stringByAppendingPathComponent:@"list.plist"]; }

- (instancetype)init {
    if ((self = [super init])) {
        _items = [NSMutableArray new];
        for (NSDictionary *p in [NSArray arrayWithContentsOfFile:self.file]) [_items addObject:[[HTPNItem alloc] initWithPlist:p]];
    }
    return self;
}

- (NSArray *)items { @synchronized (self) { return [_items copy]; } }

- (void)save {
    [Queue() addOperationWithBlock:^{
        NSMutableArray *out = [NSMutableArray new];
        for (HTPNItem *i in self.items) if (!i.ephemeral) [out addObject:i.plist]; // tab riêng tư không ghi lịch sử
        [NSFileManager.defaultManager createDirectoryAtPath:Root() withIntermediateDirectories:YES attributes:nil error:nil];
        [out writeToFile:self.file atomically:YES];
    }];
}

- (void)add:(NSURL *)url title:(NSString *)title web:(WKWebView *)web {
    if (![url.scheme.lowercaseString hasPrefix:@"http"]) { HTPNToast(@"Link này không tải được", nil, nil); return; }
    for (HTPNItem *old in self.items) if ([old.url isEqual:url] && old.state != HTPNDone) { [old resume]; HTPNToast(@"Tệp này đã có trong trình tải", @"Xem", ^{ HTPNShowDownloads(); }); return; }
    HTPNItem *i = [HTPNItem new];
    i.url = url;
    i.name = title.length ? SafeName(title) : @"";
    i.store = web.configuration.websiteDataStore;
    i.ephemeral = web && !i.store.isPersistent;
    // Như trình duyệt: khác trang thì chỉ gửi tên miền, không gửi cả đường dẫn.
    NSURL *page = web.URL;
    if (page.host && !([page.scheme isEqual:@"https"] && ![url.scheme isEqual:@"https"]))
        i.referer = [page.host isEqual:url.host] ? [page.absoluteString componentsSeparatedByString:@"#"].firstObject : [NSString stringWithFormat:@"%@://%@/", page.scheme, page.host];
    @synchronized (self) { [_items insertObject:i atIndex:0]; }
    if (web) [web evaluateJavaScript:@"navigator.userAgent" completionHandler:^(id ua, NSError *e) {
        if ([ua isKindOfClass:NSString.class]) i.agent = ua;
        [i resume];
    }];
    else [i resume];
    HTPNToast(@"Đã thêm vào trình tải", @"Xem", ^{ HTPNShowDownloads(); });
}

- (void)remove:(HTPNItem *)item {
    @synchronized (self) { [_items removeObject:item]; }
    [Queue() addOperationWithBlock:^{
        BOOL done = item.state == HTPNDone;
        if (item.state == HTPNRunning) { item.state = HTPNPaused; [item closeSession]; }
        if (!item.mark) [NSFileManager.defaultManager removeItemAtPath:done ? item.path : item.partial error:nil];
    }];
    [self save];
}

- (NSInteger)activeCount {
    NSInteger n = 0;
    for (HTPNItem *i in self.items) n += i.state == HTPNRunning;
    return n;
}

@end

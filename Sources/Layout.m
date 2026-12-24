// Thay thanh gốc: giấu thanh của Safari và cho Safari biết chiều cao thật của thanh mới,
// để trang web, thanh cuộn và các mục ghim ở đáy dừng đúng mép thanh.
#import "HTPN.h"
#import <objc/runtime.h>

static void Mask(UIView *v, BOOL hide) {
    static char key;
    if (!v) return;
    BOOL mine = objc_getAssociatedObject(v, &key) != nil;
    if (hide) {
        // Mặt nạ rỗng: Safari có đổi alpha lúc chạy hiệu ứng thì thanh gốc vẫn không hiện ra.
        if (!v.layer.mask) v.layer.mask = [CALayer layer];
        v.userInteractionEnabled = NO;
        if (!mine) objc_setAssociatedObject(v, &key, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    } else if (mine) {
        v.layer.mask = nil;
        v.userInteractionEnabled = YES;
        objc_setAssociatedObject(v, &key, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
}

static void Walk(UIView *v, BOOL hide, int depth) {
    if (depth > 8 || [v isKindOfClass:WKWebView.class]) return;
    static Class capsules;
    if (!capsules) capsules = NSClassFromString(@"SFCapsuleCollectionView");
    if (capsules && [v isKindOfClass:capsules]) { Mask(v, hide); return; }
    for (UIView *s in v.subviews) Walk(s, hide, depth + 1);
}

void HTPNHideNativeBars(BOOL hide) {
    UIViewController *root = HTPNWindow().rootViewController;
    if (!root.viewIfLoaded) return;
    Walk(root.view, hide, 0);
    SEL s = NSSelectorFromString(@"bottomToolbar");
    if ([root respondsToSelector:s]) {
        UIView *bar = ((id (*)(id, SEL))[root methodForSelector:s])(root, s);
        if ([bar isKindOfClass:UIView.class]) Mask(bar, hide);
    }
}

static BOOL Types(Class c, SEL s, const char *ret, NSArray<NSString *> *args) {
    Method m = class_getInstanceMethod(c, s);
    if (!m || method_getNumberOfArguments(m) != args.count + 2) return NO;
    char *t = method_copyReturnType(m);
    BOOL ok = !strncmp(t, ret, strlen(ret));
    free(t);
    for (unsigned i = 0; ok && i < args.count; i++) {
        t = method_copyArgumentType(m, i + 2);
        ok = !strncmp(t, args[i].UTF8String, args[i].length);
        free(t);
    }
    return ok;
}

static UIEdgeInsets Fix(UIEdgeInsets i) {
    CGFloat h = HTPNDockHeight();
    if (h > 0) i.bottom = h;
    i.top += HTPNTopHeight();
    return i;
}

void HTPNInstallLayoutHooks(void) {
    Class c = NSClassFromString(@"BrowserRootViewController");
    if (!c) return;
    // Kiểu dữ liệu phải khớp mới hook, vì gọi sai kiểu sẽ làm Safari sập.
    SEL obscured = NSSelectorFromString(@"obscuredScrollViewInsetsForTabDocumentView:unobscuredSafeAreaInsets:");
    if (Types(c, obscured, "{UIEdgeInsets", @[@"@", @"^"])) {
        HTPNSwizzle(c, obscured, ^id(IMP original) {
            return ^UIEdgeInsets(id self, id view, void *safe) { return Fix(((UIEdgeInsets (*)(id, SEL, id, void *))original)(self, obscured, view, safe)); };
        });
    } else if (Types(c, obscured, "{UIEdgeInsets", @[@"@", @"{UIEdgeInsets"])) {
        HTPNSwizzle(c, obscured, ^id(IMP original) {
            return ^UIEdgeInsets(id self, id view, UIEdgeInsets safe) { return Fix(((UIEdgeInsets (*)(id, SEL, id, UIEdgeInsets))original)(self, obscured, view, safe)); };
        });
    }
    SEL indicator = NSSelectorFromString(@"scrollIndicatorInsetsForTabDocumentView:");
    if (Types(c, indicator, "{UIEdgeInsets", @[@"@"])) {
        HTPNSwizzle(c, indicator, ^id(IMP original) {
            return ^UIEdgeInsets(id self, id view) {
                UIEdgeInsets i = ((UIEdgeInsets (*)(id, SEL, id))original)(self, indicator, view);
                CGFloat h = HTPNDockHeight();
                if (h > 0) i.bottom = MAX(0, h - ((UIViewController *)self).viewIfLoaded.safeAreaInsets.bottom);
                i.top += HTPNTopHeight();
                return i;
            };
        });
    }
}

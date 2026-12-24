// Nơi lưu do người dùng chọn trong app Tệp, nhớ lại bằng bookmark.
#import "HTPN.h"
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>

static NSURL *Folder(void) {
    NSData *d = [HTPNPrefs() dataForKey:@"folder"];
    BOOL stale = NO;
    return d ? [NSURL URLByResolvingBookmarkData:d options:0 relativeToURL:nil bookmarkDataIsStale:&stale error:nil] : nil;
}

NSString *HTPNFolderName(void) { return [HTPNPrefs() dataForKey:@"folder"] ? [HTPNPrefs() stringForKey:@"folderName"] ?: @"Đã chọn" : nil; }

void HTPNForgetFolder(void) {
    [HTPNPrefs() removeObjectForKey:@"folder"];
    [HTPNPrefs() removeObjectForKey:@"folderName"];
}

NSData *HTPNExport(NSString *path, NSString *folder) {
    NSURL *root = Folder();
    if (!root) return nil;
    BOOL scoped = [root startAccessingSecurityScopedResource];
    NSFileManager *fm = NSFileManager.defaultManager;
    NSURL *dir = [root URLByAppendingPathComponent:folder ?: @"Khác" isDirectory:YES];
    [fm createDirectoryAtURL:dir withIntermediateDirectories:YES attributes:nil error:nil];
    NSString *name = path.lastPathComponent, *base = name.stringByDeletingPathExtension, *e = name.pathExtension;
    NSURL *to = [dir URLByAppendingPathComponent:name];
    for (int n = 2; [fm fileExistsAtPath:to.path]; n++) {
        NSString *next = [NSString stringWithFormat:@"%@ %d", base, n];
        to = [dir URLByAppendingPathComponent:e.length ? [next stringByAppendingPathExtension:e] : next];
    }
    __block NSData *mark = nil;
    [[[NSFileCoordinator alloc] initWithFilePresenter:nil] coordinateWritingItemAtURL:to options:NSFileCoordinatorWritingForReplacing error:nil byAccessor:^(NSURL *url) {
        if (![fm copyItemAtPath:path toPath:url.path error:nil]) { [fm removeItemAtURL:url error:nil]; return; }
        mark = [url bookmarkDataWithOptions:0 includingResourceValuesForKeys:nil relativeToURL:nil error:nil];
        // Chỉ xóa bản gốc khi đã giữ được đường dẫn tới bản mới.
        if (mark) [fm removeItemAtPath:path error:nil]; else [fm removeItemAtURL:url error:nil];
    }];
    if (scoped) [root stopAccessingSecurityScopedResource];
    return mark;
}

@interface HTPNFolderPicker : NSObject <UIDocumentPickerDelegate>
@property (nonatomic, copy) void (^done)(void);
@end
@implementation HTPNFolderPicker
- (void)documentPicker:(UIDocumentPickerViewController *)p didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    NSURL *u = urls.firstObject;
    BOOL scoped = [u startAccessingSecurityScopedResource];
    NSData *d = [u bookmarkDataWithOptions:0 includingResourceValuesForKeys:nil relativeToURL:nil error:nil];
    if (scoped) [u stopAccessingSecurityScopedResource];
    if (!d) { HTPNToast(@"Không dùng được thư mục này", nil, nil); return; }
    [HTPNPrefs() setObject:d forKey:@"folder"];
    [HTPNPrefs() setObject:u.lastPathComponent forKey:@"folderName"];
    if (_done) _done();
}
@end

void HTPNPickFolder(void (^done)(void)) {
    static HTPNFolderPicker *keeper; // delegate của picker là weak
    keeper = [HTPNFolderPicker new];
    keeper.done = done;
    UIDocumentPickerViewController *p = [[UIDocumentPickerViewController alloc] initForOpeningContentTypes:@[UTTypeFolder]];
    p.delegate = keeper;
    [HTPNTop() presentViewController:p animated:YES completion:nil];
}

// SPDX-License-Identifier: Apache-2.0
#import "MWAppUpdate.h"
#import "../Core/MWUpdatePolicy.h"
#import "../Diagnostics/MWDiagnostics.h"
#import <CommonCrypto/CommonDigest.h>

static const int64_t MWMaxPackageBytes=64*1024*1024;
BOOL MWUpdateURLAllowed(NSURL *url) {
    return [url.scheme.lowercaseString isEqual:@"https"] && !url.user.length && !url.password.length &&
        (!url.port || url.port.integerValue==443) && !url.fragment.length &&
        [@[@"api.github.com",@"github.com",@"release-assets.githubusercontent.com",@"objects.githubusercontent.com",
            @"github-releases.githubusercontent.com"] containsObject:url.host.lowercaseString];
}
@interface MWAppUpdate () <NSURLSessionDataDelegate,NSURLSessionDownloadDelegate>
@end
@implementation MWAppUpdate {
    NSURLSession *_session;
    NSURLSessionTask *_task;
    NSMutableData *_metadata;
    NSURL *_assetURL;
    NSString *_digest,*_filename;
    NSUInteger _generation;
}
- (instancetype)init {
    if((self=[super init])) {
        _statusText=@"点击检查最新版本"; _releaseNotes=@"";
        // Retain recent files across app switching; only prune our old cache.
        for(NSURL *entry in [NSFileManager.defaultManager contentsOfDirectoryAtURL:[self cacheRoot]
            includingPropertiesForKeys:@[NSURLContentModificationDateKey] options:0 error:nil]) {
            NSDate *date=nil; [entry getResourceValue:&date forKey:NSURLContentModificationDateKey error:nil];
            if(date && -date.timeIntervalSinceNow>7*24*60*60) [NSFileManager.defaultManager removeItemAtURL:entry error:nil];
        }
    }
    return self;
}
- (NSString *)productName { return NSBundle.mainBundle.infoDictionary[@"CFBundleName"]; }
- (NSString *)installedVersion { return NSBundle.mainBundle.infoDictionary[@"CFBundleShortVersionString"]; }
- (NSString *)repositoryPath { return [@"/Airs-Kotex/" stringByAppendingString:[self productName]]; }
- (NSURL *)cacheRoot {
    return [[NSFileManager.defaultManager URLsForDirectory:NSCachesDirectory inDomains:NSUserDomainMask].firstObject URLByAppendingPathComponent:@"AppUpdates" isDirectory:YES];
}
- (void)notify { if(self.changeHandler) self.changeHandler(); }
- (void)setPhase:(MWUpdatePhase)phase text:(NSString *)text {
    _phase=phase; _statusText=[text copy]; [self notify];
}
- (void)stopNetwork {
    NSURLSession *session=_session; _session=nil; _task=nil;
    [session invalidateAndCancel]; _metadata=nil;
}
- (void)fail:(NSString *)message {
    [self stopNetwork];
    [self setPhase:MWUpdateFailed text:message];
    MWLog(@"update.failed",@{@"reason":message ?: @"unknown"});
}
- (NSURLSession *)newSession {
    NSURLSessionConfiguration *configuration=NSURLSessionConfiguration.ephemeralSessionConfiguration;
    configuration.timeoutIntervalForRequest=30; configuration.timeoutIntervalForResource=180;
    configuration.requestCachePolicy=NSURLRequestReloadIgnoringLocalCacheData;
    configuration.URLCache=nil; configuration.HTTPCookieStorage=nil;
    return [NSURLSession sessionWithConfiguration:configuration delegate:self delegateQueue:NSOperationQueue.mainQueue];
}
- (void)check {
    NSAssert(NSThread.isMainThread,@"Update state belongs to main thread");
    [self cancel];
    _assetURL=nil; _version=nil; _releaseNotes=@""; _packageBytes=0; _progress=0; _packageFile=nil;
    _metadata=[NSMutableData data]; _session=[self newSession];
    NSString *api=[NSString stringWithFormat:@"https://api.github.com/repos%@/releases/latest",[self repositoryPath]];
    NSMutableURLRequest *request=[NSMutableURLRequest requestWithURL:[NSURL URLWithString:api]];
    [request setValue:@"application/vnd.github+json" forHTTPHeaderField:@"Accept"];
    [request setValue:@"2022-11-28" forHTTPHeaderField:@"X-GitHub-Api-Version"];
    [request setValue:[[self productName] stringByAppendingString:@"-Updater"] forHTTPHeaderField:@"User-Agent"];
    _task=[_session dataTaskWithRequest:request];
    [self setPhase:MWUpdateChecking text:@"正在检查更新…"]; [_task resume];
}
- (void)readRelease {
    id release=[NSJSONSerialization JSONObjectWithData:_metadata options:0 error:nil];
    if(![release isKindOfClass:NSDictionary.class]) { [self fail:@"发布信息无效，请稍后重试。"]; return; }
    NSString *tag=release[@"tag_name"];
    if(![tag isKindOfClass:NSString.class] || ![tag hasPrefix:@"v"] ||
       ![release[@"draft"] isKindOfClass:NSNumber.class] || [release[@"draft"] boolValue] ||
       ![release[@"prerelease"] isKindOfClass:NSNumber.class] || [release[@"prerelease"] boolValue]) {
        [self fail:@"未找到可用的正式版本。"]; return;
    }
    NSString *version=[tag substringFromIndex:1];
    int comparison=MWCompareVersions(version.UTF8String,[self installedVersion].UTF8String);
    if(comparison==MWVersionInvalid) { [self fail:@"版本号格式无法识别。"]; return; }
    _version=[version copy];
    id notes=release[@"body"];
    _releaseNotes=[notes isKindOfClass:NSString.class] ? [notes substringToIndex:MIN((NSUInteger)24000,[notes length])] : @"";
    if(comparison<=0) {
        [self stopNetwork];
        [self setPhase:MWUpdateCurrent text:comparison==0 ? @"当前已是最新正式版本" : @"当前版本高于公开正式版，无需降级"];
        return;
    }
    id assets=release[@"assets"];
    NSString *expected=[NSString stringWithFormat:@"%@-%@.tipa",[self productName],version];
    NSDictionary *selected=nil;
    if([assets isKindOfClass:NSArray.class]) for(id asset in assets) {
        if(![asset isKindOfClass:NSDictionary.class] || ![asset[@"name"] isKindOfClass:NSString.class]) continue;
        if([asset[@"name"] isEqual:expected]) {
            if(selected) { [self fail:@"发布包含重复安装包，请从项目页面确认。"]; return; }
            selected=asset;
        }
    }
    id rawURL=selected[@"browser_download_url"],digest=selected[@"digest"],size=selected[@"size"];
    NSURL *url=[rawURL isKindOfClass:NSString.class] ? [NSURL URLWithString:rawURL] : nil;
    NSString *path=[NSString stringWithFormat:@"%@/releases/download/%@/%@",[self repositoryPath],tag,expected];
    BOOL validURL=MWUpdateURLAllowed(url) && [url.host.lowercaseString isEqual:@"github.com"] && [url.path isEqual:path] && !url.query.length;
    BOOL validDigest=[digest isKindOfClass:NSString.class] && [digest hasPrefix:@"sha256:"] &&
        MWValidSHA256([[digest substringFromIndex:7] UTF8String]);
    if(!selected || !validURL || !validDigest || ![size isKindOfClass:NSNumber.class] ||
       [size longLongValue]<1024 || [size longLongValue]>MWMaxPackageBytes) {
        [self fail:@"此发布缺少匹配的安装包或 SHA-256 校验信息，请从项目发布页面安装。"]; return;
    }
    _assetURL=url; _filename=expected; _digest=[[digest substringFromIndex:7] lowercaseString]; _packageBytes=[size longLongValue];
    [self stopNetwork];
    [self setPhase:MWUpdateAvailable text:[NSString stringWithFormat:@"发现新版本 %@",version]];
}
- (void)download {
    if(!_assetURL || _phase==MWUpdateDownloading || _phase==MWUpdateVerifying) return;
    [self stopNetwork]; _generation++; _progress=0; _packageFile=nil;
    _session=[self newSession]; _task=[_session downloadTaskWithURL:_assetURL];
    [self setPhase:MWUpdateDownloading text:@"正在下载安装包…"]; [_task resume];
}
- (void)cancel {
    _generation++; [self stopNetwork];
    if(_phase==MWUpdateChecking || _phase==MWUpdateDownloading || _phase==MWUpdateVerifying)
        [self setPhase:_assetURL ? MWUpdateAvailable : MWUpdateIdle text:@"已取消，可以重试"];
}
- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task willPerformHTTPRedirection:(NSHTTPURLResponse *)response
    newRequest:(NSURLRequest *)request completionHandler:(void (^)(NSURLRequest *))completionHandler {
    (void)response;
    BOOL allow=session==_session && task==_task && MWUpdateURLAllowed(request.URL);
    completionHandler(allow ? request : nil);
    if(!allow && session==_session) [self fail:@"下载地址跳转到不受支持的位置，已停止。"];
}
- (void)URLSession:(NSURLSession *)session dataTask:(NSURLSessionDataTask *)task didReceiveResponse:(NSURLResponse *)response
    completionHandler:(void (^)(NSURLSessionResponseDisposition))completionHandler {
    NSHTTPURLResponse *http=[response isKindOfClass:NSHTTPURLResponse.class] ? (id)response : nil;
    BOOL valid=session==_session && task==_task && http.statusCode==200 && response.expectedContentLength<=1024*1024;
    completionHandler(valid ? NSURLSessionResponseAllow : NSURLSessionResponseCancel);
    if(!valid && session==_session) [self fail:http.statusCode==403 || http.statusCode==429 ? @"检查过于频繁，请稍后重试。" : @"无法获取发布信息，请检查网络后重试。"];
}
- (void)URLSession:(NSURLSession *)session dataTask:(NSURLSessionDataTask *)task didReceiveData:(NSData *)data {
    if(session!=_session || task!=_task) return;
    if(_metadata.length+data.length>1024*1024) { [self fail:@"发布信息超出大小限制。"]; return; }
    [_metadata appendData:data];
}
- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task didCompleteWithError:(NSError *)error {
    if(session!=_session || task!=_task) return;
    if(error) { [self fail:@"网络请求失败，请检查连接后重试。"]; return; }
    if(_phase==MWUpdateChecking) [self readRelease];
}
- (void)URLSession:(NSURLSession *)session downloadTask:(NSURLSessionDownloadTask *)task didWriteData:(int64_t)bytes
    totalBytesWritten:(int64_t)total totalBytesExpectedToWrite:(int64_t)expected {
    (void)bytes;
    if(session!=_session || task!=_task) return;
    if(total>_packageBytes || expected>_packageBytes) { [self fail:@"安装包大小与发布信息不符。"]; return; }
    _progress=MIN(1,(double)total/MAX(1,_packageBytes)); [self notify];
}
- (void)URLSession:(NSURLSession *)session downloadTask:(NSURLSessionDownloadTask *)task didFinishDownloadingToURL:(NSURL *)location {
    if(session!=_session || task!=_task) return;
    NSHTTPURLResponse *response=[task.response isKindOfClass:NSHTTPURLResponse.class] ? (id)task.response : nil;
    if(response.statusCode!=200 || !MWUpdateURLAllowed(response.URL)) { [self fail:@"下载安装包失败，请稍后重试。"]; return; }
    NSURL *directory=[[self cacheRoot] URLByAppendingPathComponent:NSUUID.UUID.UUIDString isDirectory:YES];
    NSError *error=nil;
    if(![NSFileManager.defaultManager createDirectoryAtURL:directory withIntermediateDirectories:YES attributes:nil error:&error]) {
        [self fail:@"无法保存安装包，请检查剩余空间。"]; return;
    }
    NSURL *file=[directory URLByAppendingPathComponent:_filename];
    if(![NSFileManager.defaultManager moveItemAtURL:location toURL:file error:&error]) {
        [NSFileManager.defaultManager removeItemAtURL:directory error:nil];
        [self fail:@"无法保存安装包，请检查剩余空间。"]; return;
    }
    NSUInteger generation=_generation; NSString *expectedDigest=[_digest copy]; int64_t expectedBytes=_packageBytes;
    [self stopNetwork]; [self setPhase:MWUpdateVerifying text:@"正在校验安装包…"];
    __weak typeof(self) weakSelf=self;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY,0),^{
        NSInputStream *stream=[NSInputStream inputStreamWithURL:file]; [stream open];
        CC_SHA256_CTX context; CC_SHA256_Init(&context);
        uint8_t buffer[32768],hash[CC_SHA256_DIGEST_LENGTH]; NSInteger count; int64_t length=0;
        while((count=[stream read:buffer maxLength:sizeof(buffer)])>0) {
            length+=count; if(length>expectedBytes) break;
            CC_SHA256_Update(&context,buffer,(CC_LONG)count);
        }
        [stream close]; CC_SHA256_Final(hash,&context);
        NSMutableString *hex=[NSMutableString stringWithCapacity:64];
        for(unsigned i=0;i<sizeof(hash);i++) [hex appendFormat:@"%02x",hash[i]];
        BOOL valid=count==0 && length==expectedBytes && [hex isEqual:expectedDigest];
        dispatch_async(dispatch_get_main_queue(),^{
            MWAppUpdate *owner=weakSelf;
            if(!owner || owner->_generation!=generation || owner->_phase!=MWUpdateVerifying) {
                [NSFileManager.defaultManager removeItemAtURL:directory error:nil]; return;
            }
            if(!valid) {
                [NSFileManager.defaultManager removeItemAtURL:directory error:nil];
                [owner fail:@"安装包校验未通过，已删除，请重新下载。"]; return;
            }
            owner->_packageFile=file; owner->_progress=1;
            [owner setPhase:MWUpdateReady text:@"下载和校验完成，选择 TrollStore 安装"];
            MWLog(@"update.package_verified",@{@"version":owner.version,@"bytes":@(length)});
        });
    });
}
- (void)dealloc { [_session invalidateAndCancel]; }
@end

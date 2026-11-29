// SPDX-License-Identifier: Apache-2.0
// Runs the production Foundation updater with deterministic NSURLProtocol data.
#import <Foundation/Foundation.h>
#import <CommonCrypto/CommonDigest.h>
#import "../Sources/Platform/MWAppUpdate.h"
#include <assert.h>
void MWLog(NSString *event,NSDictionary *fields) { (void)event; (void)fields; }
static NSData *package;
static NSDictionary *manifest;
static NSInteger status=200;
static BOOL hold=NO,corrupt=NO;
@interface MWMockProtocol : NSURLProtocol
@end
@implementation MWMockProtocol
+ (BOOL)canInitWithRequest:(NSURLRequest *)request { (void)request; return YES; }
+ (NSURLRequest *)canonicalRequestForRequest:(NSURLRequest *)request { return request; }
- (void)startLoading {
    if(hold) return;
    BOOL metadata=[self.request.URL.host isEqual:@"api.github.com"];
    NSData *data=metadata ? [NSJSONSerialization dataWithJSONObject:manifest options:0 error:nil] : package;
    if(!metadata && corrupt) {
        NSMutableData *changed=[data mutableCopy]; ((uint8_t *)changed.mutableBytes)[0]^=1; data=changed;
    }
    NSHTTPURLResponse *response=[[NSHTTPURLResponse alloc] initWithURL:self.request.URL statusCode:status HTTPVersion:@"HTTP/1.1"
        headerFields:@{@"Content-Length":[NSString stringWithFormat:@"%lu",(unsigned long)data.length]}];
    [self.client URLProtocol:self didReceiveResponse:response cacheStoragePolicy:NSURLCacheStorageNotAllowed];
    [self.client URLProtocol:self didLoadData:data]; [self.client URLProtocolDidFinishLoading:self];
}
- (void)stopLoading {}
@end
@interface MWAppUpdate (TestSeams)
- (NSURLSession *)newSession;
- (NSString *)productName;
- (NSString *)installedVersion;
- (NSURL *)cacheRoot;
@end
@interface MWTestUpdate : MWAppUpdate
@end
@implementation MWTestUpdate
- (NSString *)productName { return @"TestProduct"; }
- (NSString *)installedVersion { return @"0.3.19"; }
- (NSURL *)cacheRoot { return [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:@"haru-updater-test"] isDirectory:YES]; }
- (NSURLSession *)newSession {
    NSURLSessionConfiguration *configuration=NSURLSessionConfiguration.ephemeralSessionConfiguration;
    configuration.protocolClasses=@[MWMockProtocol.class];
    return [NSURLSession sessionWithConfiguration:configuration delegate:(id)self delegateQueue:NSOperationQueue.mainQueue];
}
@end
static void waitFor(BOOL (^condition)(void)) {
    NSDate *deadline=[NSDate dateWithTimeIntervalSinceNow:8];
    while(!condition() && deadline.timeIntervalSinceNow>0)
        [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.01]];
    assert(condition());
}
static NSDictionary *release(NSString *version,NSString *digest) {
    NSString *name=[NSString stringWithFormat:@"TestProduct-%@.tipa",version];
    return @{@"tag_name":[@"v" stringByAppendingString:version],@"draft":@NO,@"prerelease":@NO,@"body":@"Release notes",
        @"assets":@[@{@"name":name,@"size":@(package.length),@"digest":[@"sha256:" stringByAppendingString:digest],
        @"browser_download_url":[NSString stringWithFormat:@"https://github.com/Airs-Kotex/TestProduct/releases/download/v%@/%@",version,name]}]};
}
int main(void) { @autoreleasepool {
    NSMutableData *data=[NSMutableData dataWithLength:4096]; memcpy(data.mutableBytes,"PK\003\004",4); package=data;
    unsigned char hash[CC_SHA256_DIGEST_LENGTH]; CC_SHA256(package.bytes,(CC_LONG)package.length,hash);
    NSMutableString *digest=[NSMutableString string]; for(unsigned i=0;i<sizeof(hash);i++) [digest appendFormat:@"%02x",hash[i]];
    manifest=release(@"0.3.20",digest);
    MWTestUpdate *updater=[MWTestUpdate new];
    [updater check]; waitFor(^{return updater.phase==MWUpdateAvailable || updater.phase==MWUpdateFailed;});
    assert(updater.phase==MWUpdateAvailable && updater.packageBytes==4096);
    [updater download]; waitFor(^{return updater.phase==MWUpdateReady || updater.phase==MWUpdateFailed;});
    assert(updater.phase==MWUpdateReady && [[NSData dataWithContentsOfURL:updater.packageFile] isEqual:package]);
    [updater check]; waitFor(^{return updater.phase==MWUpdateAvailable;});
    corrupt=YES; [updater download]; waitFor(^{return updater.phase==MWUpdateFailed;}); assert(!updater.packageFile); corrupt=NO;
    manifest=release(@"0.3.18",digest); [updater check]; waitFor(^{return updater.phase==MWUpdateCurrent;});
    manifest=release(@"0.3.19",digest); [updater check]; waitFor(^{return updater.phase==MWUpdateCurrent;});
    manifest=release(@"0.3.20",@"bad"); [updater check]; waitFor(^{return updater.phase==MWUpdateFailed;});
    manifest=release(@"0.3.20",digest); status=403; [updater check]; waitFor(^{return updater.phase==MWUpdateFailed;}); status=200;
    hold=YES; [updater check]; [updater cancel]; assert(updater.phase==MWUpdateIdle); hold=NO;
    [updater check]; waitFor(^{return updater.phase==MWUpdateAvailable;});
    hold=YES; [updater download]; [updater cancel]; assert(updater.phase==MWUpdateAvailable); hold=NO;
    [updater download]; waitFor(^{return updater.phase==MWUpdateReady || updater.phase==MWUpdateFailed;}); assert(updater.phase==MWUpdateReady);
    assert(MWUpdateURLAllowed([NSURL URLWithString:@"https://release-assets.githubusercontent.com/a?token=temporary"]));
    assert(!MWUpdateURLAllowed([NSURL URLWithString:@"http://github.com/a"]));
    assert(!MWUpdateURLAllowed([NSURL URLWithString:@"https://github.com.evil.example/a"]));
    assert(!MWUpdateURLAllowed([NSURL URLWithString:@"https://user@github.com/a"]));
    assert(!MWUpdateURLAllowed([NSURL URLWithString:@"file:///tmp/app.tipa"]));
    [updater cancel]; [NSFileManager.defaultManager removeItemAtURL:updater.cacheRoot error:nil];
    puts("PASS: production updater check/download/hash, downgrade, invalid digest, rate limit, cancel/retry and redirect host policy");
} return 0; }

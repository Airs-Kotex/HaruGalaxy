// SPDX-License-Identifier: Apache-2.0
// Tests the production runtime adapter, without installing or launching apps.
#import <Foundation/Foundation.h>
#import "../Sources/Platform/MWTrollStoreHandoff.h"
#include <assert.h>
#include <stdio.h>

@interface MWHandoffProxy : NSObject
@property(nonatomic,copy) NSString *applicationIdentifier;
@property(nonatomic,strong) NSURL *bundleURL;
@end
@implementation MWHandoffProxy
@end
static id target;
static NSString *requestedIdentifier;
@interface MWHandoffProxyClass : NSObject
@end
@implementation MWHandoffProxyClass
+ (id)applicationProxyForIdentifier:(NSString *)identifier { requestedIdentifier=identifier; return target; }
@end
@interface MWWrongLookupABI : NSObject
@end
@implementation MWWrongLookupABI
+ (NSInteger)applicationProxyForIdentifier:(NSString *)identifier { (void)identifier; assert(0); return 0; }
@end
@interface MWHandoffDocument : NSObject
@property(nonatomic,strong) NSURL *URL;
@property(nonatomic,strong) id receivedProxy;
@property(nonatomic) NSUInteger openCount;
@property(nonatomic) BOOL raises;
@end
@implementation MWHandoffDocument
- (void)_openDocumentWithApplication:(id)application {
    if(_raises) [NSException raise:@"FakeRuntimeException" format:@"Do not leak private paths"];
    _openCount++; _receivedProxy=application;
}
@end
@interface MWWrongDocumentABI : NSObject
@property(nonatomic,strong) NSURL *URL;
@end
@implementation MWWrongDocumentABI
- (BOOL)_openDocumentWithApplication:(id)application { (void)application; assert(0); return YES; }
@end
@interface MWMissingDocumentAPI : NSObject
@property(nonatomic,strong) NSURL *URL;
@end
@implementation MWMissingDocumentAPI
@end
static void rejects(id doc,Class cls) {
    NSError *error=nil;
    assert(!MWSendUpdateDocumentToTrollStoreUsingProxyClass(doc,cls,&error));
    assert(error && error.localizedDescription.length);
}
int main(void) { @autoreleasepool {
    NSURL *root=[NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString] isDirectory:YES];
    NSFileManager *fm=NSFileManager.defaultManager;
    assert([fm createDirectoryAtURL:root withIntermediateDirectories:YES attributes:nil error:nil]);
    NSURL *package=[root URLByAppendingPathComponent:@"verified.tipa"];
    assert([[NSMutableData dataWithLength:2048] writeToURL:package atomically:YES]);
    NSURL *bundle=[root URLByAppendingPathComponent:@"TrollStore.app" isDirectory:YES];
    assert([fm createDirectoryAtURL:bundle withIntermediateDirectories:YES attributes:nil error:nil]);
    NSURL *plist=[bundle URLByAppendingPathComponent:@"Info.plist"];
    assert([@{@"CFBundleIdentifier":@"com.opa334.TrollStore"} writeToURL:plist atomically:YES]);
    MWHandoffProxy *proxy=[MWHandoffProxy new]; proxy.applicationIdentifier=@"com.opa334.TrollStore"; proxy.bundleURL=bundle;
    target=proxy;
    MWHandoffDocument *document=[MWHandoffDocument new]; document.URL=package;
    NSError *error=[NSError errorWithDomain:@"old" code:1 userInfo:nil];
    assert(MWSendUpdateDocumentToTrollStoreUsingProxyClass(document,MWHandoffProxyClass.class,&error));
    assert(!error && document.openCount==1 && document.receivedProxy==proxy);
    assert([requestedIdentifier isEqual:@"com.opa334.TrollStore"]);
    puts("PASS: production adapter dispatches the exact local document to the exact TrollStore proxy");

    rejects(document,Nil); rejects(document,NSObject.class); rejects(document,MWWrongLookupABI.class);
    target=nil; rejects(document,MWHandoffProxyClass.class);
    target=[NSObject new]; rejects(document,MWHandoffProxyClass.class);
    target=proxy; proxy.applicationIdentifier=@"wrong.destination"; rejects(document,MWHandoffProxyClass.class);
    proxy.applicationIdentifier=@"com.opa334.TrollStore";
    proxy.bundleURL=[NSURL URLWithString:@"https://example.invalid/app"]; rejects(document,MWHandoffProxyClass.class);
    proxy.bundleURL=[root URLByAppendingPathComponent:@"Missing.app"]; rejects(document,MWHandoffProxyClass.class);
    proxy.bundleURL=package; rejects(document,MWHandoffProxyClass.class);
    proxy.bundleURL=bundle;
    assert([@{@"CFBundleIdentifier":@"wrong.destination"} writeToURL:plist atomically:YES]);
    rejects(document,MWHandoffProxyClass.class);
    assert([@{@"CFBundleIdentifier":@"com.opa334.TrollStore"} writeToURL:plist atomically:YES]);
    puts("PASS: unavailable, mismatched and unregistered destinations and unsafe lookup ABI are rejected");

    rejects(nil,MWHandoffProxyClass.class);
    MWWrongDocumentABI *wrong=[MWWrongDocumentABI new]; wrong.URL=package;
    rejects(wrong,MWHandoffProxyClass.class);
    MWMissingDocumentAPI *missing=[MWMissingDocumentAPI new]; missing.URL=package;
    rejects(missing,MWHandoffProxyClass.class);
    document.raises=YES; rejects(document,MWHandoffProxyClass.class); document.raises=NO;
    assert(document.openCount==1);
    puts("PASS: missing/wrong-ABI transfer methods and runtime exceptions never dispatch");

    for(NSURL *bad in @[[NSURL URLWithString:@"https://example.invalid/update.tipa"],root,
        [root URLByAppendingPathComponent:@"absent.tipa"]]) { document.URL=bad; rejects(document,MWHandoffProxyClass.class); }
    NSURL *tiny=[root URLByAppendingPathComponent:@"tiny.tipa"];
    assert([[NSData data] writeToURL:tiny atomically:YES]); document.URL=tiny; rejects(document,MWHandoffProxyClass.class);
    NSURL *link=[root URLByAppendingPathComponent:@"link.tipa"];
    assert([fm createSymbolicLinkAtURL:link withDestinationURL:package error:nil]);
    document.URL=link; rejects(document,MWHandoffProxyClass.class);
    NSURL *text=[root URLByAppendingPathComponent:@"not-a-package.txt"];
    assert([fm copyItemAtURL:package toURL:text error:nil]); document.URL=text; rejects(document,MWHandoffProxyClass.class);
    assert(document.openCount==1);
    assert([fm removeItemAtURL:root error:nil]);
    puts("PASS: remote, missing, directory, empty, symlink and incorrect-extension inputs are rejected");
    return 0;
} }

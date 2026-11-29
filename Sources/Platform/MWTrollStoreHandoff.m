// SPDX-License-Identifier: Apache-2.0
#import "MWTrollStoreHandoff.h"
#import "../Core/MWRuntimeTypes.h"
#import <objc/message.h>
#import <objc/runtime.h>
#import <dlfcn.h>
#include <sys/stat.h>
#include <string.h>

static NSString *const MWTrollStoreBundle=@"com.opa334.TrollStore";
static BOOL fail(NSError **error,NSInteger code,NSString *message) {
    if(error) *error=[NSError errorWithDomain:@"MWUpdateHandoff" code:code userInfo:@{NSLocalizedDescriptionKey:message}];
    return NO;
}
static BOOL signature(id receiver,SEL selector,char result,unsigned int arguments) {
    Method method=class_getInstanceMethod(object_getClass(receiver),selector);
    if(!method || method_getNumberOfArguments(method)!=arguments+2 || ![receiver respondsToSelector:selector]) return NO;
    char type[96]={0}; method_getReturnType(method,type,sizeof(type));
    if(!MWObjCTypeMatches(type,result)) return NO;
    for(unsigned int i=2;i<arguments+2;i++) {
        method_getArgumentType(method,i,type,sizeof(type));
        if(!MWObjCTypeMatches(type,'@') || strstr(type,"@?")) return NO;
    }
    return YES;
}
static id objectValue(id receiver,NSString *name) {
    SEL selector=NSSelectorFromString(name);
    if(!signature(receiver,selector,'@',0)) return nil;
    return ((id (*)(id,SEL))objc_msgSend)(receiver,selector);
}
BOOL MWSendUpdateDocumentToTrollStoreUsingProxyClass(id document,Class proxyClass,NSError **error) {
    NSCAssert(NSThread.isMainThread,@"Document transfer is main-thread owned");
    if(error) *error=nil;
    @try {
        NSURL *url=objectValue(document,@"URL");
        struct stat details;
        BOOL valid=[url isKindOfClass:NSURL.class] && url.isFileURL &&
            [@[@"ipa",@"tipa"] containsObject:url.pathExtension.lowercaseString] &&
            lstat(url.fileSystemRepresentation,&details)==0 && S_ISREG(details.st_mode) &&
            details.st_size>=1024 && details.st_size<=64*1024*1024;
        if(!valid) return fail(error,1,@"已校验的本地安装包不可用，请重新下载。");
        SEL lookup=NSSelectorFromString(@"applicationProxyForIdentifier:");
        if(!signature(proxyClass,lookup,'@',1))
            return fail(error,2,@"系统未提供 TrollStore 定向打开接口，可尝试手动导出。");
        id target=((id (*)(id,SEL,id))objc_msgSend)(proxyClass,lookup,MWTrollStoreBundle);
        NSString *identifier=objectValue(target,@"applicationIdentifier");
        NSURL *bundleURL=objectValue(target,@"bundleURL");
        BOOL directory=NO;
        if(![identifier isKindOfClass:NSString.class] || ![identifier isEqual:MWTrollStoreBundle] ||
           ![bundleURL isKindOfClass:NSURL.class] || !bundleURL.isFileURL ||
           ![NSFileManager.defaultManager fileExistsAtPath:bundleURL.path isDirectory:&directory] || !directory)
            return fail(error,3,@"未找到已注册的 TrollStore，请检查其安装和注册状态，或手动导出。");
        NSDictionary *info=[NSDictionary dictionaryWithContentsOfURL:[bundleURL URLByAppendingPathComponent:@"Info.plist"]];
        if(![info[@"CFBundleIdentifier"] isEqual:MWTrollStoreBundle])
            return fail(error,3,@"TrollStore 的应用记录无效，请检查其注册状态。");
        SEL open=NSSelectorFromString(@"_openDocumentWithApplication:");
        if(!signature(document,open,'v',1))
            return fail(error,4,@"当前系统不支持定向发送本地安装包，可尝试手动导出。");
        // UIKit performs its normal document transfer to this exact proxy.
        // Retention/delegate callbacks are owned by MWUpdateController.
        ((void (*)(id,SEL,id))objc_msgSend)(document,open,target);
        return YES;
    } @catch(NSException *exception) {
        (void)exception;
        return fail(error,5,@"系统未能将安装包交给 TrollStore，可重试或手动导出。");
    }
}
BOOL MWSendUpdateDocumentToTrollStore(id document,NSError **error) {
    static dispatch_once_t once;
    dispatch_once(&once,^{
        dlopen("/System/Library/Frameworks/CoreServices.framework/CoreServices",RTLD_NOW|RTLD_GLOBAL);
        dlopen("/System/Library/PrivateFrameworks/MobileCoreServices.framework/MobileCoreServices",RTLD_NOW|RTLD_GLOBAL);
    });
    return MWSendUpdateDocumentToTrollStoreUsingProxyClass(document,NSClassFromString(@"LSApplicationProxy"),error);
}

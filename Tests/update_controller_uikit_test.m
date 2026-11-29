// SPDX-License-Identifier: Apache-2.0
// Real update controller; networking, destination, and floating host are doubles.
#import <UIKit/UIKit.h>
#import "../Sources/UI/MWUpdateController.h"
#import "../Sources/Platform/MWAppUpdate.h"
#import "../Sources/Platform/MWFloatingHost.h"
#include <assert.h>
#include <stdio.h>

static BOOL overlaySuspended;
// Only this test binary links this lightweight host. Capture tests exercise the
// production root/privacy adapters independently.
@implementation MWFloatingHost
+ (instancetype)shared { static MWFloatingHost *host; if(!host) host=[self new]; return host; }
- (BOOL)isEnabled { return YES; }
- (BOOL)isReady { return YES; }
- (BOOL)isLocked { return NO; }
- (NSString *)sceneIdentifier { return @"test"; }
- (BOOL)backgroundExecutionValid { return YES; }
- (BOOL)setEnabled:(BOOL)value fromScene:(UIWindowScene *)scene error:(NSError **)error { (void)value; (void)scene; (void)error; return YES; }
- (void)setSearchInputSuspended:(BOOL)value { overlaySuspended=value; }
- (BOOL)ownsSceneIdentifier:(NSString *)identifier { (void)identifier; return NO; }
- (void)sceneDisconnected:(NSString *)identifier { (void)identifier; }
- (id)protectedDiff:(id)diff forIdentifier:(NSString *)identifier { (void)identifier; return diff; }
- (void)refreshAfterBackgroundTransition {}
- (void)updateInterfaceOrientation:(UIInterfaceOrientation)value { (void)value; }
- (NSDictionary *)capturePrivacySnapshot { return @{}; }
@end

@interface MWUpdateController (Testing)
- (MWAppUpdate *)newUpdater;
- (void)refresh;
- (void)install;
- (void)manualExport;
- (void)cancel;
- (void)applicationActive:(NSNotification *)notification;
- (void)applicationBackground:(NSNotification *)notification;
- (void)handoffTimedOut:(NSUInteger)generation document:(UIDocumentInteractionController *)document;
@end
@interface MWUpdateTestModel : MWAppUpdate
@property(nonatomic) MWUpdatePhase fakePhase;
@property(nonatomic,strong) NSURL *fakeFile;
@end
@implementation MWUpdateTestModel
- (MWUpdatePhase)phase { return _fakePhase; }
- (NSURL *)packageFile { return _fakeFile; }
- (void)check { _fakePhase=MWUpdateAvailable; if(self.changeHandler) self.changeHandler(); }
- (void)download {}
- (void)cancel {}
@end
@interface MWUpdateTestDocument : UIDocumentInteractionController
@property(nonatomic) BOOL menuShown;
@end
@implementation MWUpdateTestDocument
- (BOOL)presentOpenInMenuFromRect:(CGRect)rect inView:(UIView *)view animated:(BOOL)animated {
    (void)rect; (void)view; (void)animated; _menuShown=YES; return YES;
}
@end
@interface MWUpdateTestController : MWUpdateController
@property(nonatomic,strong) MWUpdateTestModel *model;
@property(nonatomic,strong) MWUpdateTestDocument *lastDocument;
@property(nonatomic) NSUInteger sends;
@property(nonatomic) BOOL accepts;
@end
@implementation MWUpdateTestController
- (MWAppUpdate *)newUpdater { _model=[MWUpdateTestModel new]; return _model; }
- (UIDocumentInteractionController *)documentForURL:(NSURL *)url {
    _lastDocument=[[MWUpdateTestDocument alloc] init]; _lastDocument.URL=url; return _lastDocument;
}
- (BOOL)sendDocument:(UIDocumentInteractionController *)document error:(NSError **)error {
    assert(document==_lastDocument); _sends++;
    if(!_accepts && error) *error=[NSError errorWithDomain:@"Test" code:1 userInfo:@{NSLocalizedDescriptionKey:@"Simulated dispatch failure"}];
    return _accepts;
}
@end
static void pump(void) { [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.02]]; }
static BOOL busy(MWUpdateController *vc) { return [[vc valueForKey:@"installBusy"] boolValue]; }
static NSUInteger generation(MWUpdateController *vc) { return [[vc valueForKey:@"generation"] unsignedIntegerValue]; }
static MWUpdateTestController *makeController(UIWindow *window,NSURL *file) {
    MWUpdateTestController *vc=[MWUpdateTestController new]; vc.accepts=YES;
    window.rootViewController=vc; [vc loadViewIfNeeded]; [vc viewDidAppear:NO];
    vc.model.fakeFile=file; return vc;
}
static void sent(MWUpdateTestController *vc,UIDocumentInteractionController *doc) {
    [(id<UIDocumentInteractionControllerDelegate>)vc documentInteractionController:doc didEndSendingToApplication:@"com.opa334.TrollStore"];
}
void MWRunUpdateControllerTests(UIWindow *window) {
    NSURL *file=[NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:@"controller-test.tipa"]];
    assert([[NSMutableData dataWithLength:2048] writeToURL:file atomically:YES]);
    MWUpdateTestController *vc=makeController(window,file);
    [vc install]; assert(vc.sends==0 && !busy(vc) && !overlaySuspended);
    vc.model.fakePhase=MWUpdateReady; [vc refresh]; [vc install]; [vc install]; pump();
    assert(vc.sends==1 && busy(vc) && overlaySuspended && !vc.lastDocument.menuShown);
    sent(vc,vc.lastDocument); [vc install];
    assert(vc.sends==1 && busy(vc));
    NSString *status=[vc valueForKey:@"handoffStatus"];
    assert([status containsString:@"已交给 TrollStore"] && ![status containsString:@"安装完成"]);
    [vc applicationBackground:nil]; [vc applicationActive:nil]; [vc refresh]; pump();
    assert(!busy(vc) && !overlaySuspended && vc.sends==1);
    puts("PASS: ready-only automatic direct handoff, duplicate prevention, transfer-not-install status, return restores overlay");

    UIDocumentInteractionController *old=vc.lastDocument; NSUInteger oldGeneration=generation(vc);
    [vc install]; assert(vc.sends==2 && busy(vc));
    sent(vc,old); [vc handoffTimedOut:oldGeneration document:old];
    assert(busy(vc) && overlaySuspended);
    [vc handoffTimedOut:generation(vc) document:vc.lastDocument];
    assert(!busy(vc) && !overlaySuspended && ![(UIButton *)[vc valueForKey:@"manual"] isHidden]);
    puts("PASS: stale transfer/timer ignored; missing callback exposes retry/export and restores overlay");

    vc.accepts=NO; [vc install];
    assert(!busy(vc) && !overlaySuspended && !vc.lastDocument.menuShown);
    assert(![(UIButton *)[vc valueForKey:@"manual"] isHidden]);
    [vc manualExport]; assert(busy(vc) && overlaySuspended && vc.lastDocument.menuShown);
    [(id<UIDocumentInteractionControllerDelegate>)vc documentInteractionControllerDidDismissOpenInMenu:vc.lastDocument];
    pump(); assert(!busy(vc) && !overlaySuspended);
    [vc manualExport];
    [(id<UIDocumentInteractionControllerDelegate>)vc documentInteractionControllerDidDismissOpenInMenu:vc.lastDocument];
    [(id<UIDocumentInteractionControllerDelegate>)vc documentInteractionController:vc.lastDocument willBeginSendingToApplication:@"com.opa334.TrollStore"];
    pump(); assert(busy(vc) && overlaySuspended);
    sent(vc,vc.lastDocument); [vc applicationBackground:nil]; [vc applicationActive:nil];
    assert(!busy(vc) && !overlaySuspended);
    puts("PASS: failure never opens a chooser automatically; explicit export handles cancellation and menu-dismiss/send ordering");

    vc=makeController(window,file); vc.model.fakePhase=MWUpdateReady; [vc refresh];
    [vc viewWillDisappear:NO]; pump(); assert(vc.sends==0);
    vc=makeController(window,file); vc.model.fakePhase=MWUpdateReady; [vc refresh];
    [vc cancel]; pump(); assert(vc.sends==0);
    assert([NSFileManager.defaultManager removeItemAtURL:file error:nil]);
    [vc install]; assert(vc.sends==0 && !busy(vc) && !overlaySuspended);
    puts("PASS: leaving/cancelling before queued dispatch and a disappeared package do not hand off");
    NSMethodSignature *signature=[UIDocumentInteractionController instanceMethodSignatureForSelector:NSSelectorFromString(@"_openDocumentWithApplication:")];
    NSLog(@"DIRECT_DOCUMENT_CAPABILITY present=%d return=%s arguments=%lu",signature!=nil,signature.methodReturnType ?: "absent",(unsigned long)signature.numberOfArguments);
}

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
- (void)setSearchInputSuspended:(BOOL)value { overlaySuspended=value; self.floatingWindow.hidden=value; }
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
    (void)rect; (void)animated; _menuShown=view.window && !view.window.hidden; return _menuShown;
}
@end
@interface MWUpdateTestController : MWUpdateController
@property(nonatomic,strong) MWUpdateTestModel *model;
@property(nonatomic,strong) MWUpdateTestDocument *lastDocument;
@property(nonatomic) NSUInteger sends;
@property(nonatomic) BOOL accepts;
@property(nonatomic) BOOL fakeMoving;
@end
@implementation MWUpdateTestController
- (BOOL)isMovingFromParentViewController { return _fakeMoving; }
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
static void testNavigationAndMissingFile(UIWindow *window,NSURL *file,void (^done)(void)) {
    MWUpdateTestController *leaving=makeController(window,file);
    leaving.model.fakePhase=MWUpdateReady; [leaving refresh]; [leaving viewWillDisappear:NO];
    dispatch_async(dispatch_get_main_queue(),^{
        assert(leaving.sends==0);
        MWUpdateTestController *cancelled=makeController(window,file);
        cancelled.model.fakePhase=MWUpdateReady; [cancelled refresh]; [cancelled cancel];
        dispatch_async(dispatch_get_main_queue(),^{
            assert(cancelled.sends==0);
            assert([NSFileManager.defaultManager removeItemAtURL:file error:nil]);
            [cancelled install]; assert(cancelled.sends==0 && !busy(cancelled) && !overlaySuspended);
            puts("PASS: leaving/cancelling before queued dispatch and a disappeared package do not hand off");
            NSMethodSignature *signature=[UIDocumentInteractionController instanceMethodSignatureForSelector:NSSelectorFromString(@"_openDocumentWithApplication:")];
            NSLog(@"DIRECT_DOCUMENT_CAPABILITY present=%d return=%s arguments=%lu",signature!=nil,signature.methodReturnType ?: "absent",(unsigned long)signature.numberOfArguments);
            done();
        });
    });
}
static void testInterruptedReturn(MWUpdateTestController *vc,UIWindow *window,NSURL *file,void (^done)(void)) {
    vc.accepts=YES; [vc install]; sent(vc,vc.lastDocument);
    // Returning from Control Center may produce active without background.
    [vc applicationActive:nil]; assert(!busy(vc) && !overlaySuspended);
    [vc install]; assert(busy(vc));
    vc.fakeMoving=YES; [vc viewWillDisappear:NO];
    vc.fakeMoving=NO; [vc viewDidAppear:NO];
    dispatch_async(dispatch_get_main_queue(),^{
        assert(!busy(vc) && !overlaySuspended);
        [vc install]; assert(busy(vc));
        [vc handoffTimedOut:generation(vc) document:vc.lastDocument];
        assert(!busy(vc));
        puts("PASS: activation without background and cancelled interactive navigation leave the page usable");
        testNavigationAndMissingFile(window,file,done);
    });
}
static void testManualFallback(MWUpdateTestController *vc,UIWindow *window,NSURL *file,void (^done)(void)) {
    vc.accepts=NO; [vc install];
    assert(!busy(vc) && !overlaySuspended && !vc.lastDocument.menuShown);
    assert(![(UIButton *)[vc valueForKey:@"manual"] isHidden]);
    MWFloatingHost.shared.floatingWindow=window;
    [vc manualExport]; assert(busy(vc) && !overlaySuspended && vc.lastDocument.menuShown && !window.hidden);
    [(id<UIDocumentInteractionControllerDelegate>)vc documentInteractionControllerDidDismissOpenInMenu:vc.lastDocument];
    dispatch_async(dispatch_get_main_queue(),^{
        assert(!busy(vc) && !overlaySuspended);
        [vc manualExport];
        [(id<UIDocumentInteractionControllerDelegate>)vc documentInteractionControllerDidDismissOpenInMenu:vc.lastDocument];
        [(id<UIDocumentInteractionControllerDelegate>)vc documentInteractionController:vc.lastDocument willBeginSendingToApplication:@"com.opa334.TrollStore"];
        dispatch_async(dispatch_get_main_queue(),^{
            assert(busy(vc) && overlaySuspended);
            sent(vc,vc.lastDocument); [vc applicationBackground:nil]; [vc applicationActive:nil];
            assert(!busy(vc) && !overlaySuspended);
            MWFloatingHost.shared.floatingWindow=nil;
            puts("PASS: explicit fallback keeps its floating presenter visible and handles cancellation and menu-dismiss/send ordering");
            testInterruptedReturn(vc,window,file,done);
        });
    });
}
static void testStaleAndTimeout(MWUpdateTestController *vc,UIWindow *window,NSURL *file,void (^done)(void)) {
    UIDocumentInteractionController *old=vc.lastDocument; NSUInteger oldGeneration=generation(vc);
    [vc install]; assert(vc.sends==2 && busy(vc));
    sent(vc,old); [vc handoffTimedOut:oldGeneration document:old];
    assert(busy(vc) && overlaySuspended);
    [vc handoffTimedOut:generation(vc) document:vc.lastDocument];
    assert(!busy(vc) && !overlaySuspended && ![(UIButton *)[vc valueForKey:@"manual"] isHidden]);
    puts("PASS: stale transfer/timer ignored; missing callback exposes retry/export and restores overlay");
    testManualFallback(vc,window,file,done);
}
void MWRunUpdateControllerTests(UIWindow *window,void (^done)(void)) {
    assert(UIApplication.sharedApplication.applicationState==UIApplicationStateActive);
    NSURL *file=[NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:@"controller-test.tipa"]];
    assert([[NSMutableData dataWithLength:2048] writeToURL:file atomically:YES]);
    MWUpdateTestController *vc=makeController(window,file);
    [vc install]; assert(vc.sends==0 && !busy(vc) && !overlaySuspended);
    vc.model.fakePhase=MWUpdateReady; [vc refresh];
    // Yield the main queue: nested NSRunLoop pumping cannot execute another
    // main-queue block while the current main-queue test block still runs.
    dispatch_async(dispatch_get_main_queue(),^{
        [vc install]; [vc install];
        assert(vc.sends==1 && busy(vc) && overlaySuspended && !vc.lastDocument.menuShown);
        sent(vc,vc.lastDocument); [vc install];
        assert(vc.sends==1 && busy(vc));
        NSString *status=[vc valueForKey:@"handoffStatus"];
        assert([status containsString:@"已交给 TrollStore"] && ![status containsString:@"安装完成"]);
        [vc applicationBackground:nil]; [vc applicationActive:nil]; [vc refresh];
        dispatch_async(dispatch_get_main_queue(),^{
            assert(!busy(vc) && !overlaySuspended && vc.sends==1);
            puts("PASS: ready-only automatic direct handoff, duplicate prevention, transfer-not-install status, return restores overlay");
            testStaleAndTimeout(vc,window,file,done);
        });
    });
}

// SPDX-License-Identifier: Apache-2.0
// Native simulator harness. Assertions prove state/lifecycle, not external
// screenshot or remote-conference exclusion by the simulator compositor.
#import <UIKit/UIKit.h>
#import "../Sources/Platform/MWFloatingCapturePrivacy.h"
#import "../Sources/Platform/OpusCaptureProtection.h"
#import "../Sources/UI/MWPreferences.h"
#import "../Sources/Platform/MWRootWindowAdapter.h"
#include <assert.h>
#include <stdio.h>
#include <stdlib.h>
extern void MWRunUpdateControllerTests(UIWindow *window,void (^done)(void));
void MWLog(NSString *event,NSDictionary *fields) { (void)event; (void)fields; }
void MWTrace(NSString *event,NSDictionary *fields) { (void)event; (void)fields; }
NSError *MWError(NSInteger code,NSString *message) { return [NSError errorWithDomain:@"CaptureTests" code:code userInfo:@{NSLocalizedDescriptionKey:message}]; }
@interface MWRootWindowAdapter (IntegrationTesting)
- (void)adoptRootView:(UIView *)root window:(UIWindow *)window;
@end

@interface MWTestCaptureLayer : CALayer
@property(nonatomic) unsigned int protectionBits;
@property(nonatomic) NSUInteger writes;
@property(nonatomic) BOOL refuses;
@end
@implementation MWTestCaptureLayer
- (unsigned int)disableUpdateMask { return _protectionBits; }
- (void)setDisableUpdateMask:(unsigned int)value { _writes++; if(!_refuses) _protectionBits=value; }
@end
@interface MWTestCaptureWindow : UIWindow
@end
@implementation MWTestCaptureWindow
+ (Class)layerClass { return MWTestCaptureLayer.class; }
@end
static MWTestCaptureLayer *layer(UIWindow *w) { return (MWTestCaptureLayer *)w.layer; }
static MWFloatingCapturePrivacy *privacy(BOOL (^state)(void),uint64_t mask) {
    return [[MWFloatingCapturePrivacy alloc] initWithLeaseFactory:^{return [[OpusCaptureLayerLease alloc] initWithMask:mask];}
        captureState:state];
}
static void testDefaults(void) {
    NSUserDefaults *defaults=NSUserDefaults.standardUserDefaults;
    [defaults removeObjectForKey:@"hideFloatingInCapture"];
    assert(MWPreferences.shared.hideFloatingInCapture);
    MWPreferences.shared.hideFloatingInCapture=NO;
    assert(![MWPreferences new].hideFloatingInCapture);
    MWPreferences.shared.hideFloatingInCapture=YES;
    assert([MWPreferences new].hideFloatingInCapture);
    [defaults removeObjectForKey:@"hideFloatingInCapture"];
    puts("PASS: floating-only setting defaults on and persists explicit off");
}
static void testOwnedTargets(void) {
    MWTestCaptureWindow *window=[MWTestCaptureWindow new],*root=[MWTestCaptureWindow new];
    MWTestCaptureWindow *ordinary=[MWTestCaptureWindow new],*meeting=[MWTestCaptureWindow new];
    layer(window).protectionBits=0x40; layer(root).protectionBits=2;
    __block BOOL captured=NO;
    MWFloatingCapturePrivacy *controller=privacy(^{return captured;},0x12);
    [controller updateWindow:window rootWindow:root enabled:YES];
    assert(controller.applied && !controller.suppressed);
    assert(layer(window).protectionBits==0x52 && layer(root).protectionBits==0x12);
    assert(layer(ordinary).writes==0 && layer(meeting).writes==0);
    captured=YES;
    [NSNotificationCenter.defaultCenter postNotificationName:UIScreenCapturedDidChangeNotification object:UIScreen.mainScreen];
    assert(controller.applied && !controller.suppressed);
    assert(window.alpha==1 && root.alpha==1); // applied metadata leaves local display usable
    UIViewController *modal=[UIViewController new]; window.rootViewController=modal;
    [modal.view addSubview:[UIButton buttonWithType:UIButtonTypeSystem]];
    [controller refresh]; assert(layer(window).writes==1);
    [controller updateWindow:window rootWindow:root enabled:NO];
    assert(!controller.applied && !controller.suppressed);
    assert(layer(window).protectionBits==0x40 && layer(root).protectionBits==2);
    assert(window.rootViewController==modal && modal.view.subviews.count==1);
    [controller invalidate];
    puts("PASS: exact floating/root targets, pre-capture application, modal ancestry, switch restoration and ordinary/meeting isolation");
}
static void testReplacementAndTeardown(void) {
    MWTestCaptureWindow *one=[MWTestCaptureWindow new],*two=[MWTestCaptureWindow new],*root1=[MWTestCaptureWindow new],*root2=[MWTestCaptureWindow new];
    MWFloatingCapturePrivacy *controller=privacy(^{return NO;},0x12);
    [controller updateWindow:one rootWindow:root1 enabled:YES];
    [controller updateWindow:two rootWindow:root2 enabled:YES];
    assert(layer(one).protectionBits==0 && layer(root1).protectionBits==0);
    assert(layer(two).protectionBits==0x12 && layer(root2).protectionBits==0x12);
    layer(two).protectionBits|=0x80;
    [controller invalidate]; [controller refresh];
    [controller updateWindow:one rootWindow:root1 enabled:YES];
    assert(layer(two).protectionBits==0x80 && layer(root2).protectionBits==0);
    assert(layer(one).protectionBits==0 && !controller.applied && !controller.suppressed);
    puts("PASS: root/window replacement, restore only owned bits, invalidation rejects callbacks");
}
static void testFallbackAndReset(void) {
    MWTestCaptureWindow *window=[MWTestCaptureWindow new],*root=[MWTestCaptureWindow new];
    __block BOOL captured=NO;
    MWFloatingCapturePrivacy *controller=privacy(^{return captured;},0);
    [controller updateWindow:window rootWindow:root enabled:YES];
    assert(!controller.applied && !controller.suppressed);
    captured=YES; [controller refresh]; assert(controller.suppressed);
    [controller updateWindow:window rootWindow:root enabled:NO]; assert(!controller.suppressed);
    [controller updateWindow:window rootWindow:root enabled:YES]; assert(controller.suppressed);
    captured=NO; [controller refresh]; assert(!controller.suppressed);
    [controller invalidate];
    captured=YES; controller=privacy(^{return captured;},0x12);
    layer(root).refuses=YES;
    [controller updateWindow:window rootWindow:root enabled:YES];
    for(int i=0;i<100;i++) [controller refresh];
    assert(controller.suppressed && !controller.applied && layer(root).writes==3);
    [controller updateWindow:window rootWindow:root enabled:NO];
    layer(root).refuses=NO;
    [controller updateWindow:window rootWindow:root enabled:YES];
    assert(!controller.suppressed && controller.applied);
    [controller updateWindow:window rootWindow:window enabled:YES]; assert(controller.applied);
    [controller invalidate]; assert(layer(window).protectionBits==0);
    puts("PASS: unavailable/refused masks, active capture fallback, stopped capture, preference retry and alias targets");
}
static void testRealUIKitCapability(void) {
    UIWindow *ordinary=[UIWindow new],*window=[UIWindow new],*root=[UIWindow new];
    UIViewController *vc=[UIViewController new]; window.rootViewController=vc;
    UIButton *button=[UIButton buttonWithType:UIButtonTypeSystem]; button.frame=CGRectMake(10,10,100,44); [vc.view addSubview:button];
    CALayer *before=window.layer; NSUInteger children=vc.view.subviews.count;
    MWFloatingCapturePrivacy *controller=[MWFloatingCapturePrivacy new];
    [controller updateWindow:window rootWindow:root enabled:YES];
    NSLog(@"CAPTURE_CAPABILITY %@ %@",OpusCaptureLayerLease.calibrationStatus,controller.diagnosticSnapshot);
    assert(window.layer==before && vc.view.subviews.count==children && ordinary.alpha==1);
    [controller updateWindow:window rootWindow:root enabled:NO];
    assert(!controller.applied && window.alpha==1);
    [controller invalidate];
    puts("PASS: actual UIKit capability probed without reparenting or a pixel-exclusion assertion");
}
static void testRootAdapterIntegration(void) {
    MWRootWindowAdapter *adapter=[MWRootWindowAdapter new];
    MWTestCaptureWindow *overlay=[MWTestCaptureWindow new],*root1=[MWTestCaptureWindow new],*root2=[MWTestCaptureWindow new];
    root1.layer.opacity=.85; root2.layer.opacity=.7;
    MWFloatingCapturePrivacy *controller=privacy(^{return YES;},0);
    __weak MWRootWindowAdapter *weakAdapter=adapter;
    __weak MWFloatingCapturePrivacy *weakController=controller;
    controller.changeHandler=^{weakAdapter.captureSuppressed=weakController.suppressed;};
    adapter.refreshHandler=^{[weakController updateWindow:overlay rootWindow:weakAdapter.rootWindow enabled:YES];};
    // Uses the same validated-target adoption method as binder attachment.
    adapter.overlayWindow=overlay;
    assert(adapter.captureSuppressed && !adapter.rootWindow);
    [adapter adoptRootView:root1 window:root1];
    assert(adapter.captureSuppressed && root1.layer.opacity==0);
    [controller updateWindow:overlay rootWindow:root1 enabled:NO];
    assert(!adapter.captureSuppressed && fabs(root1.layer.opacity-.85)<.001);
    [controller updateWindow:overlay rootWindow:root1 enabled:YES];
    [adapter adoptRootView:root2 window:root2]; // Same diagnostic status, new exact root.
    assert(adapter.captureSuppressed && root2.layer.opacity==0 && fabs(root1.layer.opacity-.85)<.001);
    [controller updateWindow:overlay rootWindow:root2 enabled:NO];
    assert(!adapter.captureSuppressed && fabs(root2.layer.opacity-.7)<.001);
    adapter.refreshHandler=nil; controller.changeHandler=nil;
    [adapter detach]; [controller invalidate];
    assert(root2.hidden && fabs(root2.layer.opacity-.7)<.001);
    puts("PASS: native root adapter suppression-before-attach, equivalent-status replacement and restored opacity");
}
@interface MWCaptureTestApp : UIResponder <UIApplicationDelegate>
@property(nonatomic,strong) UIWindow *window;
@property(nonatomic) BOOL started;
@end
@implementation MWCaptureTestApp
- (BOOL)application:(UIApplication *)app didFinishLaunchingWithOptions:(NSDictionary *)options {
    (void)app; (void)options;
    self.window=[[UIWindow alloc] initWithFrame:UIScreen.mainScreen.bounds];
    self.window.rootViewController=[UIViewController new]; [self.window makeKeyAndVisible];
    NSLog(@"HARNESS_LAUNCHED state=%ld",(long)app.applicationState);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,45*NSEC_PER_SEC),dispatch_get_main_queue(),^{
        NSLog(@"HARNESS_TIMEOUT started=%d state=%ld",self.started,(long)app.applicationState);
        fflush(stdout); exit(2);
    });
    return YES;
}
- (void)applicationDidBecomeActive:(UIApplication *)app {
    (void)app;
    if(self.started) return;
    self.started=YES;
    NSLog(@"HARNESS_ACTIVE");
    dispatch_async(dispatch_get_main_queue(),^{
        testDefaults(); testOwnedTargets(); testReplacementAndTeardown(); testFallbackAndReset(); testRealUIKitCapability(); testRootAdapterIntegration();
        MWRunUpdateControllerTests(self.window,^{
            NSString *file=[NSHomeDirectory() stringByAppendingPathComponent:@"Documents/capture-tests-passed.txt"];
            [@"PASS: 6 capture and 5 update-handoff UIKit groups; no real TrollStore installation or remote capture asserted\n" writeToFile:file atomically:YES encoding:NSUTF8StringEncoding error:nil];
            fflush(stdout); exit(0);
        });
    });
}
@end
int main(int argc,char **argv) { @autoreleasepool {
    setvbuf(stdout,NULL,_IONBF,0);
    return UIApplicationMain(argc,argv,nil,NSStringFromClass(MWCaptureTestApp.class));
} }

// SPDX-License-Identifier: Apache-2.0
#import "MWFloatingCapturePrivacy.h"
#import "OpusCaptureProtection.h"
#import "../Core/MWFloatingCapturePolicy.h"
#import "../Diagnostics/MWDiagnostics.h"

@implementation MWFloatingCaptureOpacityLease {
    __weak CALayer *_layer;
    float _previousOpacity;
    BOOL _acquired;
}
- (void)applyToLayer:(CALayer *)layer suppressed:(BOOL)suppressed {
    if(_layer!=layer) { [self restore]; _layer=layer; }
    if(!suppressed) { [self restore]; return; }
    if(!layer) return;
    if(!_acquired) { _previousOpacity=layer.opacity; _acquired=YES; }
    [CATransaction begin]; [CATransaction setDisableActions:YES];
    layer.opacity=0;
    [CATransaction commit];
}
- (void)restore {
    if(_acquired && _layer.opacity==0) {
        [CATransaction begin]; [CATransaction setDisableActions:YES];
        _layer.opacity=_previousOpacity;
        [CATransaction commit];
    }
    _layer=nil; _acquired=NO;
}
- (void)dealloc { [self restore]; }
@end

@implementation MWFloatingCapturePrivacy {
    __weak UIWindow *_window,*_root;
    OpusCaptureLayerLease *_windowLease,*_rootLease;
    OpusCaptureLayerLease *(^_factory)(void);
    BOOL (^_captureState)(void);
    BOOL _captured,_refreshing,_invalidated;
    NSDictionary *_lastSnapshot;
}
- (instancetype)init {
    return [self initWithLeaseFactory:^{return [OpusCaptureLayerLease new];} captureState:nil];
}
- (instancetype)initWithLeaseFactory:(OpusCaptureLayerLease *(^)(void))factory captureState:(BOOL (^)(void))captureState {
    if((self=[super init])) {
        _factory=[factory copy]; _captureState=[captureState copy];
        NSNotificationCenter *center=NSNotificationCenter.defaultCenter;
        for(NSString *name in @[UIScreenCapturedDidChangeNotification,UIApplicationDidBecomeActiveNotification,
            UISceneDidActivateNotification,UIWindowDidBecomeVisibleNotification])
            [center addObserver:self selector:@selector(changed:) name:name object:nil];
    }
    return self;
}
- (void)changed:(NSNotification *)notification {
    if([notification.name isEqual:UIWindowDidBecomeVisibleNotification] &&
       notification.object!=_window && notification.object!=_root) return;
    if(NSThread.isMainThread) [self refresh];
    else {
        __weak typeof(self) weakSelf=self;
        dispatch_async(dispatch_get_main_queue(),^{[weakSelf refresh];});
    }
}
- (void)updateWindow:(UIWindow *)window rootWindow:(UIWindow *)root enabled:(BOOL)enabled {
    NSAssert(NSThread.isMainThread,@"Floating privacy is main-thread owned");
    if(_invalidated) return;
    if(window!=_window) { [_windowLease restore]; _windowLease=nil; _window=window; }
    if(root!=_root) { [_rootLease restore]; _rootLease=nil; _root=root; }
    _enabled=enabled;
    [self refresh];
}
- (void)refresh {
    NSAssert(NSThread.isMainThread,@"Floating privacy is main-thread owned");
    if(_invalidated || _refreshing) return;
    _refreshing=YES;
    UIScreen *screen=_window.windowScene.screen ?: _window.screen ?: _root.windowScene.screen ?: _root.screen;
    _captured=_captureState ? _captureState() : screen.isCaptured;
    if(_enabled) {
        if(_window && !_windowLease) _windowLease=_factory();
        if(_root && _root!=_window && !_rootLease) _rootLease=_factory();
        [_windowLease applyToLayer:_window.layer];
        if(_root!=_window) [_rootLease applyToLayer:_root.layer];
    } else {
        [_windowLease restore]; [_rootLease restore];
        _windowLease=nil; _rootLease=nil;
    }
    BOOL windowProtected=_window && _windowLease.applied;
    BOOL rootProtected=_root && (_root==_window ? _windowLease.applied : _rootLease.applied);
    _applied=_enabled && windowProtected && rootProtected;
    _suppressed=MWFloatingCaptureShouldHide(_enabled,_captured,_window!=nil,windowProtected,_root!=nil,rootProtected);
    NSDictionary *snapshot=[self diagnosticSnapshot];
    BOOL changed=![_lastSnapshot isEqual:snapshot];
    _lastSnapshot=snapshot;
    _refreshing=NO;
    if(changed) {
        MWLog(@"overlay.capture_privacy",snapshot);
        if(self.changeHandler) self.changeHandler();
    }
}
- (NSDictionary *)diagnosticSnapshot {
    return @{@"enabled":@(_enabled),@"captured":@(_captured),@"suppressedLocally":@(_suppressed),
        @"windowPresent":@(_window!=nil),@"rootPresent":@(_root!=nil),@"applied":@(_applied),
        @"windowLease":_windowLease.status ?: @"inactive",@"rootLease":_root==_window ? @"same-as-window" : (_rootLease.status ?: @"inactive"),
        @"scope":@"owned_floating_window_and_binder_root",@"remoteVerified":@NO,@"screenshotVerified":@NO};
}
- (void)invalidate {
    if(_invalidated) return;
    _invalidated=YES; [NSNotificationCenter.defaultCenter removeObserver:self];
    [_windowLease restore]; [_rootLease restore]; _windowLease=nil; _rootLease=nil;
    _window=nil; _root=nil; _enabled=NO; _applied=NO; _suppressed=NO; self.changeHandler=nil;
}
- (void)dealloc { [self invalidate]; }
@end

// SPDX-License-Identifier: Apache-2.0
#import "MWDeviceOrientation.h"
#import "../Core/MWGuestPolicy.h"
#import "../Core/MWSceneGeometry.h"
#import "../Core/MWOrientationState.h"
#import "../Core/MWRuntimeTypes.h"
#import "../Diagnostics/MWDiagnostics.h"
#import "MWPrivate.h"
#import "MWRuntimeDiagnostics.h"
#import <objc/message.h>
#import <objc/runtime.h>
#include <string.h>
NSString *const MWDeviceOrientationDidChangeNotification=@"MWDeviceOrientationDidChange";
_Static_assert((int)UIInterfaceOrientationLandscapeRight==(int)UIDeviceOrientationLandscapeLeft,"UIKit landscape values");
_Static_assert((int)UIInterfaceOrientationLandscapeLeft==(int)UIDeviceOrientationLandscapeRight,"UIKit landscape values");
_Static_assert((int)UIInterfaceOrientationLandscapeRight==3 && (int)UIInterfaceOrientationLandscapeLeft==4,"Portable orientation values");
static BOOL MWOrientationMethod(Class cls,SEL selector,char result,const char *arguments) {
    Method method=cls ? class_getInstanceMethod(cls,selector) : NULL;
    if(!method || method_getNumberOfArguments(method)!=strlen(arguments)+2) return NO;
    char type[128]={0}; method_getReturnType(method,type,sizeof(type));
    if(!MWObjCTypeMatches(type,result)) return NO;
    for(unsigned i=0;arguments[i];i++) {
        method_getArgumentType(method,i+2,type,sizeof(type));
        if(!MWObjCTypeMatches(type,arguments[i])) return NO;
    }
    return YES;
}
@implementation MWDeviceOrientation {
    BOOL _started;
    MWOrientationState _state;
    id _systemObserver;
    NSUInteger _systemUpdates,_systemRejected;

}
- (UIInterfaceOrientation)orientation { return (UIInterfaceOrientation)_state.orientation; }
- (UIInterfaceOrientation)orientationForHost:(UIInterfaceOrientation)host floating:(BOOL)floating {
    return (UIInterfaceOrientation)MWWorkspaceOrientation(&_state,floating,(int)host);
}
- (void)start {
    if(_started) return;
    _started=YES;
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(changed:)
        name:UIDeviceOrientationDidChangeNotification object:UIDevice.currentDevice];
    [UIDevice.currentDevice beginGeneratingDeviceOrientationNotifications];
    [self changed:nil];
}
- (void)changed:(NSNotification *)notification {
    (void)notification;
    // Posture notifications may arrive under rotation lock. Never use them
    // to override the system's interface orientation.
}
- (void)receiveSystemOrientation:(id)value generation:(uint64_t)generation {
    if(!_state.active || _state.generation!=generation || !_systemObserver) return;
    NSInteger orientation=[value isKindOfClass:NSNumber.class] ? [value integerValue] : 0;
    if(orientation<1 || orientation>4) {
        if(_systemRejected++==0) MWLog(@"orientation.system_unavailable",@{@"reason":@"invalid_orientation"});
        return;
    }
    _systemUpdates++;
    if(!MWOrientationObserveSystem(&_state,generation,(int)orientation)) return;
    MWLog(@"orientation.system",@{@"interface":@(orientation),@"generation":@(generation),@"updates":@(_systemUpdates)});
    [NSNotificationCenter.defaultCenter postNotificationName:MWDeviceOrientationDidChangeNotification object:self];
}
- (void)startSystemObserver:(uint64_t)generation {
    MWLoadPrivateFrameworks();
    Class cls=NSClassFromString(@"FBSOrientationObserver");
    SEL handler=NSSelectorFromString(@"setHandler:"),invalidate=NSSelectorFromString(@"invalidate");
    if(!MWOrientationMethod(cls,@selector(init),'@',"") ||
       !MWOrientationMethod(cls,handler,'v',"@") || !MWOrientationMethod(cls,invalidate,'v',"")) {
        MWLog(@"orientation.system_unavailable",@{@"reason":@"observer_abi_unavailable"});
        return;
    }
    @try {
        _systemObserver=[[cls alloc] init];
        if(!_systemObserver) { MWLog(@"orientation.system_unavailable",@{@"reason":@"observer_init_failed"}); return; }
        __weak typeof(self) weakSelf=self;
        void (^callback)(id)=^(id update) {
            // The private observer does not promise our main queue. Validate the
            // value on that queue; teardown/resume invalidates queued callbacks.
            dispatch_async(dispatch_get_main_queue(),^{
                MWDeviceOrientation *owner=weakSelf;
                if(!owner || !owner->_state.active || owner->_state.generation!=generation) return;
                [owner receiveSystemOrientation:MWRuntimeIntegerValue(update,@"orientation") generation:generation];
            });
        };
        ((void(*)(id,SEL,id))objc_msgSend)(_systemObserver,handler,callback);
        MWLog(@"orientation.system_started",@{@"generation":@(generation)});
        [self receiveSystemOrientation:MWRuntimeIntegerValue(_systemObserver,@"activeInterfaceOrientation") generation:generation];
    } @catch(NSException *exception) {
        MWLog(@"orientation.system_unavailable",@{@"reason":@"observer_exception",@"exception":exception.name});
        [self stopSystemObserver];
    }
}
- (void)stopSystemObserver {
    id observer=_systemObserver; _systemObserver=nil;
    if(!observer) return;
    @try { ((void(*)(id,SEL,id))objc_msgSend)(observer,NSSelectorFromString(@"setHandler:"),nil); }
    @catch(NSException *exception) { (void)exception; }
    @try { ((void(*)(id,SEL))objc_msgSend)(observer,NSSelectorFromString(@"invalidate")); }
    @catch(NSException *exception) { (void)exception; }
    MWLog(@"orientation.system_stopped",@{});
}
- (void)setTrackingEnabled:(BOOL)enabled {
    if(_state.active==enabled) return;
    uint64_t generation=MWOrientationSetActive(&_state,enabled);
    [self stopSystemObserver];
    if(enabled) [self startSystemObserver:generation];
}
- (NSDictionary *)diagnosticSnapshot {
    return @{@"orientation":@(_state.orientation),@"trackingActive":@(_state.active),
        @"generation":@(_state.generation),@"systemUpdates":@(_systemUpdates),
        @"systemObserverPresent":@(_systemObserver!=nil),@"policy":@"system_interface_respects_rotation_lock",
        @"systemOrientation":@(_state.systemOrientation)};
}
- (void)stop {
    [self setTrackingEnabled:NO];
    if(!_started) return;
    _started=NO;
    [NSNotificationCenter.defaultCenter removeObserver:self name:UIDeviceOrientationDidChangeNotification object:UIDevice.currentDevice];
    [UIDevice.currentDevice endGeneratingDeviceOrientationNotifications];
}
- (void)dealloc { [self stop]; }
@end

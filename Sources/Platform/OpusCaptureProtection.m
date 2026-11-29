#import "OpusCaptureProtection.h"
#import <QuartzCore/QuartzCore.h>
#if !OPUS_PUBLIC_CAPTURE
#import <objc/runtime.h>
#import <objc/message.h>
#include <string.h>
#endif

#if !OPUS_PUBLIC_CAPTURE
static char OpusMaskABI(id layer) {
    if (!layer) return 0;
    SEL get = NSSelectorFromString(@"disableUpdateMask"), set = NSSelectorFromString(@"setDisableUpdateMask:");
    if (![layer respondsToSelector:get] || ![layer respondsToSelector:set]) return 0;
    Method reader = class_getInstanceMethod(object_getClass(layer), get);
    Method writer = class_getInstanceMethod(object_getClass(layer), set);
    if (!reader || !writer || method_getNumberOfArguments(reader) != 2 || method_getNumberOfArguments(writer) != 3) return 0;
    char result[24] = {0}, argument[24] = {0}, written[24] = {0};
    method_getReturnType(reader, result, sizeof(result));
    method_getReturnType(writer, written, sizeof(written));
    method_getArgumentType(writer, 2, argument, sizeof(argument));
    if (strcmp(written, "v") || strcmp(result, argument) || strlen(result) != 1) return 0;
    return strchr("IiQq", result[0]) ? result[0] : 0;
}
static uint64_t OpusReadMask(id layer, char abi) {
    SEL selector = NSSelectorFromString(@"disableUpdateMask");
    if (abi == 'I') return ((unsigned int(*)(id,SEL))objc_msgSend)(layer,selector);
    if (abi == 'i') return (uint32_t)((int(*)(id,SEL))objc_msgSend)(layer,selector);
    if (abi == 'Q') return ((unsigned long long(*)(id,SEL))objc_msgSend)(layer,selector);
    return (uint64_t)((long long(*)(id,SEL))objc_msgSend)(layer,selector);
}
static void OpusWriteMask(id layer, char abi, uint64_t value) {
    SEL selector = NSSelectorFromString(@"setDisableUpdateMask:");
    if (abi == 'I') ((void(*)(id,SEL,unsigned int))objc_msgSend)(layer,selector,(unsigned int)value);
    else if (abi == 'i') ((void(*)(id,SEL,int))objc_msgSend)(layer,selector,(int)value);
    else if (abi == 'Q') ((void(*)(id,SEL,unsigned long long))objc_msgSend)(layer,selector,value);
    else ((void(*)(id,SEL,long long))objc_msgSend)(layer,selector,(long long)value);
}
static void OpusCollectLayers(CALayer *layer, NSMutableArray<CALayer *> *layers, NSUInteger depth) {
    if (!layer || depth > 12 || layers.count >= 128) return;
    [layers addObject:layer];
    for (CALayer *child in layer.sublayers) OpusCollectLayers(child,layers,depth+1);
}
#endif

static uint64_t OpusProtectionMask;
static NSString *OpusCalibration = @"not-probed";

@implementation OpusCaptureLayerLease {
    __weak id _layer;
    uint64_t _mask, _added;
    NSUInteger _writes;
}
+ (uint64_t)calibratedMask {
    if (!NSThread.isMainThread) return 0;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
#if OPUS_PUBLIC_CAPTURE
        OpusCalibration = @"public-build/detection-only";
#else
        @try {
            // Observe this OS's secure-text transition without replacing a view's
            // layer, reparenting content, or assuming a private bit constant.
            UITextField *sample = [[UITextField alloc] initWithFrame:CGRectMake(0,0,160,40)];
            sample.text = @"capture probe";
            sample.secureTextEntry = YES; [sample layoutIfNeeded];
            NSMutableArray<CALayer *> *layers = [NSMutableArray array];
            OpusCollectLayers(sample.layer,layers,0);
            NSMapTable<CALayer *, NSNumber *> *secured = [NSMapTable strongToStrongObjectsMapTable];
            for (CALayer *layer in layers) {
                char abi = OpusMaskABI(layer);
                if (abi) [secured setObject:@(OpusReadMask(layer,abi)) forKey:layer];
            }
            sample.secureTextEntry = NO; [sample layoutIfNeeded];
            NSMapTable<CALayer *, NSNumber *> *plain = [NSMapTable strongToStrongObjectsMapTable];
            for (CALayer *layer in layers) {
                char abi = OpusMaskABI(layer);
                if (abi) [plain setObject:@(OpusReadMask(layer,abi)) forKey:layer];
            }
            sample.secureTextEntry = YES; [sample layoutIfNeeded];
            for (CALayer *layer in layers) {
                char abi = OpusMaskABI(layer);
                if (!abi || ![secured objectForKey:layer] || ![plain objectForKey:layer]) continue;
                uint64_t on = [[secured objectForKey:layer] unsignedLongLongValue];
                uint64_t off = [[plain objectForKey:layer] unsignedLongLongValue];
                uint64_t mask = on & ~off;
                if (mask && OpusReadMask(layer,abi) == on && (on ^ off) == mask) {
                    OpusProtectionMask = mask;
                    OpusCalibration = [NSString stringWithFormat:@"secure-text-derived mask=%llu abi=%c",mask,abi];
                    break;
                }
            }
            if (!OpusProtectionMask) OpusCalibration = @"secure-text-mask-unavailable";
        } @catch (NSException *exception) {
            (void)exception; OpusCalibration = @"secure-text-probe-exception";
        }
#endif
    });
    return OpusProtectionMask;
}
+ (NSString *)calibrationStatus { [self calibratedMask]; return OpusCalibration; }
- (instancetype)init { return [self initWithMask:OpusCaptureLayerLease.calibratedMask]; }
- (instancetype)initWithMask:(uint64_t)mask {
    if ((self=[super init])) { _mask=mask; _status=@"inactive"; }
    return self;
}
- (void)applyToLayer:(id)layer {
    if (!NSThread.isMainThread) return;
    if (layer != _layer) { [self restore]; _layer = layer; }
    _applied = NO;
#if OPUS_PUBLIC_CAPTURE
    (void)layer; _status = @"public-build/detection-only";
#else
    if (!_mask || !layer) { _status = @"protection-mask-unavailable"; return; }
    char abi = OpusMaskABI(layer);
    if (!abi || ((abi=='I' || abi=='i') && _mask > UINT32_MAX)) {
        _status = @"layer-api-unavailable-or-abi-mismatch"; return;
    }
    @try {
        uint64_t before = OpusReadMask(layer,abi);
        if ((before & _mask) != _mask) {
            if (_writes >= 3) { _status=@"layer-mask-reset-repeatedly"; return; }
            uint64_t added = _mask & ~before;
            _writes++;
            OpusWriteMask(layer,abi,before | _mask);
            // Remember only bits that actually stuck; refused writes own nothing.
            _added |= OpusReadMask(layer,abi) & added;
        }
        uint64_t value = OpusReadMask(layer,abi);
        _applied = (value & _mask) == _mask;
        _status = [NSString stringWithFormat:@"layer-mask %@ mask=%llu readback=%llu writes=%lu remote-unverified",
            _applied ? @"accepted" : @"refused",_mask,value,(unsigned long)_writes];
    } @catch (NSException *exception) { (void)exception; _status=@"layer-mask-exception"; }
#endif
}
- (void)restore {
    if (!NSThread.isMainThread) return;
#if !OPUS_PUBLIC_CAPTURE
    @try {
        char abi = OpusMaskABI(_layer);
        if (abi && _added) OpusWriteMask(_layer,abi,OpusReadMask(_layer,abi) & ~_added);
    } @catch (NSException *exception) { (void)exception; }
#endif
    _layer=nil; _added=0; _writes=0; _applied=NO; _status=@"inactive";
}
- (void)dealloc { [self restore]; }
@end

@implementation OpusCaptureViewGuard {
    __weak UIView *_view;
    OpusCaptureLayerLease *_lease;
    BOOL _invalidated, _fallbackInstalled, _heldInteraction, _heldAccessibility;
    float _previousOpacity;
    BOOL (^_captureState)(void);
}
- (instancetype)initWithView:(UIView *)view enabled:(BOOL)enabled {
    return [self initWithView:view enabled:enabled lease:[OpusCaptureLayerLease new] captureState:nil];
}
- (instancetype)initWithView:(UIView *)view enabled:(BOOL)enabled
                       lease:(OpusCaptureLayerLease *)lease captureState:(BOOL (^)(void))captureState {
    NSParameterAssert(view);
    if ((self=[super init])) {
        _view=view; _enabled=enabled;
        _lease=lease; _captureState=[captureState copy];
        NSNotificationCenter *center=NSNotificationCenter.defaultCenter;
        for (NSNotificationName name in @[UIScreenCapturedDidChangeNotification, UIApplicationDidBecomeActiveNotification,
                                         UISceneDidActivateNotification, UIWindowDidBecomeVisibleNotification]) {
            [center addObserver:self selector:@selector(changed:) name:name object:nil];
        }
        [self refresh];
    }
    return self;
}
- (void)setEnabled:(BOOL)enabled { _enabled=enabled; [self refresh]; }
- (void)setOnFallback:(dispatch_block_t)action {
    _onFallback=[action copy];
    if (_obscured) [self scheduleFallback];
}
- (void)scheduleFallback {
    if (!_onFallback) return;
    __weak typeof(self) weakSelf=self;
    dispatch_async(dispatch_get_main_queue(), ^{
        OpusCaptureViewGuard *owner=weakSelf;
        if (owner && owner.obscured && owner.onFallback) owner.onFallback();
    });
}
- (void)hideSurface {
    UIView *view=_view;
    if (!_fallbackInstalled) {
        _previousOpacity=view.layer.opacity;
        _heldInteraction=view.userInteractionEnabled;
        _heldAccessibility=!view.accessibilityElementsHidden;
        _fallbackInstalled=YES;
    }
    // A view inserted later can overtake a cover, but cannot draw through its own ancestor.
    [CATransaction begin]; [CATransaction setDisableActions:YES];
    view.layer.opacity=0;
    [CATransaction commit];
    view.userInteractionEnabled=NO;
    view.accessibilityElementsHidden=YES;
}
- (void)restoreSurface {
    if (!_fallbackInstalled) return;
    if (_view.layer.opacity==0) {
        [CATransaction begin]; [CATransaction setDisableActions:YES];
        _view.layer.opacity=_previousOpacity;
        [CATransaction commit];
    }
    if (_heldInteraction && !_view.userInteractionEnabled) _view.userInteractionEnabled=YES;
    if (_heldAccessibility && _view.accessibilityElementsHidden) _view.accessibilityElementsHidden=NO;
    _heldInteraction=NO; _heldAccessibility=NO; _fallbackInstalled=NO;
}
- (void)changed:(NSNotification *)note {
    if ([note.name isEqual:UIWindowDidBecomeVisibleNotification] && note.object != _view.window && note.object != _view) return;
    [self refresh];
}
- (BOOL)applied { return _lease.applied; }
- (void)refresh {
    NSAssert(NSThread.isMainThread, @"Capture privacy is main-thread only");
    if (_invalidated) return;
    UIView *view=_view;
    if (!view) { [self invalidate]; return; }
    UIScreen *screen=view.window.windowScene.screen ?: ([(id)view isKindOfClass:UIWindow.class] ? ((UIWindow *)view).windowScene.screen : nil);
    _captured=_captureState ? _captureState() : screen.isCaptured;
    if (_enabled) [_lease applyToLayer:view.layer]; else [_lease restore];
    BOOL wasObscured=_obscured;
    _obscured=_enabled && _captured && !_lease.applied;
    if (_obscured) {
        [self hideSurface];
        if (!wasObscured) [self scheduleFallback];
    } else { [self restoreSurface]; }
    _status=[NSString stringWithFormat:@"enabled=%d captured=%d obscured=%d %@ calibration=%@",
             _enabled,_captured,_obscured,_lease.status,OpusCaptureLayerLease.calibrationStatus];
}
- (void)invalidate {
    if (_invalidated) return;
    _invalidated=YES;
    [NSNotificationCenter.defaultCenter removeObserver:self];
    [self restoreSurface];
    [_lease restore]; _obscured=NO;
    _status=@"inactive";
}
- (void)dealloc { [self invalidate]; }
@end

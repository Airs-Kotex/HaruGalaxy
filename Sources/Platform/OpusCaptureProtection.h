#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

/// Runtime readback is not proof that a meeting's remote video omits the layer.
@interface OpusCaptureLayerLease : NSObject
@property(nonatomic, readonly) BOOL applied;
@property(nonatomic, copy, readonly) NSString *status;
+ (uint64_t)calibratedMask;
+ (NSString *)calibrationStatus;
- (instancetype)init;
/// Tests inject a mask and fake layer; production derives the mask from UIKit.
- (instancetype)initWithMask:(uint64_t)mask;
- (void)applyToLayer:(id)layer NS_SWIFT_NAME(apply(to:));
- (void)restore;
@end

/// One app-owned view, never the entire meeting application's window tree.
@interface OpusCaptureViewGuard : NSObject
@property(nonatomic) BOOL enabled;
@property(nonatomic, readonly) BOOL applied;
@property(nonatomic, readonly) BOOL captured;
@property(nonatomic, readonly) BOOL obscured;
@property(nonatomic, copy, readonly) NSString *status;
/// Set before first presentation. A guard in a separate host process defaults on.
- (instancetype)initWithView:(UIView *)view enabled:(BOOL)enabled NS_SWIFT_NAME(init(view:enabled:));
/// For a plugin panel: return focus to the host when only local redaction is available.
@property(nonatomic, copy, nullable) dispatch_block_t onFallback;
/// Dependency injection for unsupported-OS and capture transition tests.
- (instancetype)initWithView:(UIView *)view enabled:(BOOL)enabled
                       lease:(OpusCaptureLayerLease *)lease
                captureState:(nullable BOOL (^)(void))captureState;
- (void)refresh;
- (void)invalidate;
@end

NS_ASSUME_NONNULL_END

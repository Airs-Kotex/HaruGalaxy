// SPDX-License-Identifier: Apache-2.0
#import <UIKit/UIKit.h>
@class OpusCaptureLayerLease;
NS_ASSUME_NONNULL_BEGIN
/// Owns only temporary opacity added by local capture fallback. A desired
/// suppression may precede root attachment; replacement restores each root.
@interface MWFloatingCaptureOpacityLease : NSObject
- (void)applyToLayer:(nullable CALayer *)layer suppressed:(BOOL)suppressed;
- (void)restore;
@end
/// Only accepts the exact UIWindow and binder root supplied by MWFloatingHost.
/// Does not enumerate other windows or protect the ordinary application.
@interface MWFloatingCapturePrivacy : NSObject
@property(nonatomic,copy,nullable) dispatch_block_t changeHandler;
@property(nonatomic,readonly) BOOL suppressed;
@property(nonatomic,readonly) BOOL enabled;
@property(nonatomic,readonly) BOOL applied;
- (void)updateWindow:(nullable UIWindow *)window rootWindow:(nullable UIWindow *)root enabled:(BOOL)enabled;
- (void)refresh;
- (void)invalidate;
- (NSDictionary *)diagnosticSnapshot;
/// Test seams for actual UIKit lifecycle tests; no injected values in production.
- (instancetype)initWithLeaseFactory:(OpusCaptureLayerLease *(^)(void))factory captureState:(nullable BOOL (^)(void))captureState;
@end
NS_ASSUME_NONNULL_END

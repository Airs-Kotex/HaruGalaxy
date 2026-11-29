// SPDX-License-Identifier: Apache-2.0
#import <Foundation/Foundation.h>
typedef NS_ENUM(NSInteger,MWUpdatePhase) {
    MWUpdateIdle,MWUpdateChecking,MWUpdateCurrent,MWUpdateAvailable,
    MWUpdateDownloading,MWUpdateVerifying,MWUpdateReady,MWUpdateFailed
};
@interface MWAppUpdate : NSObject
@property(nonatomic,readonly) MWUpdatePhase phase;
@property(nonatomic,copy,readonly) NSString *statusText;
@property(nonatomic,copy,readonly) NSString *version;
@property(nonatomic,copy,readonly) NSString *releaseNotes;
@property(nonatomic,readonly) int64_t packageBytes;
@property(nonatomic,readonly) double progress;
@property(nonatomic,strong,readonly) NSURL *packageFile;
@property(nonatomic,copy) void (^changeHandler)(void);
- (void)check;
- (void)download;
- (void)cancel;
@end
FOUNDATION_EXPORT BOOL MWUpdateURLAllowed(NSURL *url);

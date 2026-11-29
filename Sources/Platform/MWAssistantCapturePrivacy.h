#import <UIKit/UIKit.h>
NS_ASSUME_NONNULL_BEGIN
/// Apply only to assistant-owned rows/windows, never a shared workspace canvas.
void MWRefreshAssistantCapturePrivacy(UIView *view, NSString * _Nullable bundle);
NSString *MWAssistantCapturePrivacyStatus(UIView *view);
@interface MWAssistantCaptureCell : UITableViewCell
@property(nonatomic, copy, nullable) NSString *representedBundle;
@end
NS_ASSUME_NONNULL_END

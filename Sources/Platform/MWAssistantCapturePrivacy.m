#import "MWAssistantCapturePrivacy.h"
#import "OpusCaptureProtection.h"
#import <objc/runtime.h>

static const void *MWCaptureGuardKey = &MWCaptureGuardKey;
void MWRefreshAssistantCapturePrivacy(UIView *view, NSString *bundle) {
    BOOL assistant=[bundle isEqualToString:@"com.saasau.interviewopus"] ||
                   [bundle isEqualToString:@"com.saasau.interviewopus.standard"];
    OpusCaptureViewGuard *guardValue=objc_getAssociatedObject(view,MWCaptureGuardKey);
    if (assistant) {
        if (!guardValue) {
            guardValue=[[OpusCaptureViewGuard alloc] initWithView:view enabled:YES];
            objc_setAssociatedObject(view,MWCaptureGuardKey,guardValue,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        [guardValue refresh];
    } else if (guardValue) {
        [guardValue invalidate];
        objc_setAssociatedObject(view,MWCaptureGuardKey,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
}
NSString *MWAssistantCapturePrivacyStatus(UIView *view) {
    OpusCaptureViewGuard *guardValue=objc_getAssociatedObject(view,MWCaptureGuardKey);
    return guardValue.status ?: @"not-an-assistant-surface";
}
@implementation MWAssistantCaptureCell
- (void)setRepresentedBundle:(NSString *)bundle {
    _representedBundle=[bundle copy]; MWRefreshAssistantCapturePrivacy(self,_representedBundle);
}
- (void)didMoveToWindow { [super didMoveToWindow]; MWRefreshAssistantCapturePrivacy(self,_representedBundle); }
- (void)prepareForReuse { [super prepareForReuse]; self.representedBundle=nil; }
@end

// SPDX-License-Identifier: Apache-2.0
#import "MWUpdateController.h"
#import "../Platform/MWAppUpdate.h"
#import "../Platform/MWFloatingHost.h"
@interface MWUpdateController () <UIDocumentInteractionControllerDelegate>
@end
@implementation MWUpdateController {
    MWAppUpdate *_updater;
    UILabel *_status,*_size;
    UIButton *_check,*_download,*_install,*_cancel;
    UIProgressView *_progress;
    UITextView *_notes;
    UIDocumentInteractionController *_document;
    BOOL _installOffered,_suspendedForInstall;
}
- (void)viewDidLoad {
    [super viewDidLoad]; self.title=@"应用更新"; self.view.backgroundColor=UIColor.systemBackgroundColor;
    UILabel *installed=[UILabel new]; installed.numberOfLines=0;
    installed.text=[NSString stringWithFormat:@"当前版本 %@ (%@)",NSBundle.mainBundle.infoDictionary[@"CFBundleShortVersionString"],NSBundle.mainBundle.infoDictionary[@"CFBundleVersion"]];
    _status=[UILabel new]; _status.numberOfLines=0; _status.font=[UIFont preferredFontForTextStyle:UIFontTextStyleHeadline];
    _size=[UILabel new]; _size.font=[UIFont preferredFontForTextStyle:UIFontTextStyleFootnote]; _size.textColor=UIColor.secondaryLabelColor;
    UILabel *hint=[UILabel new]; hint.numberOfLines=0; hint.font=[UIFont preferredFontForTextStyle:UIFontTextStyleFootnote]; hint.textColor=UIColor.secondaryLabelColor;
    hint.text=@"从项目 GitHub 正式发布获取更新。下载校验后，在“打开方式”中选择 TrollStore，并在 TrollStore 内确认覆盖安装。若列表没有 TrollStore，请检查其安装和注册状态。";
    _check=[self button:@"检查更新" action:@selector(check)];
    _download=[self button:@"下载更新" action:@selector(download)];
    _install=[self button:@"交给 TrollStore 安装" action:@selector(install)];
    _cancel=[self button:@"取消" action:@selector(cancel)];
    _progress=[UIProgressView new];
    _notes=[UITextView new]; _notes.editable=NO; _notes.font=[UIFont preferredFontForTextStyle:UIFontTextStyleBody];
    _notes.backgroundColor=UIColor.secondarySystemBackgroundColor; _notes.layer.cornerRadius=10;
    UIScrollView *scroll=[UIScrollView new]; scroll.translatesAutoresizingMaskIntoConstraints=NO; [self.view addSubview:scroll];
    UIStackView *stack=[[UIStackView alloc] initWithArrangedSubviews:@[installed,_status,_size,_progress,_check,_download,_install,_cancel,hint,_notes]];
    stack.axis=UILayoutConstraintAxisVertical; stack.spacing=12; stack.translatesAutoresizingMaskIntoConstraints=NO; [scroll addSubview:stack];
    [NSLayoutConstraint activateConstraints:@[
        [scroll.leadingAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.leadingAnchor],
        [scroll.trailingAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.trailingAnchor],
        [scroll.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor],
        [scroll.bottomAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.bottomAnchor],
        [stack.leadingAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.leadingAnchor constant:20],
        [stack.trailingAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.trailingAnchor constant:-20],
        [stack.widthAnchor constraintEqualToAnchor:scroll.frameLayoutGuide.widthAnchor constant:-40],
        [stack.topAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.topAnchor constant:16],
        [stack.bottomAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.bottomAnchor constant:-16],
        [_notes.heightAnchor constraintEqualToConstant:220]
    ]];
    _updater=[MWAppUpdate new]; __weak typeof(self) weakSelf=self;
    _updater.changeHandler=^{[weakSelf refresh];};
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(applicationActive:) name:UIApplicationDidBecomeActiveNotification object:nil];
    [self refresh];
}
- (UIButton *)button:(NSString *)title action:(SEL)action {
    UIButton *button=[UIButton buttonWithType:UIButtonTypeSystem]; [button setTitle:title forState:UIControlStateNormal];
    [button addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    NSLayoutConstraint *height=[button.heightAnchor constraintEqualToConstant:44]; height.priority=999; height.active=YES;
    return button;
}
- (void)check { _installOffered=NO; [_updater check]; }
- (void)download { _installOffered=NO; [_updater download]; }
- (void)cancel { [_updater cancel]; }
- (void)refresh {
    MWUpdatePhase phase=_updater.phase;
    BOOL busy=phase==MWUpdateChecking || phase==MWUpdateDownloading || phase==MWUpdateVerifying;
    _status.text=_updater.statusText; _notes.text=_updater.releaseNotes;
    _size.text=_updater.packageBytes ? [NSByteCountFormatter stringFromByteCount:_updater.packageBytes countStyle:NSByteCountFormatterCountStyleFile] : @"";
    _size.hidden=!_updater.packageBytes;
    _progress.hidden=phase!=MWUpdateDownloading && phase!=MWUpdateVerifying; _progress.progress=_updater.progress;
    _check.hidden=busy; _download.hidden=phase!=MWUpdateAvailable;
    _install.hidden=phase!=MWUpdateReady; _cancel.hidden=!busy;
    if(phase==MWUpdateReady && !_installOffered && self.view.window && !self.view.window.hidden) {
        _installOffered=YES;
        dispatch_async(dispatch_get_main_queue(),^{if(self->_updater.phase==MWUpdateReady && self.view.window) [self install];});
    }
}
- (void)install {
    NSURL *file=_updater.packageFile;
    if(!file || !self.view.window || ![NSFileManager.defaultManager fileExistsAtPath:file.path]) return;
    [self.view layoutIfNeeded];
    _document=[UIDocumentInteractionController interactionControllerWithURL:file];
    _document.delegate=self; _document.UTI=@"com.apple.itunes.ipa";
    if(![_document presentOpenInMenuFromRect:_install.bounds inView:_install animated:YES])
        _status.text=@"系统未提供打开方式，请确认 TrollStore 已安装并注册为可用应用。";
}
- (void)restoreOverlay {
    if(!_suspendedForInstall) return;
    _suspendedForInstall=NO; [MWFloatingHost.shared setSearchInputSuspended:NO];
}
- (void)applicationActive:(NSNotification *)notification { (void)notification; [self restoreOverlay]; }
- (void)documentInteractionController:(UIDocumentInteractionController *)controller willBeginSendingToApplication:(NSString *)application {
    (void)controller; (void)application;
    if(MWFloatingHost.shared.enabled) { _suspendedForInstall=YES; [MWFloatingHost.shared setSearchInputSuspended:YES]; }
}
- (void)documentInteractionController:(UIDocumentInteractionController *)controller didEndSendingToApplication:(NSString *)application {
    (void)controller; (void)application;
    _status.text=@"安装包已交给所选应用，请在 TrollStore 完成安装。";
    __weak typeof(self) weakSelf=self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,2*NSEC_PER_SEC),dispatch_get_main_queue(),^{
        if(UIApplication.sharedApplication.applicationState==UIApplicationStateActive) [weakSelf restoreOverlay];
    });
}
- (void)viewDidAppear:(BOOL)animated { [super viewDidAppear:animated]; [self refresh]; }
- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    if(self.isMovingFromParentViewController || self.isBeingDismissed || self.navigationController.isBeingDismissed) [_updater cancel];
}
- (void)dealloc { [NSNotificationCenter.defaultCenter removeObserver:self]; _updater.changeHandler=nil; [_updater cancel]; _document.delegate=nil; }
@end

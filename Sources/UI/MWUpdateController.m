// SPDX-License-Identifier: Apache-2.0
#import "MWUpdateController.h"
#import "../Platform/MWAppUpdate.h"
#import "../Platform/MWFloatingHost.h"
#import "../Platform/MWTrollStoreHandoff.h"
#import "../Diagnostics/MWDiagnostics.h"
@interface MWUpdateController () <UIDocumentInteractionControllerDelegate>
@end
@implementation MWUpdateController {
    MWAppUpdate *_updater;
    UILabel *_status,*_size;
    UIButton *_check,*_download,*_install,*_cancel,*_manual;
    UIProgressView *_progress;
    UITextView *_notes;
    UIDocumentInteractionController *_document;
    BOOL _installOffered,_suspendedForInstall,_installBusy,_documentSending,_handoffDelivered,_leftForInstall,_pageVisible,_manualAvailable;
    NSUInteger _generation;
    NSString *_handoffStatus;
}
- (void)viewDidLoad {
    [super viewDidLoad]; self.title=@"应用更新"; self.view.backgroundColor=UIColor.systemBackgroundColor;
    UILabel *installed=[UILabel new]; installed.numberOfLines=0;
    installed.text=[NSString stringWithFormat:@"当前版本 %@ (%@)",NSBundle.mainBundle.infoDictionary[@"CFBundleShortVersionString"],NSBundle.mainBundle.infoDictionary[@"CFBundleVersion"]];
    _status=[UILabel new]; _status.numberOfLines=0; _status.font=[UIFont preferredFontForTextStyle:UIFontTextStyleHeadline];
    _size=[UILabel new]; _size.font=[UIFont preferredFontForTextStyle:UIFontTextStyleFootnote]; _size.textColor=UIColor.secondaryLabelColor;
    UILabel *hint=[UILabel new]; hint.numberOfLines=0; hint.font=[UIFont preferredFontForTextStyle:UIFontTextStyleFootnote]; hint.textColor=UIColor.secondaryLabelColor;
    hint.text=@"下载并校验后会直接交给 TrollStore。想省去安装确认，可在 TrollStore → Settings → Show Install Confirmation Alert 选择 Only on Remote URL Installs（仅远程 URL 安装时确认）；此处发送的是本地包。安装失败等提示仍由 TrollStore 处理。";
    _check=[self button:@"检查更新" action:@selector(check)];
    _download=[self button:@"下载更新" action:@selector(download)];
    _install=[self button:@"交给 TrollStore 安装" action:@selector(install)];
    _manual=[self button:@"手动导出安装包" action:@selector(manualExport)];
    _cancel=[self button:@"取消" action:@selector(cancel)];
    _progress=[UIProgressView new];
    _notes=[UITextView new]; _notes.editable=NO; _notes.font=[UIFont preferredFontForTextStyle:UIFontTextStyleBody];
    _notes.backgroundColor=UIColor.secondarySystemBackgroundColor; _notes.layer.cornerRadius=10;
    UIScrollView *scroll=[UIScrollView new]; scroll.translatesAutoresizingMaskIntoConstraints=NO; [self.view addSubview:scroll];
    UIStackView *stack=[[UIStackView alloc] initWithArrangedSubviews:@[installed,_status,_size,_progress,_check,_download,_install,_manual,_cancel,hint,_notes]];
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
    _updater=[self newUpdater]; __weak typeof(self) weakSelf=self;
    _updater.changeHandler=^{[weakSelf refresh];};
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(applicationActive:) name:UIApplicationDidBecomeActiveNotification object:nil];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(applicationBackground:) name:UIApplicationDidEnterBackgroundNotification object:nil];
    [self check];
}
- (UIButton *)button:(NSString *)title action:(SEL)action {
    UIButton *button=[UIButton buttonWithType:UIButtonTypeSystem]; [button setTitle:title forState:UIControlStateNormal];
    [button addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    NSLayoutConstraint *height=[button.heightAnchor constraintEqualToConstant:44]; height.priority=999; height.active=YES;
    return button;
}
- (MWAppUpdate *)newUpdater { return [MWAppUpdate new]; }
- (UIDocumentInteractionController *)documentForURL:(NSURL *)url { return [UIDocumentInteractionController interactionControllerWithURL:url]; }
- (BOOL)sendDocument:(UIDocumentInteractionController *)document error:(NSError **)error {
    return MWSendUpdateDocumentToTrollStore(document,error);
}
- (void)resetHandoff {
    _generation++; _handoffStatus=nil; _manualAvailable=NO; _installOffered=NO;
    _document.delegate=nil; _document=nil; _documentSending=NO; _leftForInstall=NO;
}
- (void)check { if(_installBusy) return; [self resetHandoff]; [_updater check]; }
- (void)download { if(_installBusy) return; [self resetHandoff]; [_updater download]; }
- (void)cancel { _generation++; _installOffered=YES; [_updater cancel]; }
- (void)refresh {
    MWUpdatePhase phase=_updater.phase;
    BOOL busy=phase==MWUpdateChecking || phase==MWUpdateDownloading || phase==MWUpdateVerifying;
    _status.text=_handoffStatus ?: _updater.statusText; _notes.text=_updater.releaseNotes;
    _size.text=_updater.packageBytes ? [NSByteCountFormatter stringFromByteCount:_updater.packageBytes countStyle:NSByteCountFormatterCountStyleFile] : @"";
    _size.hidden=!_updater.packageBytes;
    _progress.hidden=phase!=MWUpdateDownloading && phase!=MWUpdateVerifying; _progress.progress=_updater.progress;
    _check.hidden=busy; _download.hidden=phase!=MWUpdateAvailable;
    _install.hidden=phase!=MWUpdateReady; _cancel.hidden=!busy;
    _manual.hidden=phase!=MWUpdateReady || !_manualAvailable;
    _check.enabled=_download.enabled=_install.enabled=_manual.enabled=!_installBusy;
    if(phase==MWUpdateReady && !_installOffered && _pageVisible && self.view.window && !self.view.window.hidden) {
        _installOffered=YES;
        NSUInteger generation=_generation;
        dispatch_async(dispatch_get_main_queue(),^{
            if(generation==self->_generation && self->_updater.phase==MWUpdateReady && self->_pageVisible && self.view.window) [self install];
        });
    }
}
- (BOOL)prepareDocument {
    if(_installBusy || _updater.phase!=MWUpdateReady || !_pageVisible || !self.view.window) return NO;
    NSURL *file=_updater.packageFile;
    _installOffered=YES;
    if(!file || ![NSFileManager.defaultManager fileExistsAtPath:file.path]) {
        _handoffStatus=@"安装包已不可用，请重新检查并下载更新。"; [self refresh]; return NO;
    }
    _generation++; _document.delegate=nil;
    _document=[self documentForURL:file]; _document.delegate=self; _document.UTI=@"com.apple.itunes.ipa";
    _installBusy=YES; _documentSending=NO; _handoffDelivered=NO; _leftForInstall=NO;
    return YES;
}
- (void)suspendOverlay {
    if(!_suspendedForInstall && MWFloatingHost.shared.enabled) {
        _suspendedForInstall=YES; [MWFloatingHost.shared setSearchInputSuspended:YES];
    }
}
- (void)handoffTimedOut:(NSUInteger)generation document:(UIDocumentInteractionController *)document {
    if(generation!=_generation || document!=_document || !_installBusy || _handoffDelivered) return;
    _installBusy=NO; _manualAvailable=YES;
    _handoffStatus=@"未收到文件交接完成的回执。如 TrollStore 没有打开，可重试或手动导出。";
    if(UIApplication.sharedApplication.applicationState==UIApplicationStateActive) [self restoreOverlay];
    [self refresh];
    MWLog(@"update.install.timeout",@{@"leftApplication":@(_leftForInstall)});
}
- (void)armHandoffTimeout {
    NSUInteger generation=_generation;
    // Keep the document alive even if its page is dismissed during UIKit's copy.
    UIDocumentInteractionController *document=_document;
    __weak typeof(self) weakSelf=self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,15*NSEC_PER_SEC),dispatch_get_main_queue(),^{
        [weakSelf handoffTimedOut:generation document:document];
    });
}
- (void)install {
    if(![self prepareDocument]) return;
    _documentSending=YES; _handoffStatus=@"正在将安装包直接交给 TrollStore…";
    [self suspendOverlay]; [self refresh]; [self armHandoffTimeout];
    NSError *error=nil;
    BOOL requested=[self sendDocument:_document error:&error];
    if(!requested) {
        _installBusy=NO; _documentSending=NO; _manualAvailable=YES;
        _handoffStatus=error.localizedDescription ?: @"无法直接打开 TrollStore，可重试或手动导出。";
        [self restoreOverlay]; [self refresh];
    }
    MWLog(@"update.install.dispatch",@{@"requested":@(requested),@"errorCode":@(error.code)});
}
- (void)manualExport {
    if(![self prepareDocument]) return;
    [self.view layoutIfNeeded];
    // Settings can itself live in the floating window. Keep the chooser's
    // presenting window visible; suspend only once UIKit starts transferring.
    _handoffStatus=@"请在打开方式中选择 TrollStore。"; [self refresh];
    if(![_document presentOpenInMenuFromRect:_manual.bounds inView:_manual animated:YES]) {
        _installBusy=NO; _handoffStatus=@"系统未提供打开方式，请确认 TrollStore 已安装并注册为可用应用。";
        [self restoreOverlay]; [self refresh];
    }
}
- (void)restoreOverlay {
    if(!_suspendedForInstall) return;
    _suspendedForInstall=NO; [MWFloatingHost.shared setSearchInputSuspended:NO];
}
- (void)applicationBackground:(NSNotification *)notification {
    (void)notification;
    if(_installBusy || _suspendedForInstall) _leftForInstall=YES;
}
- (void)applicationActive:(NSNotification *)notification {
    (void)notification;
    if(_leftForInstall || (_installBusy && _handoffDelivered)) {
        BOOL returned=_leftForInstall;
        _leftForInstall=NO; _installBusy=NO; _generation++;
        _document.delegate=nil;
        if(returned) _handoffStatus=@"已返回初春星河；若尚未完成安装，可重试或手动导出。";
        _manualAvailable=YES; [self refresh];
        MWLog(@"update.install.returned",@{});
    }
    [self restoreOverlay];
}
- (void)documentInteractionController:(UIDocumentInteractionController *)controller willBeginSendingToApplication:(NSString *)application {
    if(controller!=_document || !_installBusy || _handoffDelivered) return;
    _documentSending=YES; [self suspendOverlay]; [self armHandoffTimeout];
    MWLog(@"update.install.sending",@{@"trollStore":[NSNumber numberWithBool:[application isEqual:@"com.opa334.TrollStore"]]});
}
- (void)documentInteractionController:(UIDocumentInteractionController *)controller didEndSendingToApplication:(NSString *)application {
    if(controller!=_document || !_installBusy || _handoffDelivered) return;
    _handoffDelivered=YES;
    _handoffStatus=[application isEqual:@"com.opa334.TrollStore"] ?
        @"安装包已交给 TrollStore。它会按安装确认设置继续处理。" : @"安装包已交给所选应用。";
    [self refresh]; MWLog(@"update.install.sent",@{@"trollStore":@([application isEqual:@"com.opa334.TrollStore"])});
    __weak typeof(self) weakSelf=self;
    NSUInteger generation=_generation;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,2*NSEC_PER_SEC),dispatch_get_main_queue(),^{
        MWUpdateController *strongSelf=weakSelf;
        if(strongSelf && generation==strongSelf->_generation && UIApplication.sharedApplication.applicationState==UIApplicationStateActive) {
            strongSelf->_installBusy=NO; [strongSelf restoreOverlay]; [strongSelf refresh];
        }
    });
}
- (void)documentInteractionControllerDidDismissOpenInMenu:(UIDocumentInteractionController *)controller {
    // UIKit may send willBeginSending in the same menu-dismissal turn.
    NSUInteger generation=_generation;
    dispatch_async(dispatch_get_main_queue(),^{
        if(generation!=self->_generation || controller!=self->_document || self->_documentSending) return;
        self->_installBusy=NO; self->_handoffStatus=@"已取消选择，可重新交给 TrollStore。";
        [self restoreOverlay]; [self refresh];
    });
}
- (void)viewDidAppear:(BOOL)animated { [super viewDidAppear:animated]; _pageVisible=YES; [self refresh]; }
- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated]; _pageVisible=NO;
    // Invalidate an automatic handoff queued just before navigation.
    if(!_installBusy) _generation++;
    if(self.isMovingFromParentViewController || self.isBeingDismissed || self.navigationController.isBeingDismissed) {
        _generation++; _document.delegate=nil;
        // An interactive pop may be cancelled. Do not leave a returning page
        // busy after invalidating every callback that could release it.
        if(_installBusy) {
            _installBusy=NO; _documentSending=NO; _leftForInstall=NO; _manualAvailable=YES;
            _handoffStatus=@"已停止等待交接回执；如尚未安装，可重试或手动导出。";
        }
        [self restoreOverlay]; [_updater cancel];
    }
}
- (void)dealloc {
    [NSNotificationCenter.defaultCenter removeObserver:self]; _updater.changeHandler=nil; [_updater cancel];
    _document.delegate=nil;
    if(_suspendedForInstall) [MWFloatingHost.shared setSearchInputSuspended:NO];
}
@end

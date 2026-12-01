#import "DY1201Core.h"
#import <QuartzCore/QuartzCore.h>

@interface DY1201ToastCapsule : UIView
@property(nonatomic, strong) UILabel *label;
@property(nonatomic, strong) UIActivityIndicatorView *spinner;
@property(nonatomic, strong) UIView *statusView;
@property(nonatomic, strong) CAShapeLayer *check;
@property(nonatomic) NSUInteger generation;
@property(nonatomic, copy) NSString *activityToken;
@property(nonatomic, copy) NSString *progressToken;
@property(nonatomic, copy) dispatch_block_t stopAction;
@property(nonatomic, strong) UIButton *stopButton;
@property(nonatomic) BOOL progressFinished;
@property(nonatomic, strong) NSArray<CAShapeLayer *> *speedMarks;
@property(nonatomic) CFTimeInterval lastAnnouncement;
- (void)setSpeedActivity:(BOOL)active;
- (void)stopProgress;
@end
@implementation DY1201ToastCapsule
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.translatesAutoresizingMaskIntoConstraints = NO; self.userInteractionEnabled = NO;
        self.accessibilityIdentifier = @"DY1201.Toast";
        self.backgroundColor = [UIColor colorWithWhite:.08 alpha:.94]; self.layer.cornerRadius = 16;
        self.layer.cornerCurve = kCACornerCurveContinuous;
        self.layer.shadowColor = UIColor.blackColor.CGColor; self.layer.shadowOpacity = .12;
        self.layer.shadowRadius = 7; self.layer.shadowOffset = CGSizeMake(0, 3);
        _label = [UILabel new]; _label.textColor = UIColor.whiteColor; _label.numberOfLines = 2;
        _label.textAlignment = NSTextAlignmentCenter; _label.lineBreakMode = NSLineBreakByTruncatingTail;
        _label.font = [[UIFontMetrics metricsForTextStyle:UIFontTextStyleCaption1] scaledFontForFont:[UIFont monospacedDigitSystemFontOfSize:13 weight:UIFontWeightMedium] maximumPointSize:17];
        _label.adjustsFontForContentSizeCategory = YES;
        _statusView = [UIView new]; _statusView.translatesAutoresizingMaskIntoConstraints = NO;
        NSLayoutConstraint *statusWidth = [_statusView.widthAnchor constraintEqualToConstant:16];
        statusWidth.priority = UILayoutPriorityDefaultHigh; statusWidth.active = YES;
        [_statusView.heightAnchor constraintEqualToConstant:16].active = YES;
        _spinner = [[UIActivityIndicatorView alloc] initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];
        _spinner.color = UIColor.whiteColor; _spinner.transform = CGAffineTransformMakeScale(.8, .8);
        _spinner.center = CGPointMake(8, 8); [_statusView addSubview:_spinner];
        UIBezierPath *path = [UIBezierPath bezierPath]; [path moveToPoint:CGPointMake(2, 8)];
        [path addLineToPoint:CGPointMake(6, 12)]; [path addLineToPoint:CGPointMake(14, 4)];
        _check = [CAShapeLayer layer]; _check.path = path.CGPath; _check.strokeColor = [UIColor colorWithRed:.4 green:.91 blue:.72 alpha:1].CGColor;
        _check.fillColor = UIColor.clearColor.CGColor; _check.lineWidth = 2;
        _check.lineCap = kCALineCapRound; _check.lineJoin = kCALineJoinRound; _check.hidden = YES;
        [_statusView.layer addSublayer:_check];
        _stopButton = [UIButton buttonWithType:UIButtonTypeSystem];
        [_stopButton setTitle:@"停止" forState:UIControlStateNormal];
        _stopButton.titleLabel.font = [UIFont systemFontOfSize:12 weight:UIFontWeightSemibold];
        _stopButton.tintColor = UIColor.whiteColor; _stopButton.hidden = YES;
        _stopButton.accessibilityLabel = @"停止当前清理";
        [_stopButton setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
        [_stopButton setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
        NSLayoutConstraint *stopWidth = [_stopButton.widthAnchor constraintGreaterThanOrEqualToConstant:36];
        stopWidth.priority = UILayoutPriorityDefaultHigh; stopWidth.active = YES;
        [_stopButton.heightAnchor constraintGreaterThanOrEqualToConstant:28].active = YES;
        [_stopButton addTarget:self action:@selector(stopProgress) forControlEvents:UIControlEventTouchUpInside];
        UIStackView *content = [[UIStackView alloc] initWithArrangedSubviews:@[_statusView, _label, _stopButton]];
        content.spacing = 7; content.alignment = UIStackViewAlignmentCenter; content.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:content];
        [NSLayoutConstraint activateConstraints:@[[content.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:12],
            [content.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-12],
            [content.topAnchor constraintEqualToAnchor:self.topAnchor constant:8],
            [content.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:-8]]];
    } return self;
}
- (void)stopProgress {
    dispatch_block_t action = self.stopAction;
    if (!action || self.progressFinished) return;
    self.stopAction = nil; self.stopButton.enabled = NO;
    action();
}
- (void)setSpeedActivity:(BOOL)active {
    if (active && !self.speedMarks) {
        NSMutableArray *marks = [NSMutableArray new];
        for (NSUInteger i = 0; i < 2; i++) {
            CGFloat x = 2 + i * 7;
            UIBezierPath *path = [UIBezierPath bezierPath];
            [path moveToPoint:CGPointMake(x,4)]; [path addLineToPoint:CGPointMake(x+4,8)]; [path addLineToPoint:CGPointMake(x,12)];
            CAShapeLayer *mark = [CAShapeLayer layer]; mark.path = path.CGPath;
            mark.fillColor = UIColor.clearColor.CGColor; mark.strokeColor = UIColor.whiteColor.CGColor;
            mark.lineWidth = 1.8; mark.lineCap = kCALineCapRound; mark.lineJoin = kCALineJoinRound;
            [self.statusView.layer addSublayer:mark]; [marks addObject:mark];
        }
        self.speedMarks = marks;
    }
    [self.speedMarks enumerateObjectsUsingBlock:^(CAShapeLayer *mark, NSUInteger index, BOOL *stop) {
        mark.hidden = !active;
        if (!active || UIAccessibilityIsReduceMotionEnabled()) { [mark removeAllAnimations]; return; }
        if ([mark animationForKey:@"speed"]) return;
        CABasicAnimation *pulse = [CABasicAnimation animationWithKeyPath:@"opacity"];
        pulse.fromValue = @.3; pulse.toValue = @1; pulse.duration = .42; pulse.autoreverses = YES;
        pulse.repeatCount = HUGE_VALF; pulse.beginTime = CACurrentMediaTime() + index * .14;
        pulse.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
        [mark addAnimation:pulse forKey:@"speed"];
    }];
}
@end

// 所有通道（含播放）共用这个相对安全区的位置。
// 只有进行中的进度胶囊接收触摸；窗口其余部分穿透。
@interface DY1201ToastOverlay : UIView
@property(nonatomic, strong) UIStackView *stack;
@property(nonatomic, strong) NSLayoutConstraint *topConstraint;
@end
@implementation DY1201ToastOverlay
- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        self.userInteractionEnabled = YES;
        _stack = [UIStackView new]; _stack.axis = UILayoutConstraintAxisVertical;
        _stack.alignment = UIStackViewAlignmentCenter; _stack.spacing = 6;
        _stack.userInteractionEnabled = YES; _stack.translatesAutoresizingMaskIntoConstraints = NO;
        [self addSubview:_stack];
        _topConstraint = [_stack.topAnchor constraintEqualToAnchor:self.safeAreaLayoutGuide.topAnchor constant:28];
        [NSLayoutConstraint activateConstraints:@[
            [_stack.centerXAnchor constraintEqualToAnchor:self.safeAreaLayoutGuide.centerXAnchor],
            _topConstraint,
            [_stack.widthAnchor constraintEqualToAnchor:self.safeAreaLayoutGuide.widthAnchor constant:-32]]];
    }
    return self;
}
- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    UIView *hit = [super hitTest:point withEvent:event];
    for (UIView *view = hit; view && view != self; view = view.superview) {
        if ([view isKindOfClass:DY1201ToastCapsule.class]) {
            DY1201ToastCapsule *card = (DY1201ToastCapsule *)view;
            return card.stopAction && !card.progressFinished ? hit : nil;
        }
    }
    return nil;
}
- (void)updateToastPosition {
    CGFloat offset = CGRectGetWidth(self.bounds) > CGRectGetHeight(self.bounds) ? 32 : 28;
    if (self.topConstraint.constant != offset) self.topConstraint.constant = offset;
}
- (void)safeAreaInsetsDidChange {
    [super safeAreaInsetsDidChange]; [self updateToastPosition];
}
- (void)layoutSubviews {
    [self updateToastPosition]; [super layoutSubviews];
}
@end

static NSMutableDictionary<NSString *, DY1201ToastCapsule *> *DY1201Toasts;
static NSMutableDictionary<NSString *, NSString *> *DY1201ProgressTokens;
static UIStackView *DY1201ToastStack;
static DY1201ToastOverlay *DY1201ToastHost;
static void DY1201RemoveToast(NSString *channel, DY1201ToastCapsule *card) {
    if (!card || DY1201Toasts[channel] != card) return;
    [card setSpeedActivity:NO]; [card.spinner stopAnimating]; [card.layer removeAllAnimations];
    card.stopAction = nil;
    [DY1201Toasts removeObjectForKey:channel];
    [DY1201ToastStack removeArrangedSubview:card]; [card removeFromSuperview];
    if (!DY1201Toasts.count) { [DY1201ToastHost removeFromSuperview]; DY1201ToastHost = nil; DY1201ToastStack = nil; }
}
void DY1201DismissToast(NSString *channel) {
    if (!channel.length) return;
    dispatch_async(dispatch_get_main_queue(), ^{
        [DY1201ProgressTokens removeObjectForKey:channel];
        DY1201RemoveToast(channel, DY1201Toasts[channel]);
    });
}
static void DY1201PresentToast(NSString *channel, NSString *message, BOOL loading, BOOL success, NSString *activityToken, NSTimeInterval displayDuration,
                              NSString *progressToken, dispatch_block_t stopAction, BOOL beginProgress, BOOL finishProgress) {
    if (!channel.length || !message.length) return;
    dispatch_async(dispatch_get_main_queue(), ^{
        UIWindow *window = DY1201ActiveWindow();
        if (progressToken.length && (!window || UIApplication.sharedApplication.applicationState != UIApplicationStateActive)) {
            if (finishProgress && [DY1201ProgressTokens[channel] isEqual:progressToken]) {
                [DY1201ProgressTokens removeObjectForKey:channel];
                DY1201ToastCapsule *card = DY1201Toasts[channel];
                if ([card.progressToken isEqual:progressToken]) DY1201RemoveToast(channel,card);
            }
            return;
        }
        if (!window) return;
        static dispatch_once_t once; dispatch_once(&once, ^{
            DY1201Toasts = [NSMutableDictionary dictionary];
            DY1201ProgressTokens = [NSMutableDictionary dictionary];
            [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidEnterBackgroundNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(__unused NSNotification *note) {
                [DY1201ProgressTokens removeAllObjects];
                for (NSString *key in DY1201Toasts.allKeys) DY1201RemoveToast(key, DY1201Toasts[key]);
            }];
        });
        if (progressToken.length) {
            if (beginProgress) DY1201ProgressTokens[channel] = progressToken;
            else if (![DY1201ProgressTokens[channel] isEqual:progressToken]) return;
            if (finishProgress) {
                [DY1201ProgressTokens removeObjectForKey:channel];
                DY1201ToastCapsule *current = DY1201Toasts[channel];
                if (!current || ![current.progressToken isEqual:progressToken] || current.progressFinished) return;
            }
        } else [DY1201ProgressTokens removeObjectForKey:channel];
        if (DY1201ToastHost.superview != window) {
            for (NSString *key in DY1201Toasts.allKeys) DY1201RemoveToast(key, DY1201Toasts[key]);
            DY1201ToastHost = [[DY1201ToastOverlay alloc] initWithFrame:window.bounds];
            DY1201ToastStack = DY1201ToastHost.stack;
            [window addSubview:DY1201ToastHost];
        }
        DY1201ToastCapsule *card = DY1201Toasts[channel]; BOOL fresh = card == nil;
        if (progressToken.length && [card.progressToken isEqual:progressToken] && card.progressFinished) return;
        if (!card) {
            card = [DY1201ToastCapsule new]; DY1201Toasts[channel] = card;
            [DY1201ToastStack addArrangedSubview:card];
            [card.widthAnchor constraintLessThanOrEqualToAnchor:DY1201ToastStack.widthAnchor].active = YES;
            [card.widthAnchor constraintLessThanOrEqualToConstant:320].active = YES;
        }
        [card.layer removeAllAnimations]; card.alpha = 1; card.transform = CGAffineTransformIdentity;
        NSUInteger generation = ++card.generation;
        BOOL speed = activityToken.length > 0;
        card.activityToken = activityToken;
        card.progressToken = progressToken; card.progressFinished = finishProgress;
        card.stopAction = finishProgress ? nil : stopAction;
        card.stopButton.hidden = !card.stopAction; card.stopButton.enabled = card.stopAction != nil;
        card.userInteractionEnabled = card.stopAction != nil;
        card.label.numberOfLines = progressToken.length && !finishProgress ? 1 : 2;
        BOOL crossfade = !fresh && (loading || finishProgress) && ([channel isEqualToString:@"liveLike"] || progressToken.length) &&
            ![card.label.text isEqualToString:message] && !UIAccessibilityIsReduceMotionEnabled();
        if (crossfade) {
            [UIView transitionWithView:card.label duration:.15
                               options:UIViewAnimationOptionTransitionCrossDissolve | UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowAnimatedContent
                            animations:^{ card.label.text = message; } completion:nil];
        } else card.label.text = message;
        card.statusView.hidden = !(loading || success || speed);
        card.check.hidden = !success; [card.check removeAllAnimations];
        [card setSpeedActivity:speed];
        if (loading) { if (!card.spinner.isAnimating) [card.spinner startAnimating]; }
        else [card.spinner stopAnimating];
        [window bringSubviewToFront:DY1201ToastHost]; [window layoutIfNeeded];
        if (fresh) {
            card.alpha = 0; card.transform = CGAffineTransformMakeTranslation(0, -6);
            [UIView animateWithDuration:UIAccessibilityIsReduceMotionEnabled() ? 0 : .22 animations:^{ card.alpha = 1; card.transform = CGAffineTransformIdentity; }];
        }
        if (success && !UIAccessibilityIsReduceMotionEnabled()) {
            CABasicAnimation *animation = [CABasicAnimation animationWithKeyPath:@"strokeEnd"];
            animation.fromValue = @0; animation.toValue = @1; animation.duration = .25;
            [card.check addAnimation:animation forKey:@"complete"];
        }
        if (finishProgress && success) {
            UINotificationFeedbackGenerator *feedback = [UINotificationFeedbackGenerator new];
            [feedback notificationOccurred:UINotificationFeedbackTypeSuccess];
        }
        CFTimeInterval now = CACurrentMediaTime();
        if (fresh || !loading || now - card.lastAnnouncement >= 5) {
            UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, message);
            card.lastAnnouncement = now;
        }
        if (speed || (progressToken.length && !finishProgress)) return;
        NSTimeInterval duration = displayDuration > 0 ? displayDuration : loading ? 65 : UIAccessibilityIsVoiceOverRunning() ? 6 : 2.8;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(duration * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            if (DY1201Toasts[channel] != card || card.generation != generation) return;
            [UIView animateWithDuration:UIAccessibilityIsReduceMotionEnabled() ? 0 : .18 animations:^{ card.alpha = 0; } completion:^(__unused BOOL finished) {
                if (card.generation == generation) DY1201RemoveToast(channel, card);
            }];
        });
    });
}
void DY1201ShowToast(NSString *channel, NSString *message, BOOL loading, BOOL success) {
    DY1201PresentToast(channel,message,loading,success,nil,0,nil,nil,NO,NO);
}
void DY1201BeginProgressToast(NSString *channel, NSString *token, NSString *message, dispatch_block_t stopAction) {
    if (!token.length) return;
    DY1201PresentToast(channel,message,YES,NO,nil,0,token,stopAction,YES,NO);
}
void DY1201ShowProgressToast(NSString *channel, NSString *token, NSString *message, dispatch_block_t stopAction) {
    if (!token.length) return;
    DY1201PresentToast(channel,message,YES,NO,nil,0,token,stopAction,NO,NO);
}
void DY1201FinishProgressToast(NSString *channel, NSString *token, NSString *message, BOOL success) {
    if (!token.length) return;
    DY1201PresentToast(channel,message,NO,success,nil,0,token,nil,NO,YES);
}
void DY1201DismissProgressToast(NSString *channel, NSString *token) {
    if (!channel.length || !token.length) return;
    dispatch_async(dispatch_get_main_queue(), ^{
        if ([DY1201ProgressTokens[channel] isEqual:token]) [DY1201ProgressTokens removeObjectForKey:channel];
        DY1201ToastCapsule *card = DY1201Toasts[channel];
        if ([card.progressToken isEqual:token]) DY1201RemoveToast(channel,card);
    });
}
void DY1201Toast(NSString *message) { DY1201ShowToast(@"general", message, NO, NO); }

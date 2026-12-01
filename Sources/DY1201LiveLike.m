#import "DY1201LiveLike.h"
#import "DY1201Core.h"
#import "DY1201LiveLikePolicy.h"
#import <QuartzCore/QuartzCore.h>

// 观察原生手势，分别计数动作与上报。仅有动画
// 回调不算一次提交，且直播间总数还包含其他观众。
static NSString *const DY1201LikeChannel = @"liveLike";
static void DY1201LikeFloatingUpdate(void);
static void DY1201LikeFallbackDetect(void);
static char DY1201LikeReceiptKey;
static SEL DY1201LikeCountSelector(void) { return NSSelectorFromString(@"diggClicked:touchPoint:gapTime:isCountDigg:"); }
static const char *DY1201LikeType(const char *type) {
    while (type && *type && strchr("rnNoORV", *type)) type++;
    return type ?: "";
}
static BOOL DY1201LikeMatchesSignature(NSMethodSignature *s, const char *result, NSArray<NSString *> *arguments) {
    if (!s || strcmp(DY1201LikeType(s.methodReturnType), result) || s.numberOfArguments != arguments.count + 2) return NO;
    for (NSUInteger i = 0; i < arguments.count; i++) {
        const char *actual = DY1201LikeType([s getArgumentTypeAtIndex:i + 2]), *expected = arguments[i].UTF8String;
        if (!strcmp(expected, "B")) { if (strcmp(actual, "B") && strcmp(actual, "c")) return NO; }
        else if (!strcmp(expected, "@")) { if (actual[0] != '@') return NO; }
        else if (!strcmp(expected, "CGPoint")) { if (strcmp(actual, @encode(CGPoint))) return NO; }
        else if (strcmp(actual, expected)) return NO;
    }
    return YES;
}
static BOOL DY1201LikeSignature(Class cls, SEL selector, const char *result, NSArray<NSString *> *arguments) {
    Method method = cls ? class_getInstanceMethod(cls, selector) : NULL;
    return method && DY1201LikeMatchesSignature([NSMethodSignature signatureWithObjCTypes:method_getTypeEncoding(method)], result, arguments);
}
static BOOL DY1201LikeCanCall(id object, SEL selector, const char *result, NSArray<NSString *> *arguments) {
    if (!object) return NO;
    if (DY1201LikeSignature(object_getClass(object), selector, result, arguments)) return YES;
    @try { return DY1201LikeMatchesSignature([object methodSignatureForSelector:selector], result, arguments); }
    @catch (__unused NSException *exception) { return NO; }
}
static id DY1201LikeObject(id object, NSString *key) {
    id value = DY1201Read(object, key); if (value) return value;
    SEL selector = NSSelectorFromString(key);
    if (!DY1201LikeCanCall(object, selector, "@", @[])) return nil;
    @try { return ((id (*)(id, SEL))objc_msgSend)(object, selector); }
    @catch (__unused NSException *exception) { return nil; }
}
static NSString *DY1201LikeDirectRoomID(id object) {
    for (NSString *key in @[@"roomID", @"roomIdStr", @"roomId"]) {
        NSString *identifier = DY1201Identifier(DY1201LikeObject(object, key));
        if (identifier.length && ![identifier isEqualToString:@"0"]) return identifier;
    }
    return nil;
}
static NSString *DY1201LikeRoomID(id object) {
    return DY1201LikeDirectRoomID(object) ?: DY1201LikeDirectRoomID(DY1201LikeObject(object, @"roomModel"));
}
static NSString *DY1201LikeContextRoom(id fragment, id store, UIViewController *host) {
    NSArray<NSString *> * __attribute__((objc_precise_lifetime)) rooms = @[
        DY1201LikeRoomID(DY1201LikeObject(fragment, @"room")) ?: @"",
        DY1201LikeRoomID(DY1201LikeObject(fragment, @"roomService")) ?: @"",
        DY1201LikeRoomID(DY1201LikeObject(fragment, @"roomModel")) ?: @"",
        DY1201LikeRoomID(DY1201LikeObject(store, @"roomModel")) ?: @"",
        DY1201LikeRoomID(DY1201LikeObject(host, @"roomModel")) ?: @"",
        DY1201LikeRoomID(DY1201LikeObject(DY1201LikeObject(host, @"roomConfig"), @"roomModel")) ?: @""];
    const char *candidates[6];
    for (NSUInteger i = 0; i < sizeof(candidates) / sizeof(candidates[0]); i++) candidates[i] = rooms[i].UTF8String;
    const char *room = DY1201LiveLikeResolveRoom(candidates, sizeof(candidates) / sizeof(candidates[0]));
    return room ? [NSString stringWithUTF8String:room] : nil;
}
static UIViewController *DY1201LikeHost(UIView *view) {
    Class audience = NSClassFromString(@"IESLiveAudienceViewController");
    for (UIResponder *r = view; r; r = r.nextResponder) {
        if (![r isKindOfClass:UIViewController.class]) continue;
        UIViewController *c = (UIViewController *)r;
        for (NSUInteger i = 0; c && i < 20; i++, c = c.parentViewController)
            if ([c isKindOfClass:audience]) return c;
    }
    return nil;
}
static BOOL DY1201LikeVisible(UIView *view) {
    if (!view.window || view.window != DY1201ActiveWindow()) return NO;
    for (UIView *v = view; v; v = v.superview) if (v.hidden || v.alpha < .01) return NO;
    return YES;
}

@interface DY1201LikeRun : NSObject {
@public DY1201LiveLikeProgress progress;
}
@property(nonatomic, strong) id store;
@property(nonatomic, strong) id fragment;
@property(nonatomic, weak) UIViewController *host;
@property(nonatomic, weak) UIView *surface;
@property(nonatomic, copy) NSString *roomID;
@property(nonatomic, copy) NSString *accountID;
@property(nonatomic) CGPoint point;
@property(nonatomic) NSUInteger misses;
@end
@implementation DY1201LikeRun
@end

@interface DY1201LikeCapture : NSObject
@property(nonatomic, strong) id store;
@property(nonatomic, strong) id fragment;
@property(nonatomic) CGPoint point;
@property(nonatomic) BOOL counting;
@property(nonatomic) BOOL generated;
@property(nonatomic) BOOL accepted;
@property(nonatomic) double nativeGap;
@end
@implementation DY1201LikeCapture
@end
// 仅在主线程使用，对应同步的原生调用栈。
static DY1201LikeCapture *DY1201LikeCurrentCapture;
// 前置声明：点赞上下文、悬浮按钮宿主与钩子就绪标记（定义见下方悬浮按钮实现区）。
static DY1201LikeCapture *DY1201LikeLastContext;
static UIViewController *DY1201LikeCurrentHost;
static BOOL DY1201LikeReady;

@interface DY1201LikeReceipt : NSObject
@property(nonatomic) unsigned credit;
@property(nonatomic) BOOL handled;
@end
@implementation DY1201LikeReceipt
@end

@interface DY1201LikeCoordinator : NSObject
@property(atomic, strong) DY1201LikeRun *run;
@property(nonatomic, strong) NSTimer *timer;
+ (instancetype)shared;
- (void)stop:(NSString *)message;
- (void)startWithContext:(DY1201LikeCapture *)context;
- (void)tick;
- (void)showProgress;
- (void)received:(DY1201LikeReceipt *)receipt run:(DY1201LikeRun *)run success:(BOOL)success;
@end

@implementation DY1201LikeCoordinator
+ (instancetype)shared {
    static DY1201LikeCoordinator *value; static dispatch_once_t once;
    dispatch_once(&once, ^{ value = [self new]; }); return value;
}
- (BOOL)valid:(DY1201LikeRun *)run {
    return run && DY1201Bool(@"liveLike.enabled") && UIApplication.sharedApplication.applicationState == UIApplicationStateActive &&
        DY1201LikeVisible(run.surface) && DY1201LikeVisible(run.host.viewIfLoaded) && !run.host.isBeingDismissed &&
        !run.host.isMovingFromParentViewController && !run.host.presentedViewController &&
        [DY1201LikeContextRoom(run.fragment, run.store, run.host) isEqualToString:run.roomID] &&
        DY1201LiveLikeSameAccount(run.accountID.UTF8String, DY1201CurrentAccountID().UTF8String);
}
- (void)stop:(NSString *)message {
    BOOL hadRun = self.run != nil;
    self.run = nil; [self.timer invalidate]; self.timer = nil;
    DY1201DismissToast(DY1201LikeChannel);
    DY1201LikeFloatingUpdate();
    if (hadRun && message.length) DY1201ShowToast(DY1201LikeChannel, message, NO, NO);
}
- (void)startWithContext:(DY1201LikeCapture *)context {
    if (self.run) return;
    if (!DY1201LikeReady) {
        DY1201ShowToast(DY1201LikeChannel, @"当前版本暂不支持直播自动点赞", NO, NO); return;
    }
    UIViewController *host = DY1201LikeCurrentHost;
    if (!context || !context.accepted || !context.store || !context.fragment || !host) {
        DY1201ShowToast(DY1201LikeChannel, @"本次未能开始自动点赞\n请先手动点赞一次后重试", NO, NO); return;
    }
    NSString *room = DY1201LikeContextRoom(context.fragment, context.store, host);
    NSString *account = DY1201CurrentAccountID() ?: @"";
    if (!room.length) {
        DY1201ShowToast(DY1201LikeChannel, @"尚未取得当前直播间信息\n请重新进入直播后重试", NO, NO); return;
    }
    if (!DY1201LikeCanCall(context.store, DY1201LikeCountSelector(), "v", @[@"B", @"CGPoint", @"d", @"B"])) {
        DY1201ShowToast(DY1201LikeChannel, @"当前版本的点赞接口暂不可用", NO, NO); return;
    }
    DY1201LikeRun *run = [DY1201LikeRun new];
    run.store = context.store; run.fragment = context.fragment; run.host = host;
    run.surface = host.view; run.roomID = room; run.accountID = account; run.point = context.point;
    run->progress.target = DY1201LiveLikeTarget(DY1201Number(@"liveLike.target"));
    run->progress.interval = DY1201LiveLikeInterval(DY1201Number(@"liveLike.interval"));
    run->progress.pause = DY1201LiveLikePause(DY1201Number(@"liveLike.pause"));
    run->progress.nextAction = CACurrentMediaTime() + DY1201LiveLikeInitialDelay(run->progress.interval, context.nativeGap);
    if (![self valid:run]) {
        DY1201ShowToast(DY1201LikeChannel, @"请在直播画面连续点击开始\n如有弹出面板，请先收起", NO, NO); return;
    }
    self.run = run;
    __weak typeof(self) weakSelf = self;
    self.timer = [NSTimer timerWithTimeInterval:.1 repeats:YES block:^(__unused NSTimer *timer) { [weakSelf tick]; }];
    [NSRunLoop.mainRunLoop addTimer:self.timer forMode:NSRunLoopCommonModes];
    [self showProgress];
    DY1201LikeFloatingUpdate();
}
- (void)showProgress {
    DY1201LikeRun *run = self.run; if (!run) return;
    DY1201ShowToast(DY1201LikeChannel, [NSString stringWithFormat:@"自动点赞中 %u/%u", run->progress.emitted, run->progress.target], YES, NO);
}
- (void)tick {
    DY1201LikeRun *run = self.run; if (!run) return;
    if (![self valid:run]) { [self stop:nil]; return; }
    double now = CACurrentMediaTime();
    if (DY1201LiveLikeTimedOut(&run->progress, now)) { [self stop:@"点赞提交暂未完成，已停止本轮"]; return; }
    if (!DY1201LiveLikeCanEmit(&run->progress, now)) return;
    DY1201LikeCapture *capture = [DY1201LikeCapture new]; capture.generated = YES;
    DY1201LikeCapture *previous = DY1201LikeCurrentCapture; DY1201LikeCurrentCapture = capture;
    @try {
        ((void (*)(id, SEL, BOOL, CGPoint, double, BOOL))objc_msgSend)(run.store, DY1201LikeCountSelector(), YES, run.point,
            DY1201LiveLikeNativeGap(run->progress.interval), YES);
    } @catch (__unused NSException *exception) {
        [self stop:@"当前直播点赞暂不可用，已停止本轮"];
    } @finally { DY1201LikeCurrentCapture = previous; }
    if (self.run != run) return;
    if (!capture.accepted) {
        run->progress.nextAction = now + run->progress.interval;
        if (++run.misses >= 3) [self stop:@"当前直播未响应点赞，已停止本轮"];
        return;
    }
    run.misses = 0;
    [self showProgress];
}
- (void)received:(DY1201LikeReceipt *)receipt run:(DY1201LikeRun *)run success:(BOOL)success {
    if (self.run != run || receipt.handled || !receipt.credit) return;
    receipt.handled = YES;
    if (![self valid:run]) { [self stop:nil]; return; }
    if (!DY1201LiveLikeConfirm(&run->progress, receipt.credit, success, CACurrentMediaTime())) {
        if (!success) [self stop:@"点赞提交未成功，已停止本轮"];
        return;
    }
    if (DY1201LiveLikeComplete(&run->progress)) {
        [self stop:nil];
    } else [self showProgress];
}
@end

static IMP DY1201LikeOriginalGesture, DY1201LikeOriginalPost;
static IMP DY1201LikeOriginalCount[2], DY1201LikeOriginalClick[2], DY1201LikeOriginalReaction[2];
static IMP DY1201LikeOriginalUnmount[2], DY1201LikeOriginalDisappear[2];
static IMP DY1201LikeOriginalSetRoom[2];
static IMP DY1201LikeOriginalAudienceDisappear, DY1201LikeOriginalAudienceResign, DY1201LikeOriginalAudienceLeave;
static IMP DY1201LikeOriginalAudienceAppear, DY1201LikeOriginalAudienceEnter, DY1201LikeOriginalAudienceLayout;

// 悬浮按钮方案：不再依赖连点计数，改为记录最近一次手动点赞的上下文，
// 由悬浮按钮触发开始/停止；仅统计原生手势，插件自动点赞不记录。
// （DY1201LikeLastContext / DY1201LikeCurrentHost / DY1201LikeReady 已在文件前部前置声明）

static void DY1201LikeGesture(id service, SEL cmd, id argument) {
    if (!NSThread.isMainThread || DY1201LikeCurrentCapture ||
        ![argument isKindOfClass:UITapGestureRecognizer.class]) {
        ((void (*)(id, SEL, id))DY1201LikeOriginalGesture)(service, cmd, argument); return;
    }
    UITapGestureRecognizer *gesture = argument;
    if (gesture.numberOfTapsRequired != 2 || gesture.state != UIGestureRecognizerStateRecognized) {
        ((void (*)(id, SEL, id))DY1201LikeOriginalGesture)(service, cmd, argument); return;
    }
    UIViewController *host = DY1201LikeHost(gesture.view);
    if (DY1201LikeCurrentHost != host) { DY1201LikeCurrentHost = host; DY1201LikeFloatingUpdate(); }
    if (!DY1201Bool(@"liveLike.enabled")) {
        ((void (*)(id, SEL, id))DY1201LikeOriginalGesture)(service, cmd, argument); return;
    }
    DY1201LikeCapture *capture = [DY1201LikeCapture new], *previous = DY1201LikeCurrentCapture;
    DY1201LikeCurrentCapture = capture;
    @try { ((void (*)(id, SEL, id))DY1201LikeOriginalGesture)(service, cmd, argument); }
    @finally {
        DY1201LikeCurrentCapture = previous;
        if (capture.accepted) DY1201LikeLastContext = capture;
    }
}
static void DY1201LikeCountCall(id store, SEL cmd, BOOL start, CGPoint point, double gap, BOOL count, IMP original, BOOL shortForm) {
    DY1201LikeCapture *capture = NSThread.isMainThread ? DY1201LikeCurrentCapture : nil;
    BOOL previousCounting = capture.counting;
    if (capture) { capture.store = store; capture.point = point; capture.counting = count; capture.nativeGap = gap; }
    @try {
        if (shortForm) ((void (*)(id, SEL, BOOL, CGPoint, double))original)(store, cmd, start, point, gap);
        else ((void (*)(id, SEL, BOOL, CGPoint, double, BOOL))original)(store, cmd, start, point, gap, count);
    } @finally { capture.counting = previousCounting; }
}
static void DY1201LikeReactionCall(id fragment, SEL cmd, CGPoint point, IMP original) {
    DY1201LikeCapture *capture = NSThread.isMainThread ? DY1201LikeCurrentCapture : nil;
    if (capture.counting && !capture.accepted) {
        capture.fragment = fragment;
        if (!capture.generated) capture.accepted = YES;
        else {
            DY1201LikeRun *run = DY1201LikeCoordinator.shared.run;
            if (run && run.store == capture.store && run.fragment == fragment)
                capture.accepted = DY1201LiveLikeAccept(&run->progress, CACurrentMediaTime());
        }
    }
    ((void (*)(id, SEL, CGPoint))original)(fragment, cmd, point);
}
static void DY1201LikeFragmentLeaving(id fragment) {
    if (!NSThread.isMainThread) return;
    if (DY1201LikeCoordinator.shared.run.fragment == fragment) [DY1201LikeCoordinator.shared stop:nil];
}
static void DY1201LikeFragmentSetRoom(id fragment, id room) {
    if (!NSThread.isMainThread) return;
    DY1201LikeRun *run = DY1201LikeCoordinator.shared.run;
    if (run.fragment == fragment && ![DY1201LikeRoomID(room) isEqualToString:run.roomID])
        [DY1201LikeCoordinator.shared stop:nil];
}
#define DY1201_LIKE_VARIANT(N) \
static void DY1201LikeCount##N(id s, SEL c, BOOL b, CGPoint p, double d, BOOL count) { DY1201LikeCountCall(s,c,b,p,d,count,DY1201LikeOriginalCount[N],NO); } \
static void DY1201LikeClick##N(id s, SEL c, BOOL b, CGPoint p, double d) { DY1201LikeCountCall(s,c,b,p,d,YES,DY1201LikeOriginalClick[N],YES); } \
static void DY1201LikeReaction##N(id s, SEL c, CGPoint p) { DY1201LikeReactionCall(s,c,p,DY1201LikeOriginalReaction[N]); } \
static void DY1201LikeUnmount##N(id s, SEL c) { DY1201LikeFragmentLeaving(s); ((void (*)(id,SEL))DY1201LikeOriginalUnmount[N])(s,c); } \
static void DY1201LikeDisappear##N(id s, SEL c) { DY1201LikeFragmentLeaving(s); ((void (*)(id,SEL))DY1201LikeOriginalDisappear[N])(s,c); } \
static void DY1201LikeSetRoom##N(id s, SEL c, id r, id context, id track) { DY1201LikeFragmentSetRoom(s,r); ((void (*)(id,SEL,id,id,id))DY1201LikeOriginalSetRoom[N])(s,c,r,context,track); }
DY1201_LIKE_VARIANT(0)
DY1201_LIKE_VARIANT(1)
#undef DY1201_LIKE_VARIANT

// HTSLiveApiRequest.callback 收到 (解析后的模型, NSError)。包装前先校验
// block 的 ABI；保留原始回调与请求数据。
typedef struct { void *isa; int flags, reserved; void *invoke; void *descriptor; } DY1201LikeBlockLayout;
static BOOL DY1201LikeCallbackCompatible(id callback) {
    if (!callback || ![callback isKindOfClass:NSClassFromString(@"NSBlock")]) return NO;
    const DY1201LikeBlockLayout *block = (__bridge const void *)callback;
    if (!(block->flags & (1 << 30)) || !block->descriptor) return NO;
    const uint8_t *descriptor = block->descriptor;
    descriptor += sizeof(unsigned long) * 2;
    if (block->flags & (1 << 25)) descriptor += sizeof(void *) * 2;
    const char *types = *(const char *const *)descriptor;
    if (!types) return NO;
    NSMethodSignature *s = [NSMethodSignature signatureWithObjCTypes:types];
    return !strcmp(s.methodReturnType, "v") && s.numberOfArguments == 3 &&
        [s getArgumentTypeAtIndex:1][0] == '@' && [s getArgumentTypeAtIndex:2][0] == '@';
}
static void DY1201LikeOnMain(dispatch_block_t block) {
    if (NSThread.isMainThread) block(); else dispatch_async(dispatch_get_main_queue(), block);
}
static id DY1201LikePost(id api, SEL cmd, id request) {
    DY1201LikeRun *run = DY1201LikeCoordinator.shared.run;
    if (!run) return ((id (*)(id, SEL, id))DY1201LikeOriginalPost)(api, cmd, request);
    NSString *path = DY1201Read(request, @"path");
    if (run && !objc_getAssociatedObject(request, &DY1201LikeReceiptKey) && [path isKindOfClass:NSString.class] &&
        ([path isEqual:@"/room/like/"] || [path isEqual:@"/room/digg/"])) {
        NSDictionary *parameters = DY1201Read(request, @"parameters");
        NSString *room = [parameters isKindOfClass:NSDictionary.class] ? DY1201Identifier(parameters[@"room_id"]) : nil;
        id count = [parameters isKindOfClass:NSDictionary.class] ? parameters[@"count"] : nil;
        id callback = DY1201Read(request, @"callback");
        if ([room isEqual:run.roomID] && [count respondsToSelector:@selector(longLongValue)] &&
            [count longLongValue] > 0 && DY1201LikeCallbackCompatible(callback)) {
            unsigned batch = (unsigned)MIN([count longLongValue], DY1201LiveLikeMaximumTarget);
            DY1201LikeReceipt *receipt = [DY1201LikeReceipt new];
            void (^original)(id, id) = [callback copy];
            void (^wrapped)(id, id) = ^(id model, id error) {
                @try { original(model, error); }
                @finally {
                    BOOL success = model != nil && error == nil;
                    DY1201LikeOnMain(^{ [DY1201LikeCoordinator.shared received:receipt run:run success:success]; });
                }
            };
            if (DY1201Write(request, @"callback", [wrapped copy])) {
                objc_setAssociatedObject(request, &DY1201LikeReceiptKey, receipt, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                DY1201LikeOnMain(^{
                    if (DY1201LikeCoordinator.shared.run == run)
                        receipt.credit = DY1201LiveLikeAssign(&run->progress, batch);
                });
            }
        }
    }
    return ((id (*)(id, SEL, id))DY1201LikeOriginalPost)(api, cmd, request);
}
static void DY1201LikeAudienceLeaving(id host) {
    if (!NSThread.isMainThread) return;
    if (DY1201LikeCurrentHost == host) { DY1201LikeCurrentHost = nil; DY1201LikeLastContext = nil; DY1201LikeFloatingUpdate(); }
    if (DY1201LikeCoordinator.shared.run.host == host) [DY1201LikeCoordinator.shared stop:nil];
}
static void DY1201LikeAudienceDisappear(id host, SEL cmd, BOOL animated) {
    DY1201LikeAudienceLeaving(host);
    ((void (*)(id, SEL, BOOL))DY1201LikeOriginalAudienceDisappear)(host, cmd, animated);
}
static void DY1201LikeAudienceResign(id host, SEL cmd, id room) {
    DY1201LikeAudienceLeaving(host);
    ((void (*)(id, SEL, id))DY1201LikeOriginalAudienceResign)(host, cmd, room);
}
static void DY1201LikeAudienceLeave(id host, SEL cmd) {
    DY1201LikeAudienceLeaving(host);
    ((void (*)(id, SEL))DY1201LikeOriginalAudienceLeave)(host, cmd);
}
// 参考原版 LiveClock：钩取直播控制器生命周期，进入直播间即显示悬浮按钮。
static void DY1201LikeAudienceAppear(id host, SEL cmd, BOOL animated) {
    ((void (*)(id, SEL, BOOL))DY1201LikeOriginalAudienceAppear)(host, cmd, animated);
    if (!NSThread.isMainThread) return;
    if (DY1201LikeCurrentHost != host) { DY1201LikeCurrentHost = host; DY1201LikeFloatingUpdate(); }
    else DY1201LikeFloatingUpdate();
}
static void DY1201LikeAudienceEnter(id host, SEL cmd, id room) {
    ((void (*)(id, SEL, id))DY1201LikeOriginalAudienceEnter)(host, cmd, room);
    if (!NSThread.isMainThread) return;
    if (DY1201LikeCurrentHost != host) { DY1201LikeCurrentHost = host; DY1201LikeFloatingUpdate(); }
    else DY1201LikeFloatingUpdate();
}
static void DY1201LikeAudienceLayout(id host, SEL cmd) {
    ((void (*)(id, SEL))DY1201LikeOriginalAudienceLayout)(host, cmd);
    if (!NSThread.isMainThread) return;
    DY1201LikeFloatingUpdate();
}
static void DY1201LikeInstall(NSString *name, NSString *selector, const char *result, NSArray *arguments, IMP replacement, IMP *original) {
    if (*original) return;
    Class cls = NSClassFromString(name); SEL sel = NSSelectorFromString(selector);
    if (!cls || !sel) { DY1201RecordHook([NSString stringWithFormat:@"直播点赞 / %@.%@", name, selector], NO); return; }
    BOOL installed = NO;
    if (DY1201LikeSignature(cls, sel, result, arguments)) {
        installed = DY1201Hook(cls, sel, replacement, original);
    } else {
        // 签名不匹配时退回通用替换：保留方法存在性检查，避免版本差异导致静默失败。
        Method method = class_getInstanceMethod(cls, sel);
        if (method) installed = DY1201Hook(cls, sel, replacement, original);
    }
    DY1201RecordHook([NSString stringWithFormat:@"直播点赞 / %@.%@", name, selector], installed);
}
void DY1201InstallLiveLikeHooks(void) {
    if (!NSThread.isMainThread) { dispatch_async(dispatch_get_main_queue(), ^{ DY1201InstallLiveLikeHooks(); }); return; }
    DY1201LikeInstall(@"IESLiveRoomAllGestureService", @"respondAction:", "v", @[@"@"], (IMP)DY1201LikeGesture, &DY1201LikeOriginalGesture);
    DY1201LikeInstall(@"HTSLiveApi", @"post:", "@", @[@"@"], (IMP)DY1201LikePost, &DY1201LikeOriginalPost);
    NSArray *stores = @[@"HTSLiveDiggStore", @"_TtC25IESLiveCommunitySwiftImpl16HTSLiveDiggStore"];
    NSArray *fragments = @[@"HTSLiveDiggFragment", @"HTSLiveDiggSwiftFragment"];
    IMP counts[] = {(IMP)DY1201LikeCount0, (IMP)DY1201LikeCount1}, clicks[] = {(IMP)DY1201LikeClick0, (IMP)DY1201LikeClick1};
    IMP reactions[] = {(IMP)DY1201LikeReaction0, (IMP)DY1201LikeReaction1};
    IMP unmounts[] = {(IMP)DY1201LikeUnmount0, (IMP)DY1201LikeUnmount1}, disappears[] = {(IMP)DY1201LikeDisappear0, (IMP)DY1201LikeDisappear1};
    IMP setRooms[] = {(IMP)DY1201LikeSetRoom0, (IMP)DY1201LikeSetRoom1};
    for (NSUInteger i = 0; i < sizeof(counts) / sizeof(counts[0]); i++) {
        DY1201LikeInstall(stores[i], NSStringFromSelector(DY1201LikeCountSelector()), "v", @[@"B", @"CGPoint", @"d", @"B"], counts[i], &DY1201LikeOriginalCount[i]);
        DY1201LikeInstall(stores[i], @"diggClicked:touchPoint:gapTime:", "v", @[@"B", @"CGPoint", @"d"], clicks[i], &DY1201LikeOriginalClick[i]);
        DY1201LikeInstall(fragments[i], @"dispatchOwnDiggMessageWithTouchPoint:", "v", @[@"CGPoint"], reactions[i], &DY1201LikeOriginalReaction[i]);
        DY1201LikeInstall(fragments[i], @"componentUnmount", "v", @[], unmounts[i], &DY1201LikeOriginalUnmount[i]);
        DY1201LikeInstall(fragments[i], @"componentDidDisappear", "v", @[], disappears[i], &DY1201LikeOriginalDisappear[i]);
        DY1201LikeInstall(fragments[i], @"setRoom:componentContext:trackContext:", "v", @[@"@", @"@", @"@"], setRooms[i], &DY1201LikeOriginalSetRoom[i]);
    }
    DY1201LikeInstall(@"IESLiveAudienceViewController", @"viewWillDisappear:", "v", @[@"B"], (IMP)DY1201LikeAudienceDisappear, &DY1201LikeOriginalAudienceDisappear);
    DY1201LikeInstall(@"IESLiveAudienceViewController", @"roomWillResignActive:", "v", @[@"@"], (IMP)DY1201LikeAudienceResign, &DY1201LikeOriginalAudienceResign);
    DY1201LikeInstall(@"IESLiveAudienceViewController", @"onStartLeaveRoomAnimation", "v", @[], (IMP)DY1201LikeAudienceLeave, &DY1201LikeOriginalAudienceLeave);
    DY1201LikeInstall(@"IESLiveAudienceViewController", @"viewDidAppear:", "v", @[@"B"], (IMP)DY1201LikeAudienceAppear, &DY1201LikeOriginalAudienceAppear);
    DY1201LikeInstall(@"IESLiveAudienceViewController", @"didEnterRoom:", "v", @[@"@"], (IMP)DY1201LikeAudienceEnter, &DY1201LikeOriginalAudienceEnter);
    DY1201LikeInstall(@"IESLiveAudienceViewController", @"viewDidLayoutSubviews", "v", @[], (IMP)DY1201LikeAudienceLayout, &DY1201LikeOriginalAudienceLayout);
    DY1201LikeReady = DY1201LikeOriginalGesture && DY1201LikeOriginalPost &&
        ((DY1201LikeOriginalCount[0] && DY1201LikeOriginalClick[0] && DY1201LikeOriginalReaction[0]) ||
         (DY1201LikeOriginalCount[1] && DY1201LikeOriginalClick[1] && DY1201LikeOriginalReaction[1]));
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        // 兜底：每 0.5 秒检测一次当前是否处于直播间，覆盖钩子安装失败的情况。
        NSTimer *detector = [NSTimer timerWithTimeInterval:.5 repeats:YES block:^(__unused NSTimer *timer) {
            DY1201LikeFallbackDetect();
        }];
        [NSRunLoop.mainRunLoop addTimer:detector forMode:NSRunLoopCommonModes];
        NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
        [center addObserverForName:UIApplicationWillResignActiveNotification object:nil queue:NSOperationQueue.mainQueue
                       usingBlock:^(__unused NSNotification *note) { [DY1201LikeCoordinator.shared stop:nil]; }];
        [center addObserverForName:DY1201PreferencesChangedNotification object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
            NSString *key = note.userInfo[@"key"];
            if (!key.length || [key hasPrefix:@"liveLike."]) [DY1201LikeCoordinator.shared stop:nil];
            if ([key isEqualToString:@"liveLike.enabled"]) DY1201LikeFloatingUpdate();
        }];
        [center addObserverForName:UIApplicationDidBecomeActiveNotification object:nil queue:NSOperationQueue.mainQueue
                       usingBlock:^(__unused NSNotification *note) { DY1201LikeFloatingUpdate(); }];
    });
    DY1201LikeFloatingUpdate();
}

#pragma mark - 悬浮按钮

// 直播间内的可拖动悬浮按钮：点击开始/停止自动点赞，仅在直播页面
// 且点赞开关开启时显示。依赖 Core 提供的 DY1201FloatingWindow。
static CGFloat DY1201LikeFloatingSize = 56;
@interface DY1201LikeFloatingButton : UIControl @end
@implementation DY1201LikeFloatingButton {
    CGPoint _pressPoint;
    BOOL _dragging;
}
- (instancetype)initWithFrame:(CGRect)frame {
    if (self = [super initWithFrame:frame]) {
        self.layer.cornerRadius = DY1201LikeFloatingSize / 2;
        self.layer.masksToBounds = YES;
        self.backgroundColor = [UIColor colorWithWhite:0 alpha:.55];
        self.translatesAutoresizingMaskIntoConstraints = NO;
        UILabel *icon = [UILabel new];
        icon.text = @"👍"; icon.font = [UIFont systemFontOfSize:24];
        icon.translatesAutoresizingMaskIntoConstraints = NO;
        icon.userInteractionEnabled = NO;
        [self addSubview:icon];
        [NSLayoutConstraint activateConstraints:@[
            [icon.centerXAnchor constraintEqualToAnchor:self.centerXAnchor],
            [icon.centerYAnchor constraintEqualToAnchor:self.centerYAnchor]]];
        self.accessibilityLabel = @"直播自动点赞悬浮按钮";
    }
    return self;
}
- (BOOL)beginTrackingWithTouch:(UITouch *)touch withEvent:(UIEvent *)event {
    _pressPoint = [touch locationInView:self]; _dragging = NO; return YES;
}
- (BOOL)continueTrackingWithTouch:(UITouch *)touch withEvent:(UIEvent *)event {
    CGPoint point = [touch locationInView:self.superview];
    CGRect frame = self.frame;
    frame.origin.x = point.x - _pressPoint.x;
    frame.origin.y = point.y - _pressPoint.y;
    self.frame = frame;
    _dragging = YES;
    return YES;
}
- (void)endTrackingWithTouch:(UITouch *)touch withEvent:(UIEvent *)event {
    if (!_dragging) return;
    CGFloat margin = 8, size = DY1201LikeFloatingSize;
    UIView *superView = self.superview; if (!superView) return;
    CGFloat x = MIN(MAX(self.frame.origin.x, margin), superView.bounds.size.width - size - margin);
    CGFloat y = MIN(MAX(self.frame.origin.y, margin + 60), superView.bounds.size.height - size - margin);
    [UIView animateWithDuration:.2 animations:^{ self.frame = CGRectMake(x, y, size, size); }];
}
- (void)refreshState {
    // 运行中显示“停止”，空闲时显示“开始”。
    BOOL running = DY1201LikeCoordinator.shared.run != nil;
    self.backgroundColor = running ? [UIColor colorWithRed:.85 green:.25 blue:.25 alpha:.85]
                                   : [UIColor colorWithWhite:0 alpha:.55];
    for (UIView *sub in self.subviews)
        if ([sub isKindOfClass:UILabel.class]) ((UILabel *)sub).text = running ? @"⏹" : @"👍";
}
- (void)sendActionToTarget {
    DY1201LikeCoordinator *coordinator = DY1201LikeCoordinator.shared;
    if (coordinator.run) { [coordinator stop:@"已停止自动点赞"]; return; }
    if (!DY1201Bool(@"liveLike.enabled")) {
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"提示"
                                    message:@"请先在 DY1201 设置中开启「自动点赞」开关"
                                    preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"知道了" style:UIAlertActionStyleDefault handler:nil]];
        [DY1201TopController() presentViewController:alert animated:YES completion:nil];
        return;
    }
    [coordinator startWithContext:DY1201LikeLastContext];
    DY1201LikeFloatingUpdate();
}
@end
static DY1201LikeFloatingButton *DY1201LikeFloatingShared;
// 兜底检测：钩子可能因版本差异安装失败，无法通过生命周期回调得知
// 当前直播间控制器。这里定期检查顶层控制器是否是直播间，并回填 host。
// 类名匹配放宽：同时尝试多个可能的直播间控制器类名，并支持前缀匹配，
// 避免抖音版本更新导致类名变化后检测失效。
static BOOL DY1201LikeIsAudienceController(UIViewController *controller) {
    static NSArray<NSString *> *names;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        names = @[@"IESLiveAudienceViewController", @"LiveAudienceViewController",
                  @"LiveViewController", @"LivePlayViewController"];
    });
    NSString *className = NSStringFromClass(controller.class);
    if (!className.length) return NO;
    for (NSString *name in names)
        if ([className containsString:name]) return YES;
    return NO;
}

// 与原版 tweak 共存时生命周期钩子可能被对方覆盖而收不到回调，因此
// 这里做三层递归查找：parentViewController 链、子控制器树、视图响应链，
// 任一路径命中即认为处于直播间。
static UIViewController *DY1201LikeFindAudience(UIViewController *controller, NSUInteger depth) {
    if (!controller || depth > 8) return nil;
    if (DY1201LikeIsAudienceController(controller)) return controller;
    for (UIViewController *child in controller.childViewControllers)
        if (DY1201LikeFindAudience(child, depth + 1)) return DY1201LikeFindAudience(child, depth + 1);
    for (UIView *sub in controller.view.subviews) {
        UIResponder *next = sub.nextResponder;
        while (next) {
            if ([next isKindOfClass:UIViewController.class] &&
                DY1201LikeIsAudienceController((UIViewController *)next)) return (UIViewController *)next;
            next = next.nextResponder;
        }
    }
    return nil;
}

static UIViewController *DY1201LikeScanAllWindows(void) {
    // 遍历所有前台场景的所有窗口（不依赖 DY1201ActiveWindow 的严格筛选），
    // 共存场景下直播间可能位于非 Normal 级别或无 rootViewController 判定的窗口。
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:UIWindowScene.class]) continue;
        for (UIWindow *w in ((UIWindowScene *)scene).windows) {
            if (w.hidden) continue;
            UIViewController *root = w.rootViewController;
            if (!root) continue;
            for (UIViewController *c = root; c; c = c.parentViewController)
                if (DY1201LikeIsAudienceController(c)) return c;
            UIViewController *found = DY1201LikeFindAudience(root, 0);
            if (found) return found;
        }
    }
    return nil;
}

static void DY1201LikeFallbackDetect(void) {
    UIViewController *candidate = DY1201LikeScanAllWindows();
    if (candidate && DY1201LikeCurrentHost != candidate) {
        DY1201LikeCurrentHost = candidate;
        DY1201LikeFloatingUpdate();
    } else if (candidate) {
        DY1201LikeFloatingUpdate();
    } else if (DY1201LikeCurrentHost && !DY1201LikeCurrentHost.view.window) {
        // 钩子失效时兜底清理：已记录的直播间控制器不在窗口中，视为已离开。
        DY1201LikeCurrentHost = nil;
        DY1201LikeLastContext = nil;
        DY1201LikeFloatingUpdate();
    }
}

static void DY1201LikeFloatingUpdate(void) {
    if (!NSThread.isMainThread) { dispatch_async(dispatch_get_main_queue(), ^{ DY1201LikeFloatingUpdate(); }); return; }
    UIViewController *host = DY1201LikeCurrentHost;
    // 显示规则与直播时长一致：开启「自动点赞」且处于直播间即显示；
    // 未开启开关时不显示，避免误触。
    BOOL shouldShow = host != nil && DY1201Bool(@"liveLike.enabled");
    UIWindow *window = DY1201ActiveWindow();
    // 活动窗口定位失败时回退到直播控制器所在的窗口，保证按钮总能找到容器。
    if (!window) window = host.view.window;
    if (!window) { shouldShow = NO; }
    if (!shouldShow) {
        [DY1201LikeFloatingShared removeFromSuperview];
        DY1201LikeFloatingShared = nil;
        return;
    }
    if (!DY1201LikeFloatingShared) {
        DY1201LikeFloatingShared = [DY1201LikeFloatingButton new];
        [DY1201LikeFloatingShared addTarget:DY1201LikeFloatingShared action:@selector(sendActionToTarget)
                           forControlEvents:UIControlEventTouchUpInside];
    }
    UIView *container = window;
    if (DY1201LikeFloatingShared.superview != container) {
        [DY1201LikeFloatingShared removeFromSuperview];
        [container addSubview:DY1201LikeFloatingShared];
        CGFloat size = DY1201LikeFloatingSize;
        DY1201LikeFloatingShared.frame = CGRectMake(20, container.bounds.size.height - 180, size, size);
    }
    // 保证按钮在最上层，避免被直播间后来添加的子视图遮挡。
    [container bringSubviewToFront:DY1201LikeFloatingShared];
    // 每次刷新同步按钮的开始/停止状态。
    [DY1201LikeFloatingShared refreshState];
}

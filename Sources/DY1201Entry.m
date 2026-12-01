#import "DY1201Core.h"
#import "DY1201LiveLike.h"
#import "DY1201AppTarget.h"

static void DY1201InstallModules(void) {
    DY1201InstallCoreHooks();
    DY1201InstallSettingsHook();
    DY1201InstallLiveLikeHooks();
}
__attribute__((constructor)) static void DY1201Start(void) {
    @autoreleasepool {
        NSBundle *bundle = NSBundle.mainBundle;
        if ([bundle.bundlePath.pathExtension isEqualToString:@"appex"] ||
            [bundle objectForInfoDictionaryKey:@"NSExtension"]) return;
        NSString *executable = bundle.executablePath.lastPathComponent;
        if (!DY1201AppTargetMatches(bundle.bundleIdentifier.UTF8String, executable.UTF8String)) return;
        DY1201RegisterDefaults();
        dispatch_async(dispatch_get_main_queue(), ^{
            DY1201InstallModules();
            for (NSNumber *delay in @[@1, @3, @10]) {
                dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay.doubleValue * NSEC_PER_SEC)),
                               dispatch_get_main_queue(), ^{ DY1201InstallModules(); });
            }
            [NSNotificationCenter.defaultCenter addObserverForName:UIApplicationDidBecomeActiveNotification object:nil
                queue:NSOperationQueue.mainQueue usingBlock:^(__unused NSNotification *notification) { DY1201InstallModules(); }];
        });
    }
}

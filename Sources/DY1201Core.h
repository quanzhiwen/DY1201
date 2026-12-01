#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import <objc/message.h>

FOUNDATION_EXPORT NSString *const DY1201Version;
FOUNDATION_EXPORT NSString *const DY1201BuildTime;
FOUNDATION_EXPORT NSNotificationName const DY1201PreferencesChangedNotification;
FOUNDATION_EXPORT void DY1201RegisterDefaults(void);
FOUNDATION_EXPORT void DY1201ResetSettings(void);
FOUNDATION_EXPORT NSUserDefaults *DY1201CreatePreferences(void);
FOUNDATION_EXPORT NSUserDefaults *DY1201Preferences(void);
FOUNDATION_EXPORT BOOL DY1201Bool(NSString *key);
FOUNDATION_EXPORT double DY1201Number(NSString *key);
FOUNDATION_EXPORT NSString *DY1201String(NSString *key);
FOUNDATION_EXPORT void DY1201Set(NSString *key, id value);
FOUNDATION_EXPORT id DY1201Read(id object, NSString *key);
FOUNDATION_EXPORT BOOL DY1201Write(id object, NSString *key, id value);
FOUNDATION_EXPORT NSString *DY1201Identifier(id value);
FOUNDATION_EXPORT NSString *DY1201CurrentAccountID(void);
FOUNDATION_EXPORT BOOL DY1201Hook(Class cls, SEL selector, IMP replacement, IMP *original);
FOUNDATION_EXPORT void DY1201RecordHook(NSString *name, BOOL installed);
FOUNDATION_EXPORT NSDictionary<NSString *, NSNumber *> *DY1201HookReport(void);
FOUNDATION_EXPORT UIWindow *DY1201ActiveWindow(void);
FOUNDATION_EXPORT UIViewController *DY1201TopController(void);
FOUNDATION_EXPORT UIUserInterfaceStyle DY1201InterfaceStyle(void);
FOUNDATION_EXPORT UIColor *DY1201Accent(void);
FOUNDATION_EXPORT UIColor *DY1201AccentForeground(void);
FOUNDATION_EXPORT UIColor *DY1201Background(void);
FOUNDATION_EXPORT UIColor *DY1201CardBackground(void);
FOUNDATION_EXPORT UIImage *DY1201MenuIcon(NSString *symbol);
FOUNDATION_EXPORT UIColor *DY1201ColorFromHex(NSString *hex, UIColor *fallback);
FOUNDATION_EXPORT void DY1201StyleController(UIViewController *controller);
FOUNDATION_EXPORT void DY1201PresentController(UIViewController *source, UIViewController *controller);
FOUNDATION_EXPORT void DY1201Toast(NSString *message);
FOUNDATION_EXPORT void DY1201ShowToast(NSString *channel, NSString *message, BOOL loading, BOOL success);
FOUNDATION_EXPORT void DY1201DismissToast(NSString *channel);
FOUNDATION_EXPORT void DY1201BeginProgressToast(NSString *channel, NSString *token, NSString *message, dispatch_block_t stopAction);
FOUNDATION_EXPORT void DY1201ShowProgressToast(NSString *channel, NSString *token, NSString *message, dispatch_block_t stopAction);
FOUNDATION_EXPORT void DY1201FinishProgressToast(NSString *channel, NSString *token, NSString *message, BOOL success);
FOUNDATION_EXPORT void DY1201DismissProgressToast(NSString *channel, NSString *token);
FOUNDATION_EXPORT void DY1201ShowNotice(UIViewController *source, NSString *title, NSString *message);
FOUNDATION_EXPORT void DY1201Confirm(UIViewController *source, NSString *title, NSString *message,
                                  NSString *confirmTitle, BOOL destructive, dispatch_block_t action);
FOUNDATION_EXPORT void DY1201ConfirmDelayed(UIViewController *source, NSString *title, NSString *message,
                                         NSTimeInterval delay, dispatch_block_t action);
FOUNDATION_EXPORT void DY1201ConfirmDelayedEmphasized(UIViewController *source, NSString *title, NSString *message,
                                                   NSArray<NSString *> *warnings, NSTimeInterval delay, dispatch_block_t action);
FOUNDATION_EXPORT NSAttributedString *DY1201WarningText(NSString *text, UIFont *font, UIColor *color,
                                                     NSArray<NSString *> *warnings);
FOUNDATION_EXPORT void DY1201InstallCoreHooks(void);
FOUNDATION_EXPORT void DY1201InstallSettingsHook(void);
FOUNDATION_EXPORT UIViewController *DY1201SettingsController(void);

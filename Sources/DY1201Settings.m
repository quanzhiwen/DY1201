#import "DY1201Core.h"
#import "DY1201LiveLikePolicy.h"
#import "DY1201SettingsPolicy.h"
#import <objc/runtime.h>

static UIImage *DY1201EntryIcon(void);
static NSString *DY1201BuildTimeLabel(void) {
    NSDateFormatter *formatter = [NSDateFormatter new];
    formatter.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
    formatter.timeZone = [NSTimeZone timeZoneForSecondsFromGMT:8 * 60 * 60];
    formatter.dateFormat = @"yyyy-MM-dd HH:mm";
    NSDate *date = [formatter dateFromString:DY1201BuildTime];
    if (!date) return DY1201BuildTime;
    formatter.dateFormat = @"yyyy年M月d日 HH:mm";
    return [[formatter stringFromDate:date] stringByAppendingString:@"（UTC+8）"];
}

static NSDictionary *DY1201Row(NSString *title, NSString *subtitle, NSString *kind, NSString *key, NSString *icon) {
    return @{@"title": title ?: @"", @"subtitle": subtitle ?: @"", @"kind": kind, @"key": key, @"icon": icon ?: @"circle"};
}
static NSDictionary *DY1201Options(NSString *title, NSString *key, NSArray *labels, NSArray *values) {
    NSMutableDictionary *row = [DY1201Row(title, @"", @"choice", key, @"slider.horizontal.3") mutableCopy];
    row[@"labels"] = labels; row[@"values"] = values; return row;
}
static NSDictionary *DY1201Range(NSString *title, NSString *key, double low, double high, NSString *unit) {
    NSMutableDictionary *row = [DY1201Row(title, @"", @"slider", key, @"slider.horizontal.3") mutableCopy];
    row[@"min"] = @(low); row[@"max"] = @(high); row[@"unit"] = unit; return row;
}
static NSDictionary *DY1201Section(NSString *title, NSString *footer, NSArray *rows) {
    return @{@"title": title, @"footer": footer ?: @"", @"rows": rows};
}
@interface DY1201SliderCell : UITableViewCell
@property(nonatomic, strong) UILabel *name;
@property(nonatomic, strong) UILabel *valueLabel;
@property(nonatomic, strong) UISlider *slider;
@property(nonatomic, copy) NSString *preferenceKey;
@property(nonatomic, copy) NSString *unit;
@end
@implementation DY1201SliderCell
- (instancetype)init {
    if ((self = [super initWithStyle:UITableViewCellStyleDefault reuseIdentifier:nil])) {
        self.backgroundColor = DY1201CardBackground(); self.selectionStyle = UITableViewCellSelectionStyleNone;
        _name = [UILabel new]; _name.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody];
        _name.adjustsFontForContentSizeCategory = YES; _name.numberOfLines = 0; _name.textColor = UIColor.labelColor;
        _valueLabel = [UILabel new]; _valueLabel.font = [UIFont monospacedDigitSystemFontOfSize:13 weight:UIFontWeightMedium];
        _valueLabel.textColor = DY1201Accent();
        [_valueLabel setContentCompressionResistancePriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
        UIStackView *top = [[UIStackView alloc] initWithArrangedSubviews:@[_name, _valueLabel]]; top.spacing = 12;
        _slider = [UISlider new]; _slider.minimumTrackTintColor = DY1201Accent();
        [_slider addTarget:self action:@selector(changed:) forControlEvents:UIControlEventValueChanged];
        UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:@[top, _slider]];
        stack.axis = UILayoutConstraintAxisVertical; stack.spacing = 7; stack.translatesAutoresizingMaskIntoConstraints = NO;
        [self.contentView addSubview:stack];
        [NSLayoutConstraint activateConstraints:@[
            [stack.leadingAnchor constraintEqualToAnchor:self.contentView.leadingAnchor constant:20],
            [stack.trailingAnchor constraintEqualToAnchor:self.contentView.trailingAnchor constant:-20],
            [stack.topAnchor constraintEqualToAnchor:self.contentView.topAnchor constant:15],
            [stack.bottomAnchor constraintEqualToAnchor:self.contentView.bottomAnchor constant:-12],
            [_slider.heightAnchor constraintGreaterThanOrEqualToConstant:36]
        ]];
    }
    return self;
}
- (void)updateValue {
    self.valueLabel.text = [NSString stringWithFormat:@"%.1f 秒", self.slider.value];
    self.slider.accessibilityValue = self.valueLabel.text;
}
- (void)changed:(UISlider *)slider {
    float value = roundf(slider.value * 100) / 100;
    if ([self.preferenceKey isEqualToString:@"liveLike.interval"]) value = DY1201LiveLikeInterval(slider.value);
    if ([self.preferenceKey isEqualToString:@"liveLike.pause"]) value = DY1201LiveLikePause(slider.value);
    slider.value = value; [self updateValue]; DY1201Set(self.preferenceKey, @(value));
}
@end

@interface DY1201SettingsViewController : UITableViewController <UIColorPickerViewControllerDelegate>
@property(nonatomic, copy) NSString *page;
@property(nonatomic, strong) NSArray *sections;
@property(nonatomic, copy) NSString *colorKey;
@property(nonatomic, weak) UIAlertController *numberAlert;
@property(nonatomic) BOOL needsRefresh;
@end
@implementation DY1201SettingsViewController
- (instancetype)initWithPage:(NSString *)page {
    if ((self = [super initWithStyle:UITableViewStyleInsetGrouped])) self.page = page;
    return self;
}
- (void)viewDidLoad {
    [super viewDidLoad];
    self.tableView.rowHeight = UITableViewAutomaticDimension; self.tableView.estimatedRowHeight = 72;
    self.tableView.sectionHeaderHeight = UITableViewAutomaticDimension;
    self.tableView.sectionFooterHeight = UITableViewAutomaticDimension;
    self.tableView.showsVerticalScrollIndicator = NO;
    self.tableView.opaque = YES; self.tableView.clipsToBounds = YES;
    self.tableView.separatorInset = UIEdgeInsetsMake(0, 20, 0, 20);
    self.tableView.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
    self.tableView.contentInsetAdjustmentBehavior = UIScrollViewContentInsetAdjustmentAutomatic;
    if (@available(iOS 15.0, *)) self.tableView.sectionHeaderTopPadding = 6;
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(preferencesChanged:) name:DY1201PreferencesChangedNotification object:nil];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(preferencesChanged:) name:UIApplicationDidBecomeActiveNotification object:nil];
    [self refresh];
}
- (void)viewWillAppear:(BOOL)animated { [super viewWillAppear:animated]; if (self.needsRefresh) [self refresh]; }
- (void)dealloc { [NSNotificationCenter.defaultCenter removeObserver:self]; }
- (UIStatusBarStyle)preferredStatusBarStyle { return DY1201InterfaceStyle() == UIUserInterfaceStyleDark ? UIStatusBarStyleLightContent : UIStatusBarStyleDarkContent; }
- (BOOL)isCurrentPage { return self.isViewLoaded && self.view.window && self.navigationController.topViewController == self; }
- (void)preferencesChanged:(NSNotification *)notification {
    NSString *key = notification.userInfo[@"key"];
    BOOL theme = !key.length || [key isEqualToString:@"appearance"] || [key isEqualToString:@"accent"];
    BOOL relevant = theme || [self.page isEqualToString:@"home"] || [self.page isEqualToString:@"about"] ||
        [key hasPrefix:[self.page stringByAppendingString:@"."]] || [key hasPrefix:@"liveLike."];
    if (!relevant) return;
    if (![self isCurrentPage]) { self.needsRefresh = YES; return; }
    if ([key isEqualToString:@"liveLike.interval"] || [key isEqualToString:@"liveLike.pause"]) return;
    [self refresh];
}
- (void)refresh {
    if (!NSThread.isMainThread) { dispatch_async(dispatch_get_main_queue(), ^{ [self refresh]; }); return; }
    CGPoint offset = self.tableView.contentOffset;
    BOOL first = self.sections == nil;
    self.needsRefresh = NO;
    [UIView performWithoutAnimation:^{
        DY1201StyleController(self); self.tableView.backgroundColor = DY1201Background(); self.tableView.separatorColor = UIColor.separatorColor;
        [self buildSections];
        [self.tableView reloadData];
        if (!first) [self.tableView setContentOffset:offset animated:NO];
    }];
}
- (void)buildSections {
    if ([self.page isEqualToString:@"home"]) {
        self.title = @"DY1201";
        self.sections = @[
            DY1201Section(@"直播", @"", @[
                DY1201Row(@"直播自动点赞", @"连点开始、目标次数与点赞进度", @"nav", @"liveLike", @"hand.thumbsup.fill")]),
            DY1201Section(@"设置", [NSString stringWithFormat:@"DY1201 %@ · 设置即时生效", DY1201Version], @[
                DY1201Row(@"外观", @"主题与点缀色", @"nav", @"appearance", @"paintpalette.fill"),
                DY1201Row(@"关于 DY1201", @"版本信息、开源项目与频道", @"nav", @"about", @"info.circle")])
        ];
    } else if ([self.page isEqualToString:@"liveLike"]) {
        self.title = @"直播自动点赞";
        self.sections = @[
            DY1201Section(@"连击开始本轮", @"开启后，在正在观看的直播画面连续点击（约 0.8 秒内连点 5 次）开始一轮，再次连点 5 次可随时停止。手动点击计次，插件自动点赞不计入。离开直播、切到后台或关闭开关也会结束本轮，返回后需重新连点。", @[
                DY1201Row(@"启用自动点赞", @"保留原有双击操作，每次手动开始", @"switch", @"liveLike.enabled", @"hand.thumbsup"),
                DY1201Row(@"每轮点赞次数", @"1–9999 次，默认 100 次", @"number", @"liveLike.target", @"number")]),
            DY1201Section(@"点赞节奏", @"点赞间隔支持 0.1–2 秒，默认 1 秒。每完成 20 次自动点赞，将下一次间隔调整为设定的休息时间（0.5–3 秒，默认 1.5 秒），且不短于点赞间隔；等待提交反馈时可能更久。修改本页设置会结束正在进行的任务。", @[
                DY1201Range(@"点赞间隔", @"liveLike.interval", .1, 2, @"秒"),
                DY1201Range(@"每 20 次休息", @"liveLike.pause", .5, 3, @"秒")]),
            DY1201Section(@"次数与显示", @"顶部仅显示“自动点赞中 已执行次数/目标次数”，不包含触发时的手动双击。达到目标后等待本轮提交结果，确认完成后提示自动收起。直播间总数还包含其他观众的点赞，并受刷新节奏和平台计数规则影响，实际增量以直播间显示为准。网络异常、提交受限或长时间未收到反馈时会停止本轮。\n\n间隔和休息时间越短、连续使用越频繁，越容易触发抖音的频率限制或风控，可能出现延迟、少计或暂停。建议优先使用默认节奏，按需设置次数；如遇异常，可延长间隔或休息时间、稍后再试。次数上限与短暂停顿用于控制连续操作，不代表免受风控。", @[
                DY1201Row(@"单行进度", @"显示本轮已执行次数，提交确认完成后自动收起。", @"info", @"liveLike.progress", @"info.circle")])
        ];
    } else if ([self.page isEqualToString:@"appearance"]) {
        self.title = @"外观";
        self.sections = @[
            DY1201Section(@"主题", @"跟随抖音时，插件页面会同步抖音的深浅色设置。独立主题仅作用于 DY1201 界面。", @[
                DY1201Options(@"背景主题", @"appearance", @[@"跟随抖音", @"浅色", @"深色"], @[@"system", @"light", @"dark"]),
                DY1201Row(@"点缀色", @"按钮、图标与卡片的统一色彩", @"color", @"accent", @"paintpalette")])
        ];
    } else {
        self.title = @"关于 DY1201";
        self.sections = @[
            DY1201Section(@"版本信息", @"", @[
                DY1201Row(@"插件名称", @"DY1201", @"info", @"pluginName", @"app.badge"),
                DY1201Row(@"版本号", DY1201Version, @"info", @"pluginVersion", @"number.circle"),
                DY1201Row(@"构建时间", DY1201BuildTimeLabel(), @"info", @"buildTime", @"clock")]),
            DY1201Section(@"项目与频道", @"", @[
                DY1201Row(@"开源项目", @"https://github.com/jijiang2333/DY1201", @"link", @"https://github.com/jijiang2333/DY1201", @"chevron.left.forwardslash.chevron.right"),
                DY1201Row(@"TG 频道", @"https://t.me/JiJiang_778", @"link", @"https://t.me/JiJiang_778", @"paperplane")]),
            DY1201Section(@"偏好管理", @"重置仅恢复 DY1201 设置。", @[
                DY1201Row(@"恢复默认设置", @"各项增强功能将关闭", @"danger", @"reset", @"arrow.counterclockwise")])
        ];
    }
}
- (NSInteger)numberOfSectionsInTableView:(UITableView *)tableView { return self.sections.count; }
- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section { return [self.sections[section][@"rows"] count]; }
- (NSString *)tableView:(UITableView *)tableView titleForHeaderInSection:(NSInteger)section { return self.sections[section][@"title"]; }
- (NSString *)tableView:(UITableView *)tableView titleForFooterInSection:(NSInteger)section { NSString *footer = self.sections[section][@"footer"]; return footer.length ? footer : nil; }
- (NSDictionary *)rowAt:(NSIndexPath *)path { return self.sections[path.section][@"rows"][path.row]; }
- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)path {
    NSDictionary *row = [self rowAt:path]; NSString *kind = row[@"kind"], *key = row[@"key"];
    if ([kind isEqualToString:@"slider"]) {
        DY1201SliderCell *cell = [DY1201SliderCell new]; cell.name.text = row[@"title"]; cell.preferenceKey = key; cell.unit = row[@"unit"];
        cell.slider.minimumValue = [row[@"min"] floatValue]; cell.slider.maximumValue = [row[@"max"] floatValue];
        cell.slider.value = DY1201Number(key); cell.slider.accessibilityLabel = row[@"title"]; [cell updateValue]; return cell;
    }
    UITableViewCell *cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleSubtitle reuseIdentifier:nil];
    cell.backgroundColor = DY1201CardBackground(); cell.textLabel.textColor = UIColor.labelColor;
    cell.textLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleBody]; cell.textLabel.adjustsFontForContentSizeCategory = YES;
    cell.textLabel.numberOfLines = 0; cell.textLabel.text = row[@"title"];
    cell.detailTextLabel.font = [UIFont preferredFontForTextStyle:UIFontTextStyleFootnote]; cell.detailTextLabel.adjustsFontForContentSizeCategory = YES;
    cell.detailTextLabel.numberOfLines = 0; cell.detailTextLabel.textColor = UIColor.secondaryLabelColor;
    cell.detailTextLabel.text = row[@"subtitle"]; cell.accessoryType = UITableViewCellAccessoryDisclosureIndicator;
    cell.imageView.image = DY1201MenuIcon(row[@"icon"]);
    cell.imageView.tintColor = DY1201Accent();
    cell.contentView.directionalLayoutMargins = NSDirectionalEdgeInsetsMake(17, 20, 17, 16);
    if ([kind isEqualToString:@"switch"]) {
        UISwitch *toggle = [UISwitch new]; toggle.on = DY1201Bool(key); toggle.onTintColor = DY1201Accent();
        toggle.accessibilityLabel = row[@"title"]; toggle.accessibilityHint = row[@"subtitle"];
        objc_setAssociatedObject(toggle, @selector(toggleChanged:), key, OBJC_ASSOCIATION_COPY_NONATOMIC);
        [toggle addTarget:self action:@selector(toggleChanged:) forControlEvents:UIControlEventValueChanged];
        cell.accessoryView = toggle; cell.selectionStyle = UITableViewCellSelectionStyleNone;
    } else if ([kind isEqualToString:@"choice"]) {
        id value = [DY1201Preferences() objectForKey:key]; NSUInteger index = [row[@"values"] indexOfObject:value];
        cell.detailTextLabel.text = index != NSNotFound ? row[@"labels"][index] : [NSString stringWithFormat:@"自定义 · %@", value ?: @""];
    } else if ([kind isEqualToString:@"number"]) {
        long long value = (long long)DY1201Number(key);
        if ([key isEqualToString:@"liveLike.target"]) value = DY1201LiveLikeTarget(DY1201Number(key));
        cell.detailTextLabel.text = value == 0 ? @"不限制 · 点击自定义" : [NSString stringWithFormat:@"%lld 次 · 点击修改", value];
    } else if ([kind isEqualToString:@"color"]) {
        cell.detailTextLabel.text = [DY1201String(key) uppercaseString];
        UIView *swatch = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 28, 28)];
        swatch.backgroundColor = DY1201ColorFromHex(DY1201String(key), DY1201Accent()); swatch.layer.cornerRadius = 14;
        swatch.layer.borderWidth = 1; swatch.layer.borderColor = [UIColor.separatorColor resolvedColorWithTraitCollection:self.traitCollection].CGColor;
        cell.accessoryView = swatch;
    } else if ([kind isEqualToString:@"danger"]) { cell.textLabel.textColor = UIColor.systemRedColor; cell.imageView.tintColor = UIColor.systemRedColor; }
    if ([kind isEqualToString:@"nav"] && ![key isEqualToString:@"appearance"] && ![key isEqualToString:@"about"]) {
        cell.detailTextLabel.text = [NSString stringWithFormat:@"%@ · %@", DY1201Bool([key stringByAppendingString:@".enabled"]) ? @"已开启" : @"未开启", row[@"subtitle"]];
    }
    if ([kind isEqualToString:@"info"]) { cell.accessoryType = UITableViewCellAccessoryNone; cell.selectionStyle = UITableViewCellSelectionStyleNone; }
    if ([kind isEqualToString:@"link"]) { cell.accessibilityTraits |= UIAccessibilityTraitLink; cell.detailTextLabel.textColor = DY1201Accent(); }
    return cell;
}
- (void)toggleChanged:(UISwitch *)toggle {
    NSString *key = objc_getAssociatedObject(toggle, @selector(toggleChanged:));
    DY1201Set(key, @(toggle.on));
}
- (void)editNumber:(NSDictionary *)row {
    NSString *key = row[@"key"];
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:row[@"title"]
        message:@"请输入 1–9999 的整数，默认 100。达到本轮目标并完成提交后停止；修改次数会结束正在进行的任务。" preferredStyle:UIAlertControllerStyleAlert];
    alert.overrideUserInterfaceStyle = DY1201InterfaceStyle(); alert.view.tintColor = DY1201Accent(); self.numberAlert = alert;
    __weak typeof(self) weakSelf = self;
    [alert addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.text = [NSString stringWithFormat:@"%u", DY1201LiveLikeTarget(DY1201Number(key))];
        field.keyboardType = UIKeyboardTypeNumberPad; field.clearButtonMode = UITextFieldViewModeWhileEditing;
        field.accessibilityLabel = row[@"title"];
        [field addTarget:weakSelf action:@selector(numberChanged:) forControlEvents:UIControlEventEditingChanged];
    }];
    [alert addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"保存" style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
        long long value = alert.textFields.firstObject.text.longLongValue;
        if (value >= 1 && value <= DY1201LiveLikeMaximumTarget) DY1201Set(key, @(value));
    }]];
    [self numberChanged:alert.textFields.firstObject]; [self presentViewController:alert animated:YES completion:nil];
}
- (void)numberChanged:(UITextField *)field {
    NSString *text = field.text ?: @"";
    NSCharacterSet *invalid = [[NSCharacterSet characterSetWithCharactersInString:@"0123456789"] invertedSet];
    BOOL valid = text.length > 0 && text.length <= 4 && [text rangeOfCharacterFromSet:invalid].location == NSNotFound &&
        text.longLongValue >= 1 && text.longLongValue <= DY1201LiveLikeMaximumTarget;
    self.numberAlert.actions.lastObject.enabled = valid;
}
- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)path {
    [tableView deselectRowAtIndexPath:path animated:YES]; NSDictionary *row = [self rowAt:path];
    NSString *kind = row[@"kind"], *key = row[@"key"];
    if ([kind isEqual:@"link"]) {
        NSURL *url = [NSURL URLWithString:key];
        if (![@[@"https://github.com/jijiang2333/DY1201", @"https://t.me/JiJiang_778"] containsObject:key]) return;
        [UIApplication.sharedApplication openURL:url options:@{} completionHandler:^(BOOL opened) {
            if (!opened) dispatch_async(dispatch_get_main_queue(), ^{ DY1201Toast(@"暂时无法打开链接，请稍后重试"); });
        }]; return;
    }
    if ([kind isEqualToString:@"nav"]) { DY1201PresentController(self, [[DY1201SettingsViewController alloc] initWithPage:key]); return; }
    if ([kind isEqualToString:@"number"]) { [self editNumber:row]; return; }
    if ([kind isEqualToString:@"choice"]) {
        UIAlertController *sheet = [UIAlertController alertControllerWithTitle:row[@"title"] message:nil preferredStyle:UIAlertControllerStyleActionSheet];
        sheet.overrideUserInterfaceStyle = DY1201InterfaceStyle(); sheet.view.tintColor = DY1201Accent();
        NSArray *values = row[@"values"], *labels = row[@"labels"];
        for (NSUInteger i = 0; i < values.count; i++) {
            NSString *title = [[DY1201Preferences() objectForKey:key] isEqual:values[i]] ? [labels[i] stringByAppendingString:@"  ✓"] : labels[i];
            [sheet addAction:[UIAlertAction actionWithTitle:title style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) { DY1201Set(key, values[i]); }]];
        }
        [sheet addAction:[UIAlertAction actionWithTitle:@"取消" style:UIAlertActionStyleCancel handler:nil]];
        sheet.popoverPresentationController.sourceView = [tableView cellForRowAtIndexPath:path];
        sheet.popoverPresentationController.sourceRect = [tableView cellForRowAtIndexPath:path].bounds;
        [self presentViewController:sheet animated:YES completion:nil]; return;
    }
    if ([kind isEqualToString:@"color"]) {
        self.colorKey = key; UIColorPickerViewController *picker = [UIColorPickerViewController new];
        picker.supportsAlpha = NO; picker.selectedColor = DY1201ColorFromHex(DY1201String(key), DY1201Accent()); picker.delegate = self;
        picker.title = row[@"title"]; picker.overrideUserInterfaceStyle = DY1201InterfaceStyle();
        [self presentViewController:picker animated:YES completion:nil]; return;
    }
    if ([key isEqualToString:@"reset"]) DY1201Confirm(self, @"恢复默认设置？", @"各项增强功能将关闭，样式恢复默认。", @"恢复默认", YES, ^{
        DY1201ResetSettings(); DY1201Toast(@"已恢复默认设置");
    });
}
- (void)colorPickerViewControllerDidSelectColor:(UIColorPickerViewController *)viewController {
    CGFloat r, g, b, a;
    if (![viewController.selectedColor getRed:&r green:&g blue:&b alpha:&a]) return;
    NSString *hex = [NSString stringWithFormat:@"#%02X%02X%02X", (int)round(r*255), (int)round(g*255), (int)round(b*255)];
    DY1201Set(self.colorKey, hex);
}
- (void)colorPickerViewControllerDidFinish:(UIColorPickerViewController *)viewController { [self refresh]; }
@end
UIViewController *DY1201SettingsController(void) { return [[DY1201SettingsViewController alloc] initWithPage:@"home"]; }

static UIImage *DY1201EntryIcon(void) {
    static UIImage *icon; static dispatch_once_t once;
    dispatch_once(&once, ^{
        UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(24, 24)];
        icon = [[renderer imageWithActions:^(__unused UIGraphicsImageRendererContext *context) {
            [UIColor.blackColor setStroke];
            UIBezierPath *outline = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(2, 2, 20, 20) cornerRadius:5]; outline.lineWidth = 1.6; [outline stroke];
            for (NSUInteger i = 0; i < 3; i++) {
                CGFloat y = 7 + i * 5, x = i == 1 ? 15 : 9;
                UIBezierPath *line = [UIBezierPath bezierPath]; line.lineWidth = 1.5; line.lineCapStyle = kCGLineCapRound;
                [line moveToPoint:CGPointMake(6, y)]; [line addLineToPoint:CGPointMake(x - 2, y)];
                [line moveToPoint:CGPointMake(x + 2, y)]; [line addLineToPoint:CGPointMake(18, y)]; [line stroke];
                UIBezierPath *knob = [UIBezierPath bezierPathWithOvalInRect:CGRectMake(x - 2, y - 2, 4, 4)]; knob.lineWidth = 1.5; [knob stroke];
            }
        }] imageWithRenderingMode:UIImageRenderingModeAlwaysTemplate];
    }); return icon;
}
static void (*DY1201OriginalSettingIconUpdate)(id, SEL);
static void DY1201SettingIconUpdate(id cell, SEL selector) {
    DY1201OriginalSettingIconUpdate(cell, selector);
    if (![DY1201Read(DY1201Read(cell, @"itemModel"), @"identifier") isEqual:@"DY1201.Settings"]) return;
    UIImageView *view = DY1201Read(cell, @"iconImageView");
    if ([view isKindOfClass:UIImageView.class]) {
        view.image = DY1201EntryIcon(); view.hidden = NO; view.alpha = 1; view.contentMode = UIViewContentModeScaleAspectFit;
        UILabel *title = DY1201Read(cell, @"titleLabel");
        UITraitCollection *traits = [cell traitCollection];
        UIColor *textColor = [title isKindOfClass:UILabel.class] ? [title.textColor resolvedColorWithTraitCollection:traits] : [UIColor.labelColor resolvedColorWithTraitCollection:traits];
        CGFloat r=0,g=0,b=0,a=1; [textColor getRed:&r green:&g blue:&b alpha:&a];
        view.tintColor = r * .2126 + g * .7152 + b * .0722 > .5 ? UIColor.whiteColor : UIColor.blackColor;
    }
}
static IMP DY1201OriginalSections;
static id DY1201SettingsSections(id owner, SEL selector) {
    id value = ((id (*)(id, SEL))DY1201OriginalSections)(owner, selector);
    if (![value isKindOfClass:NSArray.class]) return value;
    BOOL hasAccountSection = NO;
    for (id section in value) {
        if ([DY1201Read(section, @"sectionHeaderTitle") isEqual:@"账号"]) hasAccountSection = YES;
        id items = DY1201Read(section, @"itemArray"); if (![items isKindOfClass:NSArray.class]) continue;
        for (id item in items) if ([DY1201Read(item, @"identifier") isEqual:@"DY1201.Settings"]) return value;
    }
    Class settings = NSClassFromString(@"AWESettingsTableViewController");
    id controller = DY1201Read(owner, @"controllerDelegate");
    if (!DY1201SettingsIsMainPage(hasAccountSection, settings && [controller isKindOfClass:settings],
                                [DY1201Read(controller, @"onSearchStatus") boolValue])) return value;
    Class itemClass = NSClassFromString(@"AWESettingItemModel"), sectionClass = NSClassFromString(@"AWESettingSectionModel");
    if (!itemClass || !sectionClass) return value;
    id item = [itemClass new]; __weak id weakOwner = owner;
    BOOL valid = DY1201Write(item, @"identifier", @"DY1201.Settings");
    valid &= DY1201Write(item, @"title", @"DY1201");
    DY1201Write(item, @"detail", DY1201Version);
    valid &= DY1201Write(item, @"cellType", @26); valid &= DY1201Write(item, @"isEnable", @YES);
    valid &= DY1201Write(item, @"cellTappedBlock", ^{
        UIViewController *top = DY1201TopController();
        if ([top isKindOfClass:DY1201SettingsViewController.class]) return;
        id delegate = DY1201Read(weakOwner, @"controllerDelegate");
        UIViewController *source = [delegate isKindOfClass:UIViewController.class] ? delegate : nil;
        if (!source.isViewLoaded || !source.view.window) source = top;
        DY1201PresentController(source, DY1201SettingsController());
    });
    DY1201Write(item, @"type", @0); DY1201Write(item, @"colorStyle", @2);
    UIImage *entryIcon = DY1201EntryIcon();
    if (entryIcon) { DY1201Write(item, @"specificIconImage", entryIcon); DY1201Write(item, @"svgIconImageName", nil); }
    id section = [sectionClass new]; valid &= DY1201Write(section, @"itemArray", @[item]);
    DY1201Write(section, @"sectionHeaderHeight", @16); DY1201Write(section, @"type", @0);
    if (!valid) return value;
    NSMutableArray *result = [value mutableCopy]; [result insertObject:section atIndex:0]; return result;
}
void DY1201InstallSettingsHook(void) {
    if (!DY1201OriginalSettingIconUpdate) {
        Class cell = NSClassFromString(@"AWESettingsTableViewCell"); SEL update = NSSelectorFromString(@"updateSubviews");
        Method method = class_getInstanceMethod(cell, update); char result[8] = {0}; if (method) method_getReturnType(method, result, sizeof(result));
        DY1201RecordHook(@"设置页 · 黑白入口图标", method && method_getNumberOfArguments(method) == 2 && result[0] == 'v' && DY1201Hook(cell, update, (IMP)DY1201SettingIconUpdate, (IMP *)&DY1201OriginalSettingIconUpdate));
    }
    static BOOL installed; if (installed) return;
    Class cls = NSClassFromString(@"AWESettingsViewModel"); SEL selector = NSSelectorFromString(@"sectionDataArray");
    Method method = class_getInstanceMethod(cls, selector);
    if (method) {
        NSMethodSignature *signature = [NSMethodSignature signatureWithObjCTypes:method_getTypeEncoding(method)];
        if (signature.numberOfArguments == 2 && signature.methodReturnType[0] == '@')
            installed = DY1201Hook(cls, selector, (IMP)DY1201SettingsSections, &DY1201OriginalSections);
    }
    DY1201RecordHook(@"设置页 · DY1201入口", installed);
}

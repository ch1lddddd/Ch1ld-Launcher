// Minbcraft 1.2, 2026-12-13. GPL-3.0. Shared launcher appearance.
#pragma once
#import <UIKit/UIKit.h>

static inline UIColor *MBNight(void) {
    return [UIColor colorWithRed:0.035 green:0.074 blue:0.14 alpha:1];
}
static inline UIColor *MBPanel(void) {
    return [UIColor colorWithRed:0.085 green:0.137 blue:0.225 alpha:1];
}
static inline UIColor *MBSand(void) {
    return [UIColor colorWithRed:1 green:0.89 blue:0.71 alpha:1];
}
static inline UIColor *MBCloud(void) {
    return [UIColor colorWithRed:0.72 green:0.79 blue:0.91 alpha:1];
}
static inline UIFont *MBFont(CGFloat size, UIFontWeight weight) {
    UIFont *base = [UIFont systemFontOfSize:size weight:weight];
    UIFontDescriptor *desc = [base.fontDescriptor fontDescriptorWithDesign:UIFontDescriptorSystemDesignRounded];
    return desc ? [UIFont fontWithDescriptor:desc size:size] : base;
}
static inline void MBRound(UIView *v, CGFloat radius) {
    v.layer.cornerCurve = kCACornerCurveContinuous;
    v.layer.cornerRadius = radius;
    v.clipsToBounds = YES;
}
static inline UIImage *MBGlyph(NSString *symbol, UIColor *ink) {
    // Minbcraft 1.3: use the same original artwork as the iPhone Home Screen.
    static UIImage *tile;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(34,34)];
        tile = [[renderer imageWithActions:^(UIGraphicsImageRendererContext *ctx) {
            CGRect rect = CGRectMake(0,0,34,34);
            [[UIBezierPath bezierPathWithRoundedRect:rect cornerRadius:10] addClip];
            [[UIImage imageNamed:@"MinbMark"] drawInRect:rect];
        }] imageWithRenderingMode:UIImageRenderingModeAlwaysOriginal];
    });
    return tile;
}
static inline void MBStyleCell(UITableViewCell *cell, UITableView *table) {
    if (!cell) return;
    table.backgroundColor = MBNight();
    table.separatorStyle = UITableViewCellSeparatorStyleNone;
    table.tintColor = MBSand();
    cell.tintColor = MBSand();
    cell.backgroundColor = UIColor.clearColor;
    UIBackgroundConfiguration *bg = [UIBackgroundConfiguration clearConfiguration];
    bg.backgroundColor = MBPanel();
    bg.cornerRadius = 15;
    bg.backgroundInsets = NSDirectionalEdgeInsetsMake(2,5,2,5);
    cell.backgroundConfiguration = bg;
    cell.textLabel.font = MBFont(16,UIFontWeightMedium);
    cell.detailTextLabel.font = MBFont(13,UIFontWeightRegular);
    cell.detailTextLabel.textColor = MBCloud();
    MBRound(cell.imageView,10);
    if ([cell.accessoryView isKindOfClass:UITextField.class] ||
        [cell.accessoryView isKindOfClass:UIButton.class]) {
        MBRound(cell.accessoryView,12);
    }
}
static inline void MBStyleWindow(UIWindow *window) {
    window.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    window.backgroundColor = MBNight();
    window.tintColor = MBSand();
    UINavigationBarAppearance *bar = [UINavigationBarAppearance new];
    [bar configureWithOpaqueBackground];
    bar.backgroundColor = MBNight();
    bar.shadowColor = UIColor.clearColor;
    bar.titleTextAttributes = @{NSFontAttributeName:MBFont(18,UIFontWeightSemibold),
        NSForegroundColorAttributeName:UIColor.whiteColor};
    bar.largeTitleTextAttributes = @{NSFontAttributeName:MBFont(31,UIFontWeightBold)};
    UINavigationBar *nav = UINavigationBar.appearance;
    nav.standardAppearance = bar;
    nav.scrollEdgeAppearance = bar;
    nav.compactAppearance = bar;
    UIToolbarAppearance *tools = [UIToolbarAppearance new];
    [tools configureWithOpaqueBackground];
    tools.backgroundColor = MBNight();
    tools.shadowColor = UIColor.clearColor;
    UIToolbar.appearance.standardAppearance = tools;
    if (@available(iOS 15.0,*)) UIToolbar.appearance.scrollEdgeAppearance = tools;
    UISwitch.appearance.onTintColor = [UIColor colorWithRed:0.36 green:0.51 blue:0.79 alpha:1];
    UISegmentedControl.appearance.selectedSegmentTintColor = MBPanel();

}
static inline NSString *MBStageTitle(void) {
    if (!getenv("POJAV_HOME")) return nil;
    NSString *path = [@(getenv("POJAV_HOME")) stringByAppendingPathComponent:@"minb-launch-stage.txt"];
    NSString *stage = [NSString stringWithContentsOfFile:path encoding:NSUTF8StringEncoding error:nil];
    if (!stage) return nil;
    return @{@"vm-init":@"Java 初始化", @"java-entered":@"Java 自检",
             @"java-ready":@"准备游戏", @"game-loading":@"加载游戏", @"game-main":@"游戏运行"}[stage];
}

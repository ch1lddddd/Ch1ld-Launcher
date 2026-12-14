// Minbcraft changes, 2026-12-13: native launch dashboard and version selection.
// Derived from Amethyst under GPLv3. See LICENSE.
#import "ChNight.h"
#import <CommonCrypto/CommonDigest.h>
#import "installer/FabricInstallViewController.h"
#import "installer/ForgeInstallViewController.h"
#import "MinbTouch.h"
#import "LauncherMenuViewController.h"
#import "LauncherNewsViewController.h"
#import "LauncherNavigationController.h"
#import "LauncherPreferences.h"
#import "PLProfiles.h"
#import "utils.h"
#import "ios_uikit_bridge.h"

#import "authenticator/BaseAuthenticator.h"

@interface LauncherNewsViewController ()
@property(nonatomic,strong) UIButton *play;
@property(nonatomic,strong) UILabel *status;
@property(nonatomic,strong) UIView *indicator;
@property(nonatomic,strong) UIProgressView *meter;
@property(nonatomic,strong) UILabel *detail;
@property(nonatomic,strong) UIButton *identity;
@property(nonatomic,strong) UIView *settings,*home;
@property(nonatomic,strong) UIStackView *navTabs;
@property(nonatomic,strong) UILabel *transfer;
@property(nonatomic,strong) UIProgressView *transferBar;
@property(nonatomic) BOOL installing;
@property(nonatomic,weak) UIButton *quickButton;
@property(nonatomic,strong) NSArray *components;
@property(nonatomic,strong) NSData *profileData;
@end

@implementation LauncherNewsViewController
- (id)init {
    if ((self = [super init])) self.title = @"首页";
    return self;
}
- (NSString *)imageName { return @"MenuNews"; }

- (UILabel *)label:(NSString *)text size:(CGFloat)size weight:(UIFontWeight)weight {
    UILabel *label = [UILabel new];
    label.text = text;
    label.font = MBFont(size,weight);
    label.textColor = UIColor.whiteColor;
    label.adjustsFontSizeToFitWidth = YES;
    label.minimumScaleFactor = 0.7;
    return label;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    self.detail=[UILabel new];
    self.view.backgroundColor=[UIColor colorWithRed:.025 green:.069 blue:.18 alpha:1];
    self.home=[UIView new];self.home.translatesAutoresizingMaskIntoConstraints=NO;
    [self.view addSubview:self.home];
    UIStackView *right=CHColumns(self.home,@"26.4",self.detail);
    UIStackView *tabs=self.navTabs=[UIStackView new];tabs.spacing=6;
    tabs.distribution=UIStackViewDistributionFillEqually;
    [self.view addSubview:tabs]; tabs.translatesAutoresizingMaskIntoConstraints=NO;
    NSArray *names=@[@"首页",@"存档",@"版本",@"下载",@"指南",@"设置"];
    NSArray *icons=@[@"house.fill",@"folder",@"square.stack.3d.up",@"arrow.down.circle",@"book",@"slider.horizontal.3"];
    for (NSInteger i=0;i<names.count;i++) {
        UIButton *b=CHButton([@"  " stringByAppendingString:names[i]],icons[i],self,@selector(tab:));
        b.tag=i;b.accessibilityLabel=names[i];[tabs addArrangedSubview:b];
        if (!i) b.backgroundColor=CHBlue();
    }
    [NSLayoutConstraint activateConstraints:@[
        [tabs.topAnchor constraintEqualToAnchor:self.view.topAnchor constant:12],
        [tabs.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor constant:16],
        [tabs.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor constant:-16],
        [tabs.heightAnchor constraintEqualToConstant:44],
        [self.home.topAnchor constraintEqualToAnchor:tabs.bottomAnchor constant:4],
        [self.home.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],
        [self.home.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [self.home.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor]]];
    UIView *upper=[UIView new], *lower=[UIView new];
    [right addArrangedSubview:upper];
    self.identity=CHButton(nil,@"person.crop.circle.fill",self,@selector(account:));
    [self.identity.heightAnchor constraintEqualToConstant:60].active=YES;
    [right addArrangedSubview:self.identity];
    self.play = [UIButton buttonWithType:UIButtonTypeSystem];
    self.play.backgroundColor = MBSand();
    MBRound(self.play,20);
    self.play.titleLabel.font = MBFont(17,UIFontWeightBold);
    self.play.tintColor = MBNight();
    [self.play setImage:[UIImage systemImageNamed:@"play.fill"] forState:UIControlStateNormal];
    [self.play addTarget:self action:@selector(startGame:) forControlEvents:UIControlEventPrimaryActionTriggered];
    [self.play addTarget:self action:@selector(press:) forControlEvents:UIControlEventTouchDown | UIControlEventTouchDragEnter];
    [self.play addTarget:self action:@selector(releaseButton:) forControlEvents:UIControlEventTouchUpInside | UIControlEventTouchCancel | UIControlEventTouchDragExit | UIControlEventTouchUpOutside];
    self.indicator = [UIView new];
    MBRound(self.indicator,4);
    [self.indicator.widthAnchor constraintEqualToConstant:8].active = YES;
    [self.indicator.heightAnchor constraintEqualToConstant:8].active = YES;
    self.status = [self label:@"" size:13 weight:UIFontWeightMedium];
    self.status.textColor = MBCloud();
    self.status.accessibilityTraits |= UIAccessibilityTraitUpdatesFrequently;
    UIStackView *notice = [[UIStackView alloc] initWithArrangedSubviews:@[self.indicator,self.status]];
    notice.spacing = 8;
    notice.alignment = UIStackViewAlignmentCenter;
    self.meter = [[UIProgressView alloc] initWithProgressViewStyle:UIProgressViewStyleDefault];
    self.meter.progressTintColor = MBSand();
    self.meter.trackTintColor = MBPanel();
    MBRound(self.meter,2);
    self.meter.hidden = YES;

    [right addArrangedSubview:notice];
    [right addArrangedSubview:self.meter];
    [right addArrangedSubview:lower];
    [lower.heightAnchor constraintEqualToAnchor:upper.heightAnchor].active=YES;
    [right addArrangedSubview:self.play];
    self.play.backgroundColor=[UIColor colorWithRed:.56 green:.77 blue:1 alpha:1];
    [self.play.heightAnchor constraintEqualToConstant:56].active=YES;
    for (NSString *event in @[UIApplicationDidBecomeActiveNotification,@"MinbcraftProfileChanged",@"MinbcraftLaunchProgress"]) {
        [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(update:) name:event object:nil];
    }
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self.navigationController setToolbarHidden:YES animated:NO];
    self.navigationController.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    [self.navigationController setNavigationBarHidden:YES animated:NO];
    [self refreshStatus];
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    [self.navigationController setToolbarHidden:YES animated:NO];
    self.navigationController.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
}

- (void)update:(NSNotification *)note {
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{ [self refreshStatus]; });
    } else {
        [self refreshStatus];
    }
}

- (NSString *)chosen {
    return [NSUserDefaults.standardUserDefaults stringForKey:@"ChVersion"] ?: @"26.4";
}
- (void)account:(UIButton *)sender {
    if (!self.resumeGame) [sidebarViewController selectAccount:sender];
}
- (void)tab:(UIButton *)button {
    [self closeTouchSettings];
    if (!button.tag) return;
    if (button.tag==2) { [self versions];return; }
    if (button.tag==3) { [self downloads];return; }
    UIButton *link=[UIButton new];link.tag=button.tag==1?0:button.tag-3;
    [self openPage:link];
}
- (void)highlight:(NSInteger)idx {
    for(UIButton *b in self.navTabs.arrangedSubviews){
        b.selected=b.tag==idx;
        b.backgroundColor=b.selected?CHBlue():[CHBlue() colorWithAlphaComponent:.19];
    }
}
- (void)downloads {
    if (self.resumeGame || ![(LauncherNavigationController *)self.navigationController canChangeProfile]){
        showDialog(@"当前会话正在运行",@"关闭游戏会话后再安装加载器。");return;
    }
    UIStackView *rows=[UIStackView new];
    [self addCard:@"Fabric  ·  Minecraft 26.4" detail:@"使用官方配置，从 Fabric 官网下载 7 个组件。安装后在「版本」切换。" rows:rows];
    if(!self.transfer){
        self.transfer=[self label:@"等待下载" size:14 weight:UIFontWeightMedium];
        self.transfer.numberOfLines=2;
        self.transferBar=[UIProgressView new];self.transferBar.progressTintColor=CHBlue();
    }
    [rows addArrangedSubview:self.transfer];[rows addArrangedSubview:self.transferBar];
    UIButton *quick=CHButton(@"  下载并安装 Fabric 0.20.1",@"arrow.down.circle.fill",self,@selector(fabric:));
    self.quickButton=quick;quick.backgroundColor=CHBlue();quick.enabled=!self.installing;if(self.installing)[quick setTitle:@"  正在下载…" forState:UIControlStateNormal];
    [quick.heightAnchor constraintEqualToConstant:48].active=YES;[rows addArrangedSubview:quick];
    [rows addArrangedSubview:[self label:@"下载设置  ·  选择其他版本" size:15 weight:UIFontWeightSemibold]];
    for (int i=0;i<2;i++){
        UIButton *b=CHButton(i ? @"  NeoForge / Forge   ›" : @"  Fabric / Quilt   ›",@"slider.horizontal.3",self,@selector(install:));
        b.tag=i;b.enabled=!self.installing;
        [b.heightAnchor constraintEqualToConstant:46].active=YES;[rows addArrangedSubview:b];
    }
    [self showPage:@"下载中心" rows:rows];
}
- (void)versions {
    if (self.resumeGame) {showDialog(@"当前会话正在运行",@"切换版本前请保存退出并重新打开启动器。");return;}
    if (![(LauncherNavigationController *)self.navigationController canChangeProfile]) return;
    UIStackView *rows=[UIStackView new];
    [self addCard:@"Minecraft 26.4" detail:@"点选已安装的版本。添加加载器请前往「下载」。" rows:rows];
    NSMutableArray *ids=[NSMutableArray arrayWithObject:@"26.4"];
    NSString *path=[NSString stringWithFormat:@"%s/versions",getenv("POJAV_GAME_DIR")];
    for(NSString *v in [NSFileManager.defaultManager contentsOfDirectoryAtPath:path error:nil]){
        if ([v isEqual:@"26.4"] || [v containsString:@":"]) continue;
        NSData *data=[NSData dataWithContentsOfFile:[NSString stringWithFormat:@"%@/%@/%@.json",path,v,v]];
        id info=data?[NSJSONSerialization JSONObjectWithData:data options:0 error:nil]:nil;
        if ([info isKindOfClass:NSDictionary.class] && [info[@"id"] isEqual:v] && [info[@"inheritsFrom"] isEqual:@"26.4"]) [ids addObject:v];
    }
    for(NSString *v in ids){
        UIButton *b=CHButton([@"  " stringByAppendingString:[v isEqual:@"26.4"]?@"原版 26.4":v],[v isEqual:self.chosen]?@"checkmark.circle.fill":@"circle",self,@selector(pick:));
        b.accessibilityIdentifier=v;[b.heightAnchor constraintEqualToConstant:46].active=YES;[rows addArrangedSubview:b];
    }
    [self showPage:@"版本库" rows:rows];
}
- (void)pick:(UIButton *)b {
    [NSUserDefaults.standardUserDefaults setObject:b.accessibilityIdentifier forKey:@"ChVersion"];
    [self closeTouchSettings];[self selectGameProfile];[self refreshStatus];
}
// Pinned official 26.4 profile from meta.fabricmc.net/v2/versions/loader/26.4/0.20.1/profile/json.
// Keep a small copy so a metadata outage cannot block a retry.
- (void)finishFabric:(NSString *)reason {
    self.installing=NO;
    self.transfer.text=reason ?: @"已安装 Fabric 0.20.1  ·  前往「版本」选择";
    self.transfer.textColor=reason ? UIColor.systemOrangeColor : UIColor.systemMintColor;
    if (!reason) self.transferBar.progress=1;
    self.quickButton.enabled=YES;
    [self.quickButton setTitle:reason ? @"  重试下载" : @"  重新校验" forState:UIControlStateNormal];
    if (self.quickButton.window) {
        UIButton *b=self.navTabs.arrangedSubviews[3];
        [self tab:b];
        [self.quickButton setTitle:reason ? @"  重试下载" : @"  重新校验" forState:UIControlStateNormal];
    }
}
- (BOOL)validJar:(NSData *)data hash:(NSString *)hash {
    if(data.length<22 || data.length>32*1024*1024 || memcmp(data.bytes,"PK\003\004",4))return NO;
    if(!hash) return NO;
    unsigned char digest[CC_SHA256_DIGEST_LENGTH];
    CC_SHA256(data.bytes,(CC_LONG)data.length,digest);
    NSMutableString *hex=[NSMutableString new];
    for(int j=0;j<CC_SHA256_DIGEST_LENGTH;j++)[hex appendFormat:@"%02x",digest[j]];
    return [hex isEqualToString:hash];
}
- (void)fetchFabric:(NSUInteger)i retry:(BOOL)retry {
    NSString *root=[NSString stringWithUTF8String:getenv("POJAV_GAME_DIR")];
    NSFileManager *fm=NSFileManager.defaultManager;
    NSError *error=nil;
    if(i==self.components.count){
        NSString *dir=[root stringByAppendingPathComponent:@"versions/fabric-loader-0.20.1-26.4"];
        NSString *file=[dir stringByAppendingPathComponent:@"fabric-loader-0.20.1-26.4.json"];
        if(![fm createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:&error] ||
            ![self.profileData writeToFile:file options:NSDataWritingAtomic error:&error]){
            [self finishFabric:error.localizedDescription ?: @"无法写入版本配置"];return;
        }
        [self finishFabric:nil];return;
    }
    NSDictionary *item=self.components[i];
    NSArray *parts=[item[@"name"] componentsSeparatedByString:@":"];
    NSString *path=[NSString stringWithFormat:@"%1$@/%2$@/%3$@/%2$@-%3$@.jar",[parts[0] stringByReplacingOccurrencesOfString:@"." withString:@"/"],parts[1],parts[2]];
    NSString *file=[[root stringByAppendingPathComponent:@"libraries"] stringByAppendingPathComponent:path];
    self.transferBar.progress=(float)i/self.components.count;
    NSString *label=[NSString stringWithFormat:@"%lu / %lu  ·  %@",(unsigned long)i+1,(unsigned long)self.components.count,parts[1]];
    self.transfer.text=[NSString stringWithFormat:@"%@  %@",retry?@"正在重试":@"正在下载",label];
    NSString *sha=item[@"sha256"] ?: @"d0c5a082e07410aaff9de7ab196aa6b4236002870f9ba3ad5c1260fcce5110ad";
    if([self validJar:[NSData dataWithContentsOfFile:file] hash:sha]){
        [self fetchFabric:i+1 retry:NO];return;
    }
    NSString *address=[@"https://maven.fabricmc.net/" stringByAppendingString:path];
    NSURLRequest *request=[NSURLRequest requestWithURL:[NSURL URLWithString:address] cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:25];
    [[NSURLSession.sharedSession dataTaskWithRequest:request completionHandler:^(NSData *data,NSURLResponse *response,NSError *network){
        dispatch_async(dispatch_get_main_queue(),^{
            NSInteger code=[(NSHTTPURLResponse *)response statusCode];
            if(network || code!=200 || ![response.URL.host isEqual:@"maven.fabricmc.net"]){
                if(!retry && (network || code>=500)){[self fetchFabric:i retry:YES];return;}
                NSString *why=network?[NSString stringWithFormat:@"%@ (%ld)",network.localizedDescription,(long)network.code]:[NSString stringWithFormat:@"HTTP %ld",(long)code];
                [self finishFabric:[NSString stringWithFormat:@"%@%@  ·  %@",label,@"",why]];return;
            }
            if(![self validJar:data hash:sha]){[self finishFabric:[label stringByAppendingString:@"  ·  校验失败"]];return;}
            NSError *err=nil;
            if(![fm createDirectoryAtPath:file.stringByDeletingLastPathComponent withIntermediateDirectories:YES attributes:nil error:&err] ||
               ![data writeToFile:file options:NSDataWritingAtomic error:&err]){
                [self finishFabric:err.localizedDescription ?: @"文件写入失败"];return;
            }
            [self fetchFabric:i+1 retry:NO];
        });
    }] resume];
}
- (void)fabric:(UIButton *)sender {
    if(self.installing)return;
    self.installing=YES;
    sender.enabled=NO;
    [sender setTitle:@"  正在下载…" forState:UIControlStateNormal];
    self.transfer.textColor=UIColor.whiteColor;
    self.profileData=[[NSData alloc]initWithBase64EncodedString:@"eyJpZCI6ImZhYnJpYy1sb2FkZXItMC4yMC4xLTI2LjQiLCJpbmhlcml0c0Zyb20iOiIyNi40IiwicmVsZWFzZVRpbWUiOiIyMDI2LTEyLTEzVDE2OjA0OjA4KzAwMDAiLCJ0aW1lIjoiMjAyNi0xMi0xM1QxNjowNDowOCswMDAwIiwidHlwZSI6InJlbGVhc2UiLCJtYWluQ2xhc3MiOiJuZXQuZmFicmljbWMubG9hZGVyLmltcGwubGF1bmNoLmtub3QuS25vdENsaWVudCIsImFyZ3VtZW50cyI6eyJnYW1lIjpbXSwianZtIjpbIi1YWDorVW5sb2NrRGlhZ25vc3RpY1ZNT3B0aW9ucyIsIi1YWDotVXNlQkFTRTY0SW50cmluc2ljcyIsIi1ERmFicmljTWNFbXU9IG5ldC5taW5lY3JhZnQuY2xpZW50Lm1haW4uTWFpbiAiXX0sImxpYnJhcmllcyI6W3sibmFtZSI6Im9yZy5vdzIuYXNtOmFzbTo5LjEwLjEiLCJ1cmwiOiJodHRwczovL21hdmVuLmZhYnJpY21jLm5ldC8iLCJtZDUiOiI5Y2I3MjA4MDQzOGFjZjI3ZjI2MDcwMDJlMTQ0NGE3YiIsInNoYTEiOiJhZGEyMTQxYzBjYzUyZWU4ZjVjNDhjZDVmYTRjZTBlNzk0ZjIyMjM2Iiwic2hhMjU2IjoiZWQ4MjVkMTBhYjEzOTljOGMwY2I2NjllNjg4Y2YwYzhjODI2MjliNGM4Mzk5YjU4MzUyYjY4ZTkyY2ExMGZjYiIsInNoYTUxMiI6IjhkYjZlZmEzN2Q0ZDU2OWJmMmI5NWQ5MDkzMWI4MDY0Zjg3ZWQ5MjhkMjBiYmY4ZDhlN2ZhNjE4MmU5YTExZDMyZTZhMmNjMDM0YTNkMTczYTM4ZWU3MGNlMmVhOWYyMGY1MmY5ZDg3MzBkOTQwMWQyYmM2MDYwNjc0YzE4OTI4Iiwic2l6ZSI6MTI2MTUxfSx7Im5hbWUiOiJvcmcub3cyLmFzbTphc20tYW5hbHlzaXM6OS4xMC4xIiwidXJsIjoiaHR0cHM6Ly9tYXZlbi5mYWJyaWNtYy5uZXQvIiwibWQ1IjoiNmRkOTAxMWVjODdmNjVlNGIyZTE0ZTkzOGM0MTE4ZTQiLCJzaGExIjoiOGQ0OWYxNGQ1MWY2MzJjYjFkODdjODhkMWNlYWY1MGRiMGQ4YWYxYiIsInNoYTI1NiI6ImRlZGU3NWEyMTMwNmI2NTk3NGVjZDhmODcxMTRmZjY5NzBmMDlmYjc5NDE1N2E0Y2EwOWFiMjVjODg4YzJiZmMiLCJzaGE1MTIiOiIwNTQyYTkwYmUzOGY4MWUzOWVmNDNhOTI1MzYzMGEyZDU5ZjgyYzE3YzI0NDkyZjAwNWM2NzYxOTU2MTMwOGFmYmJkMjNiZjg1MDRkM2U4M2IxZDRjZWJlNTc0NjEyNmRhNzYwMzc0NzNkZGFjMzA3MWIwMjhjMmFlMjc5Mjk2YiIsInNpemUiOjM1MTQwfSx7Im5hbWUiOiJvcmcub3cyLmFzbTphc20tY29tbW9uczo5LjEwLjEiLCJ1cmwiOiJodHRwczovL21hdmVuLmZhYnJpY21jLm5ldC8iLCJtZDUiOiI4ZWVlMGIxYmRkMDQ2YmFmNDcyZWI4M2RkNWU2YmI0NCIsInNoYTEiOiI0MjI5ZTRjNTVmZDhlMDFjMjNmOWZlOTg4NDA3NWNjNjI4YWFjYzUwIiwic2hhMjU2IjoiNmQwYWJlZmI3Y2JmOTcyZWExNmVkYjM3ZWMxNDgzNTM3MjUwNTA2M2E0NWY5NzZhYjdlYTg4OWVkOTQ5Nzg5NSIsInNoYTUxMiI6Ijg1NDBhOGY5YTYzYjIyYmFlNTRmYzUwMWYyZGE0MDVjMmMxYzQ1ZmExMzkyMWExMTkzNjI5Y2ZiZmJiNzE2NDczZjhhMTk5ODQ1NTlhZjdiMGIxZWEzODE0ZDQzOWVjNDQ1ZWExY2ZlYjE1OWJmOTIyYmI3ZTYwYTQwYWNmODIzIiwic2l6ZSI6NzQ4NDB9LHsibmFtZSI6Im9yZy5vdzIuYXNtOmFzbS10cmVlOjkuMTAuMSIsInVybCI6Imh0dHBzOi8vbWF2ZW4uZmFicmljbWMubmV0LyIsIm1kNSI6IjYyNTQxZTFkYzYyMzMxNDA4ZWYzMTMxNzU1NWJmNGZhIiwic2hhMSI6ImUyNDQzMzJhMTc1NjRjMWQxNTcyNDQ5Mzk5YTg0MmRlMzU4ODFiZTIiLCJzaGEyNTYiOiIzZGZiMGQ1YjZhMTA2Y2Q0MGI1YjI1MGUzOTkzNWZiZjJmOTI3ZjQ0Nzc1NDZhNTM2OWEzYWM2MDljZjA1MDZiIiwic2hhNTEyIjoiMmZmZTViYmZhYzUzYmJhY2MxZTRlNDc0NjI4YjQyNDdmYjFjNWY1OTIwMTdmMzkzYTMyN2IzZjJkMmE3MmEzMzgyNjNmMmY2NTQ5YTQyY2VhNTdhNDJmNjc2Yjk2NzE1M2ExMGEyMmFhZTQ2YWZmZWQ4MzYwOGY3NGRhZjM3NjgiLCJzaXplIjo1MTk1OH0seyJuYW1lIjoib3JnLm93Mi5hc206YXNtLXV0aWw6OS4xMC4xIiwidXJsIjoiaHR0cHM6Ly9tYXZlbi5mYWJyaWNtYy5uZXQvIiwibWQ1IjoiZDA4OTJlY2IyMDk4Njc4MDVlN2QyNDE4ZTVkYzZjNDIiLCJzaGExIjoiN2JiOWQ0NTBlOGQ0Y2JmOWY5ZTA0MDk2YzQ0YmJmZTdmYmE4MGIxNSIsInNoYTI1NiI6IjFiYjk5ZDA5MWZiYTI1OTdkYzZkNTExOTNlOWJiY2YwZDg0NDdlN2VkOTZiZDhmMDE5OGIxODE1MmYwOTY1NWMiLCJzaGE1MTIiOiI3MzMwZGVkOTgxZGRlYjAxYjMwMmNiYTEyZDU2YjQxOTIwN2I2YjAyZWJmYWY4MTRjYmJjM2QyZDJkMTA1NWUwNTUyOTRjZTEwOGFjOWU0ZGU5ZTFkMGYzYzRlMDA2NGYxMzNlODdlODA4NTkyMjI0MWMxYTJlNWZhMWZlZGQyYyIsInNpemUiOjk1NjI4fSx7Im5hbWUiOiJuZXQuZmFicmljbWM6c3BvbmdlLW1peGluOjAuMTcuNSttaXhpbi4wLjguNyIsInVybCI6Imh0dHBzOi8vbWF2ZW4uZmFicmljbWMubmV0LyIsIm1kNSI6IjVmZDY5ZmIxMTgwMWM1MmQ4OGE4NTRmZmUwNWViODM5Iiwic2hhMSI6IjBjZWY4NTE5YTkxMTI5ZDBjMjFmYTAzYmI5Mzc4ZjBlOGNhODEwZTUiLCJzaGEyNTYiOiIwM2YwMDY1MDIzYmZjMzA0NWQ3MWJmYjk5ODcyNDUxZDlhZDVhMDgwMGE1YTBkYWMzNGFiOGM3ZDVjMTM0ZjVkIiwic2hhNTEyIjoiNTYyMjA4MGY3NTk0ZWFhYWU2Y2EwZWVkNTA5NmFlMzQxODM1ZjdhYjM1N2ExMDNjM2JiZDg3ODQzNjg0YThjMGI5YWJhYTI5MjI3MTA0YzBkNDUyNDVhOTExYzI1NzUyZjhhYjM0OWNhNWNkNWI2NDFlOThkNThkYWJjMTFhM2IiLCJzaXplIjoxNTUxNTkzfSx7Im5hbWUiOiJuZXQuZmFicmljbWM6ZmFicmljLWxvYWRlcjowLjIwLjEiLCJ1cmwiOiJodHRwczovL21hdmVuLmZhYnJpY21jLm5ldC8ifV19" options:0];
    NSDictionary *profile=[NSJSONSerialization JSONObjectWithData:self.profileData options:NSJSONReadingMutableContainers error:nil];
    self.components=profile[@"libraries"];
    if(self.components.count!=7 || ![profile[@"inheritsFrom"] isEqual:@"26.4"]){[self finishFabric:@"配置无效"];return;}
    [self fetchFabric:0 retry:NO];
}
- (void)install:(UIButton *)b {
    if(self.installing){showDialog(@"请等待当前任务完成",self.transfer.text);return;}
    UIViewController *vc=b.tag?(UIViewController *)[ForgeInstallViewController new]:[FabricInstallViewController new];
    UINavigationController *nav=[[UINavigationController alloc]initWithRootViewController:vc];
    nav.modalPresentationStyle=UIModalPresentationFormSheet;
    nav.overrideUserInterfaceStyle=UIUserInterfaceStyleDark;
    [self.splitViewController presentViewController:nav animated:YES completion:nil];
}
- (void)refreshStatus {
    self.detail.text=[@"Minecraft   ·   " stringByAppendingString:[self.chosen isEqual:@"26.4"]?@"Java 原版":self.chosen];
    NSString *user=BaseAuthenticator.current.authData[@"username"] ?: @"登录 Microsoft";
    [self.identity setTitle:[NSString stringWithFormat:@"   %@   ›",user] forState:UIControlStateNormal];
    self.identity.enabled=!self.resumeGame;
    if (self.resumeGame) {
        self.indicator.backgroundColor=UIColor.systemTealColor;
        self.status.text=@"游戏已就绪 · 保留当前会话";
        [self.play setTitle:@"   返回游戏" forState:UIControlStateNormal];
        return;
    }
    LauncherNavigationController *nav = (id)self.navigationController;
    if (![nav isKindOfClass:LauncherNavigationController.class]) return;
    BOOL available = nav.canChangeProfile;
    BOOL signedIn = BaseAuthenticator.current.authData[@"username"] != nil;
    self.play.enabled = available;
#ifdef CH1LD_ZERO
    BOOL ready = YES;
#else
    BOOL ready = isJITEnabled(false);
#endif
    self.indicator.backgroundColor = ready ? UIColor.systemTealColor : MBSand();
    self.meter.hidden = available || !nav.progressViewMain.observedProgress;
    self.meter.progress = nav.progressViewMain.observedProgress.fractionCompleted;
    self.play.alpha = available ? 1.0 : 0.78;
    NSString *jar = [NSString stringWithFormat:@"%s/versions/26.4/26.4.jar", getenv("POJAV_GAME_DIR")];
    BOOL installed = [NSFileManager.defaultManager fileExistsAtPath:jar];
    NSString *action = signedIn ? (installed ? @"启动游戏" : @"下载并启动") : @"登录并启动";
    [self.play setTitle:available ? [@"   " stringByAppendingString:action] : @"   准备中…" forState:UIControlStateNormal];
#ifdef CH1LD_ZERO
    NSString *hint = installed ? @"Java 25 Zero · 免 JIT 实验版" : @"首次联网下载 26.4 · 免 JIT 实验版";
#else
    NSString *hint = installed ? (ready ? @"JIT 已就绪" : @"连接电脑后自动启用 JIT") : @"首次联网下载 26.4 · 需要电脑辅助";
#endif
    self.status.text = available ? hint : (nav.progressText.text.length ? nav.progressText.text : @"正在准备游戏…");
}

- (UIView *)toggleRow:(NSString *)name key:(NSString *)key initial:(BOOL)initial {
    UISwitch *toggle=[UISwitch new];
    toggle.accessibilityLabel=name;
    toggle.accessibilityIdentifier=key;
    toggle.on=MBSetting(key,initial);
    toggle.onTintColor=UIColor.systemTealColor;
    [toggle addTarget:self action:@selector(saveToggle:) forControlEvents:UIControlEventValueChanged];
    UILabel *label=[self label:name size:15 weight:UIFontWeightMedium];
    UIStackView *row=[[UIStackView alloc] initWithArrangedSubviews:@[label,toggle]];
    row.alignment=UIStackViewAlignmentCenter;
    [row.heightAnchor constraintEqualToConstant:42].active=YES;
    return row;
}
- (void)saveToggle:(UISwitch *)toggle {
    [NSUserDefaults.standardUserDefaults setBool:toggle.on forKey:toggle.accessibilityIdentifier];
}
- (UIView *)sliderRow:(NSString *)name key:(NSString *)key min:(int)lo max:(int)hi initial:(int)value {
    UILabel *label=[self label:name size:14 weight:UIFontWeightSemibold];
    UILabel *number=[self label:@"" size:13 weight:UIFontWeightMedium];
    number.textColor=MBSand();
    number.tag=42;
    number.textAlignment=NSTextAlignmentRight;
    UIStackView *line=[[UIStackView alloc] initWithArrangedSubviews:@[label,number]];
    line.distribution=UIStackViewDistributionFillEqually;
    UISlider *slider=[UISlider new];
    slider.minimumValue=lo; slider.maximumValue=hi;
    slider.value=MBSetting(key,value);
    slider.accessibilityLabel=name;
    slider.accessibilityIdentifier=key;
    slider.minimumTrackTintColor=MBSand();
    [slider addTarget:self action:@selector(saveSlider:) forControlEvents:UIControlEventValueChanged];
    UIStackView *row=[[UIStackView alloc] initWithArrangedSubviews:@[line,slider]];
    row.axis=UILayoutConstraintAxisVertical;
    [self saveSlider:slider];
    return row;
}
- (void)saveSlider:(UISlider *)slider {
    NSString *key=slider.accessibilityIdentifier;
    NSInteger value=lround(slider.value);
    NSString *unit=[key isEqual:@"ChHold"] ? @"ms" :
        (([key isEqual:@"ChBottom"] || [key isEqual:@"MinbStickDiameter"]) ? @"pt" : @"%");
    if ([key isEqual:@"ChHeap"]) unit=@"MB";
    UILabel *label=(UILabel *)[slider.superview viewWithTag:42];
    label.text=[NSString stringWithFormat:@"%ld %@",(long)value,unit];
    slider.accessibilityValue=label.text;
    [NSUserDefaults.standardUserDefaults setInteger:value forKey:key];
}
- (void)openPage:(UIButton *)tile {
    if (self.settings) return;
    if (tile.tag==2) {
        UIStackView *options=[UIStackView new];
        for(int i=0;i<2;i++){
            UIButton *b=CHButton(i?@"  高级设置":@"  触控与显示",i?@"cpu":@"hand.tap",self,@selector(settingsPage:));
            b.tag=i;[b.heightAnchor constraintEqualToConstant:54].active=YES;[options addArrangedSubview:b];
        }
        [self showPage:@"设置" rows:options];return;
    }
    UIStackView *rows=[UIStackView new];
    if (tile.tag==1) {
        for (NSArray *entry in @[
            @[@"移动与视角",@"左下摇杆移动。滑动转向时，另一指可以同时点按。"],
            @[@"攻击与使用",@"左侧点按攻击，右侧点按使用。长按可持续操作。"],
            @[@"跳跃与骑乘",@"平地轻点跳跃、长按潜行。水中长按上浮，梯子和脚手架上长按攀爬。相邻按键可下潜、潜行或沿脚手架下降。创造模式双击切换飞行。骑乘和睡觉时右上角显示离开按钮。"],
            @[@"背包与数量",@"点物品栏旁的 ··· 打开背包。选择物品后拖动滑条，确认后点目标格放置。选 0 或点空白处取消。"],
            @[@"文字输入",@"点文本框，再点右上角的「输入」。设置里可恢复自动弹出。"],
            @[@"保存与返回",@"点 × 打开暂停菜单，保存退出后可在首页返回当前游戏。"]])
            [self addCard:entry[0] detail:entry[1] rows:rows];
        [self showPage:@"操作指南" rows:rows];
        return;
    }
    NSString *root=[NSString stringWithFormat:@"%s/%@/saves",getenv("POJAV_GAME_DIR"),[self.chosen isEqual:@"26.4"]?@"Minbcraft-26.4":[@"Ch1ld-" stringByAppendingString:self.chosen]];
    NSFileManager *fm=NSFileManager.defaultManager;
    NSMutableArray *worlds=[NSMutableArray array];
    for (NSString *name in [fm contentsOfDirectoryAtPath:root error:nil]) {
        NSString *level=[[root stringByAppendingPathComponent:name] stringByAppendingPathComponent:@"level.dat"];
        NSDate *date=[fm attributesOfItemAtPath:level error:nil].fileModificationDate;
        if (date) [worlds addObject:@{@"name":name,@"date":date}];
    }
    [worlds sortUsingDescriptors:@[[NSSortDescriptor sortDescriptorWithKey:@"date" ascending:NO]]];
    if (!worlds.count) [self addCard:@"还没有本地存档" detail:@"在游戏的单人模式中创建世界并保存后，这里会显示存档。" rows:rows];
    for (NSDictionary *world in worlds) {
        NSString *date=[NSDateFormatter localizedStringFromDate:world[@"date"] dateStyle:NSDateFormatterMediumStyle timeStyle:NSDateFormatterShortStyle];
        [self addCard:world[@"name"] detail:[@"最近保存  ·  " stringByAppendingString:date] rows:rows];
    }
    [self showPage:[NSString stringWithFormat:@"世界存档  ·  %lu",(unsigned long)worlds.count] rows:rows];
}
- (void)addCard:(NSString *)name detail:(NSString *)detail rows:(UIStackView *)rows {
    UILabel *heading=[self label:name size:16 weight:UIFontWeightSemibold];
    heading.textColor=MBSand();
    UILabel *body=[self label:detail size:14 weight:UIFontWeightRegular];
    body.numberOfLines=0; body.adjustsFontSizeToFitWidth=NO; body.textColor=MBCloud();
    UIStackView *card=[[UIStackView alloc] initWithArrangedSubviews:@[heading,body]];
    card.axis=UILayoutConstraintAxisVertical; card.spacing=7;
    card.backgroundColor=MBNight(); MBRound(card,16);
    card.layoutMarginsRelativeArrangement=YES;
    card.layoutMargins=UIEdgeInsetsMake(13,15,13,15);
    [rows addArrangedSubview:card];
}
- (void)settingsPage:(UIButton *)sender {
    [self closeTouchSettings];
    if (!sender.tag) { [self showTouchSettings]; return; }
    UIStackView *rows=[UIStackView new];
    [self addCard:@"Java 25    ·    26.4" detail:@"下次启动生效。自动内存开启时忽略手动上限。" rows:rows];
    [rows addArrangedSubview:[self toggleRow:@"自动分配内存" key:@"ChAuto" initial:YES]];
    [rows addArrangedSubview:[self sliderRow:@"内存上限" key:@"ChHeap" min:1024 max:4096 initial:2048]];
    [rows addArrangedSubview:[self toggleRow:@"记录垃圾回收日志" key:@"ChGC" initial:NO]];
    [self showPage:@"高级设置" rows:rows];
}
- (void)showTouchSettings {
    if (self.settings) { [self closeTouchSettings]; return; }
    UILabel *tip=[self label:@"两侧都可滑动转向，另一指轻点或长按操作。" size:12 weight:UIFontWeightMedium];
    tip.textColor=MBCloud();
    UIStackView *rows=[[UIStackView alloc] initWithArrangedSubviews:@[
        [self toggleRow:@"显示帧率" key:@"Ch1ldShowFPS" initial:NO],
        [self toggleRow:@"点击输入才弹出键盘" key:@"ChManual" initial:YES],
        [self toggleRow:@"背包拿取数量条" key:@"ChPicker" initial:YES],
        [self toggleRow:@"显示聊天键" key:@"ChChat" initial:YES],
        [self sliderRow:@"物品栏底部留白" key:@"ChBottom" min:20 max:60 initial:26],
        [self sliderRow:@"视角灵敏度" key:@"ChLook" min:30 max:220 initial:100],
        [self sliderRow:@"长按时间" key:@"ChHold" min:180 max:650 initial:350],
        [self sliderRow:@"摇杆直径" key:@"MinbStickDiameter" min:80 max:168 initial:116],
        [self sliderRow:@"控件不透明度" key:@"ChOpacity" min:30 max:100 initial:80],
        [self toggleRow:@"反转纵向视角" key:@"ChInvert" initial:NO],tip]];
    [self showPage:@"游戏设置" rows:rows];
}
- (void)showPage:(NSString *)name rows:(UIStackView *)rows {
    [self.settings removeFromSuperview];self.home.hidden=YES;
    [self highlight:[name hasPrefix:@"世界"]?1:[name isEqual:@"版本库"]?2:[name isEqual:@"下载中心"]?3:[name isEqual:@"操作指南"]?4:5];
    UIView *shade=self.settings=[UIView new];
    shade.translatesAutoresizingMaskIntoConstraints=NO;
    [self.view addSubview:shade];
    [NSLayoutConstraint activateConstraints:@[
        [shade.topAnchor constraintEqualToAnchor:self.home.topAnchor],
        [shade.bottomAnchor constraintEqualToAnchor:self.home.bottomAnchor],
        [shade.leadingAnchor constraintEqualToAnchor:self.home.leadingAnchor],
        [shade.trailingAnchor constraintEqualToAnchor:self.home.trailingAnchor]]];
    UILabel *title=[self label:name size:20 weight:UIFontWeightBold];
    UIButton *done=[UIButton buttonWithType:UIButtonTypeSystem];
    [done setTitle:@"回首页" forState:UIControlStateNormal];
    done.backgroundColor=MBSand(); done.tintColor=MBNight();
    MBRound(done,15);
    [done.widthAnchor constraintEqualToConstant:76].active=YES;
    [done.heightAnchor constraintEqualToConstant:38].active=YES;
    [done addTarget:self action:@selector(closeTouchSettings) forControlEvents:UIControlEventTouchUpInside];
    UIStackView *header=[[UIStackView alloc] initWithArrangedSubviews:@[title,done]];
    header.alignment=UIStackViewAlignmentCenter;
    rows.axis=UILayoutConstraintAxisVertical; rows.spacing=10;
    UIScrollView *scroll=[UIScrollView new];
    scroll.contentInsetAdjustmentBehavior=UIScrollViewContentInsetAdjustmentNever;
    scroll.delaysContentTouches=NO;
    [scroll addSubview:rows];
    rows.translatesAutoresizingMaskIntoConstraints=NO;
    UIStackView *panel=[[UIStackView alloc] initWithArrangedSubviews:@[header,scroll]];
    panel.axis=UILayoutConstraintAxisVertical; panel.spacing=12;
    panel.layoutMarginsRelativeArrangement=YES;
    panel.layoutMargins=UIEdgeInsetsMake(16,22,16,22);
    panel.backgroundColor=MBPanel();
    MBRound(panel,24);
    [shade addSubview:panel]; panel.translatesAutoresizingMaskIntoConstraints=NO;
    UILayoutGuide *content=scroll.contentLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [panel.leadingAnchor constraintEqualToAnchor:shade.leadingAnchor constant:16],
        [panel.trailingAnchor constraintEqualToAnchor:shade.trailingAnchor constant:-16],
        [panel.topAnchor constraintEqualToAnchor:shade.topAnchor constant:8],
        [panel.bottomAnchor constraintEqualToAnchor:shade.bottomAnchor constant:-16],
        [rows.widthAnchor constraintEqualToAnchor:scroll.frameLayoutGuide.widthAnchor],
        [rows.topAnchor constraintEqualToAnchor:content.topAnchor],
        [rows.bottomAnchor constraintEqualToAnchor:content.bottomAnchor],
        [rows.leadingAnchor constraintEqualToAnchor:content.leadingAnchor],
        [rows.trailingAnchor constraintEqualToAnchor:content.trailingAnchor]
    ]];
}
- (void)closeTouchSettings {
    [self.settings removeFromSuperview];
    self.settings = nil; self.home.hidden=NO; [self highlight:0];
}

- (void)press:(UIButton *)button {
    if (UIAccessibilityIsReduceMotionEnabled()) return;
    [UIView animateWithDuration:0.11 animations:^{ button.transform = CGAffineTransformMakeScale(0.965,0.965); }];
}

- (void)releaseButton:(UIButton *)button {
    [UIView animateWithDuration:0.16 animations:^{ button.transform = CGAffineTransformIdentity; }];
}

- (void)startGame:(UIButton *)sender {
    if (self.installing) {showDialog(@"正在下载 Fabric",self.transfer.text);return;}
    if (self.resumeGame) { sender.enabled=NO; self.resumeGame(); return; }
    LauncherNavigationController *nav = (id)self.navigationController;
    if (!nav.canChangeProfile) return;
    [self selectGameProfile];
    if (![PLProfiles.current.selectedProfile[@"lastVersionId"] isEqual:self.chosen]) {
        showDialog(@"无法选择 26.4", @"请检查配置是否可写。");
        return;
    }
    [nav launchMinecraft:sender];
}

- (void)selectGameProfile {
    LauncherNavigationController *nav = (id)self.navigationController;
    if (![nav isKindOfClass:LauncherNavigationController.class] || !nav.canChangeProfile) return;
    PLProfiles *store = PLProfiles.current;
    NSMutableDictionary *profiles = store.profiles.mutableCopy ?: [NSMutableDictionary dictionary];
    NSString *v=self.chosen;
    NSString *name=[v isEqual:@"26.4"]?@"Minbcraft 26.4":[@"Ch1ld " stringByAppendingString:v];
    NSString *dir=[v isEqual:@"26.4"]?@"Minbcraft-26.4":[@"Ch1ld-" stringByAppendingString:v];
    for(NSInteger i=2;profiles[name] && ![profiles[name][@"lastVersionId"] isEqual:v];i++)
        name=[NSString stringWithFormat:@"Ch1ld %@ (%ld)",v,(long)i];
    if (!profiles[name]) {
        profiles[name]=[@{@"name":name,@"gameDir":dir,@"lastVersionId":v} mutableCopy];
        store.profileDict[@"profiles"]=profiles;
    }
    store.selectedProfileName=name;
    [store save];
    [nav reloadProfileList];
    [self refreshStatus];
}

@end

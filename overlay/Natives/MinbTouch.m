/* Minbcraft 2.2 — SDL3 input for the Java 26.4 window. GPL-3.0. */
#import "MinbTouch.h"
#import "ChNight.h"
#import "LauncherNewsViewController.h"
#include <dlfcn.h>
#include <SDL3/SDL.h>

#define MB_API(X) X(PushEvent) X(GetKeyboardFocus) X(GetWindowID) X(GetWindowSize) \
    X(GetWindowRelativeMouseMode) X(CursorVisible) X(GetWindowProperties) \
    X(GetPointerProperty) X(WasInit) X(RunOnMainThread) X(SetHint)
#define DECLARE(name) static __typeof__(&SDL_##name) mb##name;
MB_API(DECLARE)
static __typeof__(&SDL_AddHintCallback) addFpsCallback;

@interface MBFinger : NSObject
@property(nonatomic) CGPoint origin;
@property(nonatomic) CGPoint last;
@property(nonatomic) double began;
@property(nonatomic) Uint8 button;
@property(nonatomic) NSInteger slot;
@property(nonatomic) BOOL dragging;
@property(nonatomic) BOOL held;
@property(nonatomic,strong) NSTimer *timer;
@end
@implementation MBFinger
@end
static const CGFloat slop = 8;

@interface MBTouchSurface : UIView
@property(nonatomic) SDL_WindowID target;
@property(nonatomic) CGSize logicalSize;
@property(nonatomic) BOOL playing;

- (void)showAmount:(NSString *)value;
- (void)showInput:(BOOL)enabled;
@property(nonatomic) BOOL flying;
@property(nonatomic) NSInteger ascent;
@property(nonatomic,copy) NSString *ride;
@property(nonatomic) BOOL everPlayed;
@property(nonatomic) NSInteger guiScale;
@property(nonatomic) CGSize guiSize;
@property(nonatomic) CGFloat guiLift;
- (void)applySettings;
@property(nonatomic,strong) UILabel *fpsLabel;
@end

@implementation MBTouchSurface {
    UIView *_base, *_knob;
    UIButton *_escape, *_bag, *_jump, *_descend;
    BOOL _jumpHeld, _downHeld, _sneaking, _spaceDown;
    NSUInteger _jumpToken;
    UIButton *_chat, *_leave;
    BOOL _leaving;

    UIButton *_input;
    UIControl *_picker;
    UISlider *_amount;
    UILabel *_count;
    int _request;
    UITouch *_stick;
    NSMapTable<UITouch *,MBFinger *> *_fingers;
    MBFinger *_camera;
    unsigned _held[4];
    CGFloat _sensitivity, _holdTime, _invert;
    CGRect _slots;
    NSInteger _barInset;
    unsigned _directions;
}

- (UIButton *)button:(NSString *)symbol label:(NSString *)label action:(SEL)action {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    b.accessibilityLabel = label;
    b.tintColor = UIColor.whiteColor;
    [b setImage:[UIImage systemImageNamed:symbol withConfiguration:
        [UIImageSymbolConfiguration configurationWithPointSize:15 weight:UIImageSymbolWeightBold]]
        forState:UIControlStateNormal];
    if (action) [b addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    b.backgroundColor = [MBNight() colorWithAlphaComponent:0.48];
    b.layer.borderWidth = 1;
    b.layer.borderColor = [UIColor.whiteColor colorWithAlphaComponent:0.38].CGColor;
    MBRound(b,12);
    [self addSubview:b];
    return b;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.multipleTouchEnabled = YES;
    _fingers=[NSMapTable strongToStrongObjectsMapTable];
    self.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _base = [UIView new];
    _base.userInteractionEnabled = NO;
    _base.backgroundColor = [MBNight() colorWithAlphaComponent:0.27];
    _base.layer.borderColor = [UIColor.whiteColor colorWithAlphaComponent:0.42].CGColor;
    _base.layer.borderWidth = 1.5;
    [self addSubview:_base];
    _knob = [UIView new];
    _knob.backgroundColor = [UIColor.whiteColor colorWithAlphaComponent:0.56];
    [_base addSubview:_knob];
    _escape = [self button:@"xmark" label:@"暂停或返回" action:@selector(escape)];
    _chat = [self button:@"bubble.left.fill" label:@"聊天" action:@selector(chat)];
    _chat.hidden=YES;
    _input=[self button:@"keyboard" label:@"输入" action:@selector(typeText)];
    [_input setTitle:@" 输入" forState:UIControlStateNormal];
    _input.titleLabel.font=MBFont(13,UIFontWeightSemibold);
    _input.hidden=YES;
    _leave = [self button:@"arrow.down" label:@"离开" action:@selector(leaveRide)];
    [_leave setImage:nil forState:UIControlStateNormal];
    _leave.titleLabel.font=[UIFont systemFontOfSize:14 weight:UIFontWeightSemibold];
    [_leave setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
    _leave.hidden=YES;
    _bag = [self button:@"ellipsis" label:@"打开背包" action:@selector(inventory)];
    _jump = [self button:@"arrow.up.to.line" label:@"跳跃" action:NULL];
    _descend = [self button:@"arrow.down" label:@"下降" action:NULL];
    for (UIButton *b in @[_jump,_descend]) {
        MBRound(b,27);
        b.hidden=YES;
        [b addTarget:self action:@selector(verticalDown:) forControlEvents:UIControlEventTouchDown];
        [b addTarget:self action:@selector(verticalUp:) forControlEvents:UIControlEventTouchUpInside];
        [b addTarget:self action:@selector(cancelVertical:) forControlEvents:UIControlEventTouchUpOutside | UIControlEventTouchCancel | UIControlEventTouchDragExit];
    }
    _escape.hidden = _base.hidden = _bag.hidden = YES;
    if (addFpsCallback) {
        _fpsLabel = [UILabel new];
        _fpsLabel.text = @"— FPS";
        _fpsLabel.font = [UIFont monospacedDigitSystemFontOfSize:13 weight:UIFontWeightSemibold];
        _fpsLabel.textAlignment = NSTextAlignmentCenter;
        _fpsLabel.textColor = UIColor.whiteColor;
        _fpsLabel.backgroundColor = [MBNight() colorWithAlphaComponent:0.58];
        MBRound(_fpsLabel,10);
        [self addSubview:_fpsLabel];
    }
    [self applySettings];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(resetInput)
        name:UIApplicationWillResignActiveNotification object:nil];
    return self;
}

- (void)applySettings {
    mbSetHint("CH1LD_MANUAL",MBSetting(@"ChManual",1) ? "1" : "0");
    mbSetHint("CH1LD_PICKER",MBSetting(@"ChPicker",1) ? "1" : "0");
    _sensitivity=1.65*MBSetting(@"ChLook",100)/100;
    _invert=MBSetting(@"ChInvert",0) ? -1 : 1;
    _holdTime=MBSetting(@"ChHold",350)/1000;
    CGFloat opacity=MBSetting(@"ChOpacity",80)/100;
    for (UIView *v in @[_base,_bag,_jump,_descend,_escape,_chat,_leave]) v.alpha=opacity;
    _chat.hidden=!_playing || !MBSetting(@"ChChat",1);
    [self setNeedsLayout];
}
- (void)layoutSubviews {
    [super layoutSubviews];
    UIEdgeInsets safe = self.safeAreaInsets;
    CGFloat w = self.bounds.size.width, h = self.bounds.size.height;
    CGFloat d = MIN(MBStickDiameter(), h * 0.48);
    _base.frame = CGRectMake(safe.left+18,h-safe.bottom-22-d,d,d);
    _base.layer.cornerRadius = d/2;
    _knob.bounds = CGRectMake(0,0,d*0.43,d*0.43);
    _knob.layer.cornerRadius = d*0.215;
    if (!_stick) _knob.center = CGPointMake(d/2,d/2);
    _escape.frame = CGRectMake(w-safe.right-50,safe.top+10,38,38);
    CGFloat right=w-safe.right-82, bottom=h-safe.bottom-86;
    _jump.frame = CGRectMake(right,bottom-((_flying || _ascent) ? 64 : 0),54,54);
    _descend.frame = CGRectMake(right,bottom,54,54);
    _leave.frame=CGRectMake(w-safe.right-96,safe.top+58,84,44);
    _input.frame=CGRectMake(w-safe.right-144,safe.top+8,84,42);
    _chat.frame = CGRectMake(w-safe.right-96,safe.top+10,38,38);
    _fpsLabel.frame = CGRectMake(safe.left+12,safe.top+10,78,28);
    // Vanilla hotbar spans 182 GUI pixels. GUI scale 0 selects the largest fit.
    CGFloat px = self.window.screen.scale ?: 1;
    NSInteger fit = MAX(1,(NSInteger)floor(MIN(w*px/320,h*px/240)));
    CGFloat scale = (_guiScale > 0 ? MIN(_guiScale,fit) : fit)/px;
    if (h<=0 || w<=0) return;
    if (_guiSize.width>0) scale=w/_guiSize.width;
    CGFloat inset=MAX(safe.bottom,MBSetting(@"ChBottom",26));
    NSInteger fraction=lround(inset/h*100000);
    if (_barInset!=fraction) {
        _barInset=fraction;
        mbSetHint("CH1LD_BAR_INSET",[[NSString stringWithFormat:@"%.5f",inset/h] UTF8String]);
    }
    CGFloat lift=_guiSize.height>0 ? h*_guiLift/_guiSize.height : inset;
    CGFloat barHeight=22*scale;
    CGFloat x = MIN(w-safe.right-50,w/2+91*scale+5);
    _slots=CGRectMake(w/2-90*scale,h-lift-barHeight,180*scale,barHeight);
    _bag.frame=CGRectMake(x,h-lift-MAX(36,barHeight),44,MAX(36,barHeight));
}

- (BOOL)pointInside:(CGPoint)p withEvent:(UIEvent *)event {
    // Leave the original SDL touch path intact for menus and inventory.
    return _picker || (!_input.hidden && CGRectContainsPoint(_input.frame,p)) || _playing || (!_leave.hidden && CGRectContainsPoint(_leave.frame,p)) || (!_escape.hidden && CGRectContainsPoint(CGRectInset(_escape.frame,-3,-3),p));
}

- (void)key:(SDL_Scancode)scan code:(SDL_Keycode)key down:(BOOL)down {
    SDL_Event e = {0};
    e.key.type = down ? SDL_EVENT_KEY_DOWN : SDL_EVENT_KEY_UP;
    e.key.windowID = _target;
    e.key.scancode = scan;
    e.key.key = key;
    e.key.down = down;
    mbPushEvent(&e);
}

- (void)tapKey:(SDL_Scancode)scan code:(SDL_Keycode)key {
    [self resetInput];
    [self key:scan code:key down:YES];
    [self key:scan code:key down:NO];
}
- (void)showInput:(BOOL)enabled {
    _input.hidden=!enabled;
    if (enabled) [self.superview bringSubviewToFront:self];
}
- (void)typeText { mbSetHint("CH1LD_TYPE","1"); }
- (void)changeAmount:(UIControl *)sender {
    _amount.value=roundf(_amount.value)+sender.tag;
    _count.text=[NSString stringWithFormat:@"%d / %d",(int)_amount.value,(int)_amount.maximumValue];
}
- (void)finishAmount:(UIControl *)sender {
    int n=sender.tag==2 ? (int)_amount.value : 0;
    mbSetHint("CH1LD_TAKE",[[NSString stringWithFormat:@"%d,%d",_request,n] UTF8String]);
    _picker.userInteractionEnabled=NO;
}
- (void)showAmount:(NSString *)value {
    [_picker removeFromSuperview];
    _picker=nil; _amount=nil; _count=nil;
    double x,y;
    int limit;
    if (sscanf(value.UTF8String,"%d,%d,%lf,%lf",&_request,&limit,&x,&y)!=4 || limit<1) return;
    [self.superview bringSubviewToFront:self];
    _picker=[[UIControl alloc] initWithFrame:self.bounds];
    _picker.autoresizingMask=UIViewAutoresizingFlexibleWidth|UIViewAutoresizingFlexibleHeight;
    [_picker addTarget:self action:@selector(finishAmount:) forControlEvents:UIControlEventTouchUpInside];
    [self addSubview:_picker];
    CGRect safe=UIEdgeInsetsInsetRect(self.bounds,self.safeAreaInsets);
    CGFloat width=MIN(218,CGRectGetWidth(safe)-12);
    CGFloat px=x*self.bounds.size.width, py=y*self.bounds.size.height;
    CGFloat left=px+width+30<CGRectGetMaxX(safe) ? px+26 : px-width-26;
    left=MAX(CGRectGetMinX(safe)+6,MIN(left,CGRectGetMaxX(safe)-width-6));
    CGFloat top=MAX(CGRectGetMinY(safe)+4,MIN(py-44,CGRectGetMaxY(safe)-92));
    UIView *panel=[[UIView alloc] initWithFrame:CGRectMake(left,top,width,88)];
    panel.backgroundColor=[MBNight() colorWithAlphaComponent:0.68];
    panel.layer.borderColor=[MBSand() colorWithAlphaComponent:0.4].CGColor;
    panel.layer.borderWidth=1;
    MBRound(panel,15);
    [_picker addSubview:panel];
    NSArray *parts=[value componentsSeparatedByString:@","];
    NSString *title=parts.count>4 ? [[parts subarrayWithRange:NSMakeRange(4,parts.count-4)] componentsJoinedByString:@","] : @"物品";
    UILabel *name=[[UILabel alloc] initWithFrame:CGRectMake(12,3,width-100,21)];
    name.font=MBFont(14,UIFontWeightSemibold);
    name.textColor=UIColor.whiteColor;
    name.text=title;
    name.adjustsFontSizeToFitWidth=YES;
    name.minimumScaleFactor=0.8;
    [panel addSubview:name];
    _count=[[UILabel alloc] initWithFrame:CGRectMake(12,23,width-104,18)];
    _count.textColor=MBSand();
    _count.font=[UIFont monospacedDigitSystemFontOfSize:12 weight:UIFontWeightSemibold];
    _count.adjustsFontSizeToFitWidth=YES;
    [panel addSubview:_count];
    _amount=[[UISlider alloc] initWithFrame:CGRectMake(45,43,width-90,44)];
    _amount.tintColor=MBSand();
    _amount.maximumValue=limit;
    _amount.value=limit;
    _amount.accessibilityLabel=@"拿取数量";
    [_amount addTarget:self action:@selector(changeAmount:) forControlEvents:UIControlEventValueChanged];
    [panel addSubview:_amount];
    [self changeAmount:_amount];
    for (NSInteger i=0;i<4;i++) {
        UIButton *b=[UIButton buttonWithType:UIButtonTypeSystem];
        [b setTitle:@[@"−",@"+",@"取消",@"确认"][i] forState:UIControlStateNormal];
        b.tag=i==0 ? -1 : (i==1 ? 1 : (i==2 ? 0 : 2));
        b.frame=i<2 ? CGRectMake(i ? width-44 : 0,43,44,44) : CGRectMake(width-88+(i-2)*42,3,40,39);
        b.titleLabel.font=MBFont(i<2 ? 20 : 13,UIFontWeightSemibold);
        b.tintColor=i==3 ? MBNight() : UIColor.whiteColor;
        if (i==3) b.backgroundColor=[MBSand() colorWithAlphaComponent:0.86];
        MBRound(b,12);
        [b addTarget:self action:i<2 ? @selector(changeAmount:) : @selector(finishAmount:) forControlEvents:UIControlEventTouchUpInside];
        [panel addSubview:b];
    }
}
- (void)updateLeave {
    _leave.hidden=!_ride.length || (!_playing && ![_ride isEqualToString:@"bed"]);
}
- (void)setRide:(NSString *)ride {
    _ride=[ride copy];
    NSString *label=@{@"horse":@"下马", @"boat":@"下船", @"cart":@"下车",
                      @"bed":@"起床", @"seat":@"离开坐垫"}[ride ?: @""] ?: @"离开";
    [_leave setTitle:label forState:UIControlStateNormal];
    _leave.accessibilityLabel=label;
    [self updateLeave];
}
- (void)releaseRideKey {
    if (!_leaving) return;
    _leaving=NO;
    if (!_downHeld && !_sneaking) [self key:SDL_SCANCODE_LSHIFT code:SDLK_LSHIFT down:NO];
}
- (void)leaveRide {
    if (_leave.hidden || _leaving) return;
    if ([_ride isEqualToString:@"bed"]) {
        mbSetHint("CH1LD_WAKE","1");
        return;
    }
    if (_downHeld) return;
    _leaving=YES;
    [self key:SDL_SCANCODE_LSHIFT code:SDLK_LSHIFT down:YES];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,160*NSEC_PER_MSEC),dispatch_get_main_queue(), ^{
        [self releaseRideKey];
    });
}
- (void)escape { [self tapKey:SDL_SCANCODE_ESCAPE code:SDLK_ESCAPE]; }
- (void)chat { [self tapKey:SDL_SCANCODE_T code:SDLK_T]; }
- (void)inventory { [self tapKey:SDL_SCANCODE_E code:SDLK_E]; }

- (void)directions:(unsigned)mask {
    static const SDL_Scancode scans[] = {SDL_SCANCODE_W,SDL_SCANCODE_A,SDL_SCANCODE_S,SDL_SCANCODE_D};
    static const SDL_Keycode keys[] = {SDLK_W,SDLK_A,SDLK_S,SDLK_D};
    for (int i=0;i<4;i++) {
        unsigned bit = 1u<<i;
        if ((_directions ^ mask) & bit) [self key:scans[i] code:keys[i] down:(mask & bit)!=0];
    }
    _directions = mask;
}
- (void)moveStick:(CGPoint)p {
    CGFloat x=p.x-_base.center.x, y=p.y-_base.center.y, r=_base.bounds.size.width/2;
    CGFloat length=hypot(x,y), k=length>0 ? MIN(1,r*0.57/length) : 1;
    _knob.center = CGPointMake(r+x*k,r+y*k);
    CGFloat gate=MAX(r*0.17,length*0.38);
    [self directions:(y < -gate ? 1 : 0) | (x < -gate ? 2 : 0) |
                     (y > gate ? 4 : 0) | (x > gate ? 8 : 0)];
}

- (void)mouse:(Uint8)button down:(BOOL)down {
    SDL_Event e = {0};
    e.button.type = down ? SDL_EVENT_MOUSE_BUTTON_DOWN : SDL_EVENT_MOUSE_BUTTON_UP;
    e.button.windowID = _target;
    e.button.button = button;
    e.button.down = down;
    e.button.clicks = 1;
    e.button.x = _logicalSize.width/2;
    e.button.y = _logicalSize.height/2;
    mbPushEvent(&e);
}
- (void)verticalDown:(UIButton *)button {
    if (!_playing) return;
    if (button==_jump && !_jumpHeld) {
        if (_spaceDown) [self cancelVertical:_jump];
        _jumpHeld=YES;
        NSUInteger token=++_jumpToken;
        if (_flying || _ascent) {
            _spaceDown=YES;
            [self key:SDL_SCANCODE_SPACE code:SDLK_SPACE down:YES];
            return;
        }
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,320*NSEC_PER_MSEC),dispatch_get_main_queue(), ^{
            if (token!=self->_jumpToken || !self->_playing || !self->_jumpHeld || self->_flying || self->_ascent || self->_ride.length) return;
            self->_sneaking=YES;
            self->_jump.backgroundColor=[MBSand() colorWithAlphaComponent:0.48];
            [self key:SDL_SCANCODE_LSHIFT code:SDLK_LSHIFT down:YES];
        });
    } else if (button==_descend && (_flying || _ascent) && !_downHeld) {
        _downHeld=YES;
        [self key:SDL_SCANCODE_LSHIFT code:SDLK_LSHIFT down:YES];
    }
}
- (void)cancelVertical:(UIButton *)button {
    if (button==_jump) {
        ++_jumpToken;
        _jumpHeld=NO;
        if (_spaceDown) [self key:SDL_SCANCODE_SPACE code:SDLK_SPACE down:NO];
        _spaceDown=NO;
        if (_sneaking && !_downHeld && !_leaving) [self key:SDL_SCANCODE_LSHIFT code:SDLK_LSHIFT down:NO];
        _sneaking=NO;
        _jump.backgroundColor=[MBNight() colorWithAlphaComponent:0.48];
    } else if (button==_descend && _downHeld) {
        _downHeld=NO;
        if (!_sneaking && !_leaving) [self key:SDL_SCANCODE_LSHIFT code:SDLK_LSHIFT down:NO];
    }
}
- (void)verticalUp:(UIButton *)button {
    BOOL tap=button==_jump && _jumpHeld && !_sneaking && !_spaceDown;
    [self cancelVertical:button];
    if (tap && _playing) {
        [self key:SDL_SCANCODE_SPACE code:SDLK_SPACE down:YES];
        _spaceDown=YES;
        NSUInteger token=_jumpToken;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,85*NSEC_PER_MSEC),dispatch_get_main_queue(), ^{
            if (token==self->_jumpToken && self->_spaceDown) [self cancelVertical:self->_jump];
        });
    }
}
- (void)refreshVerticalButtons {
    BOOL pair=_flying || _ascent!=0;
    if (!pair && _downHeld) [self cancelVertical:_descend];
    _descend.hidden=!_playing || !pair;
    _jump.accessibilityLabel=_flying ? @"上升" : _ascent==1 ? @"上浮" : _ascent ? @"攀爬" : @"跳跃";
    [_jump setImage:[UIImage systemImageNamed:pair ? @"arrow.up" : @"arrow.up.to.line"] forState:UIControlStateNormal];
    NSString *title=_flying ? nil : _ascent==1 ? @"下潜" : _ascent==2 ? @"潜行" : _ascent==3 ? @"下降" : nil;
    _descend.accessibilityLabel=title ?: @"下降";
    [_descend setImage:title ? nil : [UIImage systemImageNamed:@"arrow.down"] forState:UIControlStateNormal];
    _descend.titleLabel.font=MBFont(14,UIFontWeightSemibold);
    [_descend setTitleColor:UIColor.whiteColor forState:UIControlStateNormal];
    [_descend setTitle:title forState:UIControlStateNormal];
    [self setNeedsLayout];
}
- (void)setAscent:(NSInteger)mode {
    if (_ascent==mode) return;
    _ascent=mode;
    [self refreshVerticalButtons];
    // Keep Space latched until release even if the player bobs across the surface.
    if (!mode || !_playing || !_jumpHeld || _spaceDown || _ride.length) return;
    ++_jumpToken;
    if (_sneaking && !_downHeld && !_leaving) [self key:SDL_SCANCODE_LSHIFT code:SDLK_LSHIFT down:NO];
    _sneaking=NO;
    _jump.backgroundColor=[MBNight() colorWithAlphaComponent:0.48];
    _spaceDown=YES;
    [self key:SDL_SCANCODE_SPACE code:SDLK_SPACE down:YES];
}
- (void)setFlying:(BOOL)flying {
    if (_flying==flying) return;
    if (!(_ascent && _jumpHeld && _spaceDown)) [self cancelVertical:_jump];
    _flying=flying;
    [self refreshVerticalButtons];
    NSLog(@"[Ch1ld] flight %d",flying);
}
// Each contact can click independently. Only the first actual drag owns the camera.
- (void)holdFinger:(MBFinger *)f {
    if (!_playing || f.dragging || f.held || f.slot) return;
    f.held=YES;
    if (_held[f.button]++==0) [self mouse:f.button down:YES];
}
- (void)releaseMouse:(MBFinger *)f {
    if (!f.held) return;
    f.held=NO;
    if (--_held[f.button]==0) [self mouse:f.button down:NO];
}
- (void)moveFinger:(MBFinger *)f to:(CGPoint)p {
    if (!f.dragging && hypot(p.x-f.origin.x,p.y-f.origin.y)<slop) return;
    if (!f.dragging) {
        f.dragging=YES;
        [f.timer invalidate]; f.timer=nil;
        if (!_camera) { _camera=f; [self releaseMouse:f]; }
    }
    if (_camera!=f || CGPointEqualToPoint(p,f.last)) return;
    SDL_Event e={0};
    e.motion.type=SDL_EVENT_MOUSE_MOTION;
    e.motion.windowID=_target;
    e.motion.state=(_held[SDL_BUTTON_LEFT]?SDL_BUTTON_LMASK:0) | (_held[SDL_BUTTON_RIGHT]?SDL_BUTTON_RMASK:0);
    e.motion.xrel=(p.x-f.last.x)*_sensitivity;
    e.motion.yrel=(p.y-f.last.y)*_sensitivity*_invert;
    e.motion.x=_logicalSize.width/2+e.motion.xrel;
    e.motion.y=_logicalSize.height/2+e.motion.yrel;
    mbPushEvent(&e);
    f.last=p;
}
- (void)touchesBegan:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    if (!_playing) return;
    for (UITouch *t in touches) {
        CGPoint p=[t locationInView:self];
        if (hypot(p.x-_base.center.x,p.y-_base.center.y)<=_base.bounds.size.width/2+6) {
            if (!_stick) { _stick=t; [self moveStick:p]; }
            continue;
        }
        MBFinger *f=[MBFinger new];
        f.origin=f.last=p; f.began=t.timestamp;
        f.button=p.x<CGRectGetMidX(self.bounds)?SDL_BUTTON_LEFT:SDL_BUTTON_RIGHT;
        [_fingers setObject:f forKey:t];
        if (CGRectContainsPoint(_slots,p)) {
            f.slot=MIN(9,1+(NSInteger)((p.x-_slots.origin.x)*9/_slots.size.width));
            continue;
        }
        __weak MBTouchSurface *weakSelf=self;
        __weak MBFinger *weakFinger=f;
        f.timer=[NSTimer timerWithTimeInterval:_holdTime repeats:NO block:^(NSTimer *timer) {
            MBFinger *finger=weakFinger;
            if (finger && finger.timer==timer) [weakSelf holdFinger:finger];
        }];
        [NSRunLoop.mainRunLoop addTimer:f.timer forMode:NSRunLoopCommonModes];
    }
}
- (void)touchesMoved:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    for (UITouch *t in touches) {
        if (t==_stick) [self moveStick:[t locationInView:self]];
        MBFinger *f=[_fingers objectForKey:t];
        if (f) [self moveFinger:f to:[t locationInView:self]];
    }
}
- (void)releaseStick {
    _stick=nil;
    [self directions:0];
    _knob.center=CGPointMake(_base.bounds.size.width/2,_base.bounds.size.height/2);
}
- (void)finishTouch:(UITouch *)t cancelled:(BOOL)cancelled {
    if (t==_stick) [self releaseStick];
    MBFinger *f=[_fingers objectForKey:t];
    if (!f) return;
    [f.timer invalidate]; f.timer=nil;
    if (!cancelled) {
        [self moveFinger:f to:[t locationInView:self]];
        if (!f.dragging && !f.held) {
            if (f.slot) {
                SDL_Scancode scan=(SDL_Scancode)(SDL_SCANCODE_1+f.slot-1);
                SDL_Keycode key=SDLK_1+f.slot-1;
                [self key:scan code:key down:YES]; [self key:scan code:key down:NO];
            } else [self holdFinger:f];
        }
    }
    [self releaseMouse:f];
    if (_camera==f) _camera=nil;
    [_fingers removeObjectForKey:t];
}
- (void)touchesEnded:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    for (UITouch *t in touches) [self finishTouch:t cancelled:NO];
}
- (void)touchesCancelled:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    for (UITouch *t in touches) [self finishTouch:t cancelled:YES];
}
- (void)resetInput {
    [self releaseRideKey];
    [self cancelVertical:_jump]; [self cancelVertical:_descend]; [self releaseStick];
    for (UITouch *t in _fingers.keyEnumerator.allObjects) [self finishTouch:t cancelled:YES];
}
- (void)setPlaying:(BOOL)value {
    if (_playing==value) return;
    if (!value) [self resetInput];
    _playing=value;
    _everPlayed |= value;
    [self updateLeave];
    _jump.hidden=_base.hidden=_bag.hidden=!value;
    [self refreshVerticalButtons];
    _chat.hidden=!value || !MBSetting(@"ChChat",1);
    _escape.hidden=!_everPlayed;
    NSLog(@"[MinbTouch] %@",value ? @"game" : @"menu");
}
@end

// Read SDL state on the SDL thread. Only touch UIWindow and UIKit on the main queue.
static MBTouchSurface *surface;
static BOOL pending, showingHome, inFlight;
static NSInteger ascentState;
static void MBPresentHome(void) {
    UIViewController *root=surface.window.rootViewController;
    if (showingHome || !root || root.presentedViewController) return;
    showingHome=YES;
    mbSetHint("CH1LD_IN_HOME","1");
    surface.playing=NO;
    [surface resetInput];
    surface.hidden=YES;
    LauncherNewsViewController *home=[LauncherNewsViewController new];
    UINavigationController *nav=[[UINavigationController alloc] initWithRootViewController:home];
    nav.modalPresentationStyle=UIModalPresentationOverFullScreen;
    nav.navigationBar.translucent=YES;
    __weak UINavigationController *weakNav=nav;
    home.resumeGame=^{
        BOOL show=[NSUserDefaults.standardUserDefaults boolForKey:@"Ch1ldShowFPS"];
        mbSetHint("CH1LD_SHOW_FPS",show ? "1" : "0");
        surface.fpsLabel.hidden=!show;
        [surface applySettings];
        [weakNav dismissViewControllerAnimated:YES completion:^{
            mbSetHint("CH1LD_IN_HOME","0");
            surface.hidden=NO;
            showingHome=NO;
            NSLog(@"[Ch1ld] resumed existing game");
        }];
    };
    [root presentViewController:nav animated:YES completion:nil];
    NSLog(@"[Ch1ld] launcher home");
}
static NSString *lastRide;
static NSInteger preferredScale;
static NSInteger lastFPS = -1;
static void SDLCALL MBFPSChanged(void *unused,const char *key,const char *oldValue,const char *value) {
    if (!value) return;
    if (!strcmp(key,"CH1LD_AUDIO")) { NSLog(@"[Ch1ld] audio %s",value); return; }
    if (!strcmp(key,"CH1LD_BAR_SIZE")) {
        int w,h,lift;
        if (sscanf(value,"%d,%d,%d",&w,&h,&lift)==3 && w>0 && h>0) {
            dispatch_async(dispatch_get_main_queue(), ^{
                surface.guiSize=CGSizeMake(w,h);
                surface.guiLift=lift;
                [surface setNeedsLayout];
                NSLog(@"[Ch1ld] hotbar %dx%d inset %d",w,h,lift);
            });
        }
        return;
    }
    if (!strcmp(key,"CH1LD_AMOUNT") || !strcmp(key,"CH1LD_FIELD")) {
        BOOL amount=!strcmp(key,"CH1LD_AMOUNT");
        NSString *text=[NSString stringWithUTF8String:value];
        dispatch_async(dispatch_get_main_queue(), ^{
            if (amount) [surface showAmount:text]; else [surface showInput:text.boolValue];
        });
        return;
    }
    if (!strcmp(key,"CH1LD_RIDE")) {
        NSString *ride=[NSString stringWithUTF8String:value];
        dispatch_async(dispatch_get_main_queue(), ^{ lastRide=ride; surface.ride=ride; });
        return;
    }
    if (!strcmp(key,"CH1LD_ASCENT")) {
        NSInteger mode=atoi(value);
        dispatch_async(dispatch_get_main_queue(), ^{ ascentState=mode; surface.ascent=mode; });
        return;
    }
    if (!strcmp(key,"CH1LD_FLIGHT")) {
        BOOL flight=atoi(value)!=0;
        dispatch_async(dispatch_get_main_queue(), ^{ inFlight=flight; surface.flying=flight; });
        return;
    }
    if (!strcmp(key,"CH1LD_HOME")) {
        dispatch_async(dispatch_get_main_queue(), ^{ MBPresentHome(); });
        return;
    }
    int fps = atoi(value);
    dispatch_async(dispatch_get_main_queue(), ^{
        if (lastFPS == fps) return;
        if (lastFPS < 0) NSLog(@"[Ch1ld] game FPS received: %d",fps);
        lastFPS = fps;
        surface.fpsLabel.text = [NSString stringWithFormat:@"%d FPS",fps];
    });
}
static void SDLCALL MBReadWindow(void *unused) {
    SDL_Window *window=mbGetKeyboardFocus();
    SDL_WindowID ident=window ? mbGetWindowID(window) : 0;
    void *native=window ? mbGetPointerProperty(mbGetWindowProperties(window),
        SDL_PROP_WINDOW_UIKIT_WINDOW_POINTER,NULL) : NULL;
    int w=0,h=0;
    if (window) mbGetWindowSize(window,&w,&h);
    BOOL play=window && (mbGetWindowRelativeMouseMode(window) || !mbCursorVisible());
    static BOOL subscribed;
    if (window && addFpsCallback && !subscribed) {
        subscribed=YES;
        mbSetHint("CH1LD_SHOW_FPS",[NSUserDefaults.standardUserDefaults boolForKey:@"Ch1ldShowFPS"] ? "1" : "0");
        addFpsCallback("CH1LD_GAME_FPS",MBFPSChanged,NULL);
        addFpsCallback("CH1LD_FIELD",MBFPSChanged,NULL);
        addFpsCallback("CH1LD_AMOUNT",MBFPSChanged,NULL);
        addFpsCallback("CH1LD_RIDE",MBFPSChanged,NULL);
        addFpsCallback("CH1LD_ASCENT",MBFPSChanged,NULL);
        addFpsCallback("CH1LD_FLIGHT",MBFPSChanged,NULL);
        addFpsCallback("CH1LD_HOME",MBFPSChanged,NULL);
        addFpsCallback("CH1LD_BAR_SIZE",MBFPSChanged,NULL);

        addFpsCallback("CH1LD_AUDIO",MBFPSChanged,NULL);
    }
    UIWindow *host=(__bridge UIWindow *)native;
    dispatch_async(dispatch_get_main_queue(), ^{
        pending=NO;
        if (!host || !ident || host.hidden || UIApplication.sharedApplication.applicationState!=UIApplicationStateActive) {
            surface.playing=NO;
            return;
        }
        if (surface.window!=host || surface.target!=ident) {
            [surface resetInput];
            [surface removeFromSuperview];
            surface=[[MBTouchSurface alloc] initWithFrame:host.bounds];
            surface.target=ident;
            surface.guiScale=preferredScale;
            surface.ride=lastRide;
            surface.ascent=ascentState;
            surface.flying=inFlight;
            surface.fpsLabel.hidden=![NSUserDefaults.standardUserDefaults boolForKey:@"Ch1ldShowFPS"];
            if (lastFPS>=0) surface.fpsLabel.text=[NSString stringWithFormat:@"%ld FPS",(long)lastFPS];
            [host addSubview:surface];
            [NSNotificationCenter.defaultCenter postNotificationName:@"Ch1ldWindowReady" object:nil];
            NSLog(@"[MinbTouch] attached window %u",ident);
        }
        surface.logicalSize=CGSizeMake(w,h);
        if (surface.playing != play) {
            surface.playing=play;
            if (play) [host bringSubviewToFront:surface];
        }
    });
}
void MBInstallTouch(void *library, NSString *gameDir) {
#define LOAD(name) mb##name = (__typeof__(mb##name))dlsym(library,"SDL_" #name); \
    if (!mb##name) { NSLog(@"[MinbTouch] missing SDL_%s",#name); return; }
    MB_API(LOAD)
#undef LOAD
    addFpsCallback = (__typeof__(addFpsCallback))dlsym(library,"SDL_AddHintCallback");
    NSString *options=[NSString stringWithContentsOfFile:[gameDir stringByAppendingPathComponent:@"options.txt"]
        encoding:NSUTF8StringEncoding error:nil];
    for (NSString *line in [options componentsSeparatedByString:@"\n"]) {
        if ([line hasPrefix:@"guiScale:"]) preferredScale=[line substringFromIndex:9].integerValue;
    }
    dispatch_async(dispatch_get_main_queue(), ^{
        [NSTimer scheduledTimerWithTimeInterval:0.1 repeats:YES block:^(NSTimer *timer) {
            if (showingHome || pending || UIApplication.sharedApplication.applicationState!=UIApplicationStateActive ||
                !mbWasInit(SDL_INIT_VIDEO)) return;
            pending=YES;
            if (!mbRunOnMainThread(MBReadWindow,NULL,false)) pending=NO;
        }];
        NSLog(@"[MinbTouch] input ready");
    });
}

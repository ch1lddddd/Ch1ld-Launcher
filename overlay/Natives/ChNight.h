#pragma once
#include <math.h>
#import "MinbTheme.h"
static inline UIColor *CHBlue(void) {return [UIColor colorWithRed:.22 green:.49 blue:1 alpha:1];}
static inline UIImage *CHLake(void) {
    static UIImage *image; static dispatch_once_t once;
    dispatch_once(&once,^{
        UIGraphicsBeginImageContextWithOptions(CGSizeMake(216,164),YES,1);
        void (^box)(int,int,int,int,int)=^(int x,int y,int w,int h,int rgb){
            [[UIColor colorWithRed:((rgb>>16)&255)/255. green:((rgb>>8)&255)/255. blue:(rgb&255)/255. alpha:1] setFill];
            UIRectFill(CGRectMake(x,y,w,h));
        };
        for(int y=0;y<164;y++){
            double t=y<110 ? y/110. : (164-y)/54.;
            [[UIColor colorWithRed:.035+.21*t green:.08+.28*t blue:.27+.61*t alpha:1] setFill];
            UIRectFill(CGRectMake(0,y,216,1));
        }
        for(int i=1;i<59;i++)box((i*97)%215,(i*i*7+13*i)%69,1+i%2,1+i%2,0xcedfff);
        box(139,17,21,21,0xc0d5ff);box(141,17,19,19,0xfff7dd);
        box(146,23,4,4,0xd8e0f4);box(154,30,3,3,0xd8e0f4);
        int mountains[]={0x6679ed,0x384fbd,0x183481};
        for(int l=0;l<3;l++)for(int x=0;x<216;x+=3){
            int y=69+13*l+9*sin(x*.064+l*2)+4*cos(x*.16+l)+2*sin(x*1.6);
            box(x,y,3,111-y,mountains[l]);
        }
        for(int i=0;i<42;i++)box(i*71%216,111+(i*13)%52,5+i%15,1,0x213f95);
        for(int i=0;i<12;i++)box(143+i*7%10,112+i*4,5+i*5%18,2,0x9ebaff);
        for(int i=0;i<13;i++){
            int x=i<8? i*9:175+(i-8)*10, y=76+(i*19)%43;
            for(int j=0;j<44;j+=3){int r=j/4-(j%12==0?2:0); if(r>=0)box(x-r,y+j,2*r+1,4,0x091c4b);}
            box(x-2,y+40,5,22,0x091c4b);
        }
        for(int y=110;y<164;y++){[[UIColor.blackColor colorWithAlphaComponent:(y-110)*.012] setFill];UIRectFill(CGRectMake(0,y,216,1));}
        image=UIGraphicsGetImageFromCurrentImageContext();UIGraphicsEndImageContext();
    });return image;
}
static inline UIButton *CHButton(NSString *text,NSString *icon,id target,SEL action){
    UIButton *b=[UIButton buttonWithType:UIButtonTypeSystem];
    [b setTitle:text forState:UIControlStateNormal];
    if(icon)[b setImage:[UIImage systemImageNamed:icon] forState:UIControlStateNormal];
    b.titleLabel.font=MBFont(15,UIFontWeightSemibold);b.titleLabel.adjustsFontSizeToFitWidth=YES;
    b.tintColor=UIColor.whiteColor;b.backgroundColor=[CHBlue() colorWithAlphaComponent:.19];
    MBRound(b,18);[b addTarget:target action:action forControlEvents:UIControlEventTouchUpInside];return b;
}
static inline UIStackView *CHColumns(UIView *host,NSString *title,UILabel *detail){
    host.backgroundColor=[UIColor colorWithRed:.025 green:.069 blue:.18 alpha:1];
    UIImageView *art=[[UIImageView alloc]initWithImage:CHLake()];
    art.layer.magnificationFilter=kCAFilterNearest;MBRound(art,28);
    UILabel *name=[UILabel new];name.font=MBFont(30,UIFontWeightBold);name.text=title;name.textColor=UIColor.whiteColor;
    detail.font=MBFont(14,UIFontWeightSemibold);detail.textColor=UIColor.whiteColor;
    UIStackView *text=[[UIStackView alloc]initWithArrangedSubviews:@[name,detail]];
    text.spacing=4;text.axis=UILayoutConstraintAxisVertical;
    for(UILabel *label in @[name,detail]){label.adjustsFontSizeToFitWidth=YES;label.minimumScaleFactor=.55;}
    [art addSubview:text];text.translatesAutoresizingMaskIntoConstraints=NO;
    UIStackView *right=[UIStackView new];right.axis=UILayoutConstraintAxisVertical;right.spacing=10;
    UIStackView *columns=[[UIStackView alloc]initWithArrangedSubviews:@[art,right]];
    columns.spacing=16;[host addSubview:columns];columns.translatesAutoresizingMaskIntoConstraints=NO;
    UIView *safe=host;
    [NSLayoutConstraint activateConstraints:@[
        [columns.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor constant:16],
        [columns.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor constant:-16],
        [columns.topAnchor constraintEqualToAnchor:safe.topAnchor constant:8],
        [columns.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor constant:-16],
        [art.widthAnchor constraintEqualToAnchor:columns.widthAnchor multiplier:.56],
        [text.leadingAnchor constraintEqualToAnchor:art.leadingAnchor constant:19],
        [text.trailingAnchor constraintEqualToAnchor:art.trailingAnchor constant:-16],
        [text.bottomAnchor constraintEqualToAnchor:art.bottomAnchor constant:-18]]];
    return right;
}

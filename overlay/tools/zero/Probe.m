#import <UIKit/UIKit.h>
#include <jni.h>
#include <stdio.h>
#include <unistd.h>

@interface ProbeDelegate : UIResponder <UIApplicationDelegate>
@property(nonatomic,strong) UIWindow *window;
@end

@implementation ProbeDelegate
- (BOOL)application:(UIApplication *)app didFinishLaunchingWithOptions:(NSDictionary *)options {
    self.window = [[UIWindow alloc] initWithFrame:UIScreen.mainScreen.bounds];
    UIViewController *page = [UIViewController new];
    page.view.backgroundColor = [UIColor colorWithRed:0.035 green:0.074 blue:0.14 alpha:1];
    UILabel *label = [[UILabel alloc] initWithFrame:page.view.bounds];
    label.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    label.textAlignment = NSTextAlignmentCenter;
    label.numberOfLines = 0;
    label.textColor = UIColor.whiteColor;
    label.font = [UIFont systemFontOfSize:23 weight:UIFontWeightSemibold];
    label.text = @"Java 25 Zero · 点屏幕开始自检";
    label.userInteractionEnabled = YES;
    [label addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(runProbe:)]];
    [page.view addSubview:label];
    self.window.rootViewController = page;
    [self.window makeKeyAndVisible];

    return YES;
}

- (void)runProbe:(UITapGestureRecognizer *)tap {
    UILabel *label = (UILabel *)tap.view;
    label.userInteractionEnabled = NO;
    label.text = @"Java 25 Zero · 正在自检";
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0), ^{
        NSString *bundle = NSBundle.mainBundle.bundlePath;
        NSString *jdk = [bundle stringByAppendingPathComponent:@"jdk"];
        NSString *javaHome = [@"-Djava.home=" stringByAppendingString:jdk];
        NSString *documents = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory,NSUserDomainMask,YES).firstObject;
        NSString *logPath = [documents stringByAppendingPathComponent:@"zero-startup.log"];
        if (freopen(logPath.fileSystemRepresentation,"w",stderr)) {
            setvbuf(stderr,NULL,_IONBF,0);
            dup2(STDERR_FILENO, STDOUT_FILENO);
            setvbuf(stdout,NULL,_IONBF,0);
        }
        fprintf(stderr,"Starting JNI_CreateJavaVM with java.home=%s\n",jdk.fileSystemRepresentation);
        NSString *classPath = [@"-Djava.class.path=" stringByAppendingString:bundle];
        JavaVMOption flags[] = {
            {(char *)javaHome.UTF8String,NULL}, {(char *)classPath.UTF8String,NULL},
            {"-Xint",NULL}, {"-Xms32m",NULL}, {"-Xmx256m",NULL},
            {"-XX:+UseSerialGC",NULL}, {"-Xshare:off",NULL}, {"-Djava.awt.headless=true",NULL}
        };
        JavaVMInitArgs args = {JNI_VERSION_1_8,sizeof(flags)/sizeof(flags[0]),flags,JNI_FALSE};
        JavaVM *vm = NULL;
        JNIEnv *env = NULL;
        jint rc = JNI_CreateJavaVM(&vm,(void **)&env,&args);
        NSString *result = [NSString stringWithFormat:@"Java 25 Zero · 初始化失败 (%d)",rc];
        if (rc == JNI_OK) {
            jclass probe = (*env)->FindClass(env,"ZeroProbe");
            jmethodID run = probe ? (*env)->GetStaticMethodID(env,probe,"run","()I") : NULL;
            jint value = run ? (*env)->CallStaticIntMethod(env,probe,run) : 0;
            BOOL passed = !(*env)->ExceptionCheck(env) && value == 264;
            if ((*env)->ExceptionCheck(env)) (*env)->ExceptionDescribe(env);
            result = passed ? @"Java 25 Zero · 自检通过\n已执行 Java 字节码" : @"Java 25 Zero · 字节码自检失败";
        }
        fprintf(stderr,"%s\n",result.UTF8String);
        NSLog(@"%@",result);
        dispatch_async(dispatch_get_main_queue(), ^{ label.text = result; });
    });
}
@end

int main(int argc, char **argv) {
    @autoreleasepool { return UIApplicationMain(argc,argv,nil,NSStringFromClass(ProbeDelegate.class)); }
}

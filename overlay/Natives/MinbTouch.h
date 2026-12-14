#pragma once
#import <UIKit/UIKit.h>
void MBInstallTouch(void *library, NSString *gameDir);
static inline CGFloat MBStickDiameter(void) {
    NSInteger size = [NSUserDefaults.standardUserDefaults integerForKey:@"MinbStickDiameter"];
    return size ? MAX(80, MIN(168, size)) : 116;
}

static inline CGFloat MBSetting(NSString *key,CGFloat defaultValue) {
    NSUserDefaults *d=NSUserDefaults.standardUserDefaults;
    return [d objectForKey:key] ? [d doubleForKey:key] : defaultValue;
}

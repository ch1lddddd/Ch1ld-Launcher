#include <dirent.h>
#include <dlfcn.h>
#include <errno.h>
#include <libgen.h>
#include <mach/mach.h>
#include <spawn.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

#include "utils.h"

#import "ios_uikit_bridge.h"
#import "JavaLauncher.h"
#import "MinbTouch.h"
#import "LauncherPreferences.h"
#import "PLLogOutputView.h"
#import "PLProfiles.h"

#define fm NSFileManager.defaultManager

extern char **environ;

BOOL validateVirtualMemorySpace(size_t size) {
    size <<= 20; // convert to MB
    void *map = mmap(0, size, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANONYMOUS, -1, 0);
    // check if process successfully maps and unmaps a contiguous range
    if(map == MAP_FAILED || munmap(map, size) != 0)
        return NO;
    return YES;
}

void init_loadDefaultEnv() {
    /* Define default env */

    // Silent Caciocavallo NPE error in locating Android-only lib
    setenv("LD_LIBRARY_PATH", "", 1);

    // Ignore mipmap for performance(?) seems does not affect iOS
    //setenv("LIBGL_MIPMAP", "3", 1);

    // Disable overloaded functions hack for Minecraft 1.17+
    setenv("LIBGL_NOINTOVLHACK", "1", 1);

    // Fix white color on banner and sheep, since GL4ES 1.1.5
    setenv("LIBGL_NORMALIZE", "1", 1);

    // Override OpenGL version to 4.1 for Zink
    setenv("MESA_GL_VERSION_OVERRIDE", "4.1", 1);

    // Runs JVM in a separate thread
    setenv("HACK_IGNORE_START_ON_FIRST_THREAD", "1", 1);
}

void init_loadCustomEnv() {
    NSString *envvars = getPrefObject(@"java.env_variables");
    if (envvars == nil) return;
    NSLog(@"[JavaLauncher] Reading custom environment variables");
    for (NSString *line in [envvars componentsSeparatedByCharactersInSet:NSCharacterSet.whitespaceCharacterSet]) {
        if (![line containsString:@"="]) {
            NSLog(@"[JavaLauncher] Warning: skipped empty value custom env variable: %@", line);
            continue;
        }
        NSRange range = [line rangeOfString:@"="];
        NSString *key = [line substringToIndex:range.location];
        NSString *value = [line substringFromIndex:range.location+range.length];
        setenv(key.UTF8String, value.UTF8String, 1);
        NSLog(@"[JavaLauncher] Added custom env variable: %@", line);
    }
}

void init_loadCustomJvmFlags(int* argc, const char** argv) {
    NSString *jvmargs = [PLProfiles resolveKeyForCurrentProfile:@"javaArgs"];
    if (jvmargs == nil) return;
    // Make the separator happy
    jvmargs = [jvmargs stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
    jvmargs = [@" " stringByAppendingString:jvmargs];

    NSLog(@"[JavaLauncher] Reading custom JVM flags");
    NSArray *argsToPurge = @[@"Xms", @"Xmx", @"d32", @"d64"];
    for (NSString *arg in [jvmargs componentsSeparatedByString:@" -"]) {
        NSString *jvmarg = [arg stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
        if (jvmarg.length == 0) continue;
        BOOL ignore = NO;
        for (NSString *argToPurge in argsToPurge) {
            if ([jvmarg hasPrefix:argToPurge]) {
                NSLog(@"[JavaLauncher] Ignored JVM flag: -%@", jvmarg);
                ignore = YES;
                break;
            }
        }
        if (ignore) continue;

        ++*argc;
        argv[*argc] = [@"-" stringByAppendingString:jvmarg].UTF8String;

        NSLog(@"[JavaLauncher] Added custom JVM flag: %s", argv[*argc]);
    }
}

int launchJVM(NSString *username, id launchTarget, int width, int height, int minVersion) {
    NSLog(@"[JavaLauncher] Beginning JVM launch");

    init_loadDefaultEnv();
    BOOL probe = [launchTarget isEqual:@"minbcraft:probe"];
    BOOL game264 = [launchTarget isKindOfClass:NSDictionary.class] && ([launchTarget[@"id"] isEqual:@"26.4"] || [launchTarget[@"inheritsFrom"] isEqual:@"26.4"]);
    if (!probe) init_loadCustomEnv();

    // --- [更新] TouchController 通信方式支持 ---
    // 检查是否启用了 TouchController 以及选择的通信方式
    if (getPrefBool(@"control.mod_touch_enable")) {
        NSInteger mode = [getPrefObject(@"control.mod_touch_mode") integerValue];
        if (mode == 1) { // UDP 模式
            setenv("TOUCH_CONTROLLER_PROXY", "12450", 1);
            NSLog(@"[JavaLauncher] Enabled TouchController with UDP mode");
        } else if (mode == 2) { // 静态库模式
            // 设置 Unix Domain Socket 路径
            setenv("TOUCH_CONTROLLER_PROXY_SOCKET", "/tmp/touchcontroller.sock", 1);
            NSLog(@"[JavaLauncher] Enabled TouchController with Static Library mode");
        }
    }
    // ------------------------------------------

#ifndef CH1LD_ZERO
    BOOL requiresTXMWorkaround = DeviceHasJITFlags(JIT_FLAG_FORCE_MIRRORED | JIT_FLAG_HAS_TXM);
    if (@available(iOS 27.0, *)) {
        if (probe || game264) requiresTXMWorkaround = YES;
    }
    BOOL jit26AlwaysAttached = getPrefBool(@"debug.debug_always_attached_jit");
    if (requiresTXMWorkaround) {
        static void *result;
        if(!result) result = JIT26CreateRegionLegacy(getpagesize());
        if ((uint32_t)result != 0x690000E0) {
            munmap(result, getpagesize());
            // we can't continue since legacy script only allows calling breakpoint once
            NSString *inBundleScriptPath = [NSBundle.mainBundle pathForResource:@"UniversalJIT26" ofType:@"js"];
            NSString *lcAppInfoPath = [NSBundle.mainBundle.bundlePath stringByAppendingPathComponent:@"LCAppInfo.plist"];
            NSMutableDictionary *lcAppInfo = [NSMutableDictionary dictionaryWithContentsOfFile:lcAppInfoPath];
            if(lcAppInfo) {
                // if this is inside LiveContainer, we assign script ourselves and prompt user to restart Amethyst
                lcAppInfo[@"jitLaunchScriptJs"] = [[NSData dataWithContentsOfFile:inBundleScriptPath] base64EncodedStringWithOptions:0];
                if([lcAppInfo writeToFile:lcAppInfoPath atomically:YES]) {
                    showDialog(localize(@"Error", nil), @"Amethyst was launched with a legacy script. We have updated the script to Universal, please restart LiveContainer to continue.");
                    [PLLogOutputView handleExitCode:1];
                    return 1;
                }
            }
            [NSFileManager.defaultManager copyItemAtPath:inBundleScriptPath toPath:[NSString stringWithFormat:@"%s/UniversalJIT26.js", getenv("POJAV_HOME")] error:nil];
            showDialog(localize(@"Error", nil), @"Support for legacy script has been removed. Please switch to Universal JIT script. To import it, long-press on Amethyst when enabling JIT in StikDebug and tap \"Assign Script\", then go to Amethyst's Documents directory and pick it. (on sideloaded StikDebug, the builtin script is named Amethyst-MeloNX.js)");
            [PLLogOutputView handleExitCode:1];
            return 1;
        }
        JIT26SendJITScript([NSString stringWithContentsOfFile:[NSBundle.mainBundle pathForResource:@"UniversalJIT26Extension" ofType:@"js"]]);
        JIT26SetDetachAfterFirstBr(!jit26AlwaysAttached);
        // make sure we don't get stuck in EXC_BAD_ACCESS
        task_set_exception_ports(mach_task_self(), EXC_MASK_BAD_ACCESS, 0, EXCEPTION_DEFAULT, MACHINE_THREAD_STATE);
    }
    if (jit26AlwaysAttached) {
        // Only allow StikDebug to catch our breakpoints to prevent any stutters
        task_set_exception_ports(mach_task_self(), EXC_MASK_ALL & ~EXC_MASK_BREAKPOINT, 0,
            EXCEPTION_DEFAULT, THREAD_STATE_NONE);
    }
    // Activate Library Validation bypass for external runtime and dylibs (JNA, etc)
    // iOS 26 needs the mirrored/hardware-breakpoint fallback chain, so keep this on.
    // Signed bundled libraries use the normal loader while the debugger
    // handles mirrored code mappings for the patched Java runtime.
    if (!requiresTXMWorkaround) init_bypassDyldLibValidation();

#endif
    BOOL launchJar = NO;
    NSString *gameDir;
    NSString *defaultJRETag;
    NSCAssert(launchTarget, @"Unexpected nil launchTarget");
    if ([launchTarget isKindOfClass:NSDictionary.class]) {
        // Get preferred Java version from current profile
        int preferredJavaVersion = [PLProfiles resolveKeyForCurrentProfile:@"javaVersion"].intValue;
        if (preferredJavaVersion > 0) {
            if (minVersion > preferredJavaVersion) {
                NSLog(@"[JavaLauncher] Profile's preferred Java version (%d) does not meet the minimum version (%d), dropping request", preferredJavaVersion, minVersion);
            } else {
                NSDebugLog(@"[PLProfiles] Applying javaVersion");
                minVersion = preferredJavaVersion;
            }
        }
        if (minVersion <= 8) {
            defaultJRETag = @"1_16_5_older";
        } else {
            defaultJRETag = @"1_17_newer";
        }

        // Setup POJAV_RENDERER
        NSString *renderer = [PLProfiles resolveKeyForCurrentProfile:@"renderer"];
        NSLog(@"[JavaLauncher] RENDERER is set to %@\n", renderer);
        if (game264 && [renderer isEqual:@"auto"]) renderer = @(RENDERER_NAME_MOBILEGLUES);
        setenv("POJAV_RENDERER", renderer.UTF8String, 1);
        // Setup gameDir
        gameDir = [NSString stringWithFormat:@"%s/instances/%@/%@",
            getenv("POJAV_HOME"), getPrefObject(@"general.game_directory"),
            [PLProfiles resolveKeyForCurrentProfile:@"gameDir"]]
            .stringByStandardizingPath;
    } else {
        defaultJRETag = @"execute_jar";
        gameDir = @(getenv("POJAV_GAME_DIR"));
        launchJar = YES;
    }
    NSLog(@"[JavaLauncher] Looking for Java %d or later", minVersion);
#ifdef CH1LD_ZERO
    NSString *javaHome = [NSBundle.mainBundle.bundlePath stringByAppendingPathComponent:@"java_runtimes/java-25-openjdk"];
#else
    NSString *javaHome = probe ? [NSBundle.mainBundle.bundlePath stringByAppendingPathComponent:@"java_runtimes/java-25-openjdk"] : getSelectedJavaHome(defaultJRETag, minVersion);

#endif
    if (javaHome == nil) {
        UIKit_returnToSplitView();
        BOOL isExecuteJar = [defaultJRETag isEqualToString:@"execute_jar"];
        showDialog(localize(@"Error", nil), [NSString stringWithFormat:localize(@"java.error.missing_runtime", nil),
            isExecuteJar ? [launchTarget lastPathComponent] : PLProfiles.current.selectedProfile[@"lastVersionId"], minVersion]);
        return 1;
    } else if ([javaHome hasPrefix:@(getenv("POJAV_HOME"))]) {
        // Symlink libawt_xawt.dylib
        NSString *dest = [NSString stringWithFormat:@"%@/lib/libawt_xawt.dylib", javaHome];
        NSString *source = [NSString stringWithFormat:@"%@/Frameworks/libawt_xawt.dylib", NSBundle.mainBundle.bundlePath];
        NSError *error;
        [fm createSymbolicLinkAtPath:dest withDestinationPath:source error:&error];
        if (error) {
            NSLog(@"[JavaLauncher] Symlink libawt_xawt.dylib failed: %@", error.localizedDescription);
        }
    }

    setenv("JAVA_HOME", javaHome.UTF8String, 1);
    NSLog(@"[JavaLauncher] JAVA_HOME has been set to %@", javaHome);

    int allocmem;
    if (probe) allocmem = 256;
    else if ([NSUserDefaults.standardUserDefaults objectForKey:@"ChAuto"] && ![NSUserDefaults.standardUserDefaults boolForKey:@"ChAuto"])
        allocmem=(int)MAX(1024,MIN(4096,[NSUserDefaults.standardUserDefaults integerForKey:@"ChHeap"]));
    else if (getPrefBool(@"java.auto_ram")) {
        CGFloat autoRatio = getEntitlementValue(@"com.apple.private.memorystatus") ? 0.4 : 0.25;
        allocmem = roundf((NSProcessInfo.processInfo.physicalMemory >> 20) * autoRatio);
    } else {
        allocmem = getPrefInt(@"java.allocated_memory");
    }
    NSLog(@"[JavaLauncher] Max RAM allocation is set to %d MB", allocmem);
    if (!validateVirtualMemorySpace(allocmem)) {
        UIKit_returnToSplitView();
        if (getEntitlementValue(@"com.apple.developer.kernel.increased-memory-limit")) {
            showDialog(localize(@"Error", nil), @"Insufficient contiguous virtual memory space. Lower memory allocation and try again.");
        } else {
            showDialog(localize(@"Error", nil), @"Insufficient contiguous virtual memory space. Increased Memory Limit entitlement is missing, please add it via GetMoreRam app.");
        }
        return 1;
    }

    int margc = -1;
    const char *margv[1000];

    margv[++margc] = [NSString stringWithFormat:@"%@/bin/java", javaHome].UTF8String;
    margv[++margc] = "-XstartOnFirstThread";
    if (!launchJar) {
        margv[++margc] = "-Djava.system.class.loader=net.kdt.pojavlaunch.PojavClassLoader";
    }
#ifdef CH1LD_ZERO
    margv[++margc] = (game264 && allocmem >= 2048) ? "-Xms512M" : "-Xms128M";
#else
    margv[++margc] = (game264 && allocmem >= 2048) ? "-Xms256M" : "-Xms128M";
#endif
    margv[++margc] = [NSString stringWithFormat:@"-Xmx%dM", allocmem].UTF8String;
    // Detect LWJGL version early to set correct library path
    BOOL useLWJGL33 = NO;
    if ([launchTarget isKindOfClass:NSDictionary.class]) {
        NSArray *libraries = launchTarget[@"libraries"];
        for (NSDictionary *lib in libraries) {
            NSString *name = lib[@"name"];
            if (name && [name hasPrefix:@"org.lwjgl:lwjgl:"]) {
                NSString *ver = [[name componentsSeparatedByString:@":"] lastObject];
                NSArray *parts = [ver componentsSeparatedByString:@"."];
                if (parts.count >= 2 && [[parts objectAtIndex:1] intValue] < 4) {
                    useLWJGL33 = YES;
                }
                break;
            }
        }
    }
    NSString *frameworksPath = [NSString stringWithFormat:@"%@/Frameworks", NSBundle.mainBundle.bundlePath];
    NSString *lwjglFrameworksPath = useLWJGL33
        ? [frameworksPath stringByAppendingPathComponent:@"lwjgl33"]
        : frameworksPath;
    margv[++margc] = [NSString stringWithFormat:@"-Djava.library.path=%@:%@", lwjglFrameworksPath, frameworksPath].UTF8String;
    margv[++margc] = [NSString stringWithFormat:@"-Duser.dir=%@", gameDir].UTF8String;
    margv[++margc] = [NSString stringWithFormat:@"-Duser.home=%s", getenv("POJAV_HOME")].UTF8String;
    margv[++margc] = [NSString stringWithFormat:@"-Duser.timezone=%@", NSTimeZone.localTimeZone.name].UTF8String;
    margv[++margc] = [NSString stringWithFormat:@"-DUIScreen.maximumFramesPerSecond=%d", (int)UIScreen.mainScreen.maximumFramesPerSecond].UTF8String;
    margv[++margc] = "-Dorg.lwjgl.glfw.checkThread0=false";
    margv[++margc] = "-Dorg.lwjgl.system.allocator=system";
    //margv[++margc] = "-Dorg.lwjgl.util.NoChecks=true";
    margv[++margc] = "-Dlog4j2.formatMsgNoLookups=true";

    // Preset OpenGL libname
    const char *glLibName = getenv("POJAV_RENDERER");
    if (glLibName) {
        if (!strcmp(glLibName, "auto")) {
            // workaround only applies to 1.20.2+
            glLibName = RENDERER_NAME_MTL_ANGLE;
        }
        margv[++margc] = [NSString stringWithFormat:@"-Dorg.lwjgl.opengl.libname=%s", glLibName].UTF8String;
    }

    NSString *librariesPath = [NSString stringWithFormat:@"%@/libs", NSBundle.mainBundle.bundlePath];
    margv[++margc] = [NSString stringWithFormat:@"-javaagent:%@/patchjna_agent.jar=", librariesPath].UTF8String;
    if (game264) margv[++margc] = [NSString stringWithFormat:@"-javaagent:%@/ch1ld-hud.jar", librariesPath].UTF8String;
    if(getPrefBool(@"general.cosmetica")) {
        margv[++margc] = [NSString stringWithFormat:@"-javaagent:%@/arc_dns_injector.jar=23.95.137.176", librariesPath].UTF8String;
    }
    if(getPrefBool(@"video.fix_simple_voice_chat_mod")) {
        margv[++margc] = [NSString stringWithFormat:@"-javaagent:%@/patchsvc.jar=", librariesPath].UTF8String;
    }

#ifdef CH1LD_ZERO
    margv[++margc] = "-Xint";
    margv[++margc] = "-Xshare:off";
    margv[++margc] = "-Xss4m";
    margv[++margc] = "-Dch1ld.zero=true";
    margv[++margc] = "-XX:+UseParallelGC";
    margv[++margc] = "-XX:ParallelGCThreads=2";

    margv[++margc] = [@"-Djava.home=" stringByAppendingString:javaHome].UTF8String;
#else
    // Workaround random stack guard allocation crashes
    margv[++margc] = "-XX:+UnlockExperimentalVMOptions";
    margv[++margc] = "-XX:+DisablePrimordialThreadGuardPages";

    // Minbcraft 1.2, 2026-12-13. Use the iOS OpenJDK 25 runtime option
    // supported by the bundled VM. External Java distributions vary.
    if (minVersion >= 25 && [javaHome hasPrefix:NSBundle.mainBundle.bundlePath]) {
        if (@available(iOS 26.0, *)) {
            margv[++margc] = "-XX:+MirrorMappedCodeCache";
            NSLog(@"[Minbcraft] iOS Java 25 compatibility preset enabled");
        }
    }

#endif
    if ([NSUserDefaults.standardUserDefaults boolForKey:@"ChGC"]) margv[++margc]="-Xlog:gc=info";
    // Disable Forge 1.16.x early progress window
    margv[++margc] = "-Dfml.earlyprogresswindow=false";

    // Load java
    NSString *libjlipath8 = [NSString stringWithFormat:@"%@/lib/jli/libjli.dylib", javaHome]; // java 8
    NSString *libjlipath11 = [NSString stringWithFormat:@"%@/lib/libjli.dylib", javaHome]; // java 11+
    BOOL isJava8 = [fm fileExistsAtPath:libjlipath8];
    setenv("INTERNAL_JLI_PATH", (isJava8 ? libjlipath8 : libjlipath11).UTF8String, 1);
    void* libjli = dlopen(getenv("INTERNAL_JLI_PATH"), RTLD_GLOBAL);

    if (!libjli) {
        const char *error = dlerror();
        NSLog(@"[Init] JLI lib = NULL: %s", error);
        UIKit_returnToSplitView();
        showDialog(localize(@"Error", nil), @(error));
        return 1;
    }

    // Setup Caciocavallo
    margv[++margc] = "-Djava.awt.headless=false";
    margv[++margc] = "-Dcacio.font.fontmanager=sun.awt.X11FontManager";
    margv[++margc] = "-Dcacio.font.fontscaler=sun.font.FreetypeFontScaler";
    margv[++margc] = [NSString stringWithFormat:@"-Dcacio.managed.screensize=%dx%d", width, height].UTF8String;
    margv[++margc] = "-Dswing.defaultlaf=javax.swing.plaf.metal.MetalLookAndFeel";
    if (isJava8) {
        // Setup Caciocavallo
        margv[++margc] = "-Dawt.toolkit=net.java.openjdk.cacio.ctc.CTCToolkit";
        margv[++margc] = "-Djava.awt.graphicsenv=net.java.openjdk.cacio.ctc.CTCGraphicsEnvironment";
    } else {
        // Required by Cosmetica to inject DNS
        margv[++margc] = "--add-opens=java.base/java.net=ALL-UNNAMED";

        // Setup Caciocavallo
        margv[++margc] = "-Dawt.toolkit=com.github.caciocavallosilano.cacio.ctc.CTCToolkit";
        margv[++margc] = "-Djava.awt.graphicsenv=com.github.caciocavallosilano.cacio.ctc.CTCGraphicsEnvironment";

        // Required by Caciocavallo17 to access internal API
        margv[++margc] = "--add-exports=java.desktop/java.awt=ALL-UNNAMED";
        margv[++margc] = "--add-exports=java.desktop/java.awt.peer=ALL-UNNAMED";
        margv[++margc] = "--add-exports=java.desktop/sun.awt.image=ALL-UNNAMED";
        margv[++margc] = "--add-exports=java.desktop/sun.java2d=ALL-UNNAMED";
        margv[++margc] = "--add-exports=java.desktop/java.awt.dnd.peer=ALL-UNNAMED";
        margv[++margc] = "--add-exports=java.desktop/sun.awt=ALL-UNNAMED";
        margv[++margc] = "--add-exports=java.desktop/sun.awt.event=ALL-UNNAMED";
        margv[++margc] = "--add-exports=java.desktop/sun.awt.datatransfer=ALL-UNNAMED";
        margv[++margc] = "--add-exports=java.desktop/sun.font=ALL-UNNAMED";
        margv[++margc] = "--add-exports=java.base/sun.security.action=ALL-UNNAMED";
        margv[++margc] = "--add-opens=java.base/java.util=ALL-UNNAMED";
        margv[++margc] = "--add-opens=java.desktop/java.awt=ALL-UNNAMED";
        margv[++margc] = "--add-opens=java.desktop/sun.font=ALL-UNNAMED";
        margv[++margc] = "--add-opens=java.desktop/sun.java2d=ALL-UNNAMED";
        margv[++margc] = "--add-opens=java.base/java.lang.reflect=ALL-UNNAMED";

        // TODO: workaround, will be removed once the startup part works without PLaunchApp
        margv[++margc] = "--add-exports=cpw.mods.bootstraplauncher/cpw.mods.bootstraplauncher=ALL-UNNAMED";
    }

    // Add Caciocavallo bootclasspath
    NSString *cacio_classpath = [NSString stringWithFormat:@"-Xbootclasspath/%s", isJava8 ? "p" : "a"];
    NSString *cacio_libs_path = [NSString stringWithFormat:@"%@/libs_caciocavallo%s", NSBundle.mainBundle.bundlePath, isJava8 ? "" : "17"];
    NSArray *files = [fm contentsOfDirectoryAtPath:cacio_libs_path error:nil];
    for(NSString *file in files) {
        if ([file hasSuffix:@".jar"]) {
            cacio_classpath = [NSString stringWithFormat:@"%@:%@/%@", cacio_classpath, cacio_libs_path, file];
        }
    }
    margv[++margc] = cacio_classpath.UTF8String;

    // Minbcraft 2026-12-13: match Amethyst's Java 25 class-space compatibility setting.
    if (minVersion >= 25 || !getEntitlementValue(@"com.apple.developer.kernel.extended-virtual-addressing")) {
        margv[++margc] = "-XX:-UseCompressedClassPointers";
    }

    if ([launchTarget isKindOfClass:NSDictionary.class]) {
        for (NSString *arg in launchTarget[@"arguments"][@"jvm_processed"]) {
            margv[++margc] = arg.UTF8String;
        }
    }

    if (game264) {
        // UIKit owns main(), so SDL's normal entry point never marks it ready.
        // Keep this same image loaded for LWJGL and let Minecraft call SDL_Init.
        NSString *sdlPath = [frameworksPath stringByAppendingPathComponent:@"libSDL3.dylib"];
        void *sdl = dlopen(sdlPath.fileSystemRepresentation, RTLD_NOW | RTLD_LOCAL);
        void (*ready)(void) = sdl ? (void (*)(void))dlsym(sdl, "SDL_SetMainReady") : NULL;
        if (ready) {
            ready();
            MBInstallTouch(sdl, gameDir);
            NSLog(@"[Minbcraft] SDL_SetMainReady complete");
        } else {
            NSLog(@"[Minbcraft] SDL startup error: %s", dlerror());
        }
        margv[++margc] = [NSString stringWithFormat:@"-Djna.boot.library.path=%@",frameworksPath].UTF8String;
        margv[++margc] = "-Djna.nosys=true";
        margv[++margc] = "-Djna.nounpack=true";
        margv[++margc] = [NSString stringWithFormat:@"-Dorg.lwjgl.sdl.libname=%@", sdlPath].UTF8String;
#ifndef CH1LD_ZERO
        margv[++margc] = "-XX:+UseParallelGC";
        margv[++margc] = "-XX:ParallelGCThreads=2";
#endif
    }
#ifndef CH1LD_ZERO
    if (!probe) init_loadCustomJvmFlags(&margc, (const char **)margv);
#endif
    NSLog(@"[Init] Found JLI lib");

    // Pick correct LWJGL jar based on earlier version detection
    NSString *lwjglJar = useLWJGL33
        ? [NSString stringWithFormat:@"%@/lwjgl33.jar", librariesPath]
        : [NSString stringWithFormat:@"%@/lwjgl.jar", librariesPath];
    NSLog(@"[JavaLauncher] Using LWJGL %@ jar", useLWJGL33 ? @"3.3.x" : @"3.4.x");
    // Build classpath with all jars from libs/ except lwjgl*.jar, then add correct lwjgl jar
    NSMutableString *classpathBuilder = [NSMutableString string];
    NSArray *libFiles = [fm contentsOfDirectoryAtPath:librariesPath error:nil];
    for (NSString *libFile in libFiles) {
        if ([libFile hasSuffix:@".jar"] &&
            ![libFile hasPrefix:@"lwjgl"] ) {
            [classpathBuilder appendFormat:@"%@/%@:", librariesPath, libFile];
        }
    }
    [classpathBuilder appendString:lwjglJar];
    NSString *classpath = classpathBuilder;
    if (launchJar) {
        classpath = [classpath stringByAppendingFormat:@":%@", launchTarget];
    }
    margv[++margc] = "-cp";
    margv[++margc] = classpath.UTF8String;
    margv[++margc] = "net.kdt.pojavlaunch.PojavLauncher";

    if (launchJar) {
        margv[++margc] = "-jar";
    } else {
        margv[++margc] = username.UTF8String;
    }

    if ([launchTarget isKindOfClass:NSDictionary.class]) {
        margv[++margc] = [launchTarget[@"id"] UTF8String];
    } else {
        margv[++margc] = [launchTarget UTF8String];
    }
    // Minbcraft 1.3: replace the complete argument list for the standalone test.
    // Only the bootstrap JAR is visible, with no javaagent, AWT, LWJGL or game.
    if (probe) {
        margc = 0;
        margv[++margc] = "-XstartOnFirstThread";
        margv[++margc] = "-Xms32m";
        margv[++margc] = "-Xmx256m";
#ifdef CH1LD_ZERO
        margv[++margc] = "-Xint";
        margv[++margc] = "-Xshare:off";
        margv[++margc] = [@"-Djava.home=" stringByAppendingString:javaHome].UTF8String;
#else
        margv[++margc] = "-XX:+UnlockExperimentalVMOptions";
        margv[++margc] = "-XX:+DisablePrimordialThreadGuardPages";
        if (@available(iOS 26.0,*)) margv[++margc] = "-XX:+MirrorMappedCodeCache";
#endif
        margv[++margc] = "-XX:-UseCompressedClassPointers";
        margv[++margc] = "-XX:+UseSerialGC";
        margv[++margc] = "-Djava.awt.headless=true";
        margv[++margc] = "-Dminbcraft.probe=true";
        margv[++margc] = "-cp";
        margv[++margc] = [librariesPath stringByAppendingPathComponent:@"launcher.jar"].UTF8String;
        margv[++margc] = "net.kdt.pojavlaunch.RuntimeProbe";
        NSString *file = [@(getenv("POJAV_HOME")) stringByAppendingPathComponent:@"minb-probe.txt"];
        [@"vm-init" writeToFile:file atomically:YES encoding:NSUTF8StringEncoding error:nil];
    }
    margv[margc+1] = NULL;

    pJLI_Launch = (JLI_Launch_func *)dlsym(libjli, "JLI_Launch");

    if (NULL == pJLI_Launch) {
        NSLog(@"[Init] JLI_Launch = NULL");
        return -2;
    }

    if (!launchJar) {
        NSString *state = [@(getenv("POJAV_HOME")) stringByAppendingPathComponent:@"minb-launch-stage.txt"];
        [@"vm-init" writeToFile:state atomically:YES encoding:NSUTF8StringEncoding error:nil];
    }
#ifdef CH1LD_ZERO
    // OpenJDK Mobile 0d063685: os_bsd.cpp sets java.home to HOME/Documents,
    // then os.cpp set_boot_path appends Documents/lib/modules again.
    // Keep this bootstrap tree separate from the real Documents and game files.
    NSString *zeroRoot=[NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString];
    NSString *docs=[zeroRoot stringByAppendingPathComponent:@"Documents"];
    NSError *zeroError=nil;
    if (![fm createDirectoryAtPath:docs withIntermediateDirectories:YES attributes:nil error:&zeroError]) {
        NSLog(@"[Zero] bootstrap directory: %@",zeroError);
        return -1;
    }
    for (NSString *part in @[@"lib",@"conf",@"release"]) {
        NSString *src=[javaHome stringByAppendingPathComponent:part];
        if (![fm createSymbolicLinkAtPath:[docs stringByAppendingPathComponent:part]
                     withDestinationPath:src error:&zeroError]) {
            NSLog(@"[Zero] bootstrap link: %@",zeroError);
            return -1;
        }
    }
    // Only expose the bundled module image at the nested path.
    NSString *nested=[docs stringByAppendingPathComponent:@"Documents"];
    if (![fm createDirectoryAtPath:nested withIntermediateDirectories:NO attributes:nil error:&zeroError] ||
        ![fm createSymbolicLinkAtPath:[nested stringByAppendingPathComponent:@"lib"]
                 withDestinationPath:[javaHome stringByAppendingPathComponent:@"lib"] error:&zeroError]) {
        NSLog(@"[Zero] boot path setup failed: %@",zeroError);
        return -1;
    }
    NSString *image=[nested stringByAppendingPathComponent:@"lib/modules"];
    NSFileHandle *modules=[NSFileHandle fileHandleForReadingAtPath:image];
    NSData *header=[modules readDataOfLength:4];
    [modules closeFile];
    const uint32_t magic=0xCAFEDADA;
    if (header.length!=sizeof(magic) || memcmp(header.bytes,&magic,sizeof(magic))!=0) {
        NSLog(@"[Zero] missing or invalid boot module image");
        return -1;
    }
    NSLog(@"[Zero R2] boot module image readable");
    // In the shared iOS VM the bootstrap DLL directory is Documents itself.
    NSString *libDir=[javaHome stringByAppendingPathComponent:@"lib"];
    for (NSString *leaf in [fm contentsOfDirectoryAtPath:libDir error:nil]) {
        if (![leaf hasSuffix:@".dylib"]) continue;
        if (![fm createSymbolicLinkAtPath:[docs stringByAppendingPathComponent:leaf]
                     withDestinationPath:[libDir stringByAppendingPathComponent:leaf] error:&zeroError]) {
            NSLog(@"[Zero] library link: %@",zeroError);
            return -1;
        }
    }
    if (![fm fileExistsAtPath:[docs stringByAppendingPathComponent:@"libjava.dylib"]] ||
        ![fm fileExistsAtPath:[docs stringByAppendingPathComponent:@"lib/modules"]] ||
        setenv("HOME",zeroRoot.fileSystemRepresentation,1)!=0) return -1;
    NSLog(@"[Zero] Java 25 interpreter bootstrap ready");
#endif
    NSLog(@"[Init] Calling JLI_Launch");

    // Cr4shed known issue: exit after crash dump,
    // reset signal handler so that JVM can catch them
    signal(SIGSEGV, SIG_DFL);
    signal(SIGPIPE, SIG_DFL);
    signal(SIGBUS, SIG_DFL);
    signal(SIGILL, SIG_DFL);
    signal(SIGFPE, SIG_DFL);

    // Free split VC
    tmpRootVC = nil;

    return pJLI_Launch(++margc, margv,
                   0, NULL, // sizeof(const_jargs) / sizeof(char *), const_jargs,
                   0, NULL, // sizeof(const_appclasspath) / sizeof(char *), const_appclasspath,
                   // These values are ignored in Java 17, so keep it anyways
                   "1.8.0-internal",
                   "1.8",

                   "java", "openjdk",
                   /* (const_jargs != NULL) ? JNI_TRUE : */ JNI_FALSE,
                   JNI_TRUE, JNI_FALSE, JNI_TRUE);
}

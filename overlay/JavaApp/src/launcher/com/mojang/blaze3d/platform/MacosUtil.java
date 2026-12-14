package com.mojang.blaze3d.platform;

/**
 * Minbcraft 26.4 on UIKit. The JVM reports Darwin, but there is no AppKit
 * menu bar or macOS control-click preference on iOS. Keep the desktop
 * bridge out of window creation, leaving SDL in charge of input.
 */
public final class MacosUtil {
    // SDLEventHandler.getKeyAction reads this field on every keyboard event.
    public static final boolean IS_MACOS = false;

    private MacosUtil() {}

    public static void disableCloseWindowMenuItem() {}
    public static void setFullscreenMenuVisibility(boolean visible) {}
    public static void setCtrlClickEmulatesRightClick(boolean enabled) {}
}

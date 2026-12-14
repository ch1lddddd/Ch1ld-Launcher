package net.kdt.pojavlaunch;

import java.util.Arrays;

/** Fail closed per primitive type, including for small or invalid ranges. */
public final class ZeroBulk {
    private static boolean loaded;
    static {
        try {
            System.load(System.getenv("BUNDLE_PATH")+"/Frameworks/libCh1ldVolume.dylib");
            loaded=true;
        } catch (LinkageError | SecurityException ignored) {}
    }

    private static native boolean setF(float[] a,int from,int to,float value);
    private static boolean probeF() {
        if (!loaded) return false;
        try {
            float[] a=new float[521], b=new float[521];
            Arrays.fill(b,3,518,-0.0f);
            return setF(a,3,518,-0.0f) && Arrays.equals(a,b);
        } catch (LinkageError ignored) { return false; }
    }
    private static final boolean okF=probeF();
    public static void fill(float[] a,float value) { fill(a,0,a.length,value); }
    public static void fill(float[] a,int from,int to,float value) {
        if (!okF || from<0 || to>a.length || to-from<256 || !setF(a,from,to,value))
            Arrays.fill(a,from,to,value);
    }

    private static native boolean setB(byte[] a,int from,int to,byte value);
    private static boolean probeB() {
        if (!loaded) return false;
        try {
            byte[] a=new byte[521], b=new byte[521];
            Arrays.fill(b,3,518,(byte)-31);
            return setB(a,3,518,(byte)-31) && Arrays.equals(a,b);
        } catch (LinkageError ignored) { return false; }
    }
    private static final boolean okB=probeB();
    public static void fill(byte[] a,byte value) { fill(a,0,a.length,value); }
    public static void fill(byte[] a,int from,int to,byte value) {
        if (!okB || from<0 || to>a.length || to-from<256 || !setB(a,from,to,value))
            Arrays.fill(a,from,to,value);
    }

    private static native boolean setI(int[] a,int from,int to,int value);
    private static boolean probeI() {
        if (!loaded) return false;
        try {
            int[] a=new int[521], b=new int[521];
            Arrays.fill(b,3,518,0x87543210);
            return setI(a,3,518,0x87543210) && Arrays.equals(a,b);
        } catch (LinkageError ignored) { return false; }
    }
    private static final boolean okI=probeI();
    public static void fill(int[] a,int value) { fill(a,0,a.length,value); }
    public static void fill(int[] a,int from,int to,int value) {
        if (!okI || from<0 || to>a.length || to-from<256 || !setI(a,from,to,value))
            Arrays.fill(a,from,to,value);
    }

    private static native boolean setJ(long[] a,int from,int to,long value);
    private static boolean probeJ() {
        if (!loaded) return false;
        try {
            long[] a=new long[521], b=new long[521];
            Arrays.fill(b,3,518,-398744125613L);
            return setJ(a,3,518,-398744125613L) && Arrays.equals(a,b);
        } catch (LinkageError ignored) { return false; }
    }
    private static final boolean okJ=probeJ();
    public static void fill(long[] a,long value) { fill(a,0,a.length,value); }
    public static void fill(long[] a,int from,int to,long value) {
        if (!okJ || from<0 || to>a.length || to-from<256 || !setJ(a,from,to,value))
            Arrays.fill(a,from,to,value);
    }
    static { RuntimeProbe.timing("bulk F/B/I/J "+okF+"/"+okB+"/"+okI+"/"+okJ); }
}

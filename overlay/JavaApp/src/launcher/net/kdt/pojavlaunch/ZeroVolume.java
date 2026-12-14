package net.kdt.pojavlaunch;

import java.lang.reflect.*;
import java.util.Arrays;
import java.util.concurrent.atomic.AtomicInteger;

/** Optional 26.4 bulk accelerator. A failed probe leaves vanilla in control. */
public final class ZeroVolume {
    private static final AtomicInteger mode=new AtomicInteger(); // 0 untested, 1 checking, 2 ready, -1 disabled
    private static Class<?> owner;
    private static final AtomicInteger calls=new AtomicInteger();
    private static native boolean setup(Class<?> gradient, Class<?> buffer, Class<?> volume, int[] directions);
    private static native boolean fill(Object noise, Object buffer, Object volume, double xz, double y, float gain);
    private static Field field(Class<?> type,String name) throws Exception {
        Field f=type.getDeclaredField(name);
        f.setAccessible(true);
        return f;
    }
    private static boolean verify(Object noise,Object buffer,Object volume,double xz,double y,float gain) throws Exception {
        Class<?> type=noise.getClass(), gradient=type.getSuperclass();
        Class<?> buf=type.getClassLoader().loadClass("net.minecraft.world.level.levelgen.densityfunction.DensityBuffer");
        Class<?> vol=volume.getClass();
        System.load(System.getenv("BUNDLE_PATH")+"/Frameworks/libCh1ldVolume.dylib");
        Object[] vectors=(Object[])field(gradient,"GRADIENT").get(null);
        if (vectors.length!=16) return false;
        int[] dirs=new int[48];
        int n=0;
        for (Object v:vectors) for (String axis:new String[]{"x","y","z"})
            dirs[n++]=field(v.getClass(),axis).getInt(v);
        if (!setup(gradient,buf,vol,dirs)) return false;
        Method create=buf.getMethod("createUnpooled",int.class);
        Method array=buf.getMethod("asArrayUnsafe");
        Method original=type.getMethod("addToVolume",buf,vol,double.class,double.class,float.class);
        Constructor<?> grid=vol.getConstructor(int.class,int.class,int.class,int.class,int.class,int.class,int.class,int.class,int.class);
        for (int test=0;test<3;test++) {
            Object region=test==0 ? volume : grid.newInstance(5,19,4,-97,-64,31,4,8,4);
            int size=(Integer)vol.getMethod("size").invoke(region);
            if (size<=0 || size>1048576) return false;
            Object a=create.invoke(null,size), b=create.invoke(null,size);
            double sx=test==0 ? xz : test==1 ? 0.015625 : 1.27;
            double sy=test==0 ? y : test==1 ? 0.03125 : 0.0;
            float f=test==0 ? gain : -0.73f;
            // Recursive call bypasses the accelerator while mode is checking.
            original.invoke(noise,a,region,sx,sy,f);
            if (!fill(noise,b,region,sx,sy,f) || !Arrays.equals((float[])array.invoke(a),(float[])array.invoke(b))) return false;
        }
        return true;
    }
    public static boolean add(Object noise,Object buffer,Object volume,double xz,double y,float gain) {
        int state=mode.get();
        if (state==1 || state<0) return false;
        try {
            if (state==0) {
                if (!noise.getClass().getName().equals("net.minecraft.world.level.levelgen.synth.PerlinNoise") ||
                    !mode.compareAndSet(0,1)) return false;
                boolean ok=verify(noise,buffer,volume,xz,y,gain);
                owner=noise.getClass();
                mode.set(ok ? 2 : -1);
                RuntimeProbe.timing("native volume parity "+ok);
                if (!ok) return false;
            }
            if (noise.getClass()!=owner) return false;
            int call=calls.incrementAndGet();
            if ((call&4095)!=1) return fill(noise,buffer,volume,xz,y,gain);
            long start=System.nanoTime();
            boolean done=fill(noise,buffer,volume,xz,y,gain);
            // Never ask vanilla to add the same volume twice on a logging failure.
            try { RuntimeProbe.timing("volume #"+call+" native="+done+" ns="+(System.nanoTime()-start)); }
            catch (RuntimeException | LinkageError ignored) {}
            return done;
        } catch (Exception | LinkageError ex) {
            mode.set(-1);
            RuntimeProbe.timing("volume fallback "+ex.getClass().getName());
            return false;
        }
    }
}

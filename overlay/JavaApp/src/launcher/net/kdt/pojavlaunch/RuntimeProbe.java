// Minbcraft, 2026-12-13. GPL-3.0. Does not load game classes or account data.
package net.kdt.pojavlaunch;

import java.io.File;
import java.io.FileOutputStream;
import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.util.Arrays;
import java.util.zip.CRC32;

public final class RuntimeProbe {
    private RuntimeProbe() {}
    // Keep measurements available after the game replaces System.out.
    public static synchronized void timing(String event) {
        if (!Boolean.getBoolean("ch1ld.zero")) return;
        String home=System.getenv("POJAV_HOME");
        if (home==null) return;
        try (FileOutputStream out=new FileOutputStream(new File(home,"ch1ld-performance.txt"),!"start".equals(event))) {
            String line=((System.nanoTime()-PojavLauncher.launchStart)/1000000L)+" ms "+event+"\n";
            out.write(line.getBytes(StandardCharsets.UTF_8));
        } catch (IOException ignored) {}
    }
    private static final class Pair {
        private final long wide;
        private final int small;
        Pair(long wide,int small) { this.wide=wide; this.small=small; }
        long wide() { return wide; }
        int small() { return small; }
    }
    private static void checkArithmetic(int i, long j, float f, double d) {
        int bits=0x7fc00042;
        long wide=0x7ff800000000002aL;
        float nan=Float.intBitsToFloat(bits);
        double q=Double.longBitsToDouble(wide);
        if (Float.floatToRawIntBits(nan)!=bits || Double.doubleToRawLongBits(q)!=wide ||
            Float.floatToIntBits(Math.max(f,nan))!=0x7fc00000 ||
            Double.doubleToLongBits(Math.min(q,d))!=0x7ff8000000000000L ||
            Float.floatToRawIntBits(Math.min(0f,-0f))!=Integer.MIN_VALUE ||
            Double.doubleToRawLongBits(Math.max(-0d,0d))!=0L ||
            Math.copySign(f,-1f)!=-f || Math.copySign(d,-1d)!=-d ||
            Math.signum(-f)!=-1f || Math.signum(d)!=1d ||
            Math.rint(2.5)!=2 || Math.rint(3.5)!=4 ||
            !Float.isInfinite(1f/(f-f)) || Double.isFinite(q) ||
            !Double.isInfinite(-1d/(d-d)) || !Float.isFinite(f) ||
            Math.abs(Integer.MIN_VALUE)!=Integer.MIN_VALUE || Math.abs(Long.MIN_VALUE)!=Long.MIN_VALUE ||
            Integer.divideUnsigned(-1,3)!=1431655765 || Long.divideUnsigned(-1L,3L)!=6148914691236517205L ||
            Integer.remainderUnsigned(-1,4)!=3 || Long.remainderUnsigned(-1L,8L)!=7 ||
            Long.compareUnsigned(-1,1)<=0 || Integer.compareUnsigned(0,-1)>=0 ||
            Math.multiplyExact(i,7)!=21 || Math.addExact(j,8L)!=13 ||
            Math.decrementExact(i)!=2 || Math.incrementExact(j)!=6 || Math.negateExact(j)!=-5 ||
            Math.subtractExact(j,9L)!=-4 ||
            (17-i)*i!=42 || (33L-j)*j!=140 ||
            (16f/f-f)*f!=12f || (24d/d-d)*d!=8d)
            throw new IllegalStateException("Zero native arithmetic mismatch");
        int exceptions=0;
        try { Math.addExact(Integer.MAX_VALUE,i); } catch (ArithmeticException e) { exceptions++; }
        try { Math.multiplyExact(Long.MAX_VALUE,j); } catch (ArithmeticException e) { exceptions++; }
        try { Long.divideUnsigned(j,i-3); } catch (ArithmeticException e) { exceptions++; }
        try { Integer.remainderUnsigned(i,i-3); } catch (ArithmeticException e) { exceptions++; }
        if (exceptions!=4) throw new IllegalStateException("Zero exception mismatch");
    }
    private static void checkCalls() {
        checkArithmetic(3,5L,2f,4d);
        for (int i=0;i<32;i++) {
            Pair p=new Pair(1L<<(i+32),1<<i);
            if (Long.bitCount(p.wide())!=1 || Long.numberOfTrailingZeros(p.wide())!=i+32 ||
                Integer.numberOfLeadingZeros(p.small())!=31-i || Integer.reverse(p.small())!=(1<<(31-i)) ||
                Long.reverseBytes(Long.reverseBytes(p.wide()))!=p.wide() ||
                Math.max(p.wide(),0L)!=(i==31 ? 0L : p.wide()) ||
                Math.min(i,13)!=(i<13 ? i : 13) || Math.floor(-i-0.125)!=-i-1 ||
                Math.sqrt((double)i*i)!=i || Long.numberOfLeadingZeros(p.wide()^p.wide())!=64)
                throw new IllegalStateException("Zero arithmetic/field check failed");
        }
    }

    public static void mark(String phase) {
        System.out.println("[Minbcraft] " + phase);
        String home = System.getenv("POJAV_HOME");
        if (home == null || home.isEmpty()) return;
        try (FileOutputStream out = new FileOutputStream(new File(home, Boolean.getBoolean("minbcraft.probe") ? "minb-probe.txt" : "minb-launch-stage.txt"))) {
            out.write(phase.getBytes(StandardCharsets.UTF_8));
        } catch (IOException ignored) {
            System.err.println("[Minbcraft] Could not save launch stage");
        }
    }

    public static void main(String[] args) {
        mark("java-entered");
        if (Boolean.getBoolean("ch1ld.zero")) {
            timing("start");
            checkCalls();
            timing("interpreter checks passed");
        }
        int[] values = {25, 4, 26, 1};
        Arrays.sort(values);
        CRC32 crc = new CRC32();
        crc.update("123456789".getBytes(StandardCharsets.US_ASCII));
        if (values[2] != 25 || crc.getValue() != 0xcbf43926L) {
            throw new IllegalStateException("Java runtime check failed");
        }
        mark("java-ready");
    }
}

package net.kdt.pojavlaunch;

import java.util.Arrays;

/** Trusted, bounded kernels. The same Java methods serve as the AOT oracle. */
public final class ZeroPalette {
    private static long pack(int[] values,int start,int count,int bits,long mask) {
        long word=0;
        for (int k=0;k<count;k++)
            word |= ((long)values[start+k] & mask) << (k*bits);
        return word;
    }
    private static void unpack(int[] values,int start,int count,int bits,long mask,long word) {
        for (int k=0;k<count;k++)
            values[start+k]=(int)((word >>> (k*bits)) & mask);
    }
    private static native boolean batch(long[] words,int[] values,int n,int bits,boolean encode);
    private static boolean probe() {
        try {
            String path=System.getenv("BUNDLE_PATH")+"/Frameworks/libCh1ldVolume.dylib";
            System.load(path);
            for(int bits=1;bits<=32;bits++) {
                int step=64/bits, length=step*2+1;
                long mask=(1L<<bits)-1;
                int[] input=new int[length], reference=new int[length+1], output=new int[length+1];
                for(int i=0;i<length;i++) input[i]=(i+7)*0x9e3779b9;
                long[] words=new long[3], expected=new long[3];
                reference[length]=output[length]=-3;
                for(int i=0;i<3;i++) {
                    int n=i==2?1:step;
                    expected[i]=pack(input,i*step,n,bits,mask);
                    unpack(reference,i*step,n,bits,mask,expected[i]);
                }
                if(!batch(words,input,length,bits,true) || !Arrays.equals(expected,words) ||
                   !batch(words,output,length,bits,false) || !Arrays.equals(reference,output)) return false;
            }
            return true;
        } catch (LinkageError | RuntimeException unavailable) { return false; }
    }
    private static final boolean ready=probe();
    private static volatile boolean reported;
    public static boolean apply(long[] words,int[] values,int n,int bits,boolean encode) {
        if (!ready || n<128 || n>65536 || bits<1 || bits>32 || words==null ||
            values==null || values.length<n) return false;
        int step=64/bits;
        if (words.length!=(n+step-1)/step) return false;
        if(!reported){
            reported=true;
            try { System.out.println("[Ch1ld] AOT palette active "+n+" x "+bits); }
            catch (RuntimeException | LinkageError ignored) {}
        }
        return batch(words,values,n,bits,encode);
    }
    public static void main(String[] args) {
        if(!ready) throw new AssertionError("AOT parity");
        for(int bits=1;bits<=32;bits++) for(int n:new int[]{128,255,256,4095,4096,65536}){
            int step=64/bits;
            int[] input=new int[n],result=new int[n];
            long[] words=new long[(n+step-1)/step];
            long mask=(1L<<bits)-1;
            for(int i=0;i<n;i++)input[i]=i*0x7654321+bits;
            if(!batch(words,input,n,bits,true) || !batch(words,result,n,bits,false))throw new AssertionError();
            for(int i=0;i<n;i++)if(result[i]!=(int)(input[i]&mask))throw new AssertionError();
        }
        if(batch(new long[1],new int[2],3,4,false)||batch(new long[1],new int[1],1,0,true))
            throw new AssertionError("bounds");
        System.out.println("AOT palette 192 batches passed");
    }
}

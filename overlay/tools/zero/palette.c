#include <jni.h>
#include <stdint.h>
#include "palette.generated.h"

// Use ordinary array access here so both Java buffers may be borrowed safely.
JNIEXPORT jboolean JNICALL Java_net_kdt_pojavlaunch_ZeroPalette_batch(
    JNIEnv *env, jclass type, jlongArray packed, jintArray plain,
    jint n, jint bits, jboolean encode) {
    if (!packed || !plain || n<1 || n>65536 || bits<1 || bits>32) return JNI_FALSE;
    const int step=64/bits;
    const int len=(n+step-1)/step;
    if ((*env)->GetArrayLength(env,packed)!=len ||
        (*env)->GetArrayLength(env,plain)<n) return JNI_FALSE;
    const uint64_t mask=(UINT64_C(1)<<bits)-1;
    jlong *words=(*env)->GetLongArrayElements(env,packed,NULL);
    if (!words) return JNI_FALSE;
    jint *values=(*env)->GetIntArrayElements(env,plain,NULL);
    if (!values) {
        (*env)->ReleaseLongArrayElements(env,packed,words,JNI_ABORT);
        return JNI_FALSE;
    }
    for(int j=0,base=0;j<len;++j,base+=step) {
        int count=n-base<step?n-base:step;
        if (encode) words[j]=(jlong)aot_pack(values,base,count,bits,mask);
        else aot_unpack(values,base,count,bits,mask,(uint64_t)words[j]);
    }
    (*env)->ReleaseIntArrayElements(env,plain,values,encode?JNI_ABORT:0);
    (*env)->ReleaseLongArrayElements(env,packed,words,encode?0:JNI_ABORT);
    return JNI_TRUE;
}

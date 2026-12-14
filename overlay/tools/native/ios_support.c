/* POSIX support for the iOS OpenJDK static ZIP library. */
#include <jni.h>
#include <pthread.h>
#include <stdlib.h>
#include <libkern/OSCacheControl.h>
#include <stdint.h>
char *JVM_NativePath(char *s) { return s; }
void *JVM_RawMonitorCreate(void) {
    pthread_mutex_t *mutex=malloc(sizeof *mutex);
    if (!mutex) return NULL;
    if (pthread_mutex_init(mutex,NULL)) { free(mutex); return NULL; }
    return mutex;
}
jint JVM_RawMonitorEnter(void *m) { return pthread_mutex_lock(m); }
void JVM_RawMonitorExit(void *m) { pthread_mutex_unlock(m); }
void JVM_RawMonitorDestroy(void *m) { if (!pthread_mutex_destroy(m)) free(m); }
void __clear_cache(void *start,void *end) {
    if ((uintptr_t)end>(uintptr_t)start)
        sys_icache_invalidate(start,(uintptr_t)end-(uintptr_t)start);
}
/* JDK 25.0.2 Unix socket policy, absent in the older Mobile archive. */
JNIEXPORT jboolean JNICALL Java_sun_nio_ch_Net_shouldShutdownWriteBeforeClose0(JNIEnv *env,jclass cls) {
    return JNI_FALSE;
}

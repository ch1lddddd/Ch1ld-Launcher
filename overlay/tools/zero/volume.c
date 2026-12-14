/* Ch1ld Zero: batch regular lattice evaluation, no game assets or seed state. */
#include <jni.h>
#include <math.h>
#include <stdint.h>
#include <limits.h>
#if defined(__aarch64__)
#include <arm_neon.h>
#endif
static jfieldID dims[9],offsets[3],perm,values,count;
static jint g[48];
JNIEXPORT jboolean JNICALL Java_net_kdt_pojavlaunch_ZeroVolume_setup
(JNIEnv *e,jclass cls,jclass gradient,jclass buf,jclass vol,jintArray dirs) {
    const char *grid[]={"sizeX","sizeY","sizeZ","minBlockX","minBlockY","minBlockZ","stepBlockX","stepBlockY","stepBlockZ"};
    const char *origin[]={"offsetX","offsetY","offsetZ"};
    if ((*e)->GetArrayLength(e,dirs)!=48) return JNI_FALSE;
    (*e)->GetIntArrayRegion(e,dirs,0,48,g);
    for (int i=0;i<9;i++) if (!(dims[i]=(*e)->GetFieldID(e,vol,grid[i],"I"))) return JNI_FALSE;
    for (int i=0;i<3;i++) if (!(offsets[i]=(*e)->GetFieldID(e,gradient,origin[i],"D"))) return JNI_FALSE;
    return (perm=(*e)->GetFieldID(e,gradient,"perms","[B")) &&
           (values=(*e)->GetFieldID(e,buf,"values","[F")) &&
           (count=(*e)->GetFieldID(e,buf,"size","I"));
}

typedef struct { int cell; float t,fade; } Axis;
static inline Axis axis(int start,int step,int k,double scale,double shift) {
    int pos=(int)((unsigned)start+(unsigned)k*(unsigned)step);
    double a=(double)pos*scale;
    a-=floor(a/33554432.0+0.5)*33554432.0;
    a+=shift;
    double lo=floor(a);
    float t=(float)(a-lo);
    return (Axis){(int)lo,t,t*t*t*(t*(t*6.0f-15.0f)+10.0f)};
}
static inline float mix(float a,float b,float t) { return a+t*(b-a); }
static void batch(float *dst,const int *v,const double *o,const uint8_t *p,double sx,double sy,float gain) {
    Axis ys[512],zs[128];
    for(int y=0;y<v[1];y++) ys[y]=axis(v[4],v[7],y,sy,o[1]);
    for(int z=0;z<v[2];z++) zs[z]=axis(v[5],v[8],z,sx,o[2]);
    for(int i=0;i<v[0];i++) {
        Axis x=axis(v[3],v[6],i,sx,o[0]);
        int hx[]={p[x.cell&255],p[(x.cell+1)&255]};
        for(int k=0;k<v[2];k++) {
            Axis z=zs[k];
            float base[8],slope[8];
            int prev=INT_MIN;
            for(int j=0;j<v[1];j++) {
                Axis y=ys[j];
                if(prev!=y.cell) {
                    prev=y.cell;
                    for(int q=0;q<8;q++) {
                        int u=q&1,w=q>>2;
                        int h=p[(hx[u]+y.cell+((q>>1)&1))&255];
                        const jint *d=g+3*(p[(h+z.cell+w)&255]&15);
                        base[q]=d[0]*(x.t-u)+d[2]*(z.t-w);
                        slope[q]=(float)d[1];
                    }
                }
#if defined(__aarch64__)
                // Four consecutive Y samples share the same eight gradients.
                if (j+3<v[1] && ys[j+1].cell==prev && ys[j+2].cell==prev && ys[j+3].cell==prev) {
                    float32x4_t dy={y.t,ys[j+1].t,ys[j+2].t,ys[j+3].t};
                    float32x4_t f={y.fade,ys[j+1].fade,ys[j+2].fade,ys[j+3].fade};
                    float32x4_t row4[4];
                    for(int r=0;r<4;r++){
                        float32x4_t t=dy-vdupq_n_f32(r&1);
                        float32x4_t a=vdupq_n_f32(base[2*r])+t*slope[2*r];
                        float32x4_t b=vdupq_n_f32(base[2*r+1])+t*slope[2*r+1];
                        row4[r]=a+(b-a)*x.fade;
                    }
                    float32x4_t a=row4[0]+f*(row4[1]-row4[0]);
                    float32x4_t b=row4[2]+f*(row4[3]-row4[2]);
                    vst1q_f32(dst,vld1q_f32(dst)+(a+(b-a)*z.fade)*gain);
                    dst+=4; j+=3; continue;
                }
#endif
                float row[4];
                for(int r=0;r<4;r++) {
                    float dy=y.t-(r&1);
                    row[r]=mix(base[2*r]+slope[2*r]*dy,base[2*r+1]+slope[2*r+1]*dy,x.fade);
                }
                *dst++ += gain*mix(mix(row[0],row[1],y.fade),mix(row[2],row[3],y.fade),z.fade);
            }
        }
    }
}
JNIEXPORT jboolean JNICALL Java_net_kdt_pojavlaunch_ZeroVolume_fill
(JNIEnv *e,jclass cls,jobject noise,jobject buffer,jobject region,jdouble xz,jdouble y,jfloat gain) {
    int v[9]; double o[3]; uint8_t table[256];
    for(int i=0;i<9;i++) v[i]=(*e)->GetIntField(e,region,dims[i]);
    if(v[0]<1 || v[0]>512 || v[1]<1 || v[1]>512 || v[2]<1 || v[2]>128 ||
       !isfinite(xz) || !isfinite(y) || fabs(xz)>1e6 || fabs(y)>1e6) return JNI_FALSE;
    int n=v[0]*v[1]*v[2];
    if(n>(*e)->GetIntField(e,buffer,count) || n>1048576) return JNI_FALSE;
    for(int i=0;i<3;i++) o[i]=(*e)->GetDoubleField(e,noise,offsets[i]);
    jbyteArray src=(*e)->GetObjectField(e,noise,perm);
    jfloatArray dst=(*e)->GetObjectField(e,buffer,values);
    if(!src || !dst || (*e)->GetArrayLength(e,src)!=256 || (*e)->GetArrayLength(e,dst)<n) return JNI_FALSE;
    (*e)->GetByteArrayRegion(e,src,0,256,(jbyte *)table);
    if((*e)->ExceptionCheck(e)) return JNI_FALSE;
    float *data=(*e)->GetPrimitiveArrayCritical(e,dst,NULL);
    if(!data) return JNI_FALSE;
    batch(data,v,o,table,xz,y,gain);
    (*e)->ReleasePrimitiveArrayCritical(e,dst,data,0);
    return JNI_TRUE;
}

JNIEXPORT jboolean JNICALL Java_net_kdt_pojavlaunch_ZeroBulk_setF
(JNIEnv *e,jclass cls,jfloatArray a,jint from,jint to,jfloat value) {
    if(!a || from<0 || to<from || to>(*e)->GetArrayLength(e,a) || to-from>1048576) return JNI_FALSE;
    jfloat *p=(*e)->GetPrimitiveArrayCritical(e,a,NULL);
    if(!p) return JNI_FALSE;
    for(int i=from;i<to;i++) p[i]=value;
    (*e)->ReleasePrimitiveArrayCritical(e,a,p,0);
    return JNI_TRUE;
}

JNIEXPORT jboolean JNICALL Java_net_kdt_pojavlaunch_ZeroBulk_setB
(JNIEnv *e,jclass cls,jbyteArray a,jint from,jint to,jbyte value) {
    if(!a || from<0 || to<from || to>(*e)->GetArrayLength(e,a) || to-from>1048576) return JNI_FALSE;
    jbyte *p=(*e)->GetPrimitiveArrayCritical(e,a,NULL);
    if(!p) return JNI_FALSE;
    for(int i=from;i<to;i++) p[i]=value;
    (*e)->ReleasePrimitiveArrayCritical(e,a,p,0);
    return JNI_TRUE;
}

JNIEXPORT jboolean JNICALL Java_net_kdt_pojavlaunch_ZeroBulk_setI
(JNIEnv *e,jclass cls,jintArray a,jint from,jint to,jint value) {
    if(!a || from<0 || to<from || to>(*e)->GetArrayLength(e,a) || to-from>1048576) return JNI_FALSE;
    jint *p=(*e)->GetPrimitiveArrayCritical(e,a,NULL);
    if(!p) return JNI_FALSE;
    for(int i=from;i<to;i++) p[i]=value;
    (*e)->ReleasePrimitiveArrayCritical(e,a,p,0);
    return JNI_TRUE;
}

JNIEXPORT jboolean JNICALL Java_net_kdt_pojavlaunch_ZeroBulk_setJ
(JNIEnv *e,jclass cls,jlongArray a,jint from,jint to,jlong value) {
    if(!a || from<0 || to<from || to>(*e)->GetArrayLength(e,a) || to-from>1048576) return JNI_FALSE;
    jlong *p=(*e)->GetPrimitiveArrayCritical(e,a,NULL);
    if(!p) return JNI_FALSE;
    for(int i=from;i<to;i++) p[i]=value;
    (*e)->ReleasePrimitiveArrayCritical(e,a,p,0);
    return JNI_TRUE;
}

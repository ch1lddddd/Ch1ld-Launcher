/* Independent scalar lattice reference for the batched Zero path. */
#include <assert.h>
#include <stdio.h>
#include <string.h>
#include "volume.c"
static float scalar(double x,double y,double z,const uint8_t *p) {
    int a=floor(x),b=floor(y),c=floor(z);
    float tx=x-a,ty=y-b,tz=z-c;
    float t[3]={tx,ty,tz},v[8];
    for(int q=0;q<8;q++) {
        int u=q&1,d=q>>1&1,w=q>>2;
        const int *dir=g+3*(p[(p[(p[(a+u)&255]+b+d)&255]+c+w)&255]&15);
        v[q]=(dir[0]*(tx-u)+dir[2]*(tz-w))+dir[1]*(ty-d);
    }
    for(int i=0;i<3;i++) {
        float f=t[i]; f=f*f*f*(f*(6*f-15)+10);
        for(int j=0;j<(4>>i);j++) v[j]=v[2*j]+f*(v[2*j+1]-v[2*j]);
    }
    return v[0];
}
int main(void) {
    uint8_t p[256];
    for(int i=0;i<256;i++)p[i]=(i*137+33)&255;
    for(int i=0;i<48;i++)g[i]=(i*i+7*i+5)%3-1;
    double o[]={0.13,21.7,0.58};
    int v[]={9,41,8,-620,-63,245,4,8,4};
    float data[9*41*8];
    for(int test=0;test<16;test++) {
        double sx=(test+1)*0.0123,sy=test*0.0089;
        for(int i=0;i<9*41*8;i++)data[i]=0.33f;
        batch(data,v,o,p,sx,sy,-0.67f);
        int n=0;
        for(int x=0;x<9;x++)for(int z=0;z<8;z++)for(int y=0;y<41;y++){
            float check=0.33f-0.67f*scalar((v[3]+x*4)*sx+o[0],(v[4]+y*8)*sy+o[1],(v[5]+z*4)*sx+o[2],p);
            assert(!memcmp(&check,&data[n++],sizeof(float)));
        }
    }
    puts("47232 scalar/batch samples matched");
}

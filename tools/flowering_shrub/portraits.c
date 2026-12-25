/* Offline, textured orthographic capture. Actual source geometry and alpha,
   z-buffered per texel; no images from reference photos or synthetic holes. */
#include <math.h>
#include <stdint.h>
#include <string.h>
#define CLAMP(x,a,b) fminf(fmaxf(x,a),b)
void bake(const float *v,const float *n,const float *uv,const int *idx,int nt,const uint8_t *tex,int w,int h,uint8_t *out,float *depth,int N,int axis,float r,float H){
for(int i=0;i<N*N;i++)depth[i]=-1e9f;
for(int f=0;f<nt;f++){int vi[3],zaxis=axis?0:2,ac=axis?2:0;float x[3],y[3],z[3];
for(int i=0;i<3;i++){vi[i]=idx[3*f+i];const float *p=&v[vi[i]*3];x[i]=(0.5f+p[ac]/(2*r))*N;y[i]=(1-p[1]/H)*N;z[i]=p[zaxis];}
float den=(y[1]-y[2])*(x[0]-x[2])+(x[2]-x[1])*(y[0]-y[2]);if(fabsf(den)<1e-5f)continue;
int x0=CLAMP(floorf(fminf(x[0],fminf(x[1],x[2]))),0,N-1),x1=CLAMP(ceilf(fmaxf(x[0],fmaxf(x[1],x[2]))),0,N-1),y0=CLAMP(floorf(fminf(y[0],fminf(y[1],y[2]))),0,N-1),y1=CLAMP(ceilf(fmaxf(y[0],fmaxf(y[1],y[2]))),0,N-1);
for(int j=y0;j<=y1;j++)for(int k=x0;k<=x1;k++){
float a=((y[1]-y[2])*(k+.5f-x[2])+(x[2]-x[1])*(j+.5f-y[2]))/den,b=((y[2]-y[0])*(k+.5f-x[2])+(x[0]-x[2])*(j+.5f-y[2]))/den,c=1-a-b;if(a<0||b<0||c<0)continue;
float d=a*z[0]+b*z[1]+c*z[2];if(d<depth[k+j*N])continue;
int tx=CLAMP((uv[vi[0]*2]*a+uv[vi[1]*2]*b+uv[vi[2]*2]*c)*w,0,w-1),ty=CLAMP((uv[vi[0]*2+1]*a+uv[vi[1]*2+1]*b+uv[vi[2]*2+1]*c)*h,0,h-1);
const uint8_t *s=tex+4*(tx+w*ty);if(s[3]<128)continue;uint8_t *p=out+4*(k+j*N);memcpy(p,s,4);p[3]=255;depth[k+j*N]=d;
}}}

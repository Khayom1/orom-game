// OROM civic offline illumination baker. Geometry in author space (+Z up).
// Uses only the public Embree 4 shared C interface; no runtime library dependency.
#include <cmath>
#include <cstdlib>
#include <algorithm>
#include <vector>
#include <cstdio>
#include <cstdint>
#include <cassert>
#include <cstring>
#include <omp.h>
using namespace std;
struct V3 { float x,y,z;
 V3 operator+(const V3& b)const{return {x+b.x,y+b.y,z+b.z};}
 V3 operator-(const V3& b)const{return {x-b.x,y-b.y,z-b.z};}
 V3 operator*(float f)const{return {x*f,y*f,z*f};}
};
float dot(const V3&a,const V3&b){return a.x*b.x+a.y*b.y+a.z*b.z;}
V3 cross(const V3&a,const V3&b){return {a.y*b.z-a.z*b.y,a.z*b.x-a.x*b.z,a.x*b.y-b.x*a.y};}
V3 norm(V3 v){return v*(1.f/sqrtf(max(1.e-12f,dot(v,v))));}
struct alignas(16) Ray { V3 org; float tnear; V3 dir; float time,tfar; unsigned mask,id,flags;};
struct alignas(16) RayHit {Ray ray; float ng[3],u,v; unsigned primID,geomID,instID[16];};
extern "C" {
 void *rtcNewDevice(const char*); void *rtcNewScene(void*);void *rtcNewGeometry(void*,unsigned);
 void *rtcSetNewGeometryBuffer(void*,unsigned,unsigned,unsigned,size_t,size_t);
 void rtcCommitGeometry(void*); unsigned rtcAttachGeometry(void*,void*);
 void rtcReleaseGeometry(void*); void rtcCommitScene(void*); void rtcReleaseScene(void*); void rtcReleaseDevice(void*);
 void rtcIntersect1(void*,RayHit*,void*); int rtcGetDeviceError(void*);
}
static void *scene;
float trace(const V3 &p, const V3 &v,float dist){
 RayHit r; r.ray=Ray{p,.001f,v,0.f,dist,~0u,0u,0u}; r.geomID=~0u;r.instID[0]=~0u;
 rtcIntersect1(scene,&r,nullptr);
 return r.geomID==~0u?100.f:r.ray.tfar;
}
static inline float sat(float f){return min(1.f,max(0.f,f));}
static inline float sq(float x){return x*x;}
struct Probe{V3 p,N;};
struct Sample {float shade,bounce;};
struct Window {V3 p; float w,h;};
bool hosp; float W,D,top,floorZ;
static vector<Window> lights;
static const float turn=6.283185307f;
static V3 unitSamples[256];
static int rays=24;
Sample sample(Probe m,int id){
 V3 p=m.p,N=m.N;
 p=p+N*.003f;
 const bool inside=fabsf(p.x)<W+.075f&&fabsf(p.y)<D+.075f&&p.z>floorZ-.01f&&p.z<top+.007f;
 V3 U=norm(cross(N,fabsf(N.z)>.8f?V3{1,0,0}:V3{0,0,1})),V=cross(N,U);
 float occ=0,window=0,distant=0;
 float rot=(float)(((uint32_t)id*2654435769u)>>8)*(turn/16777216.0f), c=cosf(rot),s=sinf(rot);
 V3 A=U*c+V*s,B=U*(-s)+V*c;
 for(int i=0;i<rays;i++){
   auto q=unitSamples[i];
   V3 dir=A*q.x+B*q.y+N*q.z;
   float d=trace(p,dir,inside?6.4f:1.45f);
   occ+=.57f*sat(1-d/.23f)+.43f*sat(1-d/1.15f);
   distant+=sat(1-d/2.5f);
   if(inside&&d>6.49f) window+=max(0.f,.7f+.7f*dir.z);
 }
 occ/=rays;distant/=rays;window/=rays;
 float shade=1,bounce=0;
 if(inside){
   float indirect=0;
   for(const auto &w:lights){
      V3 d=w.p-p;float d2=dot(d,d);
      if(d2>18.f||dot(d,N)<0)continue;
      float len=sqrtf(d2);
      float cost=sat(dot(d,N)/(len+.005f));
      if(cost<.001f) continue;
      // Broad practical lights model the opal panels and wall lamps.
      float off=sat(dot(d,N)/(.25f+len));float irradiance=off/(1+d2*(w.h<0?.85f:1.6f));
      float t=trace(p,norm(d),len-.01f);
      float visible=t>len-.01f?1.f:0.f;
      indirect+=irradiance*(.32f+visible*.68f)*w.w;
   }
   float zr=sat((p.z-floorZ-.06f)/2.7f);
   float reflected=.38f+.16f*zr+.072f*N.z+.03f*N.x-.027f*N.y;
   shade=(reflected+window*.68f+indirect*.65f-.11f*distant);
   bounce=min(.96f,.067f+indirect*.83f+window*.51f);
   shade*=1.f-.86f*occ;
   bounce*=1.f-.87f*occ;
   shade=clamp(shade,.064f,1.f);
 } else {
   shade=1.015f-.76f*occ-.085f*distant;
   if(p.z<=.42f&&fabsf(p.y)<D+.6f)shade*=.74f+.26f*sat(p.z/.42f);
   if(N.z<-.5f&&p.z>2.7f)shade*=.84f;
   shade=clamp(shade,.112f,1.f);
 }
 return {shade,bounce};
}
int main(int argc,char **argv){
 if(argc<5)return 3;
 hosp=atoi(argv[1]);W=hosp?7.68f:4.05f;D=hosp?4.38f:2.83f;top=hosp?3.25f:3.046f;floorZ=hosp?.18f:.24f;
 if(hosp){
    for(float x:{-5.92f,-2.11f,2.11f,5.92f})for(float y:{-2.26f,1.94f})lights.push_back({{x,y,3.154f},.85f,-1});
    for(float x:{.552f,3.855f,7.236f})lights.push_back({{x,4.202f,1.89f},.81f,1});
    lights.push_back({{-3.02f,2.39f,1.344f},1.07f,1});
    lights.push_back({{-7.492f,.668f,1.90f},.73f,1});
    lights.push_back({{-5.14f,-.61f,2.70f},.96f,1});
    lights.push_back({{0.f,-.592f,2.79f},.52f,1});
    lights.push_back({{5.13f,-.54f,2.641f},.88f,1});
 } else {
    for(float x:{-2.14f,2.14f})for(float y:{-1.32f,1.32f})lights.push_back({{x,y,2.89f},.89f,-1});
    lights.push_back({{0.f,2.46f,2.59f},1.3f,1});
    lights.push_back({{-1.176f,.417f,1.53f},1.17f,1});
 }
 rays=clamp(atoi(argv[2]),3,224);
 for(int i=0;i<rays;i++){
   float r=sqrtf((i+.5f)/rays),angle=i*2.39996323f;
   unitSamples[i]={r*cosf(angle),r*sinf(angle),sqrtf(1.f-r*r)};
 }
 auto dev=rtcNewDevice("threads=2");assert(dev);
 scene=rtcNewScene(dev); auto g=rtcNewGeometry(dev,0);
 FILE* f=fopen(argv[3],"rb"); assert(f);
 uint32_t nt,ns;assert(1==fread(&nt,4,1,f));assert(1==fread(&ns,4,1,f));
 auto v=rtcSetNewGeometryBuffer(g,1,0,0x9003,12,3*nt);assert(v);
 auto k=(uint32_t*)rtcSetNewGeometryBuffer(g,0,0,0x5003,12,nt);assert(k);
 assert(nt==fread(v,36,nt,f));
 for(unsigned i=0;i<nt*3;i++) k[i]=i;
 vector<Probe> points(ns);vector<Sample> buf(ns);
 assert(ns==fread(points.data(),24,ns,f));fclose(f);
 rtcCommitGeometry(g);rtcAttachGeometry(scene,g);rtcReleaseGeometry(g);rtcCommitScene(scene);assert(rtcGetDeviceError(dev)==0);
 #pragma omp parallel for schedule(dynamic,2048)
 for(int i=0;i<(int)ns;i++){buf[i]=sample(points[i],i);}
 f=fopen(argv[4],"wb");assert(f);assert(ns==fwrite(buf.data(),sizeof(Sample),ns,f));fclose(f);
 fprintf(stderr,"Baked %d probes @ %d cosine rays with %d static occluders.\n",ns,rays,nt);
 rtcReleaseScene(scene);rtcReleaseDevice(dev);
}

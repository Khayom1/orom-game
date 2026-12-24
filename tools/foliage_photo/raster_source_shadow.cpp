#include <vector>
#include <fstream>
#include <cmath>
#include <algorithm>
#include <iostream>
#include <array>
#include <cstdint>
struct V {float x,y,z; V operator+(V b)const{return{x+b.x,y+b.y,z+b.z};} V operator-(V b)const{return{x-b.x,y-b.y,z-b.z};} V operator*(float a)const{return{x*a,y*a,z*a};}};
float dot(V a,V b){return a.x*b.x+a.y*b.y+a.z*b.z;} V cross(V a,V b){return{a.y*b.z-a.z*b.y,a.z*b.x-a.x*b.z,a.x*b.y-a.y*b.x};}
V norm(V a){return a*(1.f/std::sqrt(dot(a,a)));}
int main(int argc,char**argv){
 if(argc!=5)return 1;std::ifstream src(argv[1],std::ios::binary),af(argv[2],std::ios::binary);std::ofstream fout(argv[3],std::ios::binary),meta(argv[4]);
 uint32_t nv,n0,n1;src.read((char*)&nv,4);src.read((char*)&n0,4);src.read((char*)&n1,4);
 std::vector<float> data(n0*14);src.read((char*)data.data(),data.size()*4);
 std::vector<unsigned char> image(2048*2048);af.read((char*)image.data(),image.size());
 V mn{1e8f,1e8f,1e8f},mx{-1e8f,-1e8f,-1e8f};for(uint32_t i=0;i<n0;i++){float*p=&data[i*14];mn={std::min(mn.x,p[0]),std::min(mn.y,p[1]),std::min(mn.z,p[2])};mx={std::max(mx.x,p[0]),std::max(mx.y,p[1]),std::max(mx.z,p[2])};}
 V c=(mn+mx)*.5f;float r=0;for(uint32_t i=0;i<n0;i++){float*p=&data[i*14];V q=V{p[0],p[1],p[2]}-c;r=std::max(r,std::sqrt(dot(q,q)));}r+=.08;
 const int az=16,el=3,sl=3,T=192,SS=3,N=T*SS,W=T*az,H=T*el*sl;
 std::vector<unsigned char> atlas(W*H*2,0),can(sl*N*N*2,0);
 auto alpha_at=[&](float u,float v){float fx=std::clamp(u*2048-.5f,0.f,2047.f),fy=std::clamp(v*2048-.5f,0.f,2047.f);int x=fx,y=fy,x1=std::min(x+1,2047),y1=std::min(y+1,2047);float dx=fx-x,dy=fy-y;return (1-dy)*((1-dx)*image[y*2048+x]+dx*image[y*2048+x1])+dy*((1-dx)*image[y1*2048+x]+dx*image[y1*2048+x1]);};
 constexpr float pi=3.14159265358979323846f;
 for(int e=0;e<el;e++){
  float elevation=(16+8*e)*pi/180;
  for(int a=0;a<az;a++){
   float angle=a*2*pi/az; V sun{std::cos(angle)*std::cos(elevation),std::sin(elevation),std::sin(angle)*std::cos(elevation)},u=norm(cross(sun,V{0,1,0})),v=norm(cross(u,sun));std::fill(can.begin(),can.end(),0);
   for(uint32_t tri=1204;tri<n0/3;tri++){
    float X[3],Y[3],U[3],Vv[3],D[3];int channel=data[tri*3*14+8]>=.75?0:1;float depth=0;
    for(int j=0;j<3;j++){float*p=&data[(tri*3+j)*14];V q=V{p[0],p[1],p[2]}-c;X[j]=(dot(q,u)/(2*r)+.5f)*N;Y[j]=(.5f-dot(q,v)/(2*r))*N;U[j]=p[6];Vv[j]=p[7];D[j]=dot(q,sun);depth+=D[j]/3;}
    int minx=std::max(0,(int)std::floor(*std::min_element(X,X+3))),maxx=std::min(N-1,(int)std::ceil(*std::max_element(X,X+3)));
    int miny=std::max(0,(int)std::floor(*std::min_element(Y,Y+3))),maxy=std::min(N-1,(int)std::ceil(*std::max_element(Y,Y+3)));
    float den=(Y[1]-Y[2])*(X[0]-X[2])+(X[2]-X[1])*(Y[0]-Y[2]);if(std::abs(den)<1e-9f)continue;
    for(int y=miny;y<=maxy;y++)for(int x=minx;x<=maxx;x++){
      float xx=x+.5f-X[2],yy=y+.5f-Y[2],b0=((Y[1]-Y[2])*xx+(X[2]-X[1])*yy)/den,b1=((Y[2]-Y[0])*xx+(X[0]-X[2])*yy)/den,b2=1-b0-b1;if(b0<0||b1<0||b2<0)continue;
      if(alpha_at(b0*U[0]+b1*U[1]+b2*U[2],b0*Vv[0]+b1*Vv[1]+b2*Vv[2])<81.6f)continue;
      float d=b0*D[0]+b1*D[1]+b2*D[2];int s=std::clamp((int)((d/r+1)*.5f*sl),0,sl-1);
      can[((s*N+y)*N+x)*2+channel]=255;
    }
   }
   for(int s=0;s<sl;s++)for(int y=0;y<T;y++)for(int x=0;x<T;x++)for(int k=0;k<2;k++){
    int sum=0;for(int j=0;j<SS;j++)for(int i=0;i<SS;i++)sum+=can[((s*N+y*SS+j)*N+x*SS+i)*2+k];
    atlas[(((e*sl+s)*T+y)*W+a*T+x)*2+k]=(sum+SS*SS/2)/(SS*SS);
   }
  }
  std::cerr<<"elevation "<<e<<"\n";
 }
 fout.write((char*)atlas.data(),atlas.size());
 meta<< "{\"center\":["<<c.x<<","<<c.y<<","<<c.z<<"],\"radius\":"<<r<<",\"azimuths\":16,\"elevation\":[16,24,32],\"slices\":3,\"tile\":192}\n";
 return 0;
}

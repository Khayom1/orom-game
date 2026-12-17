// Deterministic cosine-hemisphere micro-occlusion baker for OROM store material colors.
// Host stdin: nvertices, ntriangles, interleaved position/normals, signed 32-bit triangles.
// stdout: little-endian per-vertex visibility array with geometry unchanged.
#include <algorithm>
#include <array>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <numeric>
#include <vector>
struct V { float x,y,z; V operator+(V e)const{return{x+e.x,y+e.y,z+e.z};} V operator-(V e)const{return{x-e.x,y-e.y,z-e.z};} V operator*(float r)const{return{x*r,y*r,z*r};} float k(int i)const{return i==0?x:i==1?y:z;} };
static float dot(V a,V b){return a.x*b.x+a.y*b.y+a.z*b.z;}
static V cross(V a,V b){return{a.y*b.z-a.z*b.y,a.z*b.x-a.x*b.z,a.x*b.y-a.y*b.x};}
static V unit(V a){return a*(1.f/sqrtf(dot(a,a)));}
static V mn(V a,V b){return{fminf(a.x,b.x),fminf(a.y,b.y),fminf(a.z,b.z)};}
static V mx(V a,V b){return{fmaxf(a.x,b.x),fmaxf(a.y,b.y),fmaxf(a.z,b.z)};}
struct W { V p,n; };
struct T { V a,e,f,mid,lo,hi; };
struct B { V lo,hi; int left,right,start,count; };
static std::vector<T> triangles;
static std::vector<int> ix;
static std::vector<B> bvh;
static int make(int a,int b) {
    V L{1e4f,1e4f,1e4f},H=L*(-1);
    for(int i=a;i<b;i++){L=mn(L,triangles[ix[i]].lo); H=mx(H,triangles[ix[i]].hi);}
    int here=bvh.size(); bvh.emplace_back(B{L,H,-1,-1,a,b-a});
    if(b-a>=9){
        V d=H-L; int ax=d.x>d.y?(d.x>d.z?0:2):(d.y>d.z?1:2),c=(a+b)/2;
        std::nth_element(ix.begin()+a,ix.begin()+c,ix.begin()+b,[ax](int l,int r){return triangles[l].mid.k(ax)<triangles[r].mid.k(ax);});
        int l=make(a,c),r=make(c,b); bvh[here].left=l;bvh[here].right=r;bvh[here].count=0;
    }
    return here;
}
static bool bound(const B &b,V a,V invert,float ft) {
    float ln=.001f,hi=ft;
    for(int i=0;i<3;i++){
        float t1=(b.lo.k(i)-a.k(i))*invert.k(i), t2=(b.hi.k(i)-a.k(i))*invert.k(i);
        ln=fmaxf(ln,fminf(t1,t2)); hi=fminf(hi,fmaxf(t1,t2));
        if(ln>hi)return false;
    }
    return true;
}
static float hit(const T &g,V a,V d,float dist) {
    V p=cross(d,g.f);float s=dot(g.e,p);
    if(fabsf(s)<.000001f)return dist;
    float f=1.f/s; V w=a-g.a;
    float b=dot(w,p)*f;
    if(b<0||b>1)return dist;
    V q=cross(w,g.e);float c=dot(d,q)*f;
    if(c<0||b+c>1)return dist;
    float r=dot(g.f,q)*f;
    return(r>.0015f&&r<dist)?r:dist;
}
static float trace(V a,V d,float maxd) {
    V inv{1/d.x,1/d.y,1/d.z};int stack[64]={0};int next=1;
    while(next){
        const B &b=bvh[stack[--next]];
        if(!bound(b,a,inv,maxd))continue;
        if(b.count){
            for(int k=b.start;k<b.start+b.count;k++)maxd=hit(triangles[ix[k]],a,d,maxd);
        }else{
            stack[next++]=b.left;stack[next++]=b.right;
        }
    }
    return maxd;
}
int main(){
    uint32_t vn=0,tn=0,pharmacy=0;
    if(fread(&vn,4,1,stdin)!=1 || fread(&tn,4,1,stdin)!=1 || fread(&pharmacy,4,1,stdin)!=1 || !vn || !tn || vn>200000 || tn>200000)return 2;
    std::vector<W> v(vn);std::vector<std::array<uint32_t,3>> f(tn);
    if(fread(v.data(),sizeof(W),vn,stdin)!=vn||fread(f.data(),12,tn,stdin)!=tn)return 2;
    triangles.reserve(tn);
    for(auto w:f){
        if(std::max({w[0],w[1],w[2]})>=vn)return 3;
        V a=v[w[0]].p,b=v[w[1]].p,c=v[w[2]].p;
        triangles.push_back({a,b-a,c-a,(a+b+c)*.33333333f,mn(mn(a,b),c),mx(mx(a,b),c)});
    }
    ix.resize(tn);std::iota(ix.begin(),ix.end(),0);bvh.reserve(tn);make(0,tn);
    constexpr float reach=.39f,tau=6.28318530718f;
    std::vector<float> occ(vn*3);
    const std::array<V,5> shop={{{-2.42f,2.772f,-1.46f},{0.f,2.769f,-1.25f},{2.39f,2.764f,-1.53f},{-1.62f,2.775f,1.1f},{1.65f,2.779f,1.28f}}};
    const std::array<V,5> med={{{-2.59f,3.078f,-.85f},{0.f,3.078f,-1.36f},{2.55f,3.071f,-.64f},{-1.85f,3.073f,1.38f},{1.89f,3.078f,1.41f}}};
    const auto lamps=pharmacy?med:shop;
    for(uint32_t i=0;i<vn;i++){
        auto p=v[i];V n=unit(p.n);
        V h=fabsf(n.y)>.918f?V{1.f,0.f,0.f}:V{0.f,1.f,0.f};
        V u=unit(cross(h,n)),w=cross(n,u),a=p.p+n*.0047f;
        float total=0.f;
        for(int j=0;j<29;j++){
            float phi=tau*fmodf(j*.61803398875f+.315f,1.f),r=sqrtf((j+.373f)/29.f);
            V d=u*(cosf(phi)*r)+w*(sinf(phi)*r)+n*sqrtf(1.f-r*r);
            float h=trace(a,d,reach);
            total+=(1.f-h/reach)*(1.f-h/reach);
        }
        float E=0.f,D=0.f;
        if(p.p.y>0.f && p.p.y<3.2f && fabsf(p.p.x)<3.87f && fabsf(p.p.z)<2.687f){
            for(const V L:lamps)for(int j=-1;j<=1;j++){
                const V d=L+V{j*.27f,0.f,0.f}-a;
                float r=sqrtf(dot(d,d));
                if(r<.05f||r>5.5f||d.y<.008f)continue;
                const V ray=d*(1.f/r);
                float lambert=dot(n,ray);
                if(lambert<=0.f)continue;
                float hitdist=trace(a,ray,r-.018f);
                if(hitdist<r-.02f)continue;
                const float up=powf(fminf(1.f,d.y/r),1.28f);
                E+=(lambert*up)/(1.f+r*r*.82f) * (.91f/3.f);
            }
            for(int j=-1;j<=1;j++){
                const V d=V{j*.64f,1.36f,3.39f} - a;
                const float r=sqrtf(dot(d,d));
                if(r<.06f)continue;
                const V ray=d*(1.f/r);
                const float f=dot(n,ray);
                if(f<=0.f || trace(a,ray,r-.018f)<r-.026f)continue;
                D+=1.f/(1.f+r*r*.41f)*f;
            }
        }
        occ[i*3]=total/29.f;occ[i*3+1]=E;occ[i*3+2]=D;
    }
    return fwrite(occ.data(),4,vn*3,stdout)==vn*3?0:4;
}

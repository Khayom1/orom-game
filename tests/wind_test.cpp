#include "PanjWindMath.h"
#include <cstdlib>
#include <iostream>
#include <limits>
using std::abs;
using std::max;
using std::min;
using std::sin;
using std::sqrt;
#define PANJ_OUT_FLOAT(Name) float& Name
#include "panj_wind_field.inl"
#undef PANJ_OUT_FLOAT

int failures=0;
void check(bool cond,const char* label) {std::cout<<(cond?"PASS ":"FAIL ")<<label<<'\n';failures+=!cond;}
using namespace PanjWind;
P Bend(P p,float w,float time,float camera,const Frame& walker={},const Frame& car={}) {
    PanjWindField f;
    float x,y,z;
    f.bend(float(p.x),float(p.y),float(p.z),time,w,camera,
        float(walker.center.x),float(walker.center.y),float(walker.center.z),float(walker.strength),float(walker.velocity.x),float(walker.velocity.y),
        float(car.center.x),float(car.center.y),float(car.center.z),float(car.strength),float(car.velocity.x),float(car.velocity.y),x,y,z);
    return {x,y,z};
}
int main() {
    const Frame strong{{500,400,0},{1,0,0},1,true}, weak{{500,400,0},{1,0,0},.6,true};
    const P origin{450,525,16},carVerge{180,800,18};
    const auto at0=Bend(origin,1,0,200);
    const auto at1=Bend(origin,1,1,200);
    check(Hyp(at0-at1)>.3,"ambient cyclical bend changes the same planted leaf over time");
    check(Hyp(Bend(origin,0,1,200,strong,strong))==0.&&Bend(origin,0,1,200,strong,strong).z==0.,
          "root is immovable even under overlapping wind, foot and car inputs");
    check(Hyp(Bend(origin,.4f,1,200,strong,strong))<Hyp(Bend(origin,.75f,1,200,strong,strong)),
          "authored lower/mid UV1 guides controlled bend");
    const P footNear{555,450,12};
    check(Hyp(Bend(footNear,1,1,200,strong)-Bend(footNear,1,1,200))>2.,"walker's immediate passing bends grass");
    const auto baseline=Bend(carVerge,1,1,200);
    check(Hyp(Bend(carVerge,1,1,200,{},strong)-baseline)>.7,
          "fast wake reaches plants 4 m lateral from centerline behind BMW");
    check(Hyp(Bend(carVerge,1,1,200,{},strong)-baseline)>Hyp(Bend(carVerge,1,1,200,{},weak)-baseline),
          "stronger measured motion makes a stronger and longer wake");
    check(Hyp(Bend({-300,900,45},1,1,200,strong,strong)-Bend({-300,900,45},1,1,200))==0.,
          "both source envelopes are bounded");
    check(Hyp(Bend({480,410,220},1,1,200,strong,strong)-Bend({480,410,220},1,1,200))==0.,
          "higher floors do not bend grass several metres below");
    check(Hyp(Bend(origin,1,1,7201,strong,strong))==0.&&Hyp(Bend(origin,1,1,6200))<Hyp(at1),
          "smooth distance fade moves only vertices, no object removal or resolution change");
    bool bounded=true;
    for(int y=-450;y<=450;y+=38) for(int x=-650;x<170;x+=38) for(int s=0;s<20;++s) {
        auto d=Bend({500.+x,400.+y,15},1,static_cast<float>(s),200,strong,strong);
        bounded&=Hyp(d)<=12.00001 && std::abs(d.z)<=2.76001;
    }
    check(bounded,"combined bend never exceeds 12 cm horizontal, 2.76 cm vertical");
    Frame car{},walk{},parked{};
    double dt=1./30.;
    for(int i=0;i<50;++i) {
        Update(car,true,{i*108.3,0,0},dt,Type::Car);
        Update(walk,true,{i*4.8,0,0},dt,Type::Walker);
        Update(parked,true,{i*3.2,0,0},dt,Type::Car);
    }
    check(car.strength>.98&&walk.strength>.98&&parked.strength==0.,"speed inference from actual locations; parked/creeping vehicle inactive");
    const double before=walk.strength;
    for(int i=0;i<5;++i) Update(walk,false,{},dt,Type::Walker);
    check(walk.strength>0.&&walk.strength<before,"walker release decays instead of popping");
    Update(car,true,{80000.,0,0},dt,Type::Car);
    check(car.strength==0.&&Hyp(car.velocity)==0.,"teleport is not an artificial BMW wake");
    Update(car,true,{80500.,0,0},.34,Type::Car);
    check(car.strength==0.,"long frame/hitch does not mimic a peel-out");
    PanjWindField f;
    check(std::abs(f.carFall(-214.f,415.f,30.f,1.f,0.f,.7f)-CarFalloff({-214,415,30},{1,0,0},.7))<1.e-5,
          "shared shader and runtime falloff constants agree");
    return failures?EXIT_FAILURE:EXIT_SUCCESS;
}

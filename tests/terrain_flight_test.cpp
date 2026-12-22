#include "BmwTerrainFlight.h"
#include <cmath>
#include <cstdlib>
#include <iostream>
using namespace OromBmw;
int failures=0;
void check(bool pass,const char* label) {std::cout<<(pass?"PASS ":"FAIL ")<<label<<'\n';failures+=!pass;}
bool near(double a,double b,double eps=1.e-8) {return std::abs(a-b)<=eps;}
int main() {
    constexpr double dt=Model::stepSeconds;
    auto s=StepRoadFlight({0.,0.,true},{true,0.,0.},dt);
    check(s.body.grounded&&!s.launched&&!s.landed&&near(s.body.vz,0.),"flat road contact requires no threshold");
    // Constant 5 m/s upward component simulated over exactly 1/120 s.
    auto rising=StepRoadFlight({0.,5.,true},{true,5.*dt,5.},dt);
    check(rising.body.grounded&&near(rising.body.z,5.*dt)&&near(rising.body.vz,5.),"follows physical uphill tangent");
    const auto edge=StepRoadFlight(rising.body,{},dt);
    check(edge.launched&&!edge.body.grounded&&near(edge.body.vz,5.-Specs::gravity*dt)&&
          near(edge.body.z,2.*5.*dt-.5*Specs::gravity*dt*dt),"uphill edge inherits launch velocity and obeys gravity");
    const auto low=StepRoadFlight({0.,2.,true},{true,2.*dt-.5*6.*dt*dt,2.-6.*dt},dt);
    const auto high=StepRoadFlight({0.,2.,true},{true,2.*dt-.5*21.*dt*dt,2.-21.*dt},dt);
    check(low.body.grounded&&!low.launched&&high.launched&&!high.body.grounded,"crest separation is geometric, not a speed trigger");
    FlightState ballistic=edge.body;
    for(int i=1;i<60;++i) ballistic=StepRoadFlight(ballistic,{},dt).body;
    const double time=60.*dt;
    check(near(ballistic.vz,5.-Specs::gravity*time)&&near(ballistic.z,5.*dt+5.*time-.5*Specs::gravity*time*time),"ballistic apex matches analytic parabola");
    auto atRate=[](int hz) {
        auto a=FlightState{11.,3.,false};
        for(int k=0;k<hz;++k) a=StepRoadFlight(a,{},1./hz).body;
        return a;
    };
    const auto v30=atRate(30),v60=atRate(60),v120=atRate(120);
    check(near(v30.z,v120.z) && near(v60.z,v120.z) && near(v30.vz,v120.vz) && near(v60.vz,v120.vz),
          "analytic air path at 30, 60 and 120 updates per second");
    FlightState free{1.,0.,false};
    ContactStep landed;
    double t=0.;
    for(int i=0;i<180;++i) {
        landed=StepRoadFlight(free,{true,0.,0.},dt);free=landed.body;t+=dt;
        if(landed.landed)break;
    }
    const double expected=std::sqrt(2./Specs::gravity);
    check(landed.landed&&free.grounded&&near(free.z,0.)&&near(free.vz,0.)&&
          t>=expected&&t-expected<=dt&&std::abs(landed.landingImpact-std::sqrt(2.*Specs::gravity))<Specs::gravity*dt,
          "landing crosses support, reports closing speed within one step");
    const auto airborne=StepRoadFlight({.01,4.,false},{true,0.,0.},dt);
    check(!airborne.body.grounded&&airborne.body.z>.01,"upward wheel path cannot magnetize to floor");
    const auto wall=StepRoadFlight({0.,0.,true},{true,1.4,0.},dt);
    check(!wall.body.grounded&&wall.body.z<0.,"one-sample wall top is not drivable lift");
    const auto fall=StepRoadFlight({0.,0.,true},{true,-4.,0.},dt);
    check(fall.launched&&fall.body.z<0.&&fall.body.z>-.001,"downward discontinuity starts controlled drop, not snap");
    FlightState down{0.,-2.,true};
    for (int i=0;i<180;++i) down=StepRoadFlight(down,{true,down.z-2.*dt,-2.},dt).body;
    check(down.grounded&&near(down.z,-3.)&&near(down.vz,-2.),"normal downhill descent does not fake airtime");

    Model flat,hill;
    Inputs throttle; throttle.throttle=.85;
    auto grade=throttle;grade.grade=std::atan(.16);
    for(int i=0;i<540;++i){flat.Step(throttle);hill.Step(grade);}
    std::cout<<"4.5 s dry straight: flat "<<flat.u*3.6<<" km/h, 16% grade "<<hill.u*3.6<<" km/h\n";
    check(hill.u>18. && flat.u-hill.u>2.5,"drive climbs a 16% grade while gravity reduces acceleration");

    Model idle,straight,slick;
    Inputs parking, easy, drift;
    parking.steer=1.;
    easy.throttle=.4;
    drift=easy;drift.steer=1.;drift.surfaceGrip=.38;
    for(int i=0;i<480;++i){idle.Step(parking);straight.Step(easy);}
    slick.u=26.;
    double peak=0.,maxLat=0.;
    for(int i=0;i<90;++i){slick.Step(drift);peak=std::max(peak,slick.skidIntensity);maxLat=std::max(maxLat,std::abs(slick.v));}
    std::cout<<"slick steering peak skid intensity "<<peak<<" and lateral speed "<<maxLat<<" m/s\n";
    check(idle.skidIntensity<.001&&straight.skidIntensity<.001,"idle steering and straight throttle do not fake lateral skids");
    check(peak>.6&&maxLat>1.0,"low-grip turning generates sustained tire saturation and lateral motion");
    return failures ? EXIT_FAILURE : EXIT_SUCCESS;
}

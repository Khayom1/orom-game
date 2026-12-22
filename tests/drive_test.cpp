#include "BmwDriveModel.h"
#include <cmath>
#include <cstdlib>
#include <iostream>
#include <limits>
int failures=0;
void check(bool pass,const char* label) {std::cout<<(pass?"PASS ":"FAIL ")<<label<<'\n';failures+=!pass;}
using namespace OromBmw;
int main() {
    const double dt=Model::stepSeconds;
    check(std::abs(Specs::wheelbase-2.982)<1e-8 && Specs::ratios.size()==8 && Specs::massDIN==1825., "BMW primary-source geometry/data");
    check(torqueNm(1800.)==750. && torqueNm(5950.)==750. && std::abs(torqueNm(6000.)*6000.*2.*Specs::pi/60.-467000.)<.001, "BMW torque/RPM/power anchors");
    Model car; Inputs in; in.throttle=1.;
    double km100=0.,km200=0.,top=0.; int highest=0; bool finite=true; double low=10000.;
    for(int i=1;i<7200;++i) { auto m=car.Step(in); const double kph=3.6*car.u;
        if (kph>=100. && !km100) km100=i*dt;
        if (kph>=200. && !km200) km200=i*dt;
        top=std::max(top,kph); highest=std::max(highest,car.gear);
        finite=finite&&std::isfinite(car.rpm)&&std::isfinite(m.forwardM)&&m.forwardM>=0.; low=std::min(low,car.rpm);
    }
    std::cout<<"simulated level/dry full throttle: 0–100 "<<km100<<" s; 0–200 "<<km200<<" s; peak "<<top<<" km/h; gear "<<highest<<'\n';
    check(km100>2.6 && km100<5.0 && km200>8.8 && km200<16. && finite && low>=760., "full throttle gears accelerate plausibly; sanity band, not calibration");
    check(top>300. && top<=305.000001 && highest>=6, "speed limiter and automatic ratios");
    const double before=car.u; in={}; in.reverse=true; in.throttle=1.; car.Step(in);
    check(car.gear>0&&car.u>0.&&car.u<before, "reverse selection brakes while rolling, no instant reversal");
    in.brake=1.; in.throttle=0.;
    for(int i=0;i<1800;++i) car.Step(in);
    check(std::abs(car.u)<.015 && car.gear==-1, "brake to standstill without oscillation");
    in.brake=0.; in.throttle=1.;
    for (int i=0;i<1200;++i) car.Step(in);
    check(car.u<-.1 && car.u>=-car.cfg.reverseLimit-.0001 && car.gear==-1, "controlled reverse and reverse limit");
    in.parking=true; for(int i=0;i<900;++i) car.Step(in);
    check(std::abs(car.u)<.015, "parking stops driven reverse");
    Model left,right,dirt,grip; Inputs a; a.throttle=.45;a.steer=1.;
    auto b=a;b.steer=-1.; Inputs c;c.throttle=1.; auto d=c;d.surfaceGrip=.42;
    Motion m{}; double yaw=0.,otherYaw=0.;
    for(int i=0;i<480;++i) {m=right.Step(a); yaw+=m.yawRadians;otherYaw+=left.Step(b).yawRadians;dirt.Step(d);grip.Step(c);}
    check(yaw>0.25 && std::abs(yaw+otherYaw)<.001, "mirrored, stable steering");
    check(m.steerRadians[1]>m.steerRadians[0]&&m.wheelRadians[0]>m.wheelRadians[1], "Ackermann, inner wheel steer and independent spin");
    check(dirt.u<grip.u*.79, "surface friction affects acceleration");
    Model incline; Inputs sl; sl.grade=.10;
    for(int i=0;i<240;++i) incline.Step(sl);
    check(incline.u<-.8 && incline.gear==1, "gravity rolls backwards uphill when brakes released");
    sl.parking=true; for(int i=0;i<240;++i) incline.Step(sl);
    check(std::abs(incline.u)<.015, "parking holds incline");
    const auto frozen=incline.u; incline.Step(sl,.1);
    check(incline.u==frozen,"invalid oversized step rejected");
    return failures ? EXIT_FAILURE : EXIT_SUCCESS;
}

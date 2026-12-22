#pragma once
#include <algorithm>
#include <cmath>

namespace PanjWind {
struct P { double x=0.,y=0.,z=0.; };
inline P operator+(P a,P b){return {a.x+b.x,a.y+b.y,a.z+b.z};}
inline P operator-(P a,P b){return {a.x-b.x,a.y-b.y,a.z-b.z};}
inline P operator*(P a,double b){return {a.x*b,a.y*b,a.z*b};}
inline double Sat(double x){return std::clamp(x,0.,1.);}
inline double Smooth(double x){x=Sat(x);return x*x*(3.-2.*x);}
inline double Hyp(P p){return std::hypot(p.x,p.y);}
enum class Type{Walker,Car};
struct Frame { P center{}, velocity{}; double strength=0.; bool initialized=false; };

// cm, cm/s. Never apply a motion impulse from first sample, respawn or a hitch.
inline void Update(Frame& f,bool valid,P location,double dt,Type kind) {
    if (!(dt>0. && std::isfinite(dt))) return;
    const bool car=kind==Type::Car;
    const double rampLow=car?410.:22.,rampHigh=car?2300.:150.;
    if (!valid) {f.strength*=std::exp(-dt/(car?.30:.20));f.initialized=false;return;}
    if (!f.initialized||dt>.30) {f={location,{},0.,true};return;}
    P v=(location-f.center)*(1./dt);
    if (Hyp(v)>(car?11000.:1200.)||std::abs(v.z)>(car?4200.:2500.)) {
        f={location,{},0.,true};return;
    }
    f.center=location;
    const double speed=Hyp(v);
    const double want=Smooth((speed-rampLow)/(rampHigh-rampLow));
    const double a=1.-std::exp(-dt/(want>f.strength?.09:(car?.30:.20)));
    f.strength+=(want-f.strength)*a;
    if(f.strength<.0002) f.strength=0.;
    if(speed>rampLow*.7) {
        P d{v.x/speed,v.y/speed,0.};
        f.velocity=d; // keep last direction through the rest fade
    }
}

inline double WalkingFalloff(P diff) {
    return Smooth(1.-Hyp(diff)/145.)*Smooth(1.-std::abs(diff.z)/135.);
}
inline double CarFalloff(P diff,P direction,double strength) {
    const double along=diff.x*direction.x+diff.y*direction.y;
    const double across=-diff.x*direction.y+diff.y*direction.x;
    const double wake=310.+340.*Sat(strength), ahead=150., acrossLimit=740.;
    return Smooth(1.-std::abs(along)/(along<0.?wake:ahead))
         * Smooth(1.-std::abs(across)/acrossLimit)
         * Smooth(1.-std::abs(diff.z)/155.);
}
}

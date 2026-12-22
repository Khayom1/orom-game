#pragma once

// Engine-independent desktop-testable fixed-step dynamics. SI unless specified.
#include <algorithm>
#include <array>
#include <cmath>

namespace OromBmw {
struct Specs {
    static constexpr double pi = 3.14159265358979323846, gravity = 9.80665;
    // BMW PressClub Jan. 2021: T0324970EL/470779, p. 1–2.
    static constexpr double length = 5.001, width = 1.903, height = 1.468;
    static constexpr double massDIN = 1825., massEU = 1900., wheelbase = 2.982;
    static constexpr double trackF = 1.625, trackR = 1.594, clearance = .119, turningCircle = 12.6;
    static constexpr double dragArea = .80, steerRatio = 14.3;
    static constexpr double peakKW = 467., peakRPM = 6000., peakNm = 750.;
    static constexpr double torqueFrom = 1800., torqueTo = 5950.;
    static constexpr double speedCap = 305. / 3.6;
    static constexpr std::array<double, 8> ratios = {5., 3.2, 2.143, 1.720, 1.313, 1., .823, .640};
    static constexpr double reverseRatio = 3.478, finalRatio = 3.154;
    // Nominal unloaded radii derived from BMW tyre designations, not a measurement.
    static constexpr double nominalRadiusF = .254 + .275 * .35;
    static constexpr double nominalRadiusR = .254 + .285 * .35;
};

struct Tuning {
    // Preview estimates, not published BMW suspension/differential/tyre maps.
    double mass = Specs::massEU;
    double radiusF = .342, radiusR = .346;
    double frontFraction = .53, frontDriveFraction = .42, centerHeight = .54, yawInertia = 3200.;
    double efficiency = .86, grip = 1.10, rollingCrr = .013, density = 1.225;
    double cornerF = 115000., cornerR = 118000., brakeFront = .65;
    double shiftTime = .125, idle = 760., limit = 7200.;
    double reverseLimit = 24. / 3.6;
};

struct Inputs {
    double throttle = 0., brake = 0., steer = 0.;
    bool reverse = false, parking = false;
    double surfaceGrip = 1., grade = 0., bank = 0.;
};

struct Motion {
    double forwardM = 0., rightM = 0., yawRadians = 0.;
    std::array<double, 4> wheelRadians = {}; // FL, FR, RL, RR incremental rotations
    std::array<double, 2> steerRadians = {};
};

inline double clamp(double x, double lo, double hi) { return std::clamp(x, lo, hi); }
inline double mix(double a, double b, double t) { return a + (b-a)*t; }
inline double sign(double x) { return x < 0. ? -1. : x > 0. ? 1. : 0.; }
inline double torqueNm(double rpm) {
    // Plateau and 6000 rpm power are manufacturer anchors; other knots estimate the plot.
    constexpr double p6000 = Specs::peakKW*1000. / (Specs::peakRPM * 2. * Specs::pi / 60.);
    constexpr std::array<double, 8> speed{760., 1000., Specs::torqueFrom, Specs::torqueTo, Specs::peakRPM, 6600., 7000., 7200.};
    constexpr std::array<double, 8> load {380., 510., Specs::peakNm, Specs::peakNm, p6000, 653., 590., 550.};
    rpm = clamp(rpm, speed.front(), speed.back());
    for (std::size_t i=1; i<speed.size(); ++i)
        if (rpm <= speed[i]) return mix(load[i-1], load[i], (rpm-speed[i-1])/(speed[i]-speed[i-1]));
    return load.back();
}

class Model {
public:
    static constexpr double stepSeconds = 1. / 120.;
    Tuning cfg{};
    double u = 0., v = 0., yawRate = 0., rpm = cfg.idle, ax = 0., steerAngle = 0.;
    double shiftRemaining = 0.;
    double skidIntensity = 0.;  // demand beyond the grip circle while the tires actually move laterally
    int gear = 1; // -1 never selected until nearly stopped

    Motion Step(const Inputs& in, double dt = stepSeconds) {
        Motion out;
        if (!(dt > 0. && dt <= .025)) return out;
        const double gas = clamp(in.throttle, 0., 1.);
        double brake = clamp(in.brake, 0., 1.);
        const auto oldU = u, oldV = v, oldW = yawRate;
        const double s = std::abs(u);
        const double grip = clamp(in.surfaceGrip,.15,1.5) * cfg.grip;
        if ((gear < 0) != in.reverse) {
            if (s <= .32) {
                gear = in.reverse ? -1 : 1;
                shiftRemaining = cfg.shiftTime;
                u = 0.; v = 0.; yawRate = 0.;
            } else {
                // Block direction reversal while rolling. Brake to nearly stopped first.
                brake = std::max(brake, gas);
            }
        }
        const double radius = cfg.radiusF * cfg.frontDriveFraction + cfg.radiusR * (1.-cfg.frontDriveFraction);
        const auto rpmAtGear = [&](int g) {
            const double r = g < 0 ? Specs::reverseRatio : Specs::ratios[static_cast<std::size_t>(g-1)];
            return s / radius * r * Specs::finalRatio * 60. / (2.*Specs::pi);
        };
        const double shiftPoint = mix(2750., 6950., gas);
        if (shiftRemaining > 0.) shiftRemaining = std::max(0., shiftRemaining-dt);
        else if (gear > 0) {
            if (gear < 8 && rpmAtGear(gear) > shiftPoint) { ++gear; shiftRemaining=cfg.shiftTime; }
            else if (gear > 1) {
                // Evaluate the candidate lower gear to avoid rapid up/down hunting.
                const double downRpmLimit = mix(1600., 5600., gas);
                if (rpmAtGear(gear-1) < downRpmLimit) { --gear; shiftRemaining=cfg.shiftTime; }
            }
        }
        const double direction = gear < 0 ? -1. : 1.;
        const double ratio = (gear < 0 ? Specs::reverseRatio : Specs::ratios[static_cast<std::size_t>(gear-1)]) * Specs::finalRatio;
        const double launch = mix(cfg.idle, 2400., gas);
        const double target = clamp(std::max(rpmAtGear(gear), launch),cfg.idle,cfg.limit);
        rpm = mix(rpm, target, 1.-std::exp(-dt/.065));
        const double limit = gear < 0 ? cfg.reverseLimit : Specs::speedCap;
        const double cut = clamp((limit - direction*u)/1.5,0.,1.);
        const double lockout = ((gear < 0) != in.reverse || brake > .12 || in.parking) ? 0. : 1.;
        const double shiftFactor = shiftRemaining > 0. ? .29 : 1.;
        const double engine = torqueNm(rpm) * gas * shiftFactor * lockout * cut * ratio * cfg.efficiency / radius;
        const double movingSign = sign(u);
        const auto motion = movingSign == 0. ? direction : movingSign;
        const double normal = cfg.mass*Specs::gravity*std::cos(in.grade)*std::cos(in.bank);
        const double frontDistance = Specs::wheelbase * (1.-cfg.frontFraction);
        const double rearDistance = Specs::wheelbase * cfg.frontFraction;
        const double fzF = clamp(normal*cfg.frontFraction - cfg.mass*ax*cfg.centerHeight/Specs::wheelbase, .1*normal,.9*normal);
        const double fzR = normal-fzF;
        const double maxXF = grip*fzF, maxXR = grip*fzR;
        const double brakeTotal = brake * cfg.mass*Specs::gravity*1.29;
        const double parkN = in.parking ? fzR*grip*1.2 : 0.;
        const double fxF = clamp(direction * engine * cfg.frontDriveFraction - motion*brakeTotal*cfg.brakeFront, -maxXF,maxXF);
        const double fxR = clamp(direction * engine * (1.-cfg.frontDriveFraction) - motion*(brakeTotal*(1.-cfg.brakeFront)+parkN), -maxXR,maxXR);
        const auto remainingGrip = [](double total,double used) { return std::sqrt(std::max(0.,total*total-used*used)); };

        // Speed-dependent road-wheel angle; inner/outer angle geometry based on actual tracks.
        const double acute = .549;
        const double maxSteer = std::min(acute, .09 + .46 / (1. + s*s/157.));
        steerAngle = mix(steerAngle,maxSteer*clamp(in.steer,-1.,1.),1.-std::exp(-dt/.115));
        const double d = steerAngle, den = std::max(s,1.5);
        const double slipF = d * (u < 0. ? -1. : 1.) - std::atan2(v + yawRate * frontDistance,den);
        const double slipR = -std::atan2(v - yawRate*rearDistance,den);
        const double fyFlim = remainingGrip(maxXF, fxF);
        const double fyRlim = remainingGrip(maxXR, fxR) * (in.parking ? .53 : 1.);
        const double demandF=cfg.cornerF*slipF, demandR=cfg.cornerR*slipR;
        const double fyF = clamp(demandF, -fyFlim,fyFlim);
        const double fyR = clamp(demandR, -fyRlim,fyRlim);
        const auto skid = [s](double demand,double available,double slip) {
            const double unmet=std::max(0.,std::abs(demand)-available);
            return clamp(unmet/4500.,0.,1.) *
                   clamp(s*std::abs(std::sin(slip))/2.0,0.,1.);
        };
        skidIntensity=mix(skidIntensity,std::max(skid(demandF,fyFlim,slipF),skid(demandR,fyRlim,slipR)),1.-std::exp(-dt/.055));
        const double fLong = fxF*std::cos(d) - fyF*std::sin(d) + fxR;
        const double fLat = fxF*std::sin(d) + fyF*std::cos(d) + fyR;
        const double aero = .5 * cfg.density * Specs::dragArea * s*s;
        const double rolling = cfg.rollingCrr*normal*std::min(s*2.,1.);
        const double engineDrag = (gas < .05 && s > .3) ? (.06*rpm+120.) : 0.;
        ax = (fLong - movingSign*(aero+rolling+engineDrag))/cfg.mass - Specs::gravity*std::sin(in.grade);
        u += (ax + yawRate*v)*dt;
        // Brake/rolling drag must not kick the vehicle into the opposite direction.
        if ((u*oldU < 0. || std::abs(oldU)<.015) && (brake>.025 || in.parking || (s<.12 && gas<.01 && std::abs(in.grade)<.006))) {
            u = 0.;
        }
        if (direction*u > limit) u = direction*limit;
        if (std::abs(u)<.001 && gas<.01 && std::abs(in.grade)<.006) ax=0.;
        const double oldYaw = yawRate;
        const double integratedV = v + (fLat / cfg.mass - u*oldYaw - Specs::gravity*std::sin(in.bank))*dt;
        const double integratedYaw = yawRate + (frontDistance*(fyF*std::cos(d)+fxF*std::sin(d)) - rearDistance*fyR)/cfg.yawInertia*dt;
        const double kinYaw = (u / Specs::wheelbase) * std::tan(d);
        const double blend = clamp((s-1.1)/5.,0.,1.);
        v = mix(kinYaw*rearDistance,integratedV,blend);
        yawRate = mix(kinYaw,integratedYaw,blend);
        if (std::abs(u)<.01 && (brake>.05 || in.parking || gas < .03)) v = yawRate = 0.;

        out.forwardM=(oldU+u)*.5*dt;
        out.rightM=(oldV+v)*.5*dt;
        out.yawRadians=(oldW+yawRate)*.5*dt;
        if (std::abs(d)>.0001) {
            const double turnRadius = Specs::wheelbase/std::tan(std::abs(d));
            const double outer=std::atan(Specs::wheelbase/(turnRadius+Specs::trackF*.5));
            const double inner=std::atan(Specs::wheelbase/(turnRadius-Specs::trackF*.5));
            out.steerRadians = d > 0. ? std::array<double,2>{outer,inner} : std::array<double,2>{-inner,-outer};
        }
        for(std::size_t i=0;i<4;++i) {
            const double side = (i%2)==0 ? -1. : 1.;
            const double track = i<2 ? Specs::trackF : Specs::trackR;
            const double wheelRadius = i<2 ? cfg.radiusF : cfg.radiusR;
            const double wx = out.forwardM - side * out.yawRadians * track*.5;
            const double wy = out.rightM + (i<2 ? frontDistance : -rearDistance) * out.yawRadians;
            const double steerWheel = i<2 ? out.steerRadians[i] : 0.;
            out.wheelRadians[i] = (wx*std::cos(steerWheel)+wy*std::sin(steerWheel))/wheelRadius;
        }
        return out;
    }
};
} // namespace OromBmw

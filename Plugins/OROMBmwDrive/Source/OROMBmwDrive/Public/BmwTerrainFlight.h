#pragma once

#include "BmwDriveModel.h"

namespace OromBmw {
// All distances and vertical velocities are SI. road.centerZ includes chassis height.
struct RoadSample {
    bool valid = false;
    double centerZ = 0.;
    double tangentZ = 0.; // world vertical component of actual travel along this surface
};

struct FlightState {
    double z = 0., vz = 0.;
    bool grounded = false;
};

struct ContactStep {
    FlightState body{};
    bool launched = false, landed = false;
    double landingImpact = 0.; // vertical closing speed against the road; not impulse or damage
};

// Unilateral constraint: a road can push upward through the tires but cannot pull a
// car downward around a crest. Airborne movement is exact constant-gravity motion.
inline ContactStep StepRoadFlight(FlightState start, RoadSample road, double dt) {
    ContactStep out;
    out.body = start;
    if (!(dt > 0. && dt <= .100)) return out;

    constexpr double contactSlop = .003;  // estimate: seams/trace precision, not suspension
    constexpr double maxStep = .16;       // estimate: do not climb a vertical step by snapping to it
    const double freeZ = start.z + start.vz*dt - .5*Specs::gravity*dt*dt;
    const double freeVz = start.vz - Specs::gravity*dt;
    const double closingSpeed = road.tangentZ - freeVz;
    const bool climbReachable = road.centerZ - start.z <= maxStep + std::max(0.,start.vz*dt);
    const bool landCrossed = freeZ <= road.centerZ && start.z >= road.centerZ - maxStep;
    // A fast convex crest can fall away by less than 3 mm in one physics step.
    // Compare tangent velocities too; the road must not supply downward impulse.
    constexpr double sampleGapNoise=.00023, velocityNoise=.008;
    const bool separates = freeZ > road.centerZ + sampleGapNoise && closingSpeed < -velocityNoise;
    const bool sticking = start.grounded && freeZ <= road.centerZ + contactSlop && !separates;
    const bool contact = road.valid && climbReachable
                         && (sticking || (!start.grounded && landCrossed && closingSpeed >= 0.));
    if (contact) {
        out.body = {road.centerZ, road.tangentZ, true};
        out.landed = !start.grounded;
        out.landingImpact = out.landed ? std::max(0.,closingSpeed) : 0.;
    } else {
        out.body = {freeZ,freeVz,false};
        out.launched = start.grounded;
    }
    return out;
}
} // namespace OromBmw

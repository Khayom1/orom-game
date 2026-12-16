"""LR-116 / J2-113-C: offline, pure QA data reduction. Never admits a native run.

No game, profile, file, network or device access. A dict matching the wire schema
is data, not authenticated proof of a run. Consume an entire bounded case, never
search for a late subset that happens to pass. All distances are SI.
"""
import math
from itertools import combinations

STOCK = "b4b69a392ca76e466fcdce5cdce02d6bed38a5a1"
SCHEMA = "orom.lr116.beach-stock-sample/1"
SURFACES = ("gravel", "ground", "sand")
HZ = 60
SETTLE = 2 * HZ
HOLD = 10 * HZ
MAX_ROWS = 120 * HZ + 1  # QA storage bound, not a gameplay or acceptance threshold
FIELDS = frozenset("""
schema stock state tick hz lineage phase seat engine vehicle slot position velocity
basis angular stock_forward steering vehicle_wetness vehicle_rain patches request
command pedals
""".split())
ANCHORS = ((-1., .18, -1.45), (1., .18, -1.45), (-1., .18, 1.45), (1., .18, 1.45))
ORDER = ("FL", "FR", "RL", "RR")
LIMITS = {
    "stock_wheel_flags_and_stored_points_only": True,
    "stock_hit_rid_or_shape_known": False, "measured_normal_or_tyre_force": False,
    "independent_slip_ratio": False, "input_authenticity_proved": False,
    "command_to_integrator_tick_proved": False, "native_admitted": False,
    "physical_device_test": False, "ground_ownership_proved": False,
}


class Refusal(ValueError):
    """Invalid or incomplete candidate records have no promotable metrics."""


def need(ok, why):
    if not ok:
        raise Refusal(why)


def scalar(x, why="nonfinite_or_non_numeric"):
    # JSON integers and decimals only; bool is not 0/1. Exclude overflow and
    # extreme magnitudes outside this bounded in-game QA data format.
    need(type(x) in (float, int) and abs(x) <= 1.0e9 and math.isfinite(x), why)
    return float(x)


def vector(x):
    need(type(x) is list and len(x) == 3, "vector_arity")
    return tuple(map(scalar, x))


def add(a, b):
    return tuple(x + y for x, y in zip(a, b))


def sub(a, b):
    return tuple(x - y for x, y in zip(a, b))


def mul(a, k):
    return tuple(x * k for x in a)


def dot(a, b):
    return sum(x * y for x, y in zip(a, b))


def cross(a, b):
    x, y, z = a
    p, q, r = b
    return (y*r-z*q, z*p-x*r, x*q-y*p)


def norm(a):
    return math.hypot(*a)


def unit(a):
    n = norm(a)
    need(n > 1e-9, "degenerate_geometry")
    return mul(a, 1 / n)


def orientation(b):
    need(type(b) is list and len(b) == 3, "basis_arity")
    x, y, z = map(vector, b)
    need(max(abs(norm(axis)-1.) for axis in (x, y, z)) < 1e-4 and
         max(abs(dot(a, c)) for a, c in combinations((x, y, z), 2)) < 1e-4 and
         abs(dot(cross(x, y), z) - 1.) < 1e-4, "not_right_handed_rigid_basis")
    return (x, y, z)


def matvec(columns, v):
    return tuple(sum(columns[j][i] * v[j] for j in range(3)) for i in range(3))


def triad(points):
    """Use only the non-collinear FL->FR and FL->RL vectors."""
    right = unit(sub(points[1], points[0]))
    up = unit(cross(sub(points[2], points[0]), right))
    return right, up, cross(right, up)


def footprint(patches, position, basis, velocity, angular):
    """Screen the actual stored points. No rays or hidden terrain reconstruction.

    The unclamped stock contact depth is rest - compression + radius.
    Distances between wheel pairs are independent of chassis translation and
    rotation. Reconstruct a *candidate* solver pose; the exposed body transform
    can be offset in phase. Coherence checks are deliberately conservative.
    """
    need(type(patches) is list and len(patches) == 4, "wheel_count")
    points, local, spins, surfaces, compressions = [], [], [], [], []
    for i, p in enumerate(patches):
        need(type(p) is dict and set(p) == {"hit","surface","point","compression","spin"}, "patch_keys")
        need(p["hit"] is True, "missing_or_untyped_contact")
        need(type(p["surface"]) is str and p["surface"] in SURFACES, "unsupported_surface")
        c = scalar(p["compression"])
        need(0. < c < .46, "unresolved_compression")
        compressions.append(c)
        points.append(vector(p["point"]))
        local.append(add(ANCHORS[i], (0., c-.98, 0.)))
        spins.append(scalar(p["spin"]))
        surfaces.append(p["surface"])
    need(len(set(surfaces)) == 1, "mixed_wheel_surfaces")
    # QA numeric allowance, not a Godot or owner physics tolerance. Use 16
    # single-precision ulps at the largest coordinate; exclude off-map records.
    scale = max(1., *(abs(t) for p in points+[position] for t in p))
    need(scale <= 8192., "outside_observer_numeric_domain")
    epsilon = max(.0001, 16. * math.ldexp(1., math.frexp(scale)[1]-24))
    error = max(abs(math.dist(points[i], points[j])-math.dist(local[i], local[j]))
                for i,j in combinations(range(4),2))
    need(error <= epsilon, "inconsistent_six_stock_patch_pairs")
    a, b = triad(local), triad(points)
    fitted = tuple(matvec(b, tuple(axis[i] for axis in a)) for i in range(3))
    origin = sub(points[0], matvec(fitted, local[0]))
    residual = max(math.dist(add(origin, matvec(fitted,l)), p) for l,p in zip(local, points))
    need(residual <= 4*epsilon, "inconsistent_fourth_corner")
    # Disallow stale/misindexed rigid rectangles, even if internally coherent.
    # This one-observation-interval allowance is a screening assumption only;
    # a refusal may indicate sampler phasing rather than a stock physics bug.
    align = max(math.dist(l,r) for l,r in zip(fitted, basis))
    shift = math.dist(origin, position)
    need(align <= norm(angular)/HZ+4*epsilon, "patch_orientation_out_of_phase")
    need(shift <= (norm(velocity)+.12*norm(angular))/HZ+4*epsilon, "patch_position_out_of_phase")
    return dict(surface=surfaces[0], spins=spins, compression=compressions,
                pair_error=error, pose_error=shift, orientation_error=align, fit_error=residual)


def sample(r):
    need(type(r) is dict and set(r) == FIELDS, "row_schema")
    need(r["schema"] == SCHEMA and r["stock"] == STOCK and r["state"] == "OBSERVATION_ONLY", "not_observation")
    need(r["vehicle"] == "beach" and type(r["slot"]) is int and r["slot"] == 0, "wrong_vehicle")
    need(type(r["tick"]) is int and 0 <= r["tick"] <= 2**53-1 and
         type(r["hz"]) is int and r["hz"] == HZ, "physics_clock")
    ids = r["lineage"]
    # Distinct nonzero canonical signed 64-bit labels, not float-rounded JSON IDs.
    need(type(ids) is list and len(ids) == 11 and
         all(type(i) is str and 0 < len(i) <= 20 and i.isascii() and i.removeprefix("-").isdecimal() and
             str(int(i)) == i and -(2**63) <= int(i) < 2**63 and int(i) != 0 for i in ids) and len(set(ids)) == len(ids), "lineage")
    phase = r["phase"]
    need(phase in ("driver","exiting","parked") and type(r["seat"]) is int and
         r["seat"] == (-1 if phase=="parked" else 0) and r["engine"] is (phase!="parked"), "occupancy")
    a, c, b = command = vector(r["command"])
    request = vector(r["request"])
    pedals = r["pedals"]
    need(type(pedals) is list and len(pedals)==6 and all(type(v) is bool for v in pedals), "pedal_flags")
    key_a, touch_a, key_b, touch_b, reverse, selected = pedals
    if phase == "driver":
        need(not reverse and not selected and a == float(key_a or touch_a) and
             b == float(key_b or touch_b) and not (a and b) and abs(c)<=1. and request==command, "driver_input")
        part = "power" if a else "brake" if b else "coast"
    else:
        need(request==(0.,0.,0.) and command==(0.,0.,1.) and not any(pedals[:5]), "injected_or_unexpected_pedal")
        part = phase
    # An unmodified beach car at this pin does not receive set_weather().
    # Report nonzero fields separately, never infer tyre wetness from sky/rain.
    need(scalar(r["vehicle_wetness"]) == 0. and scalar(r["vehicle_rain"]) == 0., "unexplained_beach_weather_write")
    pos, vel, ang = map(vector, (r["position"], r["velocity"], r["angular"]))
    basis = orientation(r["basis"])
    patch = footprint(r["patches"], pos, basis, vel, ang)
    need(abs(scalar(r["steering"])) <= .510001, "steering_out_of_stock_range")
    return dict(tick=r["tick"], lineage=tuple(ids), part=part, pos=pos, velocity=vel, angular=ang,
                speed=norm(vel), forward=scalar(r["stock_forward"]), lateral=dot(vel, basis[0]), projected=-dot(vel,basis[2]),
                steer=scalar(r["steering"]), steer_request=c, pedals=pedals, **patch)


def path(window):
    return sum(math.dist(l["pos"],r["pos"]) for l,r in zip(window,window[1:]))


def segment(rows):
    t = (len(rows)-1)/HZ
    r0, r1 = rows[0], rows[-1]
    return {
        "tick_span":[r0["tick"], r1["tick"]], "duration_s":t,
        "path_m":path(rows), "displacement_m":math.dist(r0["pos"],r1["pos"]),
        "speed_3d_start_end_mps":[r0["speed"],r1["speed"]],
        "stock_forward_start_end_mps":[r0["forward"],r1["forward"]],
        "mean_forward_delta_per_s":(r1["forward"]-r0["forward"])/t if t else None,
        "peak_abs_chassis_lateral_proxy_mps":max(abs(r["lateral"]) for r in rows),
        "peak_exposed_vs_stock_forward_difference_mps":max(abs(r["projected"]-r["forward"]) for r in rows),
        "peak_abs_steer_command":max(abs(r["steer_request"]) for r in rows),
        "peak_abs_steer_angle_rad":max(abs(r["steer"]) for r in rows),
        "integrated_patch_motion_proxy_m":{label: -.44*(r1["spins"][i]-r0["spins"][i])
                                            for i,label in enumerate(ORDER)},
    }


def reduce_case(records):
    """Always HOLD. Returns raw-derived metrics, not an engineering verdict."""
    need(type(records) is list and 2 <= len(records) <= MAX_ROWS, "invalid_case_size")
    rows = []
    for record in records:
        r = sample(record)
        if rows:
            prev = rows[-1]
            need(r["tick"] == prev["tick"]+1, "gap_or_reused_frame")
            need(r["lineage"] == prev["lineage"], "context_changed")
            need(r["surface"] == prev["surface"], "surface_changed")
            # Screening for pose jumps at this sampling phase, not a proof that
            # no one injected a transform. Do not silently bridge a bad interval.
            v = max(prev["speed"],r["speed"])
            w = max(norm(prev["angular"]), norm(r["angular"]))
            need(math.dist(r["pos"],prev["pos"]) <= (v+.12*w)/HZ+.01, "position_discontinuity")
        rows.append(r)
    parts = []
    for r in rows:
        if not parts or parts[-1][0] != r["part"]:
            parts.append((r["part"], []))
        parts[-1][1].append(r)
    names = tuple(name for name,_ in parts)
    need(names in (("power","coast","brake","exiting","parked"),
                   ("power","coast","brake","coast","exiting","parked")), "case_sequence")
    power, coast, brake = (p[1] for p in parts[:3])
    exiting, parked = (p[1] for p in parts[-2:])
    need(min(len(power),len(coast),len(brake)) >= 2, "short_motion_window")
    need(len(exiting) in (65,66,67), "incomplete_stock_exit_transition")
    need(len(parked) == SETTLE+HOLD+1, "require_first_2s_settle_plus_full_10s")
    stable = parked[SETTLE:]
    first = stable[0]
    delta = math.dist(first["pos"],stable[-1]["pos"])
    excursion = max(math.dist(first["pos"],r["pos"]) for r in stable)
    peak = max(r["speed"] for r in stable)
    stop = next((i for i,r in enumerate(brake) if r["speed"] < .08), None)
    first_stop = None if stop is None else dict(observed_after_s=stop/HZ, path_m=path(brake[:stop+1]))
    # No best-window search. Include the brake-command sample in the measured
    # interval. A poor outcome remains a recorded counterexample, not a drop.
    old = dict(braking_began_above_historical_stop_reference=brake[0]["speed"]>=.08,
               forward_motion_at_power_end=power[-1]["forward"]>0.,
               speed_increased=power[-1]["speed"]>power[0]["speed"],
               speed_reduced=brake[-1]["speed"]<brake[0]["speed"],
               speed_final_below_0_08=brake[-1]["speed"]<.08,
               parked_net_below_0_015=delta<.015, parked_peak_below_0_01=peak<.01)
    return {
        "status":"HOLD_UNAUTHENTICATED_DATA_ONLY", "limits":dict(LIMITS),
        "surface":first["surface"], "case_observations":len(rows), "vehicle_wetness":0.,
        "all_four_stored_contacts_per_row":True, "stock_support_rid":"NOT_EXPOSED",
        "max_six_pair_residual_m":max(r["pair_error"] for r in rows),
        "max_fitted_corner_residual_m":max(r["fit_error"] for r in rows),
        "max_exposed_to_fitted_origin_residual_m":max(r["pose_error"] for r in rows),
        "max_basis_axis_chord_disagreement":max(r["orientation_error"] for r in rows),
        "compression_ranges_m":{label:[min(r["compression"][i] for r in rows),max(r["compression"][i] for r in rows)]
                                for i,label in enumerate(ORDER)},
        "pedal_frame_counts":dict(zip(("W","accelerate","Space","brake"),(sum(r["pedals"][i] for r in rows) for i in range(4)))),
        "power":segment(power), "coast":segment(coast), "brake":segment(brake),
        "brake_first_observed_below_0_08":first_stop,
        "post_brake_release":segment(parts[3][1]) if len(parts)==6 else None,
        "exit_transition":segment(exiting), "settle":segment(parked[:SETTLE+1]),
        "stationary":{**segment(stable), "peak_speed_mps":peak, "max_excursion_m":excursion,
                      "interval_count":len(stable)-1,"net_endpoint_drift_m":delta},
        "descriptive_signs":{k:v for k,v in old.items() if "below" not in k},
        "historical_staged_comparators_only":{k:v for k,v in old.items() if "below" in k},
        "thresholds_are_not_owner_acceptance":True,
    }

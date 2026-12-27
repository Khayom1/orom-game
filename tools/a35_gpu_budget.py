"""Model a viewport GPU time sample against the 4K/60 budget; not a benchmark."""
import argparse
import json
import math

NATIVE = (2340, 1080)
UHD = (3840, 2160)
BUDGET_MS = 1000 / 60
PIXEL_RATIO = math.prod(UHD) / math.prod(NATIVE)


def positive_ms(value):
    try:
        value = float(value)
    except (ValueError, TypeError) as exc:
        raise ValueError("time must be finite, positive and <= one hour (ms)") from exc
    if not math.isfinite(value) or not 0 < value <= 3_600_000:
        raise ValueError("time must be finite, positive and <= one hour (ms)")
    return value


def analyze(native_gpu_ms, uhd_gpu_ms=None, process_ms=None, physics_ms=None):
    native = positive_ms(native_gpu_ms)
    observed = {"gpu_2340x1080": native}
    for key, value in (("gpu_3840x2160", uhd_gpu_ms),
                       ("process", process_ms), ("physics", physics_ms)):
        if value is not None:
            observed[key] = positive_ms(value)
    sensitivity = []
    for fraction in (0, .25, .5, .75, 1):
        estimate = native * (1 + fraction * (PIXEL_RATIO - 1))
        sensitivity.append({
            "assumed_pixel_cost_fraction": fraction,
            "modeled_gpu_ms": estimate,
            "required_speedup": estimate / BUDGET_MS,
            "required_time_reduction_fraction": max(0, 1 - BUDGET_MS / estimate),
        })
    return {
        "native_size": NATIVE,
        "uhd_size": UHD,
        "target_fps": 60,
        "target_ms": BUDGET_MS,
        "pixel_ratio": PIXEL_RATIO,
        "target_output_pixels_per_second": math.prod(UHD) * 60,
        "observed_samples_ms": observed,
        "observed_sample_to_budget_ratios": {
            key: value / BUDGET_MS for key, value in observed.items()
        },
        "uhd_sensitivity": sensitivity,
        "model_assumptions": "Matched scene, camera, passes, AA and clocks; only assumed fraction scales linearly by pixel count. Scenarios, not empirical bounds.",
        "limits": "Supplied times are independent GPU/process/physics samples, not added and not sustained presented FPS. No thermal or device validation.",
        "sustained_4k60_certified": False,
    }


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--native-gpu-ms", required=True, type=positive_ms,
                        help="observed GPU time at 2340x1080")
    parser.add_argument("--uhd-gpu-ms", type=positive_ms,
                        help="optional actual GPU sample at 3840x2160")
    parser.add_argument("--process-ms", type=positive_ms)
    parser.add_argument("--physics-ms", type=positive_ms)
    print(json.dumps(analyze(**vars(parser.parse_args(argv))),
                     indent=2, allow_nan=False))


if __name__ == "__main__":
    main()

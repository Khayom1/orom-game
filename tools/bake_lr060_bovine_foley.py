#!/usr/bin/env python3
"""Build six original, deterministic OROM cattle/calf Foley one-shots offline."""
from __future__ import annotations

import argparse
import hashlib
import json
import math
import struct
import wave
from dataclasses import dataclass
from pathlib import Path

RATE = 22050
MAX_BYTES = 256 * 1024
ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "assets/audio/livestock_foley_lr060"
GENERATOR = "tools/bake_lr060_bovine_foley.py"


@dataclass(frozen=True)
class Clip:
    name: str
    species: str
    phase: str
    ground: str
    seconds: float
    peak: float
    seed: int


CLIPS = (
    Clip("cow_hoof_soil.wav", "cow", "hoof", "soil", 0.30, .47, 0x02095D35),
    Clip("cow_hoof_firm.wav", "cow", "hoof", "firm", 0.26, .49, 0x1481CE67),
    Clip("calf_hoof_soil.wav", "calf", "hoof", "soil", 0.24, .32, 0x2606CEA5),
    Clip("calf_hoof_firm.wav", "calf", "hoof", "firm", 0.21, .34, 0x0363198F),
    Clip("cow_forage.wav", "cow", "forage", "none", 0.47, .24, 0xB3721505),
    Clip("calf_forage.wav", "calf", "forage", "none", 0.36, .17, 0x5891DD67),
)


def _noise(seed: int):
    """Finite-state seeded noise; no random source or imported PCM."""
    mask = 0xffffffff
    while True:
        seed ^= (seed << 13) & mask
        seed ^= seed >> 17
        seed ^= (seed << 5) & mask
        yield (seed / mask) * 2 - 1


def _ring(t: float, hz: float, fall: float, onset: float) -> float:
    if t < onset:
        return 0.0
    u = t - onset
    return math.sin(math.tau * hz * u) * math.exp(-u / fall)


def _bump(t: float, onset: float, attack: float, decay: float) -> float:
    u = t - onset
    if u < 0:
        return 0.0
    return min(u / attack, 1.0) * math.exp(-u / decay)


def _hoof(spec: Clip, t: float, low: float, grain: float, snap: float) -> float:
    adult = spec.species == "cow"
    firm = spec.ground == "firm"
    split = (.020 if adult else .015) if firm else (.026 if adult else .020)
    body_hz = (105 if adult else 152) + (37 if firm else 0)
    shell_hz = (483 if adult else 686) + (340 if firm else 0)
    foot = 0.0
    for when, weight in ((.005, 1.0), (.005 + split, .58 if adult else .70)):
        press = _bump(t, when, .0018, .041 if adult else .027)
        contact = _bump(t, when, .0009, .009 if firm else .006)
        foot += weight * (
            low * press * (.68 if not firm else .31)
            + _ring(t, body_hz, .025 if adult else .016, when) * (.42 if not firm else .35)
            + _ring(t, shell_hz, .011 if firm else .005, when) * (.24 if firm else .06)
            + snap * contact * (.75 if firm else .26)
        )
    # Soil releases short unequal grains and a low scrape, not a synthetic
    # entire gait cycle. One call corresponds to a single planted foot.
    grain_tail = sum(
        scale * _bump(t, when, .0017, .005 if firm else .011)
        for when, scale in ((.049, .32), (.068, .23), (.091, .13), (.117, .08))
    )
    return foot + grain_tail * (grain * (.85 if firm else .45) + low * (.35 if not firm else .12))


def _forage(spec: Clip, t: float, low: float, grain: float, snap: float) -> float:
    adult = spec.species == "cow"
    grip = .018 if adult else .012
    tear = .089 if adult else .068
    settle = .175 if adult else .138
    weight = 1.0 if adult else .83
    # Grip, small vegetation fracture, and a low compressive chew. The
    # contrast is acoustic design, not a field-recording reconstruction.
    return (
        weight * low * _bump(t, grip, .009, .044 if adult else .031)
        + snap * .65 * _bump(t, tear, .0020, .014 if adult else .012)
        + grain * .48 * _bump(t, tear + .018, .005, .032)
        + low * .60 * _bump(t, settle, .012, .065 if adult else .043)
        + grain * .28 * _bump(t, settle + .068, .010, .024)
    )


def synth(spec: Clip) -> list[int]:
    n = round(RATE * spec.seconds)
    random = _noise(spec.seed)
    slow = mid = high_lp = dc = previous = 0.0
    samples = []
    for i in range(n):
        w = next(random)
        slow += (.052 if spec.species == "cow" else .078) * (w - slow)
        mid += .22 * (w - mid)
        high_lp += .61 * (w - high_lp)
        body = slow
        grain = mid - slow
        event = (
            _hoof(spec, i / RATE, body, grain, w - high_lp)
            if spec.phase == "hoof"
            else _forage(spec, i / RATE, body, grain, w - mid)
        )
        # 32 Hz DC rejection; short input/output ramps have exact zero edges.
        dc = event - previous + .9909 * dc
        previous = event
        ramp = min(i / 20, (n - 1 - i) / 112, 1.0)
        samples.append(dc * ramp)
    max_peak = max(map(abs, samples))
    gain = (32767 * spec.peak) / max_peak
    return [round(v * gain) for v in samples]


def _record(file: Path, spec: Clip, samples: list[int]) -> dict:
    peak = max(map(abs, samples)) / 32768
    rms = math.sqrt(sum(s * s for s in samples) / len(samples)) / 32768
    return {
        "file": file.name,
        "species": spec.species,
        "phase": spec.phase,
        "ground": spec.ground,
        "bytes": file.stat().st_size,
        "frames": len(samples),
        "duration_seconds": round(len(samples) / RATE, 6),
        "peak_dbfs": round(20 * math.log10(peak), 3),
        "rms_dbfs": round(20 * math.log10(rms), 3),
        "sha256": hashlib.sha256(file.read_bytes()).hexdigest(),
    }


def build(out: Path) -> dict:
    out.mkdir(parents=True, exist_ok=True)
    records = []
    for spec in CLIPS:
        samples = synth(spec)
        file = out / spec.name
        with wave.open(str(file), "wb") as wav:
            wav.setparams((1, 2, RATE, len(samples), "NONE", "not compressed"))
            wav.writeframes(struct.pack(f"<{len(samples)}h", *samples))
        records.append(_record(file, spec, samples))
    total = sum(r["bytes"] for r in records)
    if total > MAX_BYTES:
        raise RuntimeError(f"Foley exceeds review budget: {total}>{MAX_BYTES}")
    manifest = {
        "schema": 1,
        "provenance": "Original procedural Foley authored for OROM, not cattle recordings",
        "signal_inputs": "Fixed seeds and authored oscillator/envelope code only",
        "generator": GENERATOR,
        "generator_sha256": hashlib.sha256(Path(__file__).read_bytes()).hexdigest(),
        "file_format": "mono PCM16 little-endian WAV",
        "sample_rate_hz": RATE,
        "total_wav_bytes": total,
        "clips": records,
    }
    (out / "MANIFEST.json").write_text(
        json.dumps(manifest, indent=2, sort_keys=True) + "\n", encoding="utf-8"
    )
    return manifest


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--out", type=Path, default=OUT, help="Isolated bake repository directory")
    args = parser.parse_args()
    print(json.dumps(build(args.out), sort_keys=True))


if __name__ == "__main__":
    main()

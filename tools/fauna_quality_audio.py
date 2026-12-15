#!/usr/bin/env python3
"""Author small original pasture cues; no downloads, recordings or paid service.

All samples are finite mono 24 kHz PCM WAVs.  The bleat-like cues are restrained
source/filter synthesis, not a claim of a recorded goat or listening acceptance.
Use --check to verify the saved signal/file/source hashes and bounded audio data.
"""
from __future__ import annotations

import argparse
import array
import hashlib
import json
import math
from pathlib import Path
import random
import struct
import sys
import wave

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "assets/audio/fauna"
RATE = 24000
SEED = 526104
SOURCE_URL = "https://github.com/Khayom1/orom-game/blob/parallel/orom-fauna-quality/tools/fauna_quality_audio.py"
LICENSE_URL = "https://creativecommons.org/publicdomain/zero/1.0/"
TAU = math.tau


def ramp(value: float) -> float:
    value = min(1.0, max(0.0, value))
    return value * value * (3.0 - 2.0 * value)


def bleat(variant: int) -> list[float]:
    """A low, lightly irregular voiced source with a changing nasal vowel.

    This is an original stylized cue.  Gentle onset/release, slow pitch contour,
    and a short breath avoid a hard oscillator attack or a continuously looping
    call.  No part of the recipe samples a real animal or person.
    """
    rng = random.Random(SEED + variant)
    duration = (0.78, 0.94, 1.06)[variant]
    base = (192.0, 174.0, 213.0)[variant]
    phase = 0.0
    filtered_noise = 0.0
    result = []
    for i in range(round(RATE * duration)):
        t = i / RATE
        u = t / duration
        contour = 1.0 + 0.075 * math.sin(math.pi * u) - 0.10 * u
        vibrato = 1.0 + 0.012 * math.sin(TAU * (5.8 + variant * 0.31) * t)
        jitter = 1.0 + 0.0026 * math.sin(TAU * 37.7 * t + variant)
        f0 = base * contour * vibrato * jitter
        phase += TAU * f0 / RATE
        formant1 = 720.0 - 165.0 * u
        formant2 = 1610.0 - 240.0 * u
        voiced = 0.0
        for harmonic in range(1, 19):
            hz = harmonic * f0
            colour = (0.33 + 1.85 * math.exp(-((hz - formant1) / 245.0) ** 2)
                      + 0.87 * math.exp(-((hz - formant2) / 360.0) ** 2))
            voiced += math.sin(phase * harmonic + 0.035 * harmonic) * colour / harmonic ** 1.32
        filtered_noise += 0.34 * (rng.uniform(-1.0, 1.0) - filtered_noise)
        onset = ramp(t / 0.065)
        release = ramp((duration - t) / 0.21)
        phrase = (0.72 + 0.16 * math.sin(math.pi * u)
                  + 0.065 * math.sin(TAU * (6.7 + 0.2 * variant) * t))
        result.append((voiced + 0.035 * filtered_noise) * onset * release * phrase)
    return result


def hoof(variant: int, hard: bool) -> list[float]:
    """Two soft close impacts suggest a split hoof; no human heel/toe sample."""
    rng = random.Random(SEED + 100 + variant + (20 if hard else 0))
    duration = 0.12 if hard else 0.15
    delayed = 0.014 + 0.003 * variant
    result = []
    noise = 0.0
    for i in range(round(RATE * duration)):
        t = i / RATE
        noise += (0.50 if hard else 0.19) * (rng.uniform(-1.0, 1.0) - noise)
        first = ramp(t / 0.0025) * math.exp(-t * (75.0 if hard else 46.0))
        later = max(0.0, t - delayed)
        second = 0.48 * ramp(later / 0.003) * math.exp(-later * (82.0 if hard else 53.0)) if t > delayed else 0.0
        low = math.sin(TAU * (180.0 + 17.0 * variant) * t) * math.exp(-t * 49.0)
        click = math.sin(TAU * (1280.0 + 130.0 * variant) * t) * math.exp(-t * 115.0)
        surface = noise * (first + second) * (0.9 if hard else 0.65)
        signal = surface + low * 0.15 * first + (click * 0.09 * first if hard else 0.0)
        result.append(signal * ramp((duration - t) / 0.035))
    return result


def digest(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def write_sample(name: str, values: list[float], kind: str, variant: int) -> dict:
    original = struct.pack("<%df" % len(values), *values)
    # Subtract DC before final edge fading; cap peaks without a hard limiter.
    mean = sum(values) / len(values)
    centered = [value - mean for value in values]
    peak = max(abs(value) for value in centered)
    gain = (0.43 if kind == "bleat" else 0.29) / max(peak, 1e-9)
    edge = round(RATE * (0.025 if kind == "bleat" else 0.003))
    normalized = [value * gain * ramp(i / edge) * ramp((len(values) - 1 - i) / edge)
                  for i, value in enumerate(centered)]
    pcm = array.array("h", [round(max(-1.0, min(1.0, value)) * 32767) for value in normalized])
    if sys.byteorder != "little":
        pcm.byteswap()
    raw = pcm.tobytes()
    path = OUT / (name + ".wav")
    with wave.open(str(path), "wb") as output:
        output.setnchannels(1)
        output.setsampwidth(2)
        output.setframerate(RATE)
        output.writeframes(raw)
    return {
        "file": path.name,
        "kind": kind,
        "variant": variant,
        "channels": 1,
        "sample_rate": RATE,
        "bits_per_sample": 16,
        "loop": False,
        "frames": len(values),
        "duration_seconds": len(values) / RATE,
        "bytes": path.stat().st_size,
        "raw_signal_sha256": digest(original),
        "pcm_sha256": digest(raw),
        "sha256": digest(path.read_bytes()),
        "peak": max(abs(value) for value in normalized),
        "rms": math.sqrt(sum(value * value for value in normalized) / len(normalized)),
        "source_url": SOURCE_URL,
        "license": "CC0-1.0",
        "license_url": LICENSE_URL,
        "transformation": "Original deterministic float synthesis; DC removal; modest peak scaling; smooth edge fades; mono signed16 PCM WAV. No encoding dependency or runtime synthesis.",
    }


def build() -> dict:
    OUT.mkdir(parents=True, exist_ok=True)
    samples = []
    for variant in range(3):
        samples.append(write_sample("bleat_%d" % variant, bleat(variant), "bleat", variant))
    for hard in (False, True):
        for variant in range(3):
            kind = "hoof_hard" if hard else "hoof_ground"
            samples.append(write_sample("%s_%d" % (kind, variant), hoof(variant, hard), kind, variant))
    manifest = {
        "schema": 1,
        "creator": "OROM project",
        "license": "CC0-1.0",
        "license_url": LICENSE_URL,
        "source_kind": "Original authored synthesis, not field recordings, sampled goat vocalizations, or cloned voices.",
        "source_url": SOURCE_URL,
        "source_file": "tools/fauna_quality_audio.py",
        "source_sha256": digest(Path(__file__).read_bytes()),
        "recipe_seed": SEED,
        "runtime_network": False,
        "sample_count": len(samples),
        "total_pcm_bytes": sum(item["frames"] * 2 for item in samples),
        "total_file_bytes": sum(item["bytes"] for item in samples),
        "auditory_acceptance": "Pending actual subjective listening; waveform and engine mixer checks do not establish natural or pleasant sound.",
        "samples": samples,
    }
    (OUT / "manifest.json").write_text(json.dumps(manifest, indent=2, ensure_ascii=False) + "\n")
    return manifest


def check() -> dict:
    manifest = json.loads((OUT / "manifest.json").read_text())
    if manifest["source_sha256"] != digest(Path(__file__).read_bytes()):
        raise ValueError("Fauna audio recipe hash changed; regenerate original assets")
    if manifest["sample_count"] != 9 or manifest["total_pcm_bytes"] > 200_000:
        raise ValueError("Fauna audio finite sample budget exceeded")
    expected = {"bleat_%d.wav" % i for i in range(3)} | {
        "hoof_%s_%d.wav" % (surface, i) for surface in ("ground", "hard") for i in range(3)}
    if {item["file"] for item in manifest["samples"]} != expected:
        raise ValueError("Fauna sample identities changed")
    for item in manifest["samples"]:
        path = OUT / item["file"]
        if digest(path.read_bytes()) != item["sha256"] or path.stat().st_size != item["bytes"]:
            raise ValueError("Fauna sample identity failed: " + path.name)
        with wave.open(str(path), "rb") as source:
            if (source.getnchannels(), source.getsampwidth(), source.getframerate(), source.getnframes()) != (1, 2, RATE, item["frames"]):
                raise ValueError("Fauna sample format changed: " + path.name)
            raw = source.readframes(source.getnframes())
        if digest(raw) != item["pcm_sha256"]:
            raise ValueError("Fauna raw PCM hash failed: " + path.name)
        pcm = struct.unpack("<%dh" % item["frames"], raw)
        if pcm[0] != 0 or pcm[-1] != 0 or max(abs(value) for value in pcm) >= 17000:
            raise ValueError("Fauna sample edge/gain bound failed: " + path.name)
        recipe = bleat(item["variant"]) if item["kind"] == "bleat" else hoof(item["variant"], item["kind"] == "hoof_hard")
        if digest(struct.pack("<%df" % len(recipe), *recipe)) != item["raw_signal_sha256"]:
            raise ValueError("Fauna original synthesis changed: " + path.name)
    return manifest


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    manifest = check() if args.check else build()
    print("OROM_FAUNA_QUALITY_AUDIO_ASSETS_OK samples=%d pcm_bytes=%d file_bytes=%d" %
          (manifest["sample_count"], manifest["total_pcm_bytes"], manifest["total_file_bytes"]))


if __name__ == "__main__":
    main()

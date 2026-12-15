#!/usr/bin/env python3
"""Compose three original offline instrumentals; no sampled or copied music.

Plucked-string synthesis and a six-eighth-note frame-drum rhythm are deliberately
described as synthetic, Central-Asian-inspired instrumentation, not recordings
of Tajik performers or traditional songs. Every note is authored below.
"""
from pathlib import Path
import hashlib
import json
import subprocess
import tempfile
import wave
import numpy as np

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "assets/phone/music"
SR = 24000
RNG = np.random.default_rng(29042026)


def pluck(pitch, seconds, strength=1.0, soft=False):
    count = int(seconds * SR)
    t = np.arange(count, dtype=np.float64) / SR
    frequency = 440 * 2 ** ((pitch - 69) / 12)
    result = np.zeros(count)
    for harmonic in range(1, 12):
        decay = (0.28 if soft else 0.43) + harmonic * 0.10
        overtone = frequency * harmonic * (1 + harmonic * 0.0006)
        result += (1 / harmonic ** (1.55 if soft else 1.17)) * np.sin(
            2 * np.pi * overtone * t + 0.01 * np.sin(t * 8)
        ) * np.exp(-t / decay)
    result *= np.minimum(t / 0.004, 1) * np.exp(-t / (0.8 if soft else 1.1))
    return result * strength


def drum(kind):
    t = np.arange(int(SR * 0.28)) / SR
    noise = RNG.normal(0, 1, t.size)
    if kind == "dum":
        value = np.sin(2*np.pi*(98*t + 10*t*np.exp(-t*30))) * np.exp(-t*24)
        value += noise * 0.10 * np.exp(-t*80)
    else:
        value = (np.sin(2*np.pi*710*t)*0.4 + noise*0.36) * np.exp(-t*70)
    return value * np.minimum(t/0.001, 1)


def add(output, signal, start, gain=1, pan=0):
    offset = int(start * SR)
    end = min(offset + signal.size, output.shape[0])
    if end <= offset:
        return
    values = signal[:end-offset]*gain
    output[offset:end, 0] += values * np.sqrt((1-pan)*0.5)
    output[offset:end, 1] += values * np.sqrt((1+pan)*0.5)


def compose(slug, title, bpm, melody, bass, calm=False):
    eighth = 30 / bpm
    bars = 16
    duration = eighth*6*bars + 2.0
    mix = np.zeros((int(duration*SR), 2))
    dum, tak = drum("dum"), drum("tak")
    for bar in range(bars):
        start = bar*6*eighth
        pitches = melody[bar % len(melody)]
        for step, pitch in enumerate(pitches):
            if pitch is None:
                continue
            velocity = (0.6 + 0.1 * (step in [0, 3])) * (0.78 if calm else 1)
            add(mix, pluck(pitch, 1.4, soft=calm), start+step*eighth, velocity, -.16)
            if step in [0,3] and not calm:
                add(mix, pluck(pitch+12, .55, soft=True), start+step*eighth+.018, .12, .24)
        root = bass[bar % len(bass)]
        add(mix, pluck(root, 1.7, soft=True), start, .58, .14)
        add(mix, pluck(root+7, 1.1, soft=True), start+3*eighth, .37, .10)
        for step in range(6):
            gain = .23 if step in [0,3] else .07
            gain *= .48 if calm else 1
            add(mix, dum if step in [0,3] else tak, start+step*eighth, gain, -.30 if step%2 else .30)
        if not calm and bar%4==3:
            for step in [4.5,5.0,5.5]:
                add(mix, tak, start+step*eighth, .045, .1)
    # Small stereo reflections, fully synthetic and derived from our own score.
    delay = int(.103*SR)
    wet = np.zeros_like(mix)
    wet[delay:] = mix[:-delay, ::-1] * .15
    mix += wet
    peak = max(np.max(np.abs(mix)), .001)
    mix = np.tanh(mix / peak * 1.1) * .79
    fade_in = int(.12*SR); fade_out = int(1.5*SR)
    mix[:fade_in] *= np.linspace(0,1,fade_in)[:,None]
    mix[-fade_out:] *= np.linspace(1,0,fade_out)[:,None]
    OUT.mkdir(parents=True, exist_ok=True)
    target = OUT / f"{slug}.ogg"
    with tempfile.TemporaryDirectory() as directory:
        wav = Path(directory) / "score.wav"
        with wave.open(str(wav), "wb") as stream:
            stream.setnchannels(2); stream.setsampwidth(2); stream.setframerate(SR)
            stream.writeframes(np.int16(mix*32767).tobytes())
        subprocess.run(["ffmpeg","-nostdin","-hide_banner","-loglevel","error","-y","-i",str(wav),
                        "-c:a","libvorbis","-q:a","4","-metadata",f"title={title}",
                        "-metadata","artist=OROM original procedural score",str(target)], check=True)
    return {"file":str(target.relative_to(ROOT)), "title":title, "duration_seconds":duration,
            "sample_rate":SR,"channels":2, "sha256":hashlib.sha256(target.read_bytes()).hexdigest(),
            "license":"CC0-1.0", "source":"Original composition and synthesis in tools/phone_music.py",
            "not_a_recording_of_a_performer":True}


if __name__ == "__main__":
    tracks = [
        compose("sarband", "Сайри Сарбанд", 112,
                [[62,65,67,69,67,65],[62,65,69,72,69,67],[70,69,67,65,64,65],[67,65,64,62,None,57]],
                [38,38,43,45]),
        compose("joy", "Шодии соҳил", 132,
                [[69,72,74,76,74,72],[69,74,76,77,76,74],[72,71,69,67,69,71],[72,69,67,64,67,69]],
                [45,50,43,45]),
        compose("evening", "Шоми ором", 82,
                [[62,None,65,69,None,67],[65,None,62,60,None,57],[58,None,62,65,None,64],[62,None,60,57,None,None]],
                [38,41,46,45], calm=True)]
    (OUT / "manifest.json").write_text(json.dumps({"version":1,"tracks":tracks,
        "note":"Synthetic original compositions, not Tajik human performance recordings."},ensure_ascii=False,indent=2)+"\n")
    print(json.dumps(tracks,ensure_ascii=False,indent=2))

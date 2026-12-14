#!/usr/bin/env python3
"""Original deterministic synthesized water, light wind and distant birds."""
from pathlib import Path
import subprocess
import tempfile
import numpy as np
from scipy.io import wavfile

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'assets/audio'
RATE = 44100
RNG = np.random.default_rng(772)

def band_noise(n, low, high):
    freq = np.fft.rfftfreq(n, 1/RATE)
    spectrum = RNG.normal(size=freq.size) + 1j * RNG.normal(size=freq.size)
    lowpass = 1 / np.sqrt(1 + (freq / high)**6)
    highpass = 1 / np.sqrt(1 + (low / np.maximum(freq, 0.1))**6)
    result = np.fft.irfft(spectrum * lowpass * highpass, n)
    return result / max(np.std(result), 1e-8)

def ogg(name, samples):
    OUT.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory() as temp:
        wav = Path(temp) / 'audio.wav'
        wavfile.write(wav, RATE, (np.clip(samples, -1, 1) * 32767).astype(np.int16))
        subprocess.run(['ffmpeg', '-nostdin', '-hide_banner', '-loglevel', 'error', '-y', '-i', str(wav), '-c:a', 'libvorbis', '-q:a', '5', str(OUT / name)], check=True)

def main():
    duration = 64
    n = RATE * duration
    t = np.arange(n) / RATE
    swell = 0.62 + 0.19 * np.sin(2*np.pi * 9 * t / duration) + 0.13 * np.sin(2*np.pi * 13 * t / duration + 1.1)
    wind_env = 0.62 + 0.28 * np.sin(2*np.pi * 3 * t / duration + 0.8)
    shared = 0.042 * band_noise(n, 45, 500) * wind_env
    channels = []
    for side in range(2):
        water = 0.052 * band_noise(n, 210, 3700) * swell + 0.028 * band_noise(n, 700, 6500) * swell**2
        wind = 0.019 * band_noise(n, 85, 1700) * wind_env
        channels.append(shared + water + wind)
    stereo = np.column_stack(channels)
    for start, pan, freq in [(8.1,-0.5,1970),(21.8,0.65,2260),(41.0,-0.2,1850),(54.6,0.55,2420)]:
        for k in range(3):
            offset = int((start + 0.28*k) * RATE)
            length = int((0.19 + 0.015*k) * RATE)
            tt = np.arange(length)/RATE
            f = freq + 460*np.sin(2*np.pi*tt/(length/RATE)) + 80*k
            phase = 2*np.pi*np.cumsum(f)/RATE
            env = np.sin(np.pi * np.arange(length)/length)**2
            chirp = (np.sin(phase)+0.16*np.sin(phase*2.03))*env*0.020
            stereo[offset:offset+length, 0] += chirp * (1-pan)*0.5
            stereo[offset:offset+length, 1] += chirp * (1+pan)*0.5
    stereo = np.tanh(stereo*1.12)*0.78
    ogg('lake.ogg', stereo)
    n = int(1.45 * RATE)
    t = np.arange(n)/RATE
    wave = band_noise(n, 230, 4200) * np.exp(-t*5.8) * (1-np.exp(-t*65))
    droplets = sum(np.sin(2*np.pi*(740+120*k)*t + np.sin(t*35))*np.exp(-t*(7+k))*0.014 for k in range(4))
    splash = np.tanh(wave*0.16 + droplets)*0.75
    ogg('ripple.ogg', splash)
    print('Original audio generated:', stereo.shape, 'peak', float(np.max(np.abs(stereo))))

if __name__ == '__main__':
    main()

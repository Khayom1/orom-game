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
    (OUT / name).parent.mkdir(parents=True, exist_ok=True)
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
    stereo = np.tanh(stereo*1.12)*0.78
    ogg('lake.ogg', stereo)
    n = int(1.45 * RATE)
    t = np.arange(n)/RATE
    wave = band_noise(n, 230, 4200) * np.exp(-t*5.8) * (1-np.exp(-t*65))
    droplets = sum(np.sin(2*np.pi*(740+120*k)*t + np.sin(t*35))*np.exp(-t*(7+k))*0.014 for k in range(4))
    splash = np.tanh(wave*0.16 + droplets)*0.75
    ogg('ripple.ogg', splash)
    # Short spatial cues use a finite pool; bird scheduling belongs to wildlife AI.
    for index in range(3):
        n = int(RATE * 0.28)
        t = np.arange(n) / RATE
        envelope = (1 - np.exp(-t * 180)) * np.exp(-t * (22 + index * 3))
        gravel = band_noise(n, 240 + index * 80, 4300) * envelope * 0.21
        foot = np.sin(2*np.pi*(95+index*10)*t) * np.exp(-t*35) * 0.08
        ogg(f'step_{index}.ogg', np.tanh(gravel + foot))
    n = int(RATE * 0.48)
    t = np.arange(n) / RATE
    ogg('step_water.ogg', band_noise(n, 130, 3900) * (1-np.exp(-t*90))*np.exp(-t*12)*0.18)
    ogg('stone.ogg', (band_noise(n, 650, 5600)*0.16 + np.sin(t*2*np.pi*380)*0.1)*np.exp(-t*32))
    n = int(RATE * 0.65)
    t = np.arange(n) / RATE
    envelope = np.sin(np.pi*np.arange(n)/n)**3
    phase = 2*np.pi*np.cumsum(2400+380*np.sin(t*25))/RATE
    ogg('bird.ogg', np.sin(phase)*envelope*0.07)
    # Original sparse pentatonic composition. Optional, low by default, no vocals.
    n = RATE * 64
    music = np.zeros((n,2))
    for i, note in enumerate([55,62,64,67,62,69,67,64,55,62,67,69,64,62,59,62]):
        start = int((i*4+0.2)*RATE)
        length = min(n-start, int(RATE*3.8))
        t = np.arange(length)/RATE
        frequency = 440*2**((note-69)/12)
        envelope = (1-np.exp(-t*7))*np.exp(-t*1.1)
        sample = sum(np.sin(2*np.pi*frequency*k*t)*np.exp(-t*k*.35)/k**2 for k in (1,2,3))*envelope*.065
        music[start:start+length,0] += sample*(.8 if i%2 else 1)
        music[start:start+length,1] += sample*(1 if i%2 else .8)
    ogg('reflections.ogg',music)
    from field_audio import bake
    bake(ogg, RATE, band_noise)
    print('Original audio generated:', stereo.shape, 'peak', float(np.max(np.abs(stereo))))

if __name__ == '__main__':
    main()

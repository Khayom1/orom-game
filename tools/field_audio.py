"""Original offline effects for the lake, porch and rooms. No network input."""
import numpy as np


def bake(ogg, rate, band_noise):
    rng = np.random.default_rng(48149)
    pi2 = np.pi * 2

    def seconds(s):
        return np.arange(round(rate*s)) / rate

    def env(t, slope, attack=160, delay=0):
        x = np.maximum(0, t-delay)
        return (1 - np.exp(-x*attack)) * np.exp(-x*slope)

    def tone(t, hz):
        return np.sin(pi2*t*hz)

    def bounded(name, samples, level=0.57):
        result = np.tanh(samples)
        result = level * result / max(0.001, np.max(np.abs(result)))
        ogg('foley/' + name + '.ogg', result)

    for i in range(3):
        t = seconds(0.45)
        thump = tone(t, 77+i*9) * env(t, 33, 255)
        shuffle = band_noise(len(t), 270, 3300) * (env(t, 23) + 0.59*env(t, 18, 82, 0.09))
        bounded(f'sand_{i}', 0.48*thump + shuffle*0.26 + 0.19*band_noise(len(t), 80, 490)*env(t, 19))
        tap = sum(tone(t, f+i*2)*a*env(t, d, 490) for f, d, a in [(105, 12, 0.38), (191, 20, 0.28), (358, 31, 0.13), (650, 39, 0.06)])
        bounded(f'wood_{i}', tap + 0.21 * band_noise(len(t), 400, 2900)*env(t, 38, 250))
        scatter = thump * 0.45 + shuffle * 0.16
        for _ in range(19):
            delay = rng.uniform(0, 0.18)
            scatter += tone(t, rng.uniform(580, 4200))*env(t, 100, 680, delay)*rng.uniform(0.06, 0.19)
        bounded(f'gravel_{i}', scatter)
    t = seconds(0.96)
    slide = (band_noise(len(t), 215, 1450)*0.13 + band_noise(len(t), 50, 140)*0.11)
    slide *= np.maximum(0.0, np.sin(np.pi*t/0.63))**2 * (0.75+0.25*tone(t, 23))
    click = band_noise(len(t), 725, 4900) * 0.17 + tone(t, 824) * 0.10
    solid = tone(t, 138)*0.26 + tone(t, 73)*0.21 + band_noise(len(t), 95, 610)*0.10
    bounded('slide', slide + click * env(t, 67, 930) + solid*env(t, 23, 198, 0.58))
    bounded('latch', slide*0.58 + (solid+click*0.5)*env(t, 27, 378, 0.55) + click*env(t, 53, 780, 0.62))

    duration = 16
    t = seconds(duration)
    rain = []
    leaves = []
    for side in range(2):
        bed = band_noise(len(t), 130, 7100) * 0.082 + band_noise(len(t), 2100, 7600)*0.053
        drips = np.zeros_like(t)
        for _ in range(900):
            start = int(rng.uniform(0.03, duration-0.081)*rate)
            x = seconds(0.06)
            pitch = rng.uniform(520, 5600)
            drip = tone(x, pitch*(1.0+x*8)) * env(x, rng.uniform(80, 220), 1320)
            drips[start:start+len(x)] += drip*rng.uniform(0.02, 0.17)
        rain.append(bed + drips)
        gust = 0.27 + 0.4*tone(t, 3/duration)**4 + 0.15*tone(t+side, 7/duration)
        leaves.append(band_noise(len(t), 520, 6800)*gust*0.14*(0.7+0.22*tone(t, 61/duration)))
    bounded('rain', np.column_stack(rain))
    bounded('leaves', np.column_stack(leaves))
    insects = band_noise(len(t), 120, 900)*0.009
    for repeat in range(22):
        start = int(rng.uniform(0, duration-0.95)*rate)
        hz = rng.uniform(3620, 4580)
        x = seconds(0.91)
        call = tone(x, hz + 28 * tone(x, 3)) * (0.5 + 0.5*tone(x, rng.uniform(16,23)))**3
        insects[start:start+len(x)] += call * np.sin(np.pi * x / 0.91)**3 * rng.uniform(0.038, 0.12)
    bounded('night', insects, 0.34)
    quiet = band_noise(len(t), 58, 260)*0.022
    for i in range(duration):
        start = int(rate*(i+0.19))
        x = seconds(0.12)
        quiet[start:start+len(x)] += (tone(x, 942 if i%2 else 1078) + tone(x, 1328))*env(x, 62, 612)*0.065
    bounded('room', quiet, 0.24)

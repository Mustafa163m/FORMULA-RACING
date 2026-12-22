"""Generates the engine, tyre and effect sounds (original, no samples)."""
import os
import sys
import wave

import numpy as np

RATE = 44100
OUT = sys.argv[1]
rng = np.random.default_rng(3)


def save(name, data, peak=0.8):
    data = data / (np.max(np.abs(data)) + 1e-9) * peak
    with wave.open(os.path.join(OUT, name + '.wav'), 'wb') as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(RATE)
        f.writeframes((data * 32767).astype('<i2').tobytes())


def noise(n, low, high):
    """Band-limited noise that loops without a seam."""
    freqs = np.fft.rfftfreq(n, 1 / RATE)
    band = 1 / (1 + (low / (freqs + 1)) ** 4) / (1 + (freqs / high) ** 4)
    spectrum = band * np.exp(1j * rng.uniform(0, 2 * np.pi, len(freqs)))
    out = np.fft.irfft(spectrum, n)
    return out / np.std(out)


def engine(rpm):
    n = RATE * 2
    t = np.arange(n) / RATE
    # snap the crank frequency so that the loop is seamless
    crank = round(rpm / 60 * 2) / 2
    wave_sum = np.zeros(n)
    # turbo V6: three firings per turn, plus weaker half orders for the rasp
    for half in range(1, 49):
        order = half / 2
        f = crank * order
        if f > 9000:
            break
        gain = 1.0 / (order ** 0.75)
        if order % 3 == 0:
            gain *= 3.2
        elif order % 1.5 == 0:
            gain *= 1.3
        else:
            gain *= 0.35
        # exhaust resonances
        gain *= 0.35 + np.exp(-((f - 650) / 450) ** 2) + 0.8 * np.exp(-((f - 2100) / 900) ** 2)
        wobble = 1 + 0.12 * np.sin(2 * np.pi * (round(rng.uniform(2, 14))) * t + rng.uniform(0, 6))
        wave_sum += gain * wobble * np.sin(2 * np.pi * f * t + rng.uniform(0, 2 * np.pi))
    wave_sum /= np.std(wave_sum)
    pulse = 0.5 + 0.5 * np.maximum(np.sin(2 * np.pi * crank * 3 * t), 0) ** 2
    breath = noise(n, 200, 3500) * pulse
    whine = np.sin(2 * np.pi * round(crank * 17.3) * t) * (rpm / 12500) ** 2
    mix = wave_sum + 0.45 * breath + 0.12 * whine
    return np.tanh(mix * 0.9)


os.makedirs(OUT, exist_ok=True)
for rpm in (4500, 6500, 9000, 11500):
    save('engine_%d' % rpm, engine(rpm), 0.75)

n = RATE * 2
t = np.arange(n) / RATE
squeal = sum(np.sin(2 * np.pi * f * t + 3 * np.sin(2 * np.pi * 7 * t + f)) for f in (910, 1180, 1460))
save('tyres', squeal * 0.35 + noise(n, 700, 2600), 0.6)
save('wind', noise(n, 40, 700) * (1 + 0.25 * np.sin(2 * np.pi * 1.5 * t)), 0.6)
grit = noise(n, 60, 500)
for at in rng.integers(0, n - 400, 260):
    grit[at:at + 400] += rng.uniform(2, 6) * rng.standard_normal(400) * np.exp(-np.arange(400) / 60)
save('gravel', grit, 0.7)

n = int(RATE * 0.8)
t = np.arange(n) / RATE
crash = noise(n, 80, 4000) * np.exp(-t * 9) + 5 * np.sin(2 * np.pi * 62 * t) * np.exp(-t * 11)
save('crash', crash, 0.9)
for name, freq, length in (('beep', 620, 0.22), ('go', 1240, 0.6)):
    t = np.arange(int(RATE * length)) / RATE
    envelope = np.minimum(1, t * 200) * np.minimum(1, (length - t) * 40)
    save(name, (np.sin(2 * np.pi * freq * t) + 0.3 * np.sin(4 * np.pi * freq * t)) * envelope, 0.6)
print('sounds written to', OUT)

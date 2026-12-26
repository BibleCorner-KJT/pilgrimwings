#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
# SPDX-License-Identifier: GPL-2.0-or-later
"""Makes every sound of the games from numbers alone; no recording is used.
Needs numpy. Writes assets/sound/*.wav, 16 bit, one channel."""
import pathlib, wave
import numpy as np

out = pathlib.Path(__file__).resolve().parent.parent / 'assets' / 'sound'
out.mkdir(parents=True, exist_ok=True)
R = np.random.default_rng(27)
LOW, HIGH = 22050, 44100


def save(name, x, rate, peak=None, rms=None):
    x = x * (10 ** (rms / 20) / np.sqrt((x ** 2).mean()) if rms is not None else 10 ** (peak / 20) / np.abs(x).max())
    if np.abs(x).max() > .7:                      # round off rare peaks softly
        x = np.where(np.abs(x) > .6, np.sign(x) * (.6 + .35 * np.tanh((np.abs(x) - .6) / .35)), x)
    with wave.open(str(out / f'{name}.wav'), 'wb') as w:
        w.setparams((1, 2, rate, 0, 'NONE', ''))
        w.writeframes((np.clip(x, -1, 1) * 32767).astype('<i2').tobytes())


def hiss(n, rate, lo, hi, tilt=0.0):
    """Noise between two pitches that joins its own beginning without a seam."""
    f = np.fft.rfftfreq(n, 1 / rate)
    a = 1 / (1 + (lo / np.maximum(f, 1)) ** 4) / (1 + (f / hi) ** 4) * np.maximum(f, 20) ** -tilt
    a[0] = 0
    x = np.fft.irfft(a * np.exp(2j * np.pi * R.random(len(f))), n)
    return x / x.std()


def swell(n, turns, low, sharp=1.0):
    """A rise and fall that also joins its own beginning."""
    t = np.arange(n) / n * 2 * np.pi
    s = sum(w * np.sin(k * t + p) for k, w, p in turns)
    s = (s - s.min()) / (s.max() - s.min())
    return low + (1 - low) * s ** sharp


def t(sec, rate=HIGH):
    return np.arange(int(sec * rate)) / rate


def ring(sec, parts, rate=HIGH, soft=.002):
    """A struck body: (pitch, strength, seconds until it is quiet)."""
    x = t(sec, rate)
    y = sum(a * np.sin(2 * np.pi * f * x + R.random() * .6) * np.exp(-6.9 * x / d) for f, a, d in parts)
    return y * np.minimum(1, x / soft)


def click(sec, lo, hi, quiet, rate=HIGH):
    n = int(sec * rate)
    x = t(sec, rate)[:n]
    return hiss(max(n, 2048), rate, lo, hi)[:n] * np.exp(-6.9 * x / quiet) * np.minimum(1, x / .0006)


def fade(x, rate, end=.02):
    k = int(end * rate)
    x[-k:] *= np.linspace(1, 0, k)
    return x


def put(x, y, at):
    n = min(len(y), len(x) - at)
    x[at:at + n] += y[:n]


# The sea: a deep body that breathes, and foam that comes with each wave.
n = LOW * 12
# A phone's small speaker gives little below 400 Hz, so each deep sound also has a middle.
sea = hiss(n, LOW, 90, 700, .3) * swell(n, [(2, 1, 0), (3, .6, 1.1), (5, .3, 2)], .45)
sea += .9 * hiss(n, LOW, 600, 3200, .4) * swell(n, [(2, 1, -.5), (3, .7, .6), (7, .25, 1)], .08, 2.2)
save('sea', sea, LOW, rms=-23)

# Wind: three voices that take turns.
n = LOW * 10
wind = sum(w * hiss(n, LOW, f * .8, f * 1.25) * swell(n, tn, .12, 1.6) for f, w, tn in [
    (300, .8, [(1, 1, 0), (3, .4, 1)]), (520, .8, [(1, 1, 2.1), (4, .4, 0)]), (880, .45, [(2, 1, 4), (5, .5, 2)])])
save('wind', wind + .35 * hiss(n, LOW, 80, 300, .4), LOW, rms=-23)

# Rain on the deck: a soft curtain and single drops.
n = LOW * 8
rain = hiss(n, LOW, 900, 6500, .35)
drops = np.zeros(n + LOW)
for _ in range(900):
    f = R.uniform(1200, 4200)
    d = ring(.03, [(f, 1, .018)], LOW, .0008) * R.uniform(.3, 1.6)
    put(drops, d, R.integers(0, n))
drops[:LOW] += drops[n:]
save('rain', rain + drops[:n], LOW, rms=-25)

# Thunder: a tear, then rolling that dies away.
n = int(LOW * 5.2)
x = t(5.2, LOW)[:n]
roll = .75 * hiss(n, LOW, 40, 150, .4) + .75 * hiss(n, LOW, 180, 750, .5)
env = np.zeros(n)
for at, a, d in [(0, .7, 1.2), (.22, 1, 1.7), (.9, .7, 1.6), (1.6, .5, 1.9), (2.5, .32, 2.2)]:
    s = x - at
    env += np.where(s > 0, a * np.minimum(1, s / .05) * np.exp(-3.4 * np.maximum(s, 0) / d), 0)
crack = hiss(n, LOW, 300, 2400, .6) * np.exp(-9 * x) * (.6 + .4 * np.sign(np.sin(2 * np.pi * 23 * x + 3 * np.sin(17 * x)))) * np.minimum(1, x / .01)
save('thunder', fade(roll * env + .5 * crack, LOW, .5), LOW, peak=-3)

# Wood that creaks: it sticks and slips, and the planks answer.
sec = 1.5
n = int(sec * LOW)
x = t(sec, LOW)[:n]
pace = 46 + 34 * np.sin(np.pi * x / sec) + 5 * np.sin(2 * np.pi * 3.1 * x)
phase = np.cumsum(pace) / LOW
hits = np.flatnonzero(np.diff(np.floor(phase)) > 0)
creak = np.zeros(n)
for h in hits:
    b = ring(.05, [(310 * R.uniform(.97, 1.03), 1, .04), (690, .6, .03), (1240, .35, .02), (2100, .12, .012)], LOW, .0012)
    put(creak, b * R.uniform(.5, 1), h)
creak *= np.sin(np.pi * x / sec) ** 1.4 * (.7 + .3 * np.sin(2 * np.pi * 1.7 * x + 1))
save('creak', fade(creak, LOW), LOW, peak=-9)

# The hull meets a rock.
hit = ring(.7, [(84, .8, .6), (152, .8, .4), (290, .7, .26), (520, .5, .16), (870, .25, .09)], LOW, .003)
hit += .5 * click(.7, 150, 1500, .16, LOW)
save('hit', fade(hit, LOW), LOW, peak=-4)

# Something falls into the water, or a dolphin leaps.
sec = .9
sp = click(sec, 500, 5200, .5, LOW) * np.minimum(1, t(sec, LOW) / .02)
for _ in range(16):
    f, at = R.uniform(420, 1300), R.uniform(.08, .6)
    y = t(.06, LOW)
    put(sp, .7 * np.sin(2 * np.pi * (f * y + 3500 * y * y)) * np.exp(-60 * y) * np.minimum(1, y / .003), int(at * LOW))
save('splash', fade(sp, LOW), LOW, peak=-9)


def bell(f, sec=3.2, a=1.0):
    return a * ring(sec, [(f * k, w, d * sec) for k, w, d in [(.5, .35, 1), (1, 1, .85), (1.19, .4, .6), (1.5, .3, .5), (2, .55, .45), (2.66, .2, .28), (3.01, .16, .2), (4.1, .07, .12)]], HIGH, .004)


def harp(f, sec=1.6, a=1.0):
    return a * ring(sec, [(f * k, w, sec * d) for k, w, d in [(1, 1, .9), (2, .42, .55), (3, .2, .35), (4, .08, .22), (5, .04, .15)]], HIGH, .003)


# The bell of the harbour, struck twice.
x = np.zeros(int(HIGH * 4.2))
put(x, bell(392), 0)
put(x, bell(392, 3.1, .75), int(.95 * HIGH))
save('bell', fade(x, HIGH, .3), HIGH, peak=-7)

# A basket of bread is taken aboard: two warm notes.
x = np.zeros(int(HIGH * 1.1))
put(x, harp(587.3, .9), 0)
put(x, harp(880, .9), int(.09 * HIGH))
save('bread', fade(x, HIGH, .1), HIGH, peak=-9)

# A small stone is set into the mortar.
st = ring(.09, [(2350, 1, .03), (3710, .6, .022), (5480, .3, .014), (430, .5, .035)], HIGH, .0006) + .5 * click(.09, 1500, 9000, .012)
save('stone', fade(st, HIGH, .01), HIGH, peak=-11)

# All stones of one colour are laid.
x = np.zeros(int(HIGH * 1.3))
for i, f in enumerate((659.3, 987.8)):
    put(x, harp(f, 1.1, .9), int(i * .1 * HIGH))
save('colour', fade(x, HIGH, .1), HIGH, peak=-11)

# A whole picture, a whole card, a game that is won.
x = np.zeros(int(HIGH * 3.4))
for i, f in enumerate((392, 493.9, 587.3, 784, 987.8, 1174.7)):
    put(x, harp(f, 2.2, .8), int(i * .13 * HIGH))
put(x, bell(784, 2.4, .35), int(.82 * HIGH))
save('finish', fade(x, HIGH, .3), HIGH, peak=-7)

# A light tick.
tk = ring(.07, [(1480, 1, .03), (2960, .35, .018), (740, .35, .03)], HIGH, .001)
save('tick', fade(tk, HIGH, .01), HIGH, peak=-12)

# A wooden piece is set down on the board; and one that is knocked away.
def wood(k=1.0, a=1.0):
    return a * (ring(.2, [(225 * k, .9, .11), (468 * k, 1, .075), (1015 * k, .55, .045), (1720 * k, .28, .028), (2650 * k, .12, .016)], HIGH, .0008) + .35 * click(.2, 700, 5200, .016))
save('move', fade(wood(), HIGH), HIGH, peak=-9)
x = np.zeros(int(HIGH * .42))
put(x, wood(1.32, .75), 0)
put(x, wood(.93), int(.085 * HIGH))
put(x, wood(1.5, .22), int(.19 * HIGH))
save('take', fade(x, HIGH), HIGH, peak=-7)

# Control Tower. The hum of engines high above.
n = LOW * 8
x = np.arange(n) / LOW
jet = hiss(n, LOW, 220, 900, .3) * swell(n, [(1, 1, 0), (3, .4, 1)], .7) + .5 * hiss(n, LOW, 900, 3000, .5)
for f in (412, 618.25, 1236.5):                 # whole turns in 8 s, so no seam
    jet += .16 * np.sin(2 * np.pi * round(f * 8) / 8 * x) * swell(n, [(2, 1, f), (5, .5, 1)], .5)
save('jet', jet, LOW, rms=-26)

# A helicopter: eleven beats a second.
n = LOW * 4
x = np.arange(n) / LOW
beat = (x * 11) % 1
rotor = hiss(n, LOW, 200, 1300, .3) * np.exp(-7 * beat) * np.minimum(1, beat / .03) + .18 * hiss(n, LOW, 400, 2200, .4)
save('rotor', rotor, LOW, rms=-26)

# Tyres touch the ground.
sec = .55
x = t(sec, LOW)
f = 1500 - 420 * x / sec + 60 * np.sin(2 * np.pi * 31 * x)
ph = 2 * np.pi * np.cumsum(f) / LOW
ty = (np.sin(ph) + .5 * np.sin(2.01 * ph) + .3 * np.sin(3.02 * ph)) * np.exp(-9 * x) * np.minimum(1, x / .006)
save('tyre', fade(ty + 1.1 * click(sec, 500, 3200, .4, LOW), LOW, .05), LOW, peak=-11)

# The radio says that somebody comes in; and two planes are too close.
x = np.zeros(int(HIGH * .42))
put(x, harp(740, .3, .8), 0)
put(x, harp(987.8, .3, .8), int(.1 * HIGH))
save('call', fade(x, HIGH, .05), HIGH, peak=-15)
x = np.zeros(int(HIGH * .75))
for i, f in enumerate((880, 698.5, 880, 698.5)):
    put(x, ring(.17, [(f, 1, .3), (2 * f, .3, .2)], HIGH, .008), int(i * .17 * HIGH))
save('alarm', fade(x, HIGH, .05), HIGH, peak=-11)
print(sum(f.stat().st_size for f in out.glob('*.wav')) // 1024, 'kB')

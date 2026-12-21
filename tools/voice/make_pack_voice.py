#!/usr/bin/env python3
"""Makes the raptor pack's voice: every growl, snarl, bark, chirp and the rest, as .wav
files in assets/voice/.

Nothing here is a recording. Each sound is built the way a throat makes one: a train of
pulses (the "cords") with a little unsteadiness, shaped by a few resonances (the mouth
and throat), with breath noise on top. To change a sound, change its numbers below and
run this again; to replace one with a recording, drop a .wav of the same name into
assets/voice/ (and do not run this over it).

    python3 tools/voice/make_pack_voice.py [output folder]

Needs numpy and scipy. The game loads whatever is in the folder (scripts/pack/pack_voice.gd).
"""
import os
import sys
import wave

import numpy as np
from scipy import signal

SR = 44100


def curve(points, seconds):
    """A line through (time 0..1, value) points, one value per sample."""
    n = int(seconds * SR)
    t = np.linspace(0.0, 1.0, n)
    xs = [p[0] for p in points]
    ys = [p[1] for p in points]
    return np.interp(t, xs, ys)


def smooth_noise(n, rate_hz, rng):
    """Noise that wanders at about rate_hz, between -1 and 1."""
    step = max(int(SR / rate_hz), 1)
    knots = rng.uniform(-1.0, 1.0, n // step + 3)
    x = np.arange(n) / step
    i = x.astype(int)
    f = x - i
    f = f * f * (3.0 - 2.0 * f)
    return knots[i] * (1.0 - f) + knots[i + 1] * f


def pulses(f0, rng, jitter=0.03, shimmer=0.1, open_part=0.55, sub=0.0):
    """The cords: one pulse per cycle of the pitch curve f0 (Hz per sample).
    jitter: how unsteady the timing; shimmer: how unsteady the strength; open_part: how
    much of each cycle the pulse fills (less = buzzier); sub: how much weaker every other
    pulse is (a rougher, lower-sounding voice)."""
    n = len(f0)
    out = np.zeros(n + 8)
    pos = 0.0
    k = 0
    while pos < n - 1:
        period = SR / max(f0[int(pos)], 20.0) * (1.0 + jitter * rng.standard_normal())
        period = max(period, 8.0)
        amp = max(1.0 + shimmer * rng.standard_normal(), 0.1)
        if k % 2 == 1:
            amp *= 1.0 - sub
        length = int(period * open_part)
        rise = max(int(length * 0.66), 2)
        fall = max(length - rise, 2)
        shape = np.concatenate([
            0.5 * (1.0 - np.cos(np.pi * np.arange(rise) / rise)),
            np.cos(0.5 * np.pi * np.arange(fall) / fall),
        ])
        a = int(pos)
        b = min(a + len(shape), n)
        out[a:b] += amp * shape[: b - a]
        pos += period
        k += 1
    # What leaves the mouth is the change in flow, which is what makes it bright.
    return np.diff(out[: n + 1])


def tones(f0, rng, harmonics=(1.0, 0.35, 0.12), wobble=0.0):
    """A whistled voice: the pitch curve and a few overtones, for chirps."""
    phase = 2.0 * np.pi * np.cumsum(f0 * (1.0 + wobble * smooth_noise(len(f0), 60.0, rng))) / SR
    out = np.zeros(len(f0))
    for i, a in enumerate(harmonics):
        out += a * np.sin(phase * (i + 1))
    return out


def resonances(x, peaks):
    """The mouth and throat: peaks is a list of (Hz, sharpness, strength)."""
    out = np.zeros(len(x))
    for hz, q, gain in peaks:
        b, a = signal.iirpeak(min(hz, SR * 0.45), q, fs=SR)
        out += gain * signal.lfilter(b, a, x)
    return out


def moving(x, peaks_from, peaks_to, shape=1.0):
    """Resonances that move from one set to another over the sound (a mouth opening)."""
    t = np.linspace(0.0, 1.0, len(x)) ** shape
    return resonances(x, peaks_from) * (1.0 - t) + resonances(x, peaks_to) * t


def band(x, low, high, order=2):
    sos = signal.butter(order, [low, min(high, SR * 0.45)], btype="band", fs=SR, output="sos")
    return signal.sosfilt(sos, x)


def breath(n, low, high, rng):
    return band(rng.standard_normal(n), low, high)


def with_air(voice, air, amount):
    """The voice with breath in it: `amount` is how loud the breath is next to the voice
    (both are levelled first, whatever they came in at)."""
    def level(x):
        return x / (np.sqrt(np.mean(x * x)) + 1e-9)
    return level(voice) + amount * level(air)


def darker(x, hz):
    """Roll the top off above hz, as a closed mouth does."""
    sos = signal.butter(1, hz, btype="low", fs=SR, output="sos")
    return signal.sosfilt(sos, x)


def rattle(n, hz, depth, rng, unsteady=0.15):
    """A flutter in loudness, like the catch in a growl. 1 at its loudest."""
    rate = hz * (1.0 + unsteady * smooth_noise(n, 3.0, rng))
    phase = 2.0 * np.pi * np.cumsum(rate) / SR
    saw = 0.5 * (1.0 + np.cos(phase))
    return 1.0 - depth * saw ** 1.5


def grit(x, drive):
    """Push it into a soft limit: the harshness of a voice at full force."""
    x = x / (np.max(np.abs(x)) + 1e-9)
    return np.tanh(x * drive) / np.tanh(drive)


def finish(x, peak=0.89):
    sos = signal.butter(2, 55.0, btype="high", fs=SR, output="sos")
    x = signal.sosfilt(sos, x)
    fade = int(0.004 * SR)
    x[:fade] *= np.linspace(0.0, 1.0, fade)
    x[-fade:] *= np.linspace(1.0, 0.0, fade)
    return x / (np.max(np.abs(x)) + 1e-9) * peak


def gap(seconds):
    return np.zeros(int(seconds * SR))


# ------------------------------------------------------------------------------ the sounds

def growl(rng, seconds, pitch=1.0):
    """Low, long and held in the throat: the sound of a raptor that is not pleased."""
    n = int(seconds * SR)
    f0 = curve([(0, 56), (0.25, 66), (0.7, 61), (1, 50)], seconds) * pitch
    f0 = f0 * (1.0 + 0.05 * smooth_noise(n, 2.5, rng))
    voice = pulses(f0, rng, jitter=0.06, shimmer=0.25, open_part=0.42, sub=0.35)
    catch = rattle(n, 27.0 * pitch, 0.6, rng)
    air = breath(n, 250.0, 2600.0, rng)
    x = with_air(voice, air, 0.1) * catch
    x = resonances(x, [(300, 4, 1.0), (760, 6, 1.0), (1450, 7, 0.7), (2700, 8, 0.3)])
    x = darker(grit(x, 2.0), 1800.0)
    swell = curve([(0, 0), (0.14, 0.75), (0.45, 1.0), (0.8, 0.8), (1, 0)], seconds)
    return finish(x * swell)


def snarl(rng, seconds, pitch=1.0):
    """Short and open-mouthed: a growl thrown at somebody."""
    n = int(seconds * SR)
    f0 = curve([(0, 92), (0.3, 150), (1, 104)], seconds) * pitch
    voice = pulses(f0, rng, jitter=0.08, shimmer=0.3, open_part=0.4, sub=0.5)
    catch = rattle(n, 43.0, 0.6, rng, 0.25)
    air = breath(n, 900.0, 5200.0, rng)
    x = with_air(voice, air, 0.22) * catch
    x = moving(x, [(420, 5, 0.8), (1100, 6, 1.0), (2300, 6, 0.8), (3600, 7, 0.35)],
               [(560, 5, 0.7), (1400, 6, 1.0), (2700, 6, 0.9), (3900, 7, 0.45)], 0.6)
    x = darker(grit(x, 3.0), 5000.0)
    loud = curve([(0, 0), (0.08, 1.0), (0.45, 0.85), (1, 0)], seconds)
    return finish(x * loud)


def snap(rng, pitch=1.0):
    """Jaws coming together on nothing: a hard clack with a knock under it."""
    n = int(0.09 * SR)
    t = np.arange(n) / SR
    click = band(rng.standard_normal(n), 1500.0, 5500.0) * np.exp(-t / 0.004)
    tock = np.sin(2.0 * np.pi * 720.0 * pitch * t) * np.exp(-t / 0.012)
    knock = np.sin(2.0 * np.pi * 190.0 * pitch * t) * np.exp(-t / 0.025)
    return finish(click * 1.0 + tock * 0.7 + knock * 0.22)


def bark(rng, seconds, pitch=1.0):
    """The call: a hoarse cry that rises and falls. Heard across a valley."""
    n = int(seconds * SR)
    f0 = curve([(0, 270), (0.3, 430), (0.6, 400), (1, 290)], seconds) * pitch
    f0 = f0 * (1.0 + 0.03 * np.sin(2.0 * np.pi * 11.0 * np.arange(n) / SR))
    voice = pulses(f0, rng, jitter=0.035, shimmer=0.2, open_part=0.5, sub=0.45)
    air = breath(n, 1200.0, 6000.0, rng) * curve([(0, 1), (0.15, 0.4), (1, 0.5)], seconds)
    x = moving(with_air(voice, air, 0.12), [(700, 5, 0.8), (1500, 7, 1.0), (2900, 8, 0.6)],
               [(900, 5, 0.8), (1850, 7, 1.0), (3200, 8, 0.7)], 0.5)
    x = darker(grit(x, 2.4), 5000.0)
    loud = curve([(0, 0), (0.05, 1.0), (0.55, 0.9), (1, 0)], seconds)
    return finish(x * loud)


def alarm(rng, pitch=1.0):
    """Two sharp barks, close together: something big is about."""
    def one(seconds, top):
        f0 = curve([(0, 480), (0.4, top), (1, 520)], seconds) * pitch
        voice = pulses(f0, rng, jitter=0.03, shimmer=0.15, open_part=0.5, sub=0.4)
        x = resonances(voice, [(1000, 5, 1.0), (2100, 7, 0.8), (3500, 8, 0.4)])
        return darker(grit(x, 2.6), 3000.0) * curve([(0, 0), (0.08, 1.0), (0.6, 0.8), (1, 0)], seconds)
    return finish(np.concatenate([one(0.13, 700), gap(0.085), one(0.15, 760)]))


def chirp(rng, shape, pitch=1.0):
    """The small talk of the pack: a quick throaty note or two, or a rattle of clicks."""
    def note(seconds, a, b, c):
        f0 = curve([(0, a), (0.4, b), (1, c)], seconds) * pitch
        x = tones(f0, rng, harmonics=(1.0, 0.55, 0.3, 0.16, 0.08), wobble=0.015)
        x = x * (1.0 - 0.3 * (0.5 + 0.5 * np.sin(2.0 * np.pi * 90.0 * np.arange(len(x)) / SR)))
        x = with_air(x, breath(len(x), 1500.0, 6000.0, rng), 0.08)
        x = resonances(x, [(1300, 4, 1.0), (2600, 5, 0.6), (3900, 6, 0.2)])
        return x * curve([(0, 0), (0.1, 1.0), (0.5, 0.7), (1, 0)], seconds)

    def clicks(count, rate):
        n = int((count / rate + 0.03) * SR)
        x = np.zeros(n)
        t = np.arange(int(0.02 * SR)) / SR
        at = 0.0
        for i in range(count):
            hz = 1700.0 * pitch * (1.0 + 0.06 * rng.standard_normal())
            one = np.sin(2.0 * np.pi * hz * t) * np.exp(-t / 0.0035) + 0.5 * np.sin(2.0 * np.pi * hz * 0.42 * t) * np.exp(-t / 0.006)
            a0 = int(at * SR)
            x[a0:a0 + len(one)] += one[: n - a0] * (0.6 + 0.4 * i / max(count - 1, 1))
            at += (1.0 / rate) * (1.0 + 0.1 * rng.standard_normal())
        return x

    if shape == "up":
        x = note(0.11, 760, 1350, 1150)
    elif shape == "down":
        x = note(0.13, 1400, 1150, 700)
    elif shape == "double":
        x = np.concatenate([note(0.08, 850, 1300, 1150), gap(0.06), note(0.1, 1200, 1400, 850)])
    else:
        x = clicks(7, 26.0)
    return finish(x, 0.8)


def trill(rng, seconds, pitch=1.0):
    """A soft rolling purr, for a friend."""
    n = int(seconds * SR)
    f0 = curve([(0, 180), (0.5, 215), (1, 235)], seconds) * pitch
    voice = pulses(f0, rng, jitter=0.02, shimmer=0.08, open_part=0.7, sub=0.1)
    roll = rattle(n, 21.0, 0.85, rng, 0.08)
    x = darker(resonances(voice * roll, [(480, 4, 1.0), (1150, 6, 0.5), (2250, 7, 0.14)]), 1500.0)
    loud = curve([(0, 0), (0.15, 0.8), (0.6, 1.0), (1, 0)], seconds)
    return finish(x * loud, 0.75)


def chuff(rng, pitch=1.0):
    """A breath pushed out through the nose: understood."""
    seconds = 0.19
    n = int(seconds * SR)
    air = breath(n, 180.0, 1300.0, rng)
    low = pulses(np.full(n, 82.0 * pitch), rng, jitter=0.05, open_part=0.6)
    x = darker(resonances(with_air(low, air, 1.2), [(350, 3, 1.0), (900, 4, 0.5)]), 1200.0)
    return finish(x * curve([(0, 0), (0.1, 1.0), (0.35, 0.6), (1, 0)], seconds), 0.7)


def yelp(rng, pitch=1.0):
    """Hurt: a high cry cut short."""
    seconds = 0.18
    f0 = curve([(0, 900), (0.2, 1250), (1, 580)], seconds) * pitch
    voice = pulses(f0, rng, jitter=0.03, shimmer=0.15, open_part=0.55, sub=0.3)
    x = resonances(voice, [(1100, 5, 1.0), (2300, 6, 0.7), (3600, 7, 0.3)])
    x = darker(grit(x, 2.2), 3000.0)
    return finish(x * curve([(0, 0), (0.05, 1.0), (0.5, 0.7), (1, 0)], seconds))


def shriek(rng, pitch=1.0):
    """The last sound one of them makes."""
    seconds = 0.75
    n = int(seconds * SR)
    f0 = curve([(0, 1050), (0.15, 1450), (0.6, 1100), (1, 620)], seconds) * pitch
    f0 = f0 * (1.0 + 0.05 * np.sin(2.0 * np.pi * 14.0 * np.arange(n) / SR))
    voice = pulses(f0, rng, jitter=0.05, shimmer=0.25, open_part=0.5, sub=0.5)
    air = breath(n, 1500.0, 7000.0, rng)
    x = resonances(with_air(voice, air, 0.15), [(1200, 5, 1.0), (2500, 6, 0.8), (3800, 7, 0.4)])
    x = darker(grit(x, 3.0), 3200.0)
    return finish(x * curve([(0, 0), (0.04, 1.0), (0.5, 0.8), (1, 0)], seconds))


def hiss(rng, seconds, pitch=1.0):
    """Air through teeth: a warning that costs nothing."""
    n = int(seconds * SR)
    air = rng.standard_normal(n)
    x = moving(air, [(1800 * pitch, 3, 1.0), (3400, 3, 0.8), (5200, 3, 0.4)],
               [(2400 * pitch, 3, 1.0), (4000, 3, 0.9), (6000, 3, 0.4)])
    x = darker(x, 5000.0)
    x = x * rattle(n, 36.0, 0.2, rng, 0.3)
    return finish(x * curve([(0, 0), (0.2, 1.0), (0.55, 0.85), (1, 0)], seconds), 0.6)


def build():
    """Every file the game looks for: name -> samples. Each has its own seed, so adding
    a sound does not change the others."""
    def r(seed):
        return np.random.default_rng(seed)
    out = {}
    out["growl_1"] = growl(r(11), 2.2)
    out["growl_2"] = growl(r(12), 1.8, 1.08)
    out["growl_3"] = growl(r(13), 2.6, 0.93)
    out["snarl_1"] = snarl(r(21), 0.42)
    out["snarl_2"] = snarl(r(22), 0.34, 1.1)
    out["snarl_3"] = snarl(r(23), 0.5, 0.92)
    out["snap_1"] = snap(r(31))
    out["snap_2"] = snap(r(32), 1.12)
    out["bark_1"] = bark(r(41), 0.5)
    out["bark_2"] = bark(r(42), 0.38, 1.1)
    out["bark_3"] = bark(r(43), 0.62, 0.93)
    out["alarm_1"] = alarm(r(51))
    out["alarm_2"] = alarm(r(52), 1.08)
    out["chirp_1"] = chirp(r(61), "up")
    out["chirp_2"] = chirp(r(62), "down")
    out["chirp_3"] = chirp(r(63), "double")
    out["chirp_4"] = chirp(r(64), "chitter")
    out["trill_1"] = trill(r(71), 0.8)
    out["trill_2"] = trill(r(72), 0.62, 1.07)
    out["chuff_1"] = chuff(r(81))
    out["chuff_2"] = chuff(r(82), 1.1)
    out["yelp_1"] = yelp(r(91))
    out["yelp_2"] = yelp(r(92), 1.1)
    out["shriek_1"] = shriek(r(101))
    out["hiss_1"] = hiss(r(111), 0.8)
    out["hiss_2"] = hiss(r(112), 0.6, 1.1)
    return out


def main():
    folder = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(__file__), "..", "..", "assets", "voice")
    os.makedirs(folder, exist_ok=True)
    for name, x in build().items():
        data = (np.clip(x, -1.0, 1.0) * 32767.0).astype("<i2")
        with wave.open(os.path.join(folder, name + ".wav"), "wb") as f:
            f.setnchannels(1)
            f.setsampwidth(2)
            f.setframerate(SR)
            f.writeframes(data.tobytes())
        # Where its energy is, as a check that nothing came out as a buzz or a hiss by mistake.
        power = np.abs(np.fft.rfft(x)) ** 2
        freqs = np.fft.rfftfreq(len(x), 1.0 / SR)
        total = np.sum(power) + 1e-12
        shares = [100.0 * np.sum(power[(freqs >= lo) & (freqs < hi)]) / total for lo, hi in [(0, 400), (400, 1200), (1200, 3000), (3000, SR)]]
        rms = float(np.sqrt(np.mean(x * x)))
        print("%-10s %5.2f s  rms %.3f  energy below 400 Hz %3.0f%%, to 1.2 kHz %3.0f%%, to 3 kHz %3.0f%%, above %3.0f%%" % (
            name, len(x) / SR, rms, shares[0], shares[1], shares[2], shares[3]))


if __name__ == "__main__":
    main()

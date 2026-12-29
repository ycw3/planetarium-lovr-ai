#!/usr/bin/env python3
"""Generate data/sounds/*.ogg: night sounds, synthesized from scratch so that they are free to use.

Usage: pip install numpy scipy soundfile && python3 tools/build_sounds.py

All but the owl loop without a seam: everything is made in a circular buffer.
"""
import pathlib

import numpy as np
import soundfile

RATE = 32000
OUT = pathlib.Path(__file__).resolve().parent.parent / "data/sounds"


def noise(rng, seconds, shape):
    """Looping noise. `shape` gives the strength of each frequency in Hz."""
    n = int(seconds * RATE)
    spectrum = np.fft.rfft(rng.normal(size=n)) * shape(np.fft.rfftfreq(n, 1 / RATE))
    sound = np.fft.irfft(spectrum, n)
    return sound / np.abs(sound).max()


def slow(rng, seconds, period, low, high):
    """Looping random variation between low and high, changing over about `period` seconds."""
    wave = noise(rng, seconds, lambda f: np.exp(-(f * period) ** 2) * (f > 0))
    return low + (high - low) * (wave - wave.min()) / (wave.max() - wave.min())


def cricket(rng, seconds, pitch, rate, pulses):
    """A field cricket: short chirps, each a few pulses of an almost pure tone."""
    n = int(seconds * RATE)
    sound = np.zeros(n)
    count = round(seconds * rate)  # a whole number of chirps fits the loop
    for i in range(count):
        if rng.random() < .06:  # misses one now and then
            continue
        start = (i + rng.normal(0, .025)) / count * seconds
        level = rng.uniform(.8, 1)
        for p in range(pulses):
            length = .017
            t = np.arange(int(length * RATE)) / RATE
            envelope = np.sin(np.pi * t / length) ** 1.5 * (.6 + .4 * p / max(pulses - 1, 1))
            tone = np.sin(2 * np.pi * (pitch * t - 900 * t**2)) + .12 * np.sin(4 * np.pi * pitch * t)
            index = (int((start + p * .034) * RATE) + np.arange(len(t))) % n
            sound[index] += level * envelope * tone
    return sound


def owl():
    """A great horned owl: five deep hoots, the second and third short and close together."""
    sound = np.zeros(int(4.2 * RATE))
    for start, length, pitch, level in ((.1, .42, 292, .8), (.72, .16, 300, .6), (.96, .30, 305, 1), (1.72, .46, 292, .85), (2.62, .50, 288, .8)):
        t = np.arange(int(length * RATE)) / RATE
        envelope = np.minimum(1, np.minimum(t / .05, (length - t) / .12)) ** 1.3
        phase = 2 * np.pi * np.cumsum(pitch * (1 + .03 * np.sin(np.pi * t / length))) / RATE
        hoot = np.sin(phase) + .18 * np.sin(2 * phase) + .05 * np.sin(3 * phase)
        begin = int(start * RATE)
        sound[begin:begin + len(t)] += level * envelope * hoot
    for delay, level in ((.19, .22), (.41, .12), (.66, .06)):  # echo from the trees
        k = int(delay * RATE)
        sound[k:] += level * sound[:-k]
    return sound


def main():
    rng = np.random.default_rng(7)
    seconds = 12
    wind = noise(rng, seconds, lambda f: (f > 40) / (1 + (f / 260) ** 1.6)) * slow(rng, seconds, 2.5, .25, 1)
    leaves = noise(rng, seconds, lambda f: np.exp(-((np.log2(np.maximum(f, 1) / 2600)) / 1.1) ** 2)) * slow(rng, seconds, 1.5, 0, 1) ** 2
    city = noise(rng, seconds, lambda f: (f > 60) / (1 + (f / 200) ** 2)) * slow(rng, seconds, 4, .7, 1)
    sounds = {
        "wind": wind + .16 * leaves,
        "city": city,
        "cricket1": cricket(rng, 10, 4350, 2.1, 3),
        "cricket2": cricket(rng, 11, 4720, 1.7, 4),
        "cricket3": cricket(rng, 9, 4080, 2.5, 3),
        "owl": owl(),
    }
    OUT.mkdir(parents=True, exist_ok=True)
    for name, sound in sounds.items():
        soundfile.write(OUT / f"{name}.ogg", (.7 * sound / np.abs(sound).max()).astype(np.float32), RATE, format="OGG", subtype="VORBIS")
    print(f"{OUT}: {sum(p.stat().st_size for p in OUT.iterdir())} bytes")


if __name__ == "__main__":
    main()

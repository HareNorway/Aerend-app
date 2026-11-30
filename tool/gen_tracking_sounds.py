"""Live Tracking (step plan P9, MSA §9.4, §11.3): the door sound and the globe's bell, generated, not recorded.

    python tool/gen_tracking_sounds.py

writes assets/sounds/tracking_door.wav (sine 880 Hz, then 1318.5 Hz 170 ms later, each fading over 0.9 s, ~1.1 s)
and assets/sounds/tracking_bell.wav (two rings 170 ms apart of 2637 / 3520 / 5274 Hz, fading 0.5 s) — the tones the
design synthesises. WAV, not the plan's .ogg: iOS's player cannot decode Ogg Vorbis (Fjordløpet's sounds are WAV for
the same reason). 22.05 kHz mono keeps each under 50 KB. Needs numpy.
"""
import os
import wave

import numpy as np

RATE = 22050
OUT = os.path.join(os.path.dirname(__file__), '..', 'assets', 'sounds')


def tone(freqs, start, fade, total, amp):
    t = np.arange(int(total * RATE)) / RATE
    out = np.zeros_like(t)
    on = t >= start
    u = t[on] - start
    # A 5 ms attack, then an exponential fade to −60 dB over `fade`.
    env = np.minimum(1.0, u / 0.005) * np.exp(-6.9 * u / fade)
    for f, a in freqs:
        out[on] += a * np.sin(2 * np.pi * f * u) * env
    return out * amp


def write(name, signal):
    signal = np.clip(signal, -1, 1)
    pcm = (signal * 32767 * 0.9).astype('<i2')
    dst = os.path.abspath(os.path.join(OUT, name + '.wav'))
    with wave.open(dst, 'wb') as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(pcm.tobytes())
    print(dst, os.path.getsize(dst), 'bytes')


def main():
    os.makedirs(OUT, exist_ok=True)
    total = 1.1
    door = tone([(880, 1.0)], 0.0, 0.9, total, 0.5) + tone([(1318.5, 1.0)], 0.17, 0.9, total, 0.5)
    write('tracking_door', door)
    bell_parts = [(2637, 1.0), (3520, 0.55), (5274, 0.3)]
    bell = tone(bell_parts, 0.0, 0.5, 0.75, 0.35) + tone(bell_parts, 0.17, 0.5, 0.75, 0.35)
    write('tracking_bell', bell)


if __name__ == '__main__':
    main()

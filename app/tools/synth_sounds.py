"""Synthesizes the game-won, game-lost and achievement sounds. Python stdlib only.
Usage, from app/: python3 tools/synth_sounds.py assets/sounds"""
import math, struct, sys, wave

SR = 22050

def note(buf, freq, start, dur, amp, decay):
    """Soft mallet tone: fundamental plus two quiet partials, 8 ms attack."""
    first = int(start * SR)
    for i in range(int(dur * SR)):
        if first + i >= len(buf):
            break
        t = i / SR
        env = min(1.0, t / 0.008)
        v = (math.sin(2 * math.pi * freq * t) * math.exp(-t / decay)
             + 0.25 * math.sin(2 * math.pi * freq * 2 * t) * math.exp(-t / (decay * 0.5))
             + 0.08 * math.sin(2 * math.pi * freq * 3.01 * t) * math.exp(-t / (decay * 0.25)))
        buf[first + i] += amp * env * v

def save(path, seconds, notes, peak):
    buf = [0.0] * int(seconds * SR)
    for n in notes:
        note(buf, *n)
    top = max(abs(v) for v in buf)
    fade = int(0.08 * SR)
    for i in range(fade):
        buf[-1 - i] *= i / fade
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(b"".join(struct.pack("<h", int(v / top * peak * 32767)) for v in buf))

C5, E5, G5, A4, F4, C6 = 523.25, 659.25, 783.99, 440.0, 349.23, 1046.5
out = sys.argv[1]
# won: rising C major arpeggio
save(out + "/won.wav", 0.90, [(C5, 0.00, 0.6, 0.8, 0.18), (E5, 0.09, 0.6, 0.8, 0.18),
     (G5, 0.18, 0.6, 0.8, 0.20), (C6, 0.28, 0.62, 1.0, 0.24)], 0.40)
# lost: two falling notes, lower and quieter
save(out + "/lost.wav", 0.80, [(A4, 0.00, 0.5, 0.9, 0.18), (F4, 0.22, 0.58, 1.0, 0.24)], 0.32)
# achievement / lex: quick high sparkle
save(out + "/earned.wav", 0.65, [(G5, 0.00, 0.4, 0.8, 0.14), (C6, 0.08, 0.55, 1.0, 0.20)], 0.36)

"""Generates the four UI chime sounds as WAV files, matching the PWA exactly.

The PWA makes these tones live with WebAudio oscillators (vda-mobile/src/utils/i18n.ts:442-483).
Flutter cannot do that directly, so this script renders the same tones into
assets/sounds/*.wav: same waveform, frequencies, exponential ramps, volumes and lengths.

Run from the project root (standard library only):  python tool/generate_chimes.py
"""
import math
import struct
import wave
from pathlib import Path

RATE = 44100
OUT = Path(__file__).resolve().parent.parent / "assets" / "sounds"


def exp_ramp(start, end, t, ramp_end):
    """WebAudio exponentialRampToValueAtTime from time 0 to ramp_end, then hold."""
    if t >= ramp_end:
        return end
    return start * (end / start) ** (t / ramp_end)


def render(name, duration, freq_at, gain_start, gain_end, gain_ramp_end, wave_type="sine"):
    samples, phase = [], 0.0
    for i in range(int(RATE * duration)):
        t = i / RATE
        phase += 2 * math.pi * freq_at(t) / RATE
        if wave_type == "sine":
            value = math.sin(phase)
        else:  # sawtooth, as WebAudio's 'sawtooth' oscillator
            value = 2 * ((phase / (2 * math.pi)) % 1.0) - 1
        samples.append(value * exp_ramp(gain_start, gain_end, t, gain_ramp_end))
    OUT.mkdir(parents=True, exist_ok=True)
    with wave.open(str(OUT / f"{name}.wav"), "wb") as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(RATE)
        f.writeframes(b"".join(struct.pack("<h", int(max(-1, min(1, s)) * 32767)) for s in samples))
    print(f"wrote {name}.wav ({duration * 1000:.0f} ms)")


# 'start': 440 -> 880 Hz over 0.15 s; gain 0.12 -> 0.01 over 0.2 s (i18n.ts:453-459)
render("start", 0.2, lambda t: exp_ramp(440, 880, t, 0.15), 0.12, 0.01, 0.2)
# 'stop': 660 -> 330 Hz over 0.15 s; gain 0.1 -> 0.01 over 0.2 s (i18n.ts:460-466)
render("stop", 0.2, lambda t: exp_ramp(660, 330, t, 0.15), 0.1, 0.01, 0.2)
# 'alert': sawtooth 800 / 600 / 800 Hz steps at 0, 0.1, 0.2 s; gain 0.2 -> 0.01 over 0.4 s (i18n.ts:467-475)
render("alert", 0.4, lambda t: 600 if 0.1 <= t < 0.2 else 800, 0.2, 0.01, 0.4, wave_type="sawtooth")
# 'success' (the default branch): 523.25 -> 659.25 Hz over 0.1 s; gain 0.1 -> 0.01 over 0.25 s (i18n.ts:476-483)
render("success", 0.25, lambda t: exp_ramp(523.25, 659.25, t, 0.1), 0.1, 0.01, 0.25)

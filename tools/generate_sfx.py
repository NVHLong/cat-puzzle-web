#!/usr/bin/env python3
"""
Cat Puzzle Web - Procedural Placeholder SFX Generator (Python stdlib only)
Generates 24 short 16-bit mono 22050Hz .wav files into assets/audio/sfx/.
"""

from __future__ import annotations

import math
import random
import struct
import wave
from pathlib import Path
from typing import Callable, List

SAMPLE_RATE = 22050


def write_wav(path: Path, samples: List[float]) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    with wave.open(str(path), "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(SAMPLE_RATE)
        frames = bytearray()
        for s in samples:
            clamped = max(-1.0, min(1.0, s))
            frames.extend(struct.pack("<h", int(clamped * 30000)))
        wf.writeframes(bytes(frames))


def synth(duration: float, fn: Callable[[float, float], float]) -> List[float]:
    n = max(1, int(SAMPLE_RATE * duration))
    out: List[float] = []
    for i in range(n):
        t = i / SAMPLE_RATE
        u = i / n
        out.append(fn(t, u))
    return out


def env_perc(u: float, attack: float = 0.05) -> float:
    if u < attack:
        return u / max(1e-5, attack)
    return math.pow(max(0.0, 1.0 - (u - attack) / max(1e-5, 1.0 - attack)), 1.8)


def sine_sweep(duration: float, f0: float, f1: float, amp: float = 0.65, attack: float = 0.04) -> List[float]:
    n = max(1, int(SAMPLE_RATE * duration))
    phase = 0.0
    out: List[float] = []
    for i in range(n):
        u = i / n
        f = f0 + (f1 - f0) * u
        phase += 2.0 * math.pi * f / SAMPLE_RATE
        out.append(math.sin(phase) * env_perc(u, attack) * amp)
    return out


def notes_seq(notes: List[tuple[float, float, float]], wave_type: str = "sine") -> List[float]:
    out: List[float] = []
    for freq, dur, amp in notes:
        seg = synth(
            dur,
            lambda t, u, f=freq, a=amp: (
                (math.sin(2.0 * math.pi * f * t) + 0.25 * math.sin(4.0 * math.pi * f * t))
                if wave_type == "bell"
                else (1.0 if math.sin(2.0 * math.pi * f * t) >= 0 else -1.0) * 0.45
                if wave_type == "square"
                else math.sin(2.0 * math.pi * f * t)
            )
            * env_perc(u, 0.06)
            * a,
        )
        out.extend(seg)
    return out


def gen_meow(f_start: float, f_peak: float, f_end: float, dur: float) -> List[float]:
    n = max(1, int(SAMPLE_RATE * dur))
    phase = 0.0
    out: List[float] = []
    for i in range(n):
        u = i / n
        if u < 0.35:
            f = f_start + (f_peak - f_start) * (u / 0.35)
        else:
            f = f_peak + (f_end - f_peak) * ((u - 0.35) / 0.65)
        phase += 2.0 * math.pi * f / SAMPLE_RATE
        # Formant-like harmonics for cute meow timbre
        sig = (
            0.55 * math.sin(phase)
            + 0.30 * math.sin(2.0 * phase)
            + 0.15 * math.sin(3.0 * phase)
        )
        env = math.sin(math.pi * u) ** 0.75
        out.append(sig * env * 0.6)
    return out


def main() -> None:
    random.seed(42)
    out_dir = Path(__file__).resolve().parent.parent / "assets" / "audio" / "sfx"
    out_dir.mkdir(parents=True, exist_ok=True)

    sfx_map = {
        "cat_pickup": sine_sweep(0.11, 320, 620, 0.55),
        "cat_rotate": sine_sweep(0.08, 480, 740, 0.50),
        "cat_drop_ok": notes_seq([(392.0, 0.06, 0.55), (523.25, 0.09, 0.6)], "bell"),
        "cat_drop_bad": sine_sweep(0.16, 260, 140, 0.6),
        "cat_locked": synth(
            0.12,
            lambda t, u: (math.sin(2 * math.pi * 180 * t) + 0.5 * math.sin(2 * math.pi * 270 * t))
            * env_perc(u, 0.02)
            * 0.5,
        ),
        "cat_satisfy": notes_seq([(523.25, 0.07, 0.5), (659.25, 0.07, 0.55), (783.99, 0.12, 0.6)], "bell"),
        "cat_meow_01": gen_meow(560, 860, 520, 0.28),
        "cat_meow_02": gen_meow(640, 960, 610, 0.25),
        "cat_purr": synth(
            0.42,
            lambda t, u: math.sin(2 * math.pi * 110 * t)
            * (0.5 + 0.5 * math.sin(2 * math.pi * 24 * t))
            * math.sin(math.pi * u)
            * 0.45,
        ),
        "booster_hint": notes_seq([(660, 0.08, 0.45), (880, 0.12, 0.5), (1174, 0.16, 0.55)], "bell"),
        "booster_wand": notes_seq([(587, 0.06, 0.5), (784, 0.06, 0.5), (987, 0.07, 0.55), (1318, 0.15, 0.6)], "bell"),
        "booster_catnip": sine_sweep(0.28, 440, 1080, 0.55, 0.08),
        "ui_click": sine_sweep(0.05, 700, 920, 0.45, 0.02),
        "ui_tab": sine_sweep(0.07, 520, 680, 0.42, 0.03),
        "ui_popup_open": notes_seq([(440, 0.06, 0.45), (660, 0.10, 0.5)], "bell"),
        "star_pop": notes_seq([(784, 0.05, 0.55), (1046.5, 0.13, 0.65)], "bell"),
        "victory_jingle": notes_seq(
            [(523.25, 0.10, 0.55), (659.25, 0.10, 0.55), (783.99, 0.10, 0.6), (1046.5, 0.26, 0.68)],
            "bell",
        ),
        "fail_soft": notes_seq([(392.0, 0.14, 0.5), (349.23, 0.14, 0.48), (293.66, 0.24, 0.45)], "sine"),
        "fish_collect": notes_seq([(880, 0.05, 0.45), (1174.66, 0.09, 0.55)], "bell"),
        "gacha_shake": synth(
            0.22,
            lambda t, u: (random.uniform(-1, 1) * 0.25 + math.sin(2 * math.pi * 340 * t) * 0.4)
            * (0.5 + 0.5 * math.sin(2 * math.pi * 18 * t))
            * env_perc(u, 0.04)
            * 0.55,
        ),
        "gacha_pop": sine_sweep(0.14, 280, 980, 0.65, 0.02),
        "gacha_rare": notes_seq([(587, 0.08, 0.55), (880, 0.10, 0.6), (1174, 0.20, 0.65)], "bell"),
        "gacha_epic": notes_seq(
            [(523, 0.08, 0.55), (659, 0.08, 0.55), (784, 0.08, 0.6), (1046, 0.10, 0.65), (1318, 0.24, 0.7)],
            "bell",
        ),
        "fav_heart": notes_seq([(698.46, 0.07, 0.5), (880.0, 0.12, 0.58)], "bell"),
    }

    for name, samples in sfx_map.items():
        write_wav(out_dir / f"{name}.wav", samples)

    print(f"Generated {len(sfx_map)} SFX .wav files in {out_dir}")


if __name__ == "__main__":
    main()

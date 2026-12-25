#!/usr/bin/env python3
"""Prepare SFX clips for WebGL2 (OGG Vorbis 44100 Hz Mono, -q:a 3).

Reads raw SFX files from raw_assets/audio_src/sfx/, trims leading/trailing
silence (-40dB / -42dB), normalizes loudness (I=-16 LUFS, TP=-1.5 dBTP, LRA=11),
and writes assets/audio/sfx/<stem>.ogg.
"""

from __future__ import annotations

import json
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SRC_DIR = ROOT / "raw_assets" / "audio_src" / "sfx"
OUT_DIR = ROOT / "assets" / "audio" / "sfx"
AUDIO_EXTS = {".mp3", ".wav", ".ogg", ".flac", ".m4a"}


def probe_audio(path: Path) -> dict:
    cmd = [
        "ffprobe",
        "-v",
        "error",
        "-show_entries",
        "format=duration,bit_rate:stream=sample_rate,channels,codec_name",
        "-of",
        "json",
        str(path),
    ]
    res = subprocess.run(cmd, capture_output=True, text=True, check=True)
    data = json.loads(res.stdout)
    stream = (data.get("streams") or [{}])[0]
    fmt = data.get("format") or {}
    return {
        "duration": float(fmt.get("duration", 0.0)),
        "bit_rate": int(fmt.get("bit_rate", 0)) if fmt.get("bit_rate") else 0,
        "sample_rate": int(stream.get("sample_rate", 0)) if stream.get("sample_rate") else 0,
        "channels": int(stream.get("channels", 0)) if stream.get("channels") else 0,
        "codec": stream.get("codec_name", ""),
    }


def process_sfx(src: Path, dst: Path) -> dict:
    dst.parent.mkdir(parents=True, exist_ok=True)
    af = (
        "silenceremove=start_periods=1:start_threshold=-40dB:"
        "stop_periods=-1:stop_threshold=-42dB,"
        "loudnorm=I=-16:TP=-1.5:LRA=11"
    )
    cmd = [
        "ffmpeg",
        "-y",
        "-hide_banner",
        "-loglevel",
        "error",
        "-i",
        str(src),
        "-vn",
        "-af",
        af,
        "-c:a",
        "libvorbis",
        "-ar",
        "44100",
        "-ac",
        "1",
        "-q:a",
        "3",
        str(dst),
    ]
    subprocess.run(cmd, check=True)
    info = probe_audio(dst)
    info["size_kb"] = dst.stat().st_size / 1024.0
    return info


def main() -> int:
    if not SRC_DIR.is_dir():
        raise FileNotFoundError(f"SFX source directory not found: {SRC_DIR}")

    sources = sorted(
        p for p in SRC_DIR.iterdir() if p.is_file() and p.suffix.lower() in AUDIO_EXTS
    )
    if not sources:
        raise RuntimeError(f"No audio files found in {SRC_DIR}")

    print(f"[prep_sfx] Source: {SRC_DIR}")
    print(f"[prep_sfx] Output: {OUT_DIR}\n")
    rows = []
    for src in sources:
        src_info = probe_audio(src)
        dst = OUT_DIR / f"{src.stem}.ogg"
        out_info = process_sfx(src, dst)
        rows.append((dst.name, src_info["duration"], out_info))

    print(f"{'File':<28} {'Src(s)':>7} {'Out(s)':>7} {'Size(KB)':>9} {'Rate':>7} {'Ch':>3} {'kbps':>6}")
    print("-" * 74)
    total_kb = 0.0
    for fname, src_dur, info in rows:
        total_kb += info["size_kb"]
        kbps = info["bit_rate"] / 1000.0
        print(
            f"{fname:<28} {src_dur:>7.2f} {info['duration']:>7.2f} "
            f"{info['size_kb']:>9.1f} {info['sample_rate']:>7d} {info['channels']:>3d} {kbps:>6.1f}"
        )
    print("-" * 74)
    print(f"Total SFX ({len(rows)} files): {total_kb:.1f} KB")
    return 0


if __name__ == "__main__":
    sys.exit(main())

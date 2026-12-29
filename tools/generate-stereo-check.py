#!/usr/bin/env python3
"""Generate CrossDesk StereoCheck.wav (48 kHz, 16-bit interleaved stereo).

Produces a clean, click-free ~1.40 s stereo imaging cue:
  - First half:  warm harmonic chime strictly on the Left channel (R = 0)
  - Middle gap:  brief silence separating the channels
  - Second half: ascending warm harmonic chime strictly on the Right channel (L = 0)

Zero external dependencies: pure Python standard library (`wave`, `math`, `struct`).
"""

from __future__ import annotations

import argparse
import math
import struct
import wave
from pathlib import Path

SAMPLE_RATE = 48_000
CHANNELS = 2
SAMPLE_WIDTH = 2  # 16-bit signed PCM
DURATION_SEC = 1.40
TOTAL_FRAMES = int(round(SAMPLE_RATE * DURATION_SEC))
TARGET_PEAK = 0.65  # ~ -3.7 dBFS, clear headroom without clipping


def _cosine_fade(t: float, duration: float, attack: float = 0.012, release: float = 0.030) -> float:
    if t <= 0.0 or t >= duration:
        return 0.0
    env = 1.0
    if t < attack:
        env *= 0.5 * (1.0 - math.cos(math.pi * t / attack))
    if t > duration - release:
        rem = duration - t
        env *= 0.5 * (1.0 - math.cos(math.pi * rem / release))
    return env


def _warm_note(t: float, duration: float, freq: float, decay_rate: float) -> float:
    if t <= 0.0 or t >= duration:
        return 0.0
    env = _cosine_fade(t, duration) * math.exp(-decay_rate * t)
    w = 2.0 * math.pi * freq * t
    # Fundamental + soft octave and twelfth overtones for a pleasant acoustic chime
    tone = (
        1.00 * math.sin(w)
        + 0.22 * math.sin(2.0 * w)
        + 0.06 * math.sin(3.0 * w)
    )
    return env * tone


def synthesize_stereo_check() -> list[tuple[int, int]]:
    """Return a list of (left, right) signed 16-bit PCM sample pairs."""
    left_start, left_dur = 0.03, 0.58   # 0.03s .. 0.61s (strictly Left)
    right_start, right_dur = 0.77, 0.60  # 0.77s .. 1.37s (strictly Right)

    raw_samples: list[tuple[float, float]] = []
    peak = 0.0

    for i in range(TOTAL_FRAMES):
        t = i / SAMPLE_RATE
        l_val = 0.0
        r_val = 0.0

        # Left channel: warm C5 -> E5 harmonic chime
        if left_start < t < left_start + left_dur:
            u = t - left_start
            l_val += _warm_note(u, left_dur, 523.25, 4.2)  # C5
            if u > 0.14:
                l_val += 0.72 * _warm_note(u - 0.14, left_dur - 0.14, 659.25, 5.0)  # E5

        # Right channel: ascending G5 -> C6 harmonic chime
        if right_start < t < right_start + right_dur:
            u = t - right_start
            r_val += _warm_note(u, right_dur, 783.99, 4.4)  # G5
            if u > 0.14:
                r_val += 0.78 * _warm_note(u - 0.14, right_dur - 0.14, 1046.50, 4.8)  # C6

        peak = max(peak, abs(l_val), abs(r_val))
        raw_samples.append((l_val, r_val))

    scale = (TARGET_PEAK * 32767.0) / peak if peak > 0.0 else 1.0
    pcm_pairs: list[tuple[int, int]] = []
    for l_val, r_val in raw_samples:
        l_int = max(-32767, min(32767, int(round(l_val * scale))))
        r_int = max(-32767, min(32767, int(round(r_val * scale))))
        pcm_pairs.append((l_int, r_int))
    return pcm_pairs


def write_stereo_check_wav(out_path: Path) -> Path:
    out_path = out_path.expanduser()
    out_path.parent.mkdir(parents=True, exist_ok=True)
    pcm_pairs = synthesize_stereo_check()

    payload = bytearray(len(pcm_pairs) * 4)
    pack_into = struct.Struct("<hh").pack_into
    for idx, (l_int, r_int) in enumerate(pcm_pairs):
        pack_into(payload, idx * 4, l_int, r_int)

    with wave.open(str(out_path), "wb") as wf:
        wf.setnchannels(CHANNELS)
        wf.setsampwidth(SAMPLE_WIDTH)
        wf.setframerate(SAMPLE_RATE)
        wf.writeframes(payload)

    return out_path


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        prog="generate-stereo-check.py",
        description="Generate a 48 kHz 16-bit stereo Left-then-Right verification WAV.",
    )
    parser.add_argument(
        "--out",
        default="StereoCheck.wav",
        help="Destination WAV file path (default: StereoCheck.wav).",
    )
    args = parser.parse_args(argv)
    written = write_stereo_check_wav(Path(args.out))
    print(
        f"Generated {written} ({DURATION_SEC:.2f}s, {SAMPLE_RATE} Hz, "
        f"{CHANNELS}ch, {SAMPLE_WIDTH * 8}-bit PCM)"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

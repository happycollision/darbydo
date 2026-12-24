"""Writes the sound effects rendered by render-sfx.browser.js as WAV files and checks them.

Reads the browser's JSON ({name: base64 PCM}) from the file given as the first
argument, writes apple/Audio/sfx/<name>.wav (mono, 44.1 kHz, 16-bit), prints each
file's duration and peak level, and exits non-zero if a file is silent, clipped,
missing, or of an odd length. Run through render-sfx.sh.
"""

import base64
import json
import math
import sys
import wave
from array import array
from pathlib import Path

RATE = 44100
OUT = Path(__file__).resolve().parents[2] / "apple" / "Audio" / "sfx"
# SfxName in apple/Game/Audio/Sfx.swift.
NAMES = [
    "shoot", "slingshot", "laser", "jump", "land", "letter", "wrong", "hurt", "heart", "powerup",
    "botShoot", "warn", "bossHit", "bossSwat", "bossDown", "gateOpen", "gateEnter",
    "win", "lose", "select", "pause",
]
MIN_SECONDS, MAX_SECONDS = 0.03, 1.5
SILENT_PEAK_DB = -40.0
CLIP = 32767


def main() -> int:
    raw = Path(sys.argv[1]).read_text().strip()
    data = json.loads(raw)
    # agent-browser prints the returned string as a JSON string literal.
    if isinstance(data, str):
        data = json.loads(data)

    problems = []
    missing = sorted(set(NAMES) - set(data))
    extra = sorted(set(data) - set(NAMES))
    if missing:
        problems.append(f"missing recipes: {missing}")
    if extra:
        problems.append(f"recipes without a SfxName case: {extra}")

    OUT.mkdir(parents=True, exist_ok=True)
    print(f"{'file':<16}{'seconds':>9}{'peak dBFS':>11}")
    for name in NAMES:
        if name not in data:
            continue
        pcm = base64.b64decode(data[name])
        samples = array("h")
        samples.frombytes(pcm)
        if sys.byteorder != "little":
            samples.byteswap()
        with wave.open(str(OUT / f"{name}.wav"), "wb") as w:
            w.setnchannels(1)
            w.setsampwidth(2)
            w.setframerate(RATE)
            w.writeframes(pcm)

        seconds = len(samples) / RATE
        peak = max((abs(s) for s in samples), default=0)
        peak_db = 20 * math.log10(peak / 32768) if peak else -math.inf
        print(f"{name + '.wav':<16}{seconds:>9.3f}{peak_db:>11.1f}")
        if peak_db < SILENT_PEAK_DB:
            problems.append(f"{name}: silent (peak {peak_db:.1f} dBFS)")
        if peak >= CLIP:
            problems.append(f"{name}: clipped")
        if not MIN_SECONDS <= seconds <= MAX_SECONDS:
            problems.append(f"{name}: odd length {seconds:.3f} s")

    for problem in problems:
        print(f"PROBLEM: {problem}", file=sys.stderr)
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())

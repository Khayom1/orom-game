#!/usr/bin/env python3
"""Encode actual Godot MovieMaker video, preserving and verifying its own audio.

No soundtrack substitution, frame generation, temporal interpolation, or claimed
real-time device performance. The optional source commit must be the checkout
that produced the AVI; CI supplies its verified checkout SHA.
"""
from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path
import re
import subprocess
from fractions import Fraction

import numpy as np


def run(arguments: list[str], **kwargs) -> subprocess.CompletedProcess:
    result = subprocess.run(arguments, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                            timeout=180, **kwargs)
    if result.returncode:
        raise RuntimeError(result.stderr.decode("utf-8", errors="replace")[-8000:])
    return result


def sha256(path: Path) -> str:
    digest = hashlib.sha256()
    with path.open("rb") as file:
        for block in iter(lambda: file.read(1024*1024), b""):
            digest.update(block)
    return digest.hexdigest()


def probe(path: Path) -> dict:
    return json.loads(run(["ffprobe", "-v", "error", "-show_streams", "-show_format",
                           "-of", "json", str(path)]).stdout)


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--input", type=Path, default=Path("build/gameplay.avi"))
    parser.add_argument("--output", type=Path, default=Path("build/OROM-0.5-gameplay.mp4"))
    parser.add_argument("--report", type=Path, default=Path("build/gameplay-media.json"))
    parser.add_argument("--source-commit")
    args = parser.parse_args()
    if args.source_commit and not re.fullmatch(r"[0-9a-f]{40}", args.source_commit):
        parser.error("--source-commit must be an exact 40-character SHA")
    original = probe(args.input)
    if not any(s["codec_type"] == "audio" for s in original["streams"]):
        raise RuntimeError("The native movie has no engine audio; cannot claim mixed-audio evidence")
    args.output.parent.mkdir(parents=True, exist_ok=True)
    run(["ffmpeg", "-hide_banner", "-loglevel", "error", "-y", "-i", str(args.input),
         "-map", "0:v:0", "-map", "0:a:0", "-c:v", "libx264", "-preset", "medium",
         "-crf", "20", "-pix_fmt", "yuv420p", "-c:a", "aac", "-b:a", "160k",
         "-movflags", "+faststart", str(args.output)])
    encoded = probe(args.output)
    video = next(s for s in encoded["streams"] if s["codec_type"] == "video")
    audio = next(s for s in encoded["streams"] if s["codec_type"] == "audio")
    pcm = run(["ffmpeg", "-hide_banner", "-loglevel", "error", "-i", str(args.output),
               "-map", "0:a:0", "-ac", "2", "-ar", "48000", "-f", "f32le", "pipe:1"]).stdout
    samples = np.frombuffer(pcm, dtype="<f4").reshape(-1, 2)
    rms = np.sqrt(np.mean(samples.astype(np.float64)**2, axis=0))
    peak = float(np.max(np.abs(samples))) if samples.size else 0.0
    duration = float(encoded["format"]["duration"])
    fps = float(Fraction(video["avg_frame_rate"]))
    ok = bool(samples.size and float(np.max(rms)) > 0.00001 and duration > 15.0
              and video["width"] == 1280 and video["height"] == 720 and abs(fps-20.0) < 0.01)
    result = {
        "passed": ok,
        "source_commit": args.source_commit,
        "source_commit_note": "Explicit CI checkout SHA" if args.source_commit else "Local worktree capture; no clean commit claim",
        "scope": "Actual staged Godot movie (engine version recorded in capture report); 20 fps is encoding cadence, not measured A35/Linux performance",
        "audio_source": "Original Godot MovieMaker master mix retained, no external soundtrack",
        "input": {"file": str(args.input), "bytes": args.input.stat().st_size, "sha256": sha256(args.input)},
        "output": {"file": str(args.output), "bytes": args.output.stat().st_size, "sha256": sha256(args.output)},
        "video": {"codec": video["codec_name"], "width": video["width"], "height": video["height"],
                  "duration_seconds": duration, "encoded_fps": fps, "frames": int(video.get("nb_frames", 0))},
        "audio": {"codec": audio["codec_name"], "sample_rate": int(audio["sample_rate"]),
                  "channels": int(audio["channels"]), "decoded_rms_by_channel": rms.tolist(),
                  "decoded_peak": peak, "samples_at_or_above_full_scale": int(np.count_nonzero(np.abs(samples) >= 0.99999)),
                  "scope": "Numerical check of the encoded real mix, not A35 speaker/listening certification"},
    }
    args.report.parent.mkdir(parents=True, exist_ok=True)
    args.report.write_text(json.dumps(result, indent=2) + "\n", encoding="utf-8")
    print(json.dumps({"passed": ok, "duration_s": duration, "encoded_fps": fps,
                      "audio_rms": rms.tolist(), "output": str(args.output), "sha256": result["output"]["sha256"]}))
    if ok:
        print("OROM_PRODUCT_VIDEO_OK: encoded native frames and verified original engine mix")
    return 0 if ok else 1


if __name__ == "__main__":
    raise SystemExit(main())

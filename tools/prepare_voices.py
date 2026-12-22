#!/usr/bin/env python3
"""Optional offline production step. The normal Android build uses checked-in clips.

Use the pinned facebook/mms-tts-tgk revision under its CC BY-NC 4.0 terms.
Install torch 2.6.0 CPU, transformers 4.49.0, numpy 2.2.6, scipy 1.15.3
and FFmpeg with rubberband + libvorbis. No user audio or voice samples.
"""
from pathlib import Path
import hashlib
import json
import re
import subprocess
import sys

import numpy as np
from scipy.signal import butter, sosfilt
import torch
from transformers import AutoTokenizer, VitsModel

ROOT = Path(__file__).resolve().parents[1]
ID = "facebook/mms-tts-tgk"
REV = "df7cb4bd7ab732587045120cb502d5bda8d8c68c"
WEIGHTS = "81bd5918d71f6f85274721ff5e1c83013a2a5d94ce97d69732eef7c7d03f870e"
DEST = ROOT / "assets/audio/voices/tg"
RATE = 16000


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def render(model, tokenizer, text, name):
    pieces = []
    seed = int.from_bytes(hashlib.sha256(name.encode()).digest()[:4], "little")
    torch.manual_seed(seed)
    for phrase in re.split(r"(?<=[.!?])\s+", text):
        clean = re.sub(r"[^а-яёғӯҷқӣҳъ ]", "", phrase.lower())
        if not clean or set(clean) - set(tokenizer.get_vocab()):
            raise ValueError(phrase)
        inputs = tokenizer(clean, return_tensors="pt")
        with torch.inference_mode():
            clip = model(**inputs).waveform[0].numpy()
        voiced = np.flatnonzero(abs(clip) > 0.012 * abs(clip).max())
        clip = clip[max(0, voiced[0]-720):voiced[-1]+800].copy()
        fade = np.linspace(0, 1, 128)
        clip[:128] *= fade
        clip[-128:] *= fade[::-1]
        pieces.extend([clip, np.zeros(2560 if phrase.endswith("?") else 1940)])
    samples = np.concatenate(pieces)
    samples = sosfilt(butter(2, 74, fs=RATE, btype="highpass", output="sos"), samples)
    gain = 0.108 / np.sqrt(np.mean(samples**2))
    return (np.tanh(samples * gain) * 0.93).astype("<f4").tobytes()


def main(model_path):
    if digest(model_path / "model.safetensors") != WEIGHTS:
        raise ValueError("Wrong weights for the pinned revision")
    torch.set_num_threads(2)
    model = VitsModel.from_pretrained(model_path, local_files_only=True).eval()
    tokenizer = AutoTokenizer.from_pretrained(model_path, local_files_only=True)
    dialogue = json.loads((ROOT / "assets/dialogue/tg.json").read_text())
    outputs = {}
    for pool, lines in dialogue["topics"].items():
        for line in lines:
            key, text = line["id"], line["text"]
            audio = render(model, tokenizer, text, key)
            print(key, round(len(audio) / (RATE*4), 2), flush=True)
            for register, filters in (
                ("low", "anull"),
                ("high", "rubberband=pitch=1.255:tempo=1.045:transients=smooth:window=long"),
            ):
                if pool == "player" and register == "high":
                    continue
                if line.get("actor") == ("daler" if register == "high" else "farzona"):
                    continue
                dest = DEST / register / (key + ".ogg")
                dest.parent.mkdir(parents=True, exist_ok=True)
                subprocess.run([
                    "ffmpeg", "-v", "error", "-y", "-f", "f32le", "-ar", str(RATE), "-ac", "1", "-i", "-",
                    "-af", filters, "-c:a", "libvorbis", "-q:a", "4", "-fflags", "+bitexact",
                    "-flags:a", "+bitexact", "-metadata", "artist=OROM, synthetic via Meta MMS",
                    "-metadata", "license=CC BY-NC 4.0", str(dest)
                ], input=audio, check=True)
                outputs[dest.relative_to(DEST).as_posix()] = {
                    "text_sha256": hashlib.sha256(text.encode()).hexdigest(),
                    "sha256": digest(dest),
                }
    manifest = {
        "model": ID, "revision": REV, "model_sha256": WEIGHTS, "rate": RATE,
        "source": f"https://huggingface.co/{ID}/tree/{REV}",
        "license": "https://creativecommons.org/licenses/by-nc/4.0/",
        "credit": "Meta AI, MMS. Authored Tajik text, VITS synthesis, edits and two registers by OROM. No weights distributed.",
        "clips": outputs,
    }
    (ROOT / "assets/audio/speech.json").write_text(json.dumps(manifest, indent=2) + "\n")


if __name__ == "__main__":
    main(Path(sys.argv[1]))

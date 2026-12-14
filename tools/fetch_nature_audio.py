#!/usr/bin/env python3
"""Bake licensed field recordings into quiet offline ambience and spatial calls."""
from pathlib import Path
import hashlib
import json
import subprocess
import urllib.request
import numpy as np

ROOT = Path(__file__).resolve().parents[1]
CACHE = ROOT / '.asset-cache/nature'
OUT = ROOT / 'assets/audio'
RATE = 44100
SOURCES = {
    'waves': {
        'title': 'Waves', 'author': 'Dsw4', 'license': 'Public domain dedication by copyright holder',
        'license_url': 'https://commons.wikimedia.org/wiki/File:Waves.ogg#Licensing',
        'source_page': 'https://commons.wikimedia.org/w/index.php?title=File:Waves.ogg&oldid=722681120',
        'url': 'https://upload.wikimedia.org/wikipedia/commons/1/1f/Waves.ogg',
        'sha256': '8015cbcf2e8016ccdcaab103342cc53c105f2592e29c0fa754285c9b54bfaaba',
        'description': 'Real waves recorded at Lake Ontario, Webster, New York, autumn 2008.',
    },
    'sparrow': {
        'title': 'House Sparrow', 'author': 'Gypsypkd', 'license': 'Public domain dedication by copyright holder',
        'license_url': 'https://commons.wikimedia.org/wiki/File:House_Sparrow.ogg#Licensing',
        'source_page': 'https://commons.wikimedia.org/w/index.php?title=File:House_Sparrow.ogg&oldid=1255378894',
        'url': 'https://upload.wikimedia.org/wikipedia/commons/0/01/House_Sparrow.ogg',
        'sha256': '74be92d234318a9d164b5a07b93e5a6a70220484b02684b776c94288ff73ab50',
        'description': 'Real house sparrow calls recorded in India on 5 September 2010.',
    },
    'wind': {
        'title': 'Wind in sparren in het Vijlenerbos', 'author': 'luc de bruijn', 'license': 'CC BY 3.0',
        'license_url': 'https://creativecommons.org/licenses/by/3.0/',
        'source_page': 'https://commons.wikimedia.org/w/index.php?title=File:Wind_in_sparren_in_het_Vijlenerbos_-_SoundCloud_-_luc_de_bruijn.ogg&oldid=456085200',
        'url': 'https://upload.wikimedia.org/wikipedia/commons/9/9c/Wind_in_sparren_in_het_Vijlenerbos_-_SoundCloud_-_luc_de_bruijn.ogg',
        'sha256': '7afb48d4d79d91856198027b89a69d504ebb7cd09b033da5616b74492e034ec5',
        'description': 'Real spring breeze in fir trees, from Geluid van Nederland / Netherlands Institute for Sound and Vision.',
    },
}


def sha256(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def fetch(name, source):
    target = CACHE / (name + '.ogg')
    if not target.is_file() or sha256(target) != source['sha256']:
        request = urllib.request.Request(source['url'], headers={'User-Agent': 'OROMGame/0.2 (offline licensed asset preparation)'})
        with urllib.request.urlopen(request, timeout=90) as response:
            content = response.read(64 * 1024 * 1024 + 1)
        if hashlib.sha256(content).hexdigest() != source['sha256']:
            raise RuntimeError('Field recording source checksum mismatch: ' + name)
        target.write_bytes(content)
    return target


def decode(path, start, duration, channels, filters):
    raw = subprocess.check_output([
        'ffmpeg', '-nostdin', '-hide_banner', '-loglevel', 'error', '-ss', str(start), '-i', str(path),
        '-t', str(duration), '-af', filters, '-ac', str(channels), '-ar', str(RATE), '-f', 'f32le', '-',
    ])
    audio = np.frombuffer(raw, dtype='<f4').reshape(-1, channels).copy()
    if len(audio) < int((duration - .1) * RATE) or not np.isfinite(audio).all():
        raise RuntimeError('Invalid or truncated field recording')
    return audio


def level(audio, rms_target, ceiling=.66):
    audio -= np.mean(audio, axis=0, keepdims=True)
    rms = float(np.sqrt(np.mean(audio ** 2)))
    peak = float(np.max(np.abs(audio)))
    gain = min(rms_target / max(rms, 1e-6), ceiling / max(peak, 1e-6))
    return audio * gain


def loop(audio, duration, overlap=6.0):
    """Crossfade the extra tail into the start; the loop join remains adjacent samples."""
    length = int(duration * RATE)
    cross = int(overlap * RATE)
    if len(audio) < length + cross:
        raise ValueError('Crossfade needs an extra tail after the requested loop length')
    weight = (0.5 - 0.5 * np.cos(np.linspace(0, np.pi, cross, endpoint=True)))[:, None]
    beginning = audio[length:length + cross] * (1 - weight) + audio[:cross] * weight
    return np.concatenate((beginning, audio[cross:length])).astype(np.float32)


def encode(name, audio, source_id, transform):
    path = OUT / name
    subprocess.run([
        'ffmpeg', '-nostdin', '-hide_banner', '-loglevel', 'error', '-y', '-f', 'f32le',
        '-ar', str(RATE), '-ac', str(audio.shape[1]), '-i', '-', '-c:a', 'libvorbis', '-q:a', '5',
        '-metadata', 'artist=' + SOURCES[source_id]['author'],
        '-metadata', 'license=' + SOURCES[source_id]['license'],
        '-metadata', 'source=' + SOURCES[source_id]['source_page'], str(path),
    ], input=np.asarray(audio, dtype='<f4').tobytes(), check=True)
    return {
        'file': 'assets/audio/' + name, 'sha256': sha256(path), 'source_id': source_id,
        'seconds': len(audio) / RATE, 'channels': audio.shape[1], 'modifications': transform,
        'peak_before_encode': float(np.max(np.abs(audio))), 'rms_before_encode': float(np.sqrt(np.mean(audio ** 2))),
        'loop_seam_step_before_encode': float(np.max(np.abs(audio[0] - audio[-1]))),
    }


def main():
    CACHE.mkdir(parents=True, exist_ok=True)
    OUT.mkdir(parents=True, exist_ok=True)
    originals = {name: fetch(name, source) for name, source in SOURCES.items()}
    outputs = []
    waves = decode(originals['waves'], 18.0, 70.1, 2, 'highpass=f=65,lowpass=f=11000')
    waves = level(loop(waves, 64.0), .075)
    outputs.append(encode('water_recorded.ogg', waves, 'waves', 'Excerpt 18–88s; gentle 65Hz high-pass/11kHz low-pass; 6s wrap crossfade; gain adjustment; Vorbis encoding.'))
    wind = decode(originals['wind'], 20.0, 60.1, 2, 'highpass=f=100,lowpass=f=8500')
    wind = level(loop(wind, 54.0), .060)
    outputs.append(encode('wind_recorded.ogg', wind, 'wind', 'Excerpt 20–80s; 100Hz high-pass/8.5kHz low-pass; 6s wrap crossfade; gain adjustment; Vorbis encoding.'))
    for index, start in enumerate((1.1, 5.1, 10.0)):
        call = decode(originals['sparrow'], start, 2.35, 1, 'highpass=f=1500,lowpass=f=9500')
        call = level(call, .060, .62)
        fade = min(int(.06 * RATE), len(call) // 4)
        envelope = np.linspace(0.0, 1.0, fade, endpoint=True)[:, None]
        call[:fade] *= envelope
        call[-fade:] *= envelope[::-1]
        name = 'bird_recorded.ogg' if index == 0 else f'bird_recorded_{index}.ogg'
        outputs.append(encode(name, call, 'sparrow', f'Excerpt beginning {start}s for 2.35s; mono for positional playback; 1.5kHz high-pass/9.5kHz low-pass; 60ms fades; gain adjustment; Vorbis encoding.'))
    manifest = {'runtime_network': False, 'source_kind': 'Original field recordings, not synthesized nature or cloned voices', 'sources': SOURCES, 'outputs': outputs}
    (OUT / 'sources.json').write_text(json.dumps(manifest, indent=2, ensure_ascii=False) + '\n')
    print('OROM_RECORDED_AUDIO_READY:', ', '.join(item['file'] for item in outputs))
    print('Max encoded-input peak:', max(item['peak_before_encode'] for item in outputs))


if __name__ == '__main__':
    main()

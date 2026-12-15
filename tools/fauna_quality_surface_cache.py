#!/usr/bin/env python3
"""Read-only proof for this goat's one Godot PackedScene import remap.

No engine execution, import, filesystem writes, or generic Godot INI parser.
Unexpected remap formats fail closed. Call after a separately authorized import.
"""
import hashlib
import json
from pathlib import Path
import re

SOURCE = 'res://assets/rural_fauna/goat.glb'


def section(text, name):
    matches = re.findall(r'^\[' + re.escape(name) + r'\]\s*\n(.*?)(?=^\[|\Z)',
                         text, flags=re.M | re.S)
    if len(matches) != 1:
        raise ValueError('Expected exactly one [' + name + '] section')
    return matches[0]


def value(text, name):
    matches = re.findall(r'^' + re.escape(name) + r'\s*=\s*([^\r\n]+)\s*$', text, flags=re.M)
    if len(matches) != 1:
        raise ValueError('Expected exactly one ' + name + ' assignment')
    return json.loads(matches[0])


def goat_cache_proof(repo):
    repo = Path(repo).resolve()
    proof = {'passed': False, 'source_file': SOURCE, 'files': {}, 'errors': [],
             'scope': 'Actual goat raw GLB, one PackedScene remap, and source/destination MD5 consistency. SHA256 binds all four files. This is read-only cache-content proof, not an import job or a geometry/renderer test.'}
    try:
        source = repo / SOURCE.removeprefix('res://')
        remap = Path(str(source) + '.import')
        if source.is_symlink() or remap.is_symlink():
            raise ValueError('Unexpected source/remap symlink')
        source_bytes = source.read_bytes()
        remap_bytes = remap.read_bytes()
        text = remap_bytes.decode('utf-8')
        mapping = section(text, 'remap'); deps = section(text, 'deps')
        if value(mapping, 'importer') != 'scene' or value(mapping, 'type') != 'PackedScene':
            raise ValueError('Goat remap is not a scene/PackedScene import')
        path = value(mapping, 'path'); destinations = value(deps, 'dest_files')
        if value(deps, 'source_file') != SOURCE:
            raise ValueError('Import source_file does not point to the actual goat GLB')
        if not isinstance(path, str) or not re.fullmatch(r'res://\.godot/imported/goat\.glb-[0-9a-f]{32}\.scn', path):
            raise ValueError('Unexpected goat scene remap path')
        if destinations != [path]:
            raise ValueError('Exactly one dest_files entry must equal remap/path')
        scene = repo / path.removeprefix('res://')
        metadata = scene.with_suffix('.md5')
        if scene.is_symlink() or metadata.is_symlink() or not scene.resolve().is_relative_to((repo / '.godot/imported').resolve()):
            raise ValueError('Scene/metadata is outside the scoped regular imported-cache files')
        scene_bytes = scene.read_bytes(); metadata_bytes = metadata.read_bytes()
        source_md5 = value(metadata_bytes.decode('utf-8'), 'source_md5')
        destination_md5 = value(metadata_bytes.decode('utf-8'), 'dest_md5')
        if not all(isinstance(item, str) and re.fullmatch(r'[0-9a-f]{32}', item)
                   for item in [source_md5, destination_md5]):
            raise ValueError('Unexpected Godot MD5 metadata format')
        blobs = {'source_glb': (source, source_bytes), 'import_remap': (remap, remap_bytes),
                 'imported_scene': (scene, scene_bytes), 'import_md5': (metadata, metadata_bytes)}
        for name, (filename, raw) in blobs.items():
            expected = hashlib.sha256(raw).hexdigest()
            with filename.open('rb') as stream:
                stable = hashlib.file_digest(stream, 'sha256').hexdigest() == expected
            proof['files'][name] = {'path': str(filename), 'bytes': len(raw),
                                    'sha256': expected, 'stable_during_read': stable}
        actual_source_md5 = hashlib.md5(source_bytes).hexdigest()
        actual_destination_md5 = hashlib.md5(scene_bytes).hexdigest()
        proof.update(remap_path=path, dest_files=destinations,
                     source_md5_recorded=source_md5, source_md5_actual=actual_source_md5,
                     dest_md5_recorded=destination_md5, dest_md5_actual=actual_destination_md5)
        if source_md5 != actual_source_md5:
            proof['errors'].append('STALE SOURCE: raw goat GLB MD5 differs from imported source_md5; a separately authorized import is required')
        if destination_md5 != actual_destination_md5:
            proof['errors'].append('STALE DESTINATION: actual PackedScene MD5 differs from imported dest_md5')
        if not all(item['stable_during_read'] for item in proof['files'].values()):
            proof['errors'].append('A source/cache file changed while the proof was read')
        proof['passed'] = not proof['errors']
    except (OSError, ValueError, UnicodeError, TypeError) as error:
        proof['errors'].append(str(error))
    return proof

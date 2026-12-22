"""Strict same-checkout Godot4.6.3 prepared-input proof for the host-focus CI gate.

Pure file inspection only. No donor fallback, import, engine launch or code eval.
The bounded native resource parser is retained from the reviewed render-budget
input validator (720b80d22efd812ba5264b9645bf05ece36df421); it checks resource
bindings rather than claiming decoded pixels or mixer acceptance.
"""
from __future__ import annotations
import configparser
import ctypes
import ctypes.util
import hashlib
import json
import os
from pathlib import Path, PurePosixPath
import re
import stat
import struct

MAX_FILE=64*1024*1024
MAX_TOTAL=2*1024**3
MAX_FILES=8192
META=('uid_cache.bin','global_script_class_cache.cfg','extension_list.cfg')
RESOURCE_SUFFIXES={'.ctex','.scn','.sample','.oggvorbisstr','.res'}

class Refusal(ValueError):pass

def require(ok,message):
    if not ok:raise Refusal(message)

def digest(data):return hashlib.sha256(data).hexdigest()
def record(data):return {'bytes':len(data),'sha256':digest(data)}

def canonical_path(value):
    require(isinstance(value,str) and value and '\\' not in value and '\0' not in value,'Invalid relative input path')
    p=PurePosixPath(value)
    require(not p.is_absolute() and '..' not in p.parts and p.as_posix()==value,'Noncanonical/escaping input path')
    return value

def res_path(value):
    require(isinstance(value,str) and value.startswith('res://'),'Expected local res:// dependency')
    return canonical_path(value[6:])

def unique_object(pairs):
    value={}
    for key,item in pairs:
        require(key not in value,'Duplicate JSON field')
        value[key]=item
    return value

def json_data(data):
    try:return json.loads(data,object_pairs_hook=unique_object,parse_constant=lambda v:(_ for _ in ()).throw(Refusal('Nonfinite JSON')))
    except (ValueError,UnicodeError) as error:raise Refusal('Invalid JSON: '+str(error)) from error


class Reader:
    def __init__(self, data):
        self.data, self.at = data, 0

    def take(self, count):
        require(0 <= count <= MAX_FILE and self.at + count <= len(self.data), "Truncated resource table")
        result = self.data[self.at:self.at + count]
        self.at += count
        return result

    def u32(self):
        return struct.unpack("<I", self.take(4))[0]

    def u64(self):
        return struct.unpack("<Q", self.take(8))[0]

    def text(self):
        count = self.u32()
        require(0 < count <= 65536, "Unbounded resource string")
        data = self.take(count)
        require(data[-1:] == b"\0", "Unterminated resource string")
        return data[:-1].decode("utf-8")


def binary_info(data):
    """Bounded4.6 RSRC/RSCC external tables, not a substitute for engine decoding.

    Layout: official4.6.3 core/io/{resource_format_binary,file_access_compressed}.cpp.
    Full original compressed bytes remain independently SHA-bound in the receipt.
    """
    require(len(data) <= MAX_FILE, "Oversized native resource")
    magic = data[:4]
    if magic == b"GST2":
        require(len(data) >= 64, "Truncated texture header")
        version, width, height = struct.unpack_from("<III", data, 4)
        require(version == 1 and 0 < width <= 16384 and 0 < height <= 16384, "Invalid GST2 header")
        return {"magic": "GST2", "width": width, "height": height, "dependencies": []}
    require(magic in (b"RSRC", b"RSCC"), "Invalid native resource header")
    payload = data[4:]
    if magic == b"RSCC":
        require(len(data) >= 16, "Truncated compressed resource")
        codec, block, total = struct.unpack_from("<III", data, 4)
        require(codec == 2 and 0 < block <= 65536 and 0 < total <= MAX_FILE, "Unsupported RSCC bounds/codec")
        count = total // block + 1
        require(count <= 16385 and 16 + 4 * count <= len(data), "Invalid RSCC block table")
        sizes = struct.unpack_from("<" + "I" * count, data, 16)
        library = ctypes.util.find_library("zstd")
        require(library, "libzstd required for full bounded RSCC table validation")
        zstd = ctypes.CDLL(library)
        zstd.ZSTD_decompress.argtypes = [ctypes.c_void_p, ctypes.c_size_t, ctypes.c_void_p, ctypes.c_size_t]
        zstd.ZSTD_decompress.restype = ctypes.c_size_t
        zstd.ZSTD_isError.argtypes, zstd.ZSTD_isError.restype = [ctypes.c_size_t], ctypes.c_uint
        at, parts = 16 + 4 * count, []
        for i, size in enumerate(sizes):
            require(0 < size <= MAX_FILE and at + size <= len(data), "Truncated compressed block")
            expected = block if i < count - 1 else total % block
            output, source = ctypes.create_string_buffer(max(1, expected)), ctypes.create_string_buffer(data[at:at + size])
            actual = zstd.ZSTD_decompress(output, expected, source, size)
            require(not zstd.ZSTD_isError(actual) and actual == expected, "Invalid compressed payload")
            parts.append(output.raw[:actual]); at += size
        require(data[at:] == b"RSCC", "Invalid compressed trailer")
        payload = b"".join(parts)
    r = Reader(payload)
    require([r.u32() for _ in range(5)] == [0, 0, 4, 6, 6], "Wrong native engine/resource version")
    kind, _offset, flags, uid = r.text(), r.u64(), r.u32(), r.u64()
    if flags & 8:
        r.text()
    r.take(44)
    count = r.u32(); require(count <= 65536, "Unbounded native string table")
    for _ in range(count):
        r.text()
    count = r.u32(); require(count <= 4096, "Unbounded native dependency table")
    dependencies = []
    for _ in range(count):
        row = {"type": r.text(), "path": r.text()}
        if flags & 2:
            row["uid"] = r.u64()
        dependencies.append(row)
    count = r.u32(); require(count <= 65536, "Unbounded internal resource table")
    for _ in range(count):
        r.text(); require(r.u64() < len(payload) + (4 if magic == b"RSRC" else 0), "Invalid internal resource offset")
    return {"magic": magic.decode(), "type": kind, "uid": uid, "dependencies": dependencies}


def uid_map(data):
    r, result = Reader(data), {}
    count = r.u32(); require(count <= 50000, "Unbounded UID cache")
    for _ in range(count):
        uid, length = r.u64(), r.u32()
        require(length <= 65536, "Unbounded UID path")
        path = r.take(length).decode()
        require(uid not in result or result[uid] == path, "Conflicting UID cache")
        result[uid] = path
    require(r.at == len(data), "Trailing UID cache data")
    return result


def import_config(data):
    parser = configparser.RawConfigParser(interpolation=None, strict=True)
    # Godot multiline Dictionary values are not INI continuations. We need only
    # single-line binding fields, while hashing every original sidecar byte.
    # Preserve a key for duplicate detection, and consume only known dictionary
    # fields with balanced delimiters. Embedded scene settings can be nested;
    # a regex stopping at the first closing brace is not a ConfigFile parser.
    lines, clean, index = data.decode().splitlines(keepends=True), [], 0
    while index < len(lines):
        line = lines[index]
        match = re.fullmatch(r"(metadata|_subresources|generator_parameters)=\{\s*", line)
        index += 1
        if not match:
            clean.append(line)
            continue
        stack, quoted, escaped = ["{"], False, False
        while stack and index < len(lines):
            line = lines[index]; index += 1
            for at, char in enumerate(line):
                if quoted:
                    if escaped:
                        escaped = False
                    elif char == "\\":
                        escaped = True
                    elif char == '"':
                        quoted = False
                elif char == '"':
                    quoted = True
                elif char in "{[":
                    stack.append(char)
                elif char in "}]":
                    require(stack and stack.pop() == {"}": "{", "]": "["}[char], "Malformed import dictionary")
                    if not stack:
                        require(not line[at + 1:].strip(), "Trailing import dictionary data")
                        break
        require(not stack and not quoted, "Unterminated import dictionary")
        clean.append(match[1] + "={}\n")
    text = "".join(clean)
    try:
        parser.read_string(text)
    except configparser.Error as error:
        raise Refusal("Invalid import sidecar") from error
    return parser


def regular_file(root, name):
    """Reject links at every component; CI never borrows a recovery cache."""
    name=canonical_path(name)
    root=Path(root).absolute()
    require(root.is_dir() and root.resolve()==root,'CI project root must be an ordinary resolved directory')
    current=root
    for part in PurePosixPath(name).parts:
        current=current/part
        require(not current.is_symlink(),'Linked prepared component: '+name)
    info=current.stat()
    require(stat.S_ISREG(info.st_mode) and info.st_nlink==1,'Prepared input must be a private regular file: '+name)
    require(info.st_size<=MAX_FILE,'Oversized prepared input: '+name)
    return current


def read_regular(root,name):
    path=regular_file(root,name)
    data=path.read_bytes()
    require(len(data)<=MAX_FILE and len(data)==path.stat().st_size,'Prepared input changed while reading: '+name)
    return data


def inventory_paths(root):
    root=Path(root).absolute()
    names=set()
    for start in ('assets','.godot/imported'):
        directory=root/start
        require(directory.is_dir(),'Missing prepared directory: '+start)
        for parent in (directory,*directory.parents):
            require(not parent.is_symlink(),'Linked prepared directory: '+start)
            if parent==root:break
        for directory,children,files in os.walk(directory,followlinks=False):
            for name in children:
                require(not (Path(directory)/name).is_symlink(),'Linked prepared directory')
            for name in files:
                relative=(Path(directory)/name).relative_to(root).as_posix()
                regular_file(root,relative)
                names.add(relative)
    for name in META:
        path=root/'.godot'/name
        if path.exists() or path.is_symlink():
            relative='.godot/'+name;regular_file(root,relative);names.add(relative)
    require(0<len(names)<=MAX_FILES,'Incomplete/unbounded prepared inventory')
    return sorted(names)


def ci_identity(project,commit,controller_root,environ):
    project=Path(project).absolute();controller_root=Path(controller_root).absolute()
    require(project==project.resolve() and controller_root==project,'CI wrapper and project must be the same resolved checkout')
    require(environ.get('GITHUB_ACTIONS')=='true' and environ.get('GITHUB_REPOSITORY')=='Khayom1/orom-game','Explicit supported Actions context required')
    workspace=Path(environ.get('GITHUB_WORKSPACE',''))
    require(workspace.is_absolute() and workspace==project and workspace.resolve()==project,'CI workspace mismatch')
    require(re.fullmatch('[0-9a-f]{40}',commit or '') and environ.get('OROM_CHECKOUT_SOURCE')==commit,'CI checked-out source mismatch; PR merge SHA is not a substitute')
    numbers={}
    for key in ('GITHUB_RUN_ID','GITHUB_RUN_ATTEMPT'):
        value=environ.get(key,'')
        require(re.fullmatch('[1-9][0-9]{0,18}',value) and int(value)<2**63,'Missing/invalid CI identity: '+key)
        numbers[key]=int(value)
    return {'repository':'Khayom1/orom-game','source_commit':commit,'run_id':numbers['GITHUB_RUN_ID'],
            'run_attempt':numbers['GITHUB_RUN_ATTEMPT'],
            'scope':'Claimed Actions execution identity; final delivery also binds the provider run and artifact.'}


def snapshot(project,source,identity):
    """Hash actual local imports and validate their own raw, remap and UID links."""
    project=Path(project).absolute()
    require(source.get('commit')==identity.get('source_commit') and
            re.fullmatch('[0-9a-f]{40}',source.get('tree','')) and
            isinstance(source.get('files'),dict) and source['files'],'Exact verified source snapshot required')
    names=inventory_paths(project)
    rows,binary,total={},{},0
    for name in names:
        data=read_regular(project,name);total+=len(data)
        require(total<=MAX_TOTAL,'Prepared input total exceeds bound')
        rows[name]=record(data)
        if PurePosixPath(name).suffix in RESOURCE_SUFFIXES:binary[name]=binary_info(data)
    def checked(name):
        require(name in rows,'Uninventoried input: '+name)
        data=read_regular(project,name)
        require(record(data)==rows[name],'Input changed during binding validation: '+name)
        return data
    require('.godot/uid_cache.bin' in rows,'Prepared UID cache missing')
    uids=uid_map(checked('.godot/uid_cache.bin'))
    available=set(rows)|set(source['files'])
    for name,info in binary.items():
        for dependency in info['dependencies']:
            target=res_path(dependency['path'])
            require(target in available,'Unbound imported dependency: '+target)
            regular_file(project,target)
            uid=dependency.get('uid',0xffffffffffffffff)
            if uid!=0xffffffffffffffff:
                require(uids.get(uid)=='res://'+target,'Unresolved/mismatched imported UID: '+target)
    bindings={}
    for name in names:
        if not name.endswith('.import'):continue
        config=import_config(checked(name))
        require(not config.defaults() and all(config.has_section(s) for s in ('deps','remap','params')),'Incomplete/ambient-default import sidecar')
        raw=res_path(json_data(config['deps']['source_file']))
        dest=[res_path(v) for v in json_data(config['deps']['dest_files'])]
        require(raw==name[:-7] and raw in rows and dest and len(dest)==len(set(dest)),'Wrong raw/import destinations')
        mapped=[res_path(json_data(v)) for k,v in config['remap'].items() if k=='path' or k.startswith('path.')]
        require(set(mapped)==set(dest) and all(p in rows and p.startswith('.godot/imported/') for p in dest),'Incomplete local import remap')
        md5s={re.sub(r'(?:\.(?:s3tc|etc2))?\.[^.]+$','.md5',p) for p in dest}
        require(len(md5s)==1,'Ambiguous import MD5 receipt')
        md5_name=next(iter(md5s));md5_text=checked(md5_name).decode()
        target_hash=hashlib.md5()
        for p in dest:target_hash.update(checked(p))
        require(re.findall(r'^source_md5="([0-9a-f]{32})"$',md5_text,re.M)==[hashlib.md5(checked(raw)).hexdigest()] and
                re.findall(r'^dest_md5="([0-9a-f]{32})"$',md5_text,re.M)==[target_hash.hexdigest()], 'Stale raw/imported MD5 binding')
        bindings[name]={'raw':raw,'destinations':dest,'md5':md5_name,
                        'sidecar':rows[name],'source_md5':hashlib.md5(checked(raw)).hexdigest(),'destination_md5':target_hash.hexdigest()}
    require(binary and bindings,'No actual prepared native resources')
    build_info=json_data(checked('assets/build_info.json'))
    project_bytes=read_regular(project,'project.godot')
    require(record(project_bytes)=={k:source['files']['project.godot'][k] for k in ('bytes','sha256')},'Project source changed during input validation')
    versions=re.findall(r'^config/version="([^"]+)"$',project_bytes.decode(),re.M)
    require(len(versions)==1 and build_info.get('source_commit')==source['commit'] and
            build_info.get('engine')=='4.6.3' and build_info.get('version')==versions[0],'Stale generated build identity')
    pipeline={}
    for name in ('build/import.log','build/reimport.log','build/settlement-bake.log'):
        data=read_regular(project,name);text=data.decode(errors='strict')
        require(not re.search(r'SCRIPT ERROR|Parse Error|Shader compilation failed|Failed to load|ERROR:',text,re.I),'Preparation pipeline retained an error')
        if name=='build/settlement-bake.log':require(text.count('OROM_SETTLEMENT_BAKE_OK')==1,'Missing/ambiguous actual mesh bake completion')
        else:require('Godot Engine v4.6.3.stable.official.7d41c59c4' in text,'Unpinned or missing import banner')
        pipeline[name]=record(data)
    data=read_regular(project,'build/texture-cache.json');texture=json_data(data)
    texture_names={PurePosixPath(name).name:name for name in rows if name.startswith('.godot/imported/') and name.endswith('.ctex')}
    reported=texture.get('files',[])
    require(texture.get('schema')=='orom-imported-texture-header-v1' and texture.get('passed') is True and
            type(texture.get('count')) is int and texture['count']==len(reported)>0 and
            len(texture_names)==len(reported) and {r.get('file') for r in reported}==set(texture_names),'Texture-cache report is incomplete or duplicated')
    for row in reported:require({k:row.get(k) for k in ('bytes','sha256')}==rows[texture_names[row['file']]],'Stale texture-cache bytes')
    pipeline['build/texture-cache.json']=record(data)
    require(names==inventory_paths(project),'Input inventory changed during validation')
    return {'schema':'orom-host-focus-ci-inputs-v1','mode':'ci-local-import','source_commit':source['commit'],
            'source_tree':source['tree'],'ci':identity,'files':rows,'total_bytes':total,
            'native_resources':binary,'import_bindings':bindings,'pipeline':pipeline,
            'build_info':build_info,'private_regular_inputs':True,'external_links_allowed':False,
            'scope':'Actual same-checkout raw/import/resource/UID bindings before and after native execution. Generated hashes are CI observations, not Git blobs or decoded visual acceptance.'}

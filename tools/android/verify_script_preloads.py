#!/usr/bin/env python3
"""Cross-check literal GDScript preload/extends bindings in source against an exact Android PCK.

The unit of evidence is a source binding AND the referenced resource in the pack,
not a title that opened or a source directory test. Dynamic load() calls, native
code and complete GDScript syntax are intentionally not inferred here.
"""
import argparse
import ast
import hashlib
import json
import posixpath
import re
import subprocess
from pathlib import Path
try:
    from .verify_pack_closure import packed_entries, read_exact
except ImportError:  # Direct command line, not package import.
    from verify_pack_closure import packed_entries, read_exact

def tokens(s):
    # Single-pass lexer for identifiers and quoted paths. Treat entire strings
    # as opaque tokens so comments or quoted documentation cannot introduce
    # pretend hard dependencies. A source file is read-only; no evaluation.
    n=len(s);i=0
    while i<n:
        ch=s[i];start=i
        if ch.isspace():
            i+=1;continue
        if ch=="#":
            j=s.find("\n",i);i=n if j<0 else j+1;continue
        if ch in ("'", '"'):
            delim=ch*3 if s.startswith(ch*3,i) else ch
            i+=len(delim)
            while i<n and not s.startswith(delim,i):
                i+=2 if s[i]=="\\" else 1
            i=min(i+len(delim),n)
            yield "literal",s[start:i],start
        elif ch=="_" or ch.isalpha():
            i+=1
            while i<n and (s[i]=="_" or s[i].isalnum()):i+=1
            yield "name",s[start:i],start
        else:
            i+=1
            yield "other",ch,start


def source_bindings(s):
    # Skip comments/triple-quoted documentation as entire tokens; a path
    # described inside a string literal is NOT an actual GDScript preload.
    seq=list(tokens(s))
    for i,(kind,val,start) in enumerate(seq):
        if kind!='name':continue
        if val=='preload' and i+3<len(seq) and seq[i+1][1]=='(' and seq[i+2][0]=='literal' and seq[i+3][1]==')':
            arg=seq[i+2][1]
        elif val=='extends' and i+1<len(seq) and seq[i+1][0]=='literal':
            arg=seq[i+1][1]
        else:continue
        v=ast.literal_eval(arg)
        if isinstance(v,str):
            yield val,v,s.count('\n',0,start)+1


def binding_path(module, reference):
    if reference.startswith('uid://'):
        return None  # report separately; an Android file name cannot prove a UID.
    if reference.startswith('res://'):
        name=reference[6:]
    else:
        name=posixpath.join(posixpath.dirname(module),reference)
    name=posixpath.normpath(name)
    if name.startswith('/') or name=='..' or name.startswith('../') or '://' in name:
        raise ValueError('Unresolved/non-project GDScript dependency: '+reference)
    return name


def remap_targets(descriptor, raw, names):
    dest=re.findall(rb'^path(?:\.[^\s=]+)?="res://([^"]+)"',raw,re.M)
    if not dest:raise ValueError('No file in Godot remap/import descriptor: '+descriptor)
    missing=[p.decode('utf-8') for p in dest if p.decode('utf-8') not in names]
    if missing:raise ValueError('Missing compiled/imported path from '+descriptor+': '+', '.join(missing))
    return len(dest)


def inspect(root, entries):
    root=Path(root)
    modules={path[:-6] if path.endswith('.gd.remap') else path for path in entries
             if path.endswith(('.gd','.gd.remap'))}
    if not modules:
        raise ValueError('No packaged GDScript modules were found')
    missing=[]
    unresolved_uid=[]
    count=0
    targets=set()
    for mod in sorted(modules):
        src=root/mod
        if not src.is_file():raise ValueError('Pack has a script absent from matching checkout: '+mod)
        for how,raw,line in source_bindings(src.read_text('utf-8')):
            key=binding_path(mod,raw)
            if key is None:
                unresolved_uid.append([mod,line,raw]);continue
            count+=1;targets.add(key)
            source_name=key;options=(source_name,source_name+'.remap',source_name+'.import')
            if not any(n in entries for n in options):
                missing.append({'caller':mod,'line':line,'binding':how,'missing':'res://'+key})
    return {'scripts_scanned':len(modules),'literal_bindings':count,'distinct_targets':len(targets),
            'missing':missing,'uid_references_not_file_verified':unresolved_uid}


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument('pck',type=Path);p.add_argument('--source',type=Path,required=True)
    p.add_argument('--sha256',required=True,help='Previously recorded SHA256 of the exact exported PCK')
    a=p.parse_args()
    if not re.fullmatch('[0-9a-f]{64}',a.sha256):p.error('Expected complete lowercase SHA256')
    with a.pck.open('rb') as f:
        if hashlib.file_digest(f,'sha256').hexdigest()!=a.sha256:raise ValueError('Wrong PCK bytes')
        entries={k:(off,n) for k,off,n in packed_entries(f)}
        if 'assets/build_info.json' not in entries:raise ValueError('No source identity in tested PCK')
        off,n=entries['assets/build_info.json'];f.seek(off);info=json.loads(read_exact(f,n))
        mappings=0;descriptors=0
        for name,(off,n) in entries.items():
            if not name.endswith(('.remap','.import')):continue
            if n>1024*1024:raise ValueError('Unsupported large remap/import descriptor')
            f.seek(off);mappings+=remap_targets(name,read_exact(f,n),entries);descriptors+=1
    commit=subprocess.check_output(['git','-C',str(a.source),'rev-parse','HEAD'],text=True).strip()
    if info.get('source_commit')!=commit:raise ValueError('Supplied source is not the build commit recorded in this PCK')
    modules=sorted({name[:-6] if name.endswith('.gd.remap') else name for name in entries
                    if name.endswith(('.gd','.gd.remap'))})
    subprocess.run(['git','-C',str(a.source),'ls-files','--error-unmatch','--',*modules],
                   stdout=subprocess.DEVNULL,check=True)
    subprocess.run(['git','-C',str(a.source),'diff','--quiet','HEAD','--',*modules],check=True)
    result=inspect(a.source,entries);result.update({'pck_sha256':a.sha256,'source_commit':commit,
        'remap_import_descriptors':descriptors,'compiled_import_targets':mappings,
        'scope':'Literal GDScript preload and path-based extends only; not dynamic load, UID, shader, or runtime acceptance.'})
    print(json.dumps(result,sort_keys=True))
    return int(bool(result['missing'] or result['uid_references_not_file_verified']))


if __name__=='__main__':
    raise SystemExit(main())

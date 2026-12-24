#!/usr/bin/env python3
"""Repack an isolated Godot export staging tree with byte-identical decoded resources.

Run after imports, before packaging. Without --apply only reports. Limit to paths
present in a baseline native export's log if --pack-log is provided. Never
rewrites meshes, normals, animation, textures, or any other resource fields.
"""
import argparse, ctypes as C, ctypes.util, hashlib, json, os, re, stat, struct, tempfile
from pathlib import Path

U = C.c_size_t
LIB = C.CDLL(ctypes.util.find_library('zstd') or 'libzstd.so.1')
for sym, args, ret in [('ZSTD_compressBound',[U],U),('ZSTD_compress',[C.c_void_p,U,C.c_void_p,U,C.c_int],U),('ZSTD_decompress',[C.c_void_p,U,C.c_void_p,U],U),('ZSTD_isError',[U],C.c_uint)]:
    f=getattr(LIB,sym); f.argtypes=args; f.restype=ret

def checked(n):
    if LIB.ZSTD_isError(n): raise ValueError('Invalid Zstandard stream')
    return n

def unpack(data):
    if len(data)<24 or data[:4] != b'RSCC' or data[-4:] != b'RSCC': raise ValueError('Not a stock compressed resource')
    mode,block,size=struct.unpack_from('<III',data,4)
    if mode!=2 or not 0 < block <= (1<<24) or size > (1<<29): raise ValueError('Unsupported resource')
    count=size//block+1
    if 16+count*4 > len(data)-4: raise ValueError('Invalid block table size')
    lens=struct.unpack_from(f'<{count}I',data,16); at=16+count*4
    if sum(lens)+at !=len(data)-4: raise ValueError('Invalid block table')
    out=bytearray(); buf=C.create_string_buffer(block)
    for length in lens:
        n=min(block,size-len(out))
        if checked(LIB.ZSTD_decompress(buf,block,data[at:at+length],length)) != n: raise ValueError('Decoded block size differs')
        out.extend(buf.raw[:n]); at+=length
    return bytes(out)

def pack(raw,block,level):
    capacity=LIB.ZSTD_compressBound(block); buf=C.create_string_buffer(capacity); chunks=[]
    for i in range(len(raw)//block+1):
        src=raw[i*block:(i+1)*block]
        n=checked(LIB.ZSTD_compress(buf,capacity,src,len(src),level))
        chunks.append(buf.raw[:n])
    return b'RSCC'+struct.pack('<III',2,block,len(raw))+ struct.pack(f'<{len(chunks)}I',*(len(b) for b in chunks))+b''.join(chunks)+b'RSCC'

def process(root,apply,paths):
    entries=[]
    for rel in paths:
        p=root/rel
        if not p.is_file() or p.is_symlink() or not p.resolve().is_relative_to(root): continue
        data=p.read_bytes()
        if len(data)<8192 or data[:8] != b'RSCC\x02\x00\x00\x00': continue
        raw=unpack(data); candidate=pack(raw,32768,17)
        if len(candidate)>=len(data): continue
        if unpack(candidate)!=raw: raise ValueError('Round-trip differs: '+rel)
        if apply:
            with tempfile.NamedTemporaryFile(dir=p.parent,delete=False) as tmp:
                try:
                    tmp.write(candidate);tmp.flush();os.fchmod(tmp.fileno(),stat.S_IMODE(p.stat().st_mode))
                except BaseException:
                    os.unlink(tmp.name);raise
            os.replace(tmp.name,p)
        entries.append(dict(path=rel,before=len(data),after=len(candidate),saved=len(data)-len(candidate),decoded=len(raw),sha256=hashlib.sha256(raw).hexdigest()))
    return entries

def main():
    a=argparse.ArgumentParser(description=__doc__);a.add_argument('--project',type=Path,required=True);a.add_argument('--pack-log',type=Path);a.add_argument('--apply',action='store_true');a.add_argument('--report',type=Path);args=a.parse_args()
    root=args.project.resolve()
    if not(root/'project.godot').is_file(): a.error('Project root must contain project.godot')
    if args.pack_log:
        ansi=re.sub(r'\x1b\[[0-9;]*m','',args.pack_log.read_text(errors='replace'))
        paths=sorted({p for p in re.findall(r'Storing File: res://([^\r\n]+)',ansi) if p.endswith(('.scn','.res'))})
    else:
        paths=sorted({str(p.relative_to(root)) for folder in ['assets','game','.godot/imported'] for ext in ['*.scn','*.res'] for p in (root/folder).rglob(ext)})
    files=process(root,args.apply,paths);report=dict(count=len(files),before=sum(e['before'] for e in files),after=sum(e['after'] for e in files),saved=sum(e['saved'] for e in files),files=files)
    if args.report: args.report.write_text(json.dumps(report,indent=2)+'\n')
    print(json.dumps({k:v for k,v in report.items() if k!='files'}))
if __name__=='__main__': main()

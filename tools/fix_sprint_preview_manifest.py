#!/usr/bin/env python3
"""Finalize the *unsigned* Godot 4.6.3 quick export before zipalign/Android signing.

Work around the exporter's duplicate provider authorities; only rewrite the
verified AndroidX startup provider XML attribute. No runtime or signing bypass.
"""
from __future__ import annotations
import argparse
import hashlib
import re
import struct
import subprocess
from pathlib import Path
from zipfile import ZipFile

PACKAGE = "com.orom.stillwaters.sprintpreview"
ANDROID = "http://schemas.android.com/apk/res/android"
TEMPLATE = "e91ef7e517e73aec1ddcc4c455c5fd53de1837c240a7c520ac438b73874b54c1"
ICON = "res/mipmap-anydpi-v26/themed_icon.xml"
NO = 0xFFFFFFFF

def need(condition, msg):
    if not condition:
        raise ValueError(msg)

def fix_axml(src):
    """Keep every existing string index; insert one new UTF-16 string and retarget one attribute."""
    u16=lambda i: struct.unpack_from("<H",src,i)[0]
    u32=lambda i: struct.unpack_from("<I",src,i)[0]
    need((u16(0),u16(2),u32(4)) == (3,8,len(src)), "Expected whole binary Android XML")
    pos=8
    need((u16(pos),u16(pos+2)) == (1,28), "Expected leading Godot string pool")
    count,styles,flags,beg,stylebeg=struct.unpack_from("<IIIII",src,pos+8)
    size=u32(pos+4)
    need(styles==0 and flags==0 and stylebeg==0 and beg==28+4*count and size%4==0 and pos+size<=len(src), "Unsupported string pool layout")
    strings=[]
    for i in range(count):
        start=pos+beg+u32(pos+28+i*4)
        length=u16(start)
        if length & 0x8000:
            length=((length & 0x7fff)<<16)|u16(start+2)
            start+=2
        stop=start+2+2*length
        need(stop+2<=pos+size and u16(stop)==0,"Invalid string pool member")
        strings.append(src[start+2:stop].decode("utf-16-le"))
    source_id=[]
    providers={}
    off=pos+size
    stack=[]
    while off<len(src):
        kind,h,sz=struct.unpack_from("<HHI",src,off)
        need(8<=h<=sz and off+sz<=len(src),"Invalid XML chunk")
        if kind==0x102:
            need(h==16 and sz>=36,"Unexpected element header")
            name=strings[u32(off+20)]
            aid,aw,n=struct.unpack_from("<HHH",src,off+24)
            need(aw==20 and aid>=20 and 16+aid+n*aw<=sz,"Unexpected attribute layout")
            attrs={}
            for j in range(n):
                a=off+16+aid+j*aw
                ns,attr,raw,typed_size,zero,typ,val=struct.unpack_from("<IIIHBBI",src,a)
                key=(None if ns==NO else strings[ns],strings[attr])
                need(key not in attrs and typed_size==8 and zero==0,"Unexpected XML attribute")
                attrs[key]=(a,raw,typ,val)
            if not stack and name=="manifest":
                a,raw,typ,val=attrs[(None,"package")]
                need(typ==3,"Missing package")
                source_id.append(strings[val])
            if stack==["manifest","application"] and name=="provider":
                _,_,typ,v=attrs[(ANDROID,"name")]
                need(typ==3,"Missing provider class")
                owner=strings[v]
                need(owner not in providers,"Duplicate provider class")
                a,raw,typ,val=attrs[(ANDROID,"authorities")]
                need(typ==3 and (raw==NO or strings[raw]==strings[val]),"Unexpected authority type")
                _,_,typ,exported=attrs[(ANDROID,"exported")]
                need(typ==18 and exported==0,"Exported provider is not supported")
                providers[owner]=(a,raw,strings[val])
            stack.append(name)
        elif kind==0x103:
            need(stack and stack.pop()==strings[u32(off+20)],"Unmatched XML element")
        off+=sz
    need(not stack and source_id==[PACKAGE],"Wrong package or incomplete manifest")
    file_class="androidx.core.content.FileProvider"
    init_class="androidx.startup.InitializationProvider"
    need(set(providers)=={file_class,init_class},"Unexpected providers")
    before=PACKAGE+".fileprovider"
    after=PACKAGE+".androidx-startup"
    need(providers[file_class][2]==before,"Unexpected file provider authority")
    at, raw, value=providers[init_class]
    if value==after: return src
    need(value==before,"Not the affected Godot quick export")
    tail=bytearray(src[pos+size:])
    at-=pos+size
    if raw!=NO: struct.pack_into("<I",tail,at+8,count)
    struct.pack_into("<I",tail,at+16,count)
    encoded=struct.pack("<H",len(after))+after.encode("utf-16-le")+b"\0\0"
    encoded+=b"\0"*(-len(encoded)%4)
    pool=bytearray(src[pos:pos+beg])+struct.pack("<I",size-beg)+src[pos+beg:pos+size]+encoded
    struct.pack_into("<I",pool,4,len(pool));struct.pack_into("<I",pool,8,count+1)
    struct.pack_into("<I",pool,20,beg+4)
    out=bytearray(src[:8])+pool+tail
    struct.pack_into("<I",out,4,len(out))
    return bytes(out)

def require_unsigned_layout(path):
    """Fail closed: only Godot's contiguous last member followed immediately by CD.

    Reject signature metadata even if a signed archive is damaged and normal
    apksigner verification fails. Do not transform general-purpose ZIP layouts.
    """
    with ZipFile(path) as archive, path.open("rb") as raw:
        rows=archive.infolist()
        need(rows and len(rows)==len(set(archive.namelist())),"Empty or duplicate ZIP members")
        need(not any(re.fullmatch(r"META-INF/(?:MANIFEST\.MF|[^/]+\.(?:SF|RSA|DSA|EC)|SIG-[^/]+)",
                                  r.filename,re.I) for r in rows),"Unexpected JAR signature metadata")
        cd=archive.start_dir
        need(cd>=16,"Short ZIP file")
        raw.seek(cd-16)
        need(raw.read(16)!=b"APK Sig Block 42","Refusing an APK Signing Block")
        last=max(rows,key=lambda i:i.header_offset)
        raw.seek(last.header_offset)
        header=raw.read(30)
        need(len(header)==30 and header[:4]==b"PK\x03\x04" and not (last.flag_bits & 8),
             "Not a simple Godot unsigned export")
        filename_length,extra=struct.unpack_from("<HH",header,26)
        end=last.header_offset+30+filename_length+extra+last.compress_size
        need(end==cd,"Unexpected data before the central directory")

def finalize(source, template, output, signer):
    need(source.is_file() and not output.exists(),"Use an existing unsigned input and a new output")
    require_unsigned_layout(source)
    need(subprocess.run([str(signer),"verify",str(source)],capture_output=True).returncode!=0,"Refusing signed input")
    with template.open("rb") as f:
        need(hashlib.file_digest(f,"sha256").hexdigest()==TEMPLATE,"Unexpected Godot 4.6.3 release template")
    with ZipFile(source) as z,ZipFile(template) as t:
        names=z.namelist()
        need(len(names)==len(set(names)) and "assets/assets.sparsepck" in names,"Unexpected input APK")
        icon_ids = {
            ("0x7f0a0001", "mipmap/icon_background"),
            ("0x7f0a0002", "mipmap/icon_foreground"),
            ("0x7f0a0003", "mipmap/icon_monochrome"),
            ("0x7f0a0004", "mipmap/themed_icon"),
        }
        aapt = signer.resolve().with_name("aapt2")
        for apk in [source, template]:
            table = subprocess.run([str(aapt), "dump", "resources", str(apk)], check=True,
                                   stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True).stdout
            need(icon_ids <= set(re.findall(r"resource (0x[0-9a-f]+) (mipmap/\w+)",table)),
                 "Incompatible themed icon resource IDs")
        info=z.read("AndroidManifest.xml")
        fixed=fix_axml(info)
        need(fix_axml(fixed)==fixed,"Manifest check after transformation failed")
        # Some simple exports omit the themed drawable referenced by resources.arsc.
        # Godot's corresponding Godot 4.6.3 template uses identical resource IDs.
        with ZipFile(output,"x") as w:
            for item in z.infolist():
                w.writestr(item, fixed if item.filename=="AndroidManifest.xml" else z.read(item))
            if ICON not in names:
                w.writestr(t.getinfo(ICON),t.read(ICON))
        print("Manifest before/after SHA256:", hashlib.sha256(info).hexdigest(), hashlib.sha256(fixed).hexdigest())
        print("All original non-manifest entries unchanged; zipalign and signing still required.")

if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__)
    for arg in ("unsigned","template","output","apksigner"): p.add_argument(arg,type=Path)
    o=p.parse_args()
    finalize(o.unsigned,o.template,o.output,o.apksigner)

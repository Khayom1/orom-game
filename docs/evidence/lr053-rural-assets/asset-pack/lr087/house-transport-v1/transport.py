#!/usr/bin/env python3
"""Pinned LR-097 asset transport; restores exact standard GLB bytes before import."""
from argparse import ArgumentParser
from collections import Counter
from dataclasses import dataclass
from hashlib import sha1, sha256
from io import BytesIO
from pathlib import Path
import json
import struct
import zipfile
import zlib

REQUEST = "09a557063245b8ff5a7da2e96b9dae0f88660aaa"
SOURCE = {
    "houses": "ec2a1e2b011cda50d00bdc0f45e03d72f521f2c3",
    "houses-index-v1": "5483668ead48cec9de0b35c5ce4fc8fbe9b8b5ab",
    "houses-threshold-v1": "f737c298592d4a77d4ff2b44c18de1a3699f26aa",
    "houses-entry-index-v2": "e8ee2e0b7fb434e1c4730cf6cfd53fee12e949ea",
}
ASSET = {
    "houses-index-v1/du_hujra_far_indexed.glb": (44472, "be41036e7a1d2782f9e3fdeddbd4b093d87a1622ecd402bdef01728c9713d99d", "11f2c63a4072e440d0f28cdd5fc6e803e7a1e657"),
    "houses/du_hujra_far.glb": (57420, "d7627b0153675d9b7e89ca2536be7cfd1c3c03305736409cb9f6b3ca12e384cf", "11f10f13c1b4e7f0ebc565649028d88a4449da5b"),
    "houses-index-v1/du_hujra_near_indexed.glb": (142276, "325819e2003ed1df17938e90a1f6cd9ea73670433317cbe97e884fc79877d324", "14c0914c496e5f9f8cb40080a1cdd112f8dea771"),
    "houses/du_hujra_near.glb": (177368, "16212994471d076b7000aab326a1b2e2e6f2fbb6d11244b91cbdfc9811446b07", "0c7d6dd6c234ac338c277105bbeef8b9d7abb427"),
    "houses-index-v1/gil_i_safed_far_indexed.glb": (24316, "a57eb62102660d33d3fe1098bc14236d6d32ece5e2a6a87d758a78fd714c3e45", "f406f078b0c3c0c4ae790444d6b756d9d5650e8a"),
    "houses/gil_i_safed_far.glb": (31712, "5db1c1a0f278b0ec978405f19cdf88a9f44b21961f9f2560f6b7b598c99e8c4d", "bf4b94e014b92532fd4d0860ab26dcfdac174c10"),
    "houses-index-v1/gil_i_safed_near_indexed.glb": (69512, "d45c920792a225b796163eaf2ed6d5fe3d7332dc779bf49d528d80d0e787d046", "b20431b8b3da6ece81f734ddbb604cdbe70a0644"),
    "houses/gil_i_safed_near.glb": (87120, "0c95a02231f0514e3db1dfc2f28e83c821f3c92788fb0610abfb7753c0d74a16", "e01acff3c649d5056be8ca9a5caee9872808ce66"),
    "houses-index-v1/havlii_bogh_far_indexed.glb": (38880, "118b961ee4a016a6a0792a62e8e981bca189d349f99fd01048ac6b1fdfd33dd9", "b02222f15b9d2f7962a803598b4477b270067538"),
    "houses/havlii_bogh_far.glb": (50864, "2626dc172003d70d4a19ff0635884d60dd2fad5fb0745b540d89136f44a6a7d0", "1911aefd03c63898c87b9496a869ccd6d2d2d104"),
    "houses-index-v1/havlii_bogh_near_indexed.glb": (139340, "181aea6840fa1cb82c2a02c4cd783782e12c6c62acf5f6a42c448793908bd811", "fb2db6f9e8ddd45f555bd89728820b4623597b7d"),
    "houses/havlii_bogh_near.glb": (175140, "ede787c13309feeafe5359699122336d17bda313ba504b1333c31f16529492e6", "b4fc1b9f0b8c3985d86bbea2763f3b3ad667b17a"),
    "houses-entry-index-v2/du_hujra_entry_near_indexed.glb": (139820, "1df7f6414f8ee2cf639449986b4e4422216bd41b1df4495464668b25405bea0c", "e44e7f27f1e1aa87b310df7702e99df529e9e5cc"),
    "houses-threshold-v1/near/du_hujra_near.glb": (174408, "72a7e0d6d862045495999b098aa57685f48c375eed1e983ece67733a0685ce06", "7f83e79c21162498fbea76185c453f7dc84769e6"),
    "houses-entry-index-v2/gil_i_safed_entry_near_indexed.glb": (67912, "99023c5461092629891112b388db3819242c56aa2777f6be483364f67f0058eb", "a0671adc3e426bbb2dab272ab0349d247fcc494a"),
    "houses-threshold-v1/near/gil_i_safed_near.glb": (85172, "ca543af612ab50eda1bde8a58fe48d18d24ebf0a94dbd23aed5641c392ef99ed", "e798efc0b7350e04bf12514432df58642c879497"),
    "houses-entry-index-v2/havlii_bogh_entry_near_indexed.glb": (136940, "b222981bb58c17efaf1db590f026d18a98f015fb216766a1f7a2625bbe991129", "5039d5277e7696823aae84a32c923f5a81f3d218"),
    "houses-threshold-v1/near/havlii_bogh_near.glb": (172244, "b0e1174e2b1aaa25ef42c4d36c1bc2675bc728e8e50d316e26c62ccfa8aa6c7b", "ac5be3bc6cab067b6f7fd7233c2ce0507d9777dc"),
    "houses-threshold-v1/ramps/du_hujra_threshold.glb": (3616, "0d9c85fc8e1e7f9fb807944126b1a94a4e959c07c706d71634a3277919f68239", "804959e0e2b01a47dd2c08d468942ea10da4f5c7"),
    "houses-threshold-v1/ramps/gil_i_safed_threshold.glb": (2268, "0eb3c2f87ff4980301423443d4ab80f52ebb09be2666e2e798278c6a11d18cc9", "6c41c6794dbfb837b8014420dff74e975e9d5c1f"),
    "houses-threshold-v1/ramps/havlii_bogh_threshold.glb": (3620, "6732cf56d0ad1fa89bb8e4f4463404c97c7b8550eceb3a38ca0ba99c35434697", "fe135d46cb0ec2e4762b6a4782e10bd25427871c"),
}
# Values are the exact unindexed comparison GLBs, not runtime selections.
SETS = {
    "stock-index-v1": {
        "houses-index-v1/du_hujra_far_indexed.glb": "houses/du_hujra_far.glb",
        "houses-index-v1/du_hujra_near_indexed.glb": "houses/du_hujra_near.glb",
        "houses-index-v1/gil_i_safed_far_indexed.glb": "houses/gil_i_safed_far.glb",
        "houses-index-v1/gil_i_safed_near_indexed.glb": "houses/gil_i_safed_near.glb",
        "houses-index-v1/havlii_bogh_far_indexed.glb": "houses/havlii_bogh_far.glb",
        "houses-index-v1/havlii_bogh_near_indexed.glb": "houses/havlii_bogh_near.glb",
    },
    "entry-index-v2": {
        "houses-entry-index-v2/du_hujra_entry_near_indexed.glb": "houses-threshold-v1/near/du_hujra_near.glb",
        "houses-entry-index-v2/gil_i_safed_entry_near_indexed.glb": "houses-threshold-v1/near/gil_i_safed_near.glb",
        "houses-entry-index-v2/havlii_bogh_entry_near_indexed.glb": "houses-threshold-v1/near/havlii_bogh_near.glb",
        "houses-threshold-v1/ramps/du_hujra_threshold.glb": "houses-threshold-v1/ramps/du_hujra_threshold.glb",
        "houses-threshold-v1/ramps/gil_i_safed_threshold.glb": "houses-threshold-v1/ramps/gil_i_safed_threshold.glb",
        "houses-threshold-v1/ramps/havlii_bogh_threshold.glb": "houses-threshold-v1/ramps/havlii_bogh_threshold.glb",
        "houses/du_hujra_far.glb": "houses/du_hujra_far.glb",
        "houses/gil_i_safed_far.glb": "houses/gil_i_safed_far.glb",
        "houses/havlii_bogh_far.glb": "houses/havlii_bogh_far.glb",
    },
}
TAG = b"OROM-J2-ASSET-1\x00"
ZIP_ENTRIES = ("transport.json", "streams.bin")
LEVELS = (1,3,6,9)
LIMIT = 2 * 1024 * 1024
TYPE = {"POSITION":("VEC3",5126,12),"NORMAL":("VEC3",5126,12),
        "COLOR_0":("VEC4",5121,4),"indices":("SCALAR",5123,2)}


def need(ok, why):
    if not ok:
        raise ValueError(why)


def sha(data):
    return sha256(data).hexdigest()


def blob(data):
    return sha1(f"blob {len(data)}\x00".encode()+data).hexdigest()


def doc(value):
    return (json.dumps(value,sort_keys=True,separators=(",",":"),ensure_ascii=False)+"\n").encode()


def admitted(name,data):
    size,digest,git = ASSET[name]
    need(len(data)==size and sha(data)==digest and blob(data)==git, "asset mismatch: "+name)
    return data


def load(names, root, threshold):
    result = {}
    for n in names:
        kind,inner = n.split("/",1)
        folder = threshold if kind=="houses-threshold-v1" else root/kind
        p = folder/inner
        need(not folder.is_symlink() and not p.is_symlink() and p.is_file() and
             p.resolve().is_relative_to(folder.resolve()) and p.stat().st_size==ASSET[n][0],
             "wrong source file: "+n)
        result[n] = admitted(n,p.read_bytes())
    return result


@dataclass(frozen=True)
class Block:
    start: int
    kind: str
    width: int
    count: int
    vertex_count: int

    @property
    def end(self):
        return self.start + self.count*self.width


class Reader:
    def __init__(self, data):
        self.raw, self.at = data, 0

    def take(self, n):
        need(isinstance(n,int) and 0<=n<=len(self.raw)-self.at, "truncated storage stream")
        p = self.at
        self.at += n
        return self.raw[p:p+n]

    def finished(self):
        need(self.at == len(self.raw), "extra storage bytes")


def prefix(source, total):
    head = source.take(20)
    magic,version,size,n,json_tag = struct.unpack("<4sIII4s",head)
    need(magic==b"glTF" and version==2 and size==total and json_tag==b"JSON" and
         n%4==0 and 24<n<8192 and n+28<size, "unsupported GLB header")
    js, binary = source.take(n), source.take(8)
    length,tag = struct.unpack("<I4s",binary)
    need(length==size-28-n and tag==b"BIN\x00" and length%4==0, "unsupported GLB BIN")
    return head+js+binary,json.loads(js),length


def layout(d,n):
    need(set(d)=={"asset","scene","scenes","nodes","meshes","materials","buffers","bufferViews","accessors"}
         and d["buffers"]==[{"byteLength":n}], "unsupported document")
    accessors,views = d["accessors"],d["bufferViews"]
    bs,seen,used = [],set(),set()
    counts = Counter()
    for m in d["meshes"]:
        need(len(m["primitives"])==1, "unexpected mesh")
        p, = m["primitives"]
        aa = p["attributes"]
        need(set(aa)=={"POSITION","NORMAL","COLOR_0"} and set(p)<={"attributes","material","mode","indices"}
             and p.get("mode",4)==4 and p["material"]==0, "primitive requires pinned triangle form")
        count = accessors[aa["POSITION"]]["count"]
        need(0<count<65535,"vertex count")
        for kind,i in {**aa, **({"indices":p["indices"]} if "indices" in p else {})}.items():
            a = accessors[i]
            view_idx = a["bufferView"]
            v = views[view_idx]
            shape,component,width = TYPE[kind]
            items = a["count"]
            need(0<=i<len(accessors) and i not in seen and 0<=view_idx<len(views) and view_idx not in used,
                 "shared or invalid accessor")
            need((a["type"],a["componentType"],a.get("normalized",False))==(shape,component,kind=="COLOR_0")
                 and not a.get("byteOffset",0) and "sparse" not in a, "attribute form")
            need(set(v)=={"buffer","byteLength","byteOffset","target"} and v["buffer"]==0 and
                 v["target"]==(34963 if kind=="indices" else 34962) and
                 v["byteOffset"]>=0 and v["byteOffset"]%4==0 and 0<items<65535 and
                 items*width==v["byteLength"] and v["byteOffset"]+v["byteLength"]<=n, "view form")
            need(items==count if kind!="indices" else items%3==0,"attribute count")
            seen.add(i); used.add(view_idx)
            bs.append(Block(v["byteOffset"],kind,width,items,count))
        corners = accessors[p["indices"]]["count"] if "indices" in p else count
        need(corners%3==0, "incomplete triangle")
        counts.update({"primitives":1,"vertex_rows":count,"triangles":corners//3})
    need(len(seen)==len(accessors)==len(used)==len(views),"orphaned accessor")
    end = 0
    bs.sort(key=lambda b:b.start)
    for b in bs:
        need(b.start == (end+3)&~3,"aliased, strided or orphaned buffer")
        end = b.end
    need(n == (end+3)&~3,"unreferenced BIN tail")
    return bs,dict(counts)


def words(data,w):
    return [r[0] for r in struct.iter_unpack(f"<{w}s",data)]


def lanes(data):
    return data[::2]+data[1::2]


def wide(source,n):
    lo,hi = source.take(n),source.take(n)
    return [a+(b<<8) for a,b in zip(lo,hi,strict=True)]


def codes16(ids):
    return lanes(struct.pack(f"<{len(ids)}H",*ids))


def palette(rows):
    seen,indices = {},[]
    for elem in rows:
        indices.append(seen.setdefault(elem,len(seen)))
    n = len(seen)
    need(0<n<65536,"palette capacity")
    return struct.pack("<H",n)+b"".join(seen)+(bytes(indices) if n<=256 else codes16(indices))


def unpalette(source,n,w):
    count, = struct.unpack("<H",source.take(2))
    need(0<count<=n,"palette count")
    colors = words(source.take(count*w),w)
    need(len(set(colors))==count,"duplicate palette word")
    ids = list(source.take(n)) if count<=256 else wide(source,n)
    need(list(dict.fromkeys(ids))==list(range(count)),"unreferenced or noncanonical palette")
    return [colors[i] for i in ids]


def filter_block(b, block):
    if block.kind=="COLOR_0":
        return b
    if block.kind=="NORMAL":
        return palette(words(b,12))
    if block.kind=="POSITION":
        p = list(struct.iter_unpack("<4s4s4s",b))
        return b"".join(palette(axis) for axis in zip(*p))
    seen, codes = 0,[]
    for i, in struct.iter_unpack("<H",b):
        need(i<=seen,"unsupported index order")
        if i==seen:
            codes.append(0)
            seen+=1
        else:
            codes.append(seen-i)
    need(seen==block.vertex_count,"missing index vertex")
    return codes16(codes)


def unfilter_block(source,block):
    n = block.count
    if block.kind=="COLOR_0":
        return source.take(n*4)
    if block.kind=="NORMAL":
        return b"".join(unpalette(source,n,12))
    if block.kind=="POSITION":
        return b"".join(b"".join(p) for p in zip(*(unpalette(source,n,4) for _ in range(3)),strict=True))
    seen, indices = 0,[]
    for code in wide(source,n):
        need(code<=seen and (code or seen<block.vertex_count),"illegal index prediction")
        indices.append(seen-code)
        seen += code==0
    need(seen==block.vertex_count,"incomplete index prediction")
    return struct.pack(f"<{n}H",*indices)


def filter_asset(raw):
    source = Reader(raw)
    p,d,n = prefix(source,len(raw))
    bin = source.take(n)
    source.finished()
    specs,cost = layout(d,n)
    result = bytearray(p)
    end = 0
    for b in specs:
        need(not any(bin[end:b.start]),"nonzero view padding")
        result.extend(filter_block(bin[b.start:b.end],b))
        end = b.end
    need(not any(bin[end:]),"nonzero tail padding")
    return bytes(result),cost


def unfilter_asset(reader,name):
    p,d,n = prefix(reader,ASSET[name][0])
    specs,_ = layout(d,n)
    binary=bytearray(n)
    for b in specs:
        data=unfilter_block(reader,b)
        need(len(data)==b.end-b.start,"storage block length mismatch")
        binary[b.start:b.end] = data
    return admitted(name,p+binary)


def manifest(variant):
    return doc({"format":"OROM off-device DEFLATE transport 1", "variant":variant,
                "request_commit":REQUEST, "source_commits":SOURCE,
                "restore":[{"path":n,"bytes":ASSET[n][0],"sha256":ASSET[n][1],"git_blob":ASSET[n][2]}
                           for n in SETS[variant]],
                "scope":"Exact GLB storage only. Use the separately pinned native intake and collision "
                         "contracts. Do not ship this ZIP or decoder to the game."})


def zip_bytes(entries,level):
    out=BytesIO()
    with zipfile.ZipFile(out,"w",compression=zipfile.ZIP_DEFLATED,compresslevel=level,allowZip64=False) as z:
        for name,payload in entries:
            meta = zipfile.ZipInfo(name,date_time=(1980,1,1,0,0,0))
            meta.create_system = 3
            meta.external_attr = 0o100644 << 16
            z.writestr(meta,payload,compress_type=zipfile.ZIP_DEFLATED,compresslevel=level)
    return out.getvalue()


def encode(variant, assets, level=6):
    need(list(assets)==list(SETS[variant]), "wrong variant files or order")
    blocks = [filter_asset(admitted(n,raw))[0] for n,raw in assets.items()]
    return zip_bytes(list(zip(ZIP_ENTRIES,(manifest(variant),TAG+b"".join(blocks)))),level)


def decode(variant, archive):
    need(len(archive)<LIMIT,"oversized ZIP")
    with zipfile.ZipFile(BytesIO(archive),"r") as z:
        members = z.infolist()
        need(tuple(m.filename for m in members)==ZIP_ENTRIES and not z.comment and
             all(m.compress_type==zipfile.ZIP_DEFLATED and not m.flag_bits and
                 not m.extra and not m.comment and 0<m.file_size<LIMIT and
                 m.external_attr==0o100644<<16 for m in members),"unexpected ZIP entries")
        need(z.read(members[0])==manifest(variant),"wrong exact variant manifest")
        reader = Reader(z.read(members[1]))
        need(reader.take(len(TAG))==TAG,"wrong stream version")
        files = {n:unfilter_asset(reader,n) for n in SETS[variant]}
        reader.finished()
        return files

def deflate(data,level):
    enc = zlib.compressobj(level,wbits=-15)
    return len(enc.compress(data)+enc.flush())


def restored_stats(files):
    data=Counter()
    for raw in files.values():
        source = Reader(raw)
        _,d,bin_bytes = prefix(source,len(raw))
        _,st = layout(d,bin_bytes)
        data.update(st)
        data.update({"files":1, "glb_bytes":len(raw), "bin_bytes":bin_bytes})
    return dict(data)


def normal_zip(files, metadata, level):
    return zip_bytes([("contents.json",metadata),*files.items()],level)


def solid_zip(payload, metadata, level):
    return zip_bytes([("contents.json",metadata),("streams.bin",payload)],level)


def measured(variant,root,threshold):
    before = load(SETS[variant].values(),root,threshold)
    selected = load(SETS[variant],root,threshold)
    a,b = tuple(before.values()),tuple(selected.values())
    original_stream = [filter_asset(r)[0] for r in a]
    original_manifest = doc({"comparison":"original art, not the selected indexed tier",
                             "records":[(n,*ASSET[n]) for n in before]})
    selected_manifest = manifest(variant)
    totals = {}
    for n in LEVELS:
        deliverable = encode(variant,selected,n)
        need(decode(variant,deliverable) == selected, "not exact restored bytes")
        totals[str(n)] = {
            "original_glbs_independent_raw_deflate":sum(deflate(r,n) for r in a),
            "approved_glbs_independent_raw_deflate":sum(deflate(r,n) for r in b),
            "original_zip_per_member":len(normal_zip(before,original_manifest,n)),
            "approved_zip_per_member":len(normal_zip(selected,selected_manifest,n)),
            "original_zip_solid":len(solid_zip(b"".join(a),original_manifest,n)),
            "approved_zip_solid":len(solid_zip(b"".join(b),selected_manifest,n)),
            "original_filtered_zip_solid_comparator_only":len(solid_zip(TAG+b"".join(original_stream),original_manifest,n)),
            "approved_filtered_zip":len(deliverable),
        }
        m = totals[str(n)]
        need(m["approved_filtered_zip"]*100 <= 80*min(m["original_zip_per_member"],
             m["original_zip_solid"],m["approved_zip_per_member"],m["approved_zip_solid"]),
             "transport did not beat the ordinary ZIP comparisons; prefer original GLB delivery")
    if variant=="entry-index-v2":
        near = [(p,q) for p,q in zip(a,b,strict=True) if len(p)!=len(q)]
        near_comparison = {str(n):{"before":sum(deflate(x,n) for x,_ in near),
                                   "approved":sum(deflate(y,n) for _,y in near)}
                           for n in LEVELS}
    else:
        near_comparison = None
    archive=encode(variant,selected)
    need(archive==encode(variant,selected),"non-deterministic local encode")
    real = decode(variant,archive)
    need(real==selected, "transport byte drift")
    stats = restored_stats(selected)
    need(stats==restored_stats(real),"restored cost mismatch")
    return {
        "archive_sha256":sha(archive),"archive_bytes":len(archive),"archive_level":6,
        "source_stats_before_indexing":restored_stats(before),
        "approved_and_restored_identical":stats,
        "zip_and_raw_deflate_bytes_by_level":totals,
        "negative_controls":negative_controls(variant,selected,archive),
        "entry_near_only_independent_raw_deflate_bytes":near_comparison,
    }


def negative_controls(key,selected,archive):
    passed=[]
    def no(name,fn):
        try:
            fn()
        except (ValueError,zipfile.BadZipFile,struct.error,UnicodeError,IndexError,KeyError):
            passed.append(name)
            return
        raise ValueError("accepted a negative control: "+name)
    other = next(k for k in SETS if k!=key)
    no("wrong kit",lambda:decode(other,archive))
    no("truncation",lambda:decode(key,archive[:-17]))
    m,p = manifest(key),TAG+b"".join(filter_asset(r)[0] for r in selected.values())
    def rec(meta=m,payload=p,name="streams.bin",extra=()):
        return zip_bytes([(ZIP_ENTRIES[0],meta),(name,payload),*extra],6)
    no("manifest changed",lambda:decode(key,rec(meta=m+b" ")))
    no("unsolicited ZIP member",lambda:decode(key,rec(extra=(("extra.bin",b"x"),))))
    no("incorrect storage member name",lambda:decode(key,rec(name="wrong.bin")))
    no("empty payload",lambda:decode(key,rec(payload=b"")))
    no("partial payload with valid ZIP",lambda:decode(key,rec(payload=p[:-1])))
    no("trailing storage byte",lambda:decode(key,rec(payload=p+b"\x00")))
    no("foreign transport version",lambda:decode(key,rec(payload=b"X"+p[1:])))
    head=bytearray(p)
    head[len(TAG)+4] ^= 1
    no("wrong GLB header inside valid ZIP",lambda:decode(key,rec(payload=head)))
    bad=bytearray(p)
    bad[-1]^=1
    no("mutated asset inside valid ZIP",lambda:decode(key,rec(payload=bad)))
    reorder=dict(reversed(list(selected.items())))
    no("misordered kit",lambda:encode(key,reorder))
    only=dict(list(selected.items())[:-1])
    no("partial kit",lambda:encode(key,only))
    name=next(iter(selected))
    altered={**selected,name:selected[name][:-1]+bytes([selected[name][-1]^1])}
    no("wrong exact source bytes",lambda:encode(key,altered))
    for kind in ("POSITION","NORMAL","indices"):
        r=Reader(b"\xff\xff\xff\xff\xff\xff")
        w=TYPE[kind][2]
        no("invalid "+kind+" predictor",lambda:unfilter_block(r,Block(0,kind,w,1,1)))
    return passed


def create_new(dest,data):
    target = dest.resolve()
    need(not dest.is_symlink(),"output symlink")
    target.parent.mkdir(parents=True,exist_ok=True)
    with target.open("xb") as sink:
        sink.write(data)


def restore_new(key,path,dest):
    need(not path.is_symlink() and path.is_file() and path.stat().st_size<LIMIT,"not a bounded archive")
    files = decode(key,path.read_bytes())
    target = dest.resolve()
    need(not dest.is_symlink(),"output symlink")
    target.mkdir(parents=True,exist_ok=False)
    for n,data in files.items():
        create_new(target/n,data)
    need({n:admitted(n,(target/n).read_bytes()) for n in files}==files,"restore writeback mismatch")
    return files


def main():
    cli = ArgumentParser(description=__doc__)
    menu = cli.add_subparsers(dest="command",required=True)
    for sub in ("pack","check","restore"):
        p = menu.add_parser(sub)
        if sub!="check":
            p.add_argument("variant",choices=tuple(SETS))
        if sub!="restore":
            p.add_argument("--root",type=Path,required=True,help="LR-087 root with reviewed sibling sources")
            p.add_argument("--threshold-root",type=Path,required=True,help="exact houses-threshold-v1")
        if sub=="pack":
            p.add_argument("--output",type=Path,required=True,help="new archive path; never overwrite")
            p.add_argument("--level",type=int,choices=LEVELS,default=6)
        if sub=="restore":
            p.add_argument("--archive",type=Path,required=True)
            p.add_argument("--output",type=Path,required=True,help="absent output directory")
        if sub=="check":
            p.add_argument("--archives",type=Path,help="optional standalone level-6 ZIP outputs for exact readback")
    x=cli.parse_args()
    try:
        if x.command=="pack":
            if any(x.output.resolve().is_relative_to(d.resolve()) for d in
                   (*tuple(x.root/n for n in SOURCE if n!="houses-threshold-v1"),x.threshold_root)):
                raise ValueError("output must be outside the pinned source kits")
            src=load(SETS[x.variant],x.root,x.threshold_root)
            data=encode(x.variant,src,x.level)
            need(decode(x.variant,data)==src,"round-trip mismatch")
            create_new(x.output,data)
            print(sha(data),len(data),x.output.name)
        elif x.command=="restore":
            restored=restore_new(x.variant,x.archive,x.output)
            print("PASS: restored",len(restored),"exact pinned GLBs;",sum(map(len,restored.values())),"bytes")
        else:
            results = {}
            for v in SETS:
                results[v] = measured(v,x.root,x.threshold_root)
                if x.archives:
                    archive_path = x.archives/(v+".zip")
                    need(not archive_path.is_symlink() and archive_path.stat().st_size<LIMIT,"archive path/pin mismatch")
                    data = archive_path.read_bytes()
                    # Equal exact identities even where zlib versions differ.
                    restored = decode(v,data)
                    need(restored==load(SETS[v],x.root,x.threshold_root),"archive comparison mismatch")
                    results[v]["candidate_archive_verified"]={"bytes":len(data),"sha256":sha(data)}
            print(json.dumps({"method":"CPU only; ordinary ZIP comparators and two-entry filtered ZIP "
                  "include central directory, local headers and manifest; raw DEFLATE numbers exclude framing.",
                  "zlib_version":zlib.ZLIB_RUNTIME_VERSION,"variants":results},sort_keys=True,indent=2))
    except (ValueError,OSError,zipfile.BadZipFile,struct.error,UnicodeError,IndexError,KeyError) as e:
        cli.exit(1,"REFUSED: "+str(e)+"\n")


if __name__=="__main__":
    main()

#!/usr/bin/env python3
"""Independent, read-only review of immutable J2 paired GLB geometry.

This tool does not execute, import or rebuild the J2 generator and is not a
native renderer, Godot importer, collision solver, or mobile benchmark.
"""
import argparse
import hashlib
import json
import math
import re
from pathlib import Path
import struct
import sys


MAX_GLB = 512 * 1024
PAIRS = ("apricot", "blossom", "crate", "prunings", "wall")
GRID = 112
AZIMUTHS = (0, 30, 60, 90, 120, 150)
TILT = 12
LAYOUT_PIN = '324670d140f6080de84d4482bb9f76888c35be246c989ff165db119d1159c6ae'


def require(condition, reason):
    if not condition:
        raise ValueError(reason)


def chunks(blob):
    require(20 <= len(blob) <= MAX_GLB, "GLB bound")
    require(struct.unpack_from("<4sII", blob) == (b"glTF", 2, len(blob)), "GLB header")
    p = 12
    blocks = []
    while p < len(blob):
        n, kind = struct.unpack_from("<I4s", blob, p)
        p += 8
        require(n > 0 and n % 4 == 0 and p + n <= len(blob), "invalid chunk")
        blocks.append((kind, blob[p:p+n]))
        p += n
    require([kind for kind, _ in blocks] == [b"JSON", b"BIN\x00"], "unexpected chunks")
    return json.loads(blocks[0][1]), blocks[1][1]


def bounds(coords):
    return ([min(row[i] for row in coords) for i in range(3)],
            [max(row[i] for row in coords) for i in range(3)])


def read_mesh(blob, record):
    doc, raw = chunks(blob)
    require(hashlib.sha256(blob).hexdigest() == record["sha256"] and len(blob) == record["bytes"], "inventory digest")
    require(doc["asset"]["version"] == "2.0" and not any(
        doc.get(k) for k in ("images", "textures", "samplers", "extensionsRequired",
                             "extensionsUsed", "animations", "skins", "cameras")), "external/dependent features")
    require(len(doc["buffers"]) == 1 and not doc["buffers"][0].get("uri")
            and 0 <= len(raw) - doc["buffers"][0]["byteLength"] <= 3, "non-embedded buffer")
    require(doc.get("scene", 0) == 0 and len(doc["scenes"]) == len(doc["nodes"]) == len(doc["meshes"]) == 1
            and doc["scenes"][0]["nodes"] == [0] and doc["nodes"][0].get("mesh") == 0
            and not set(doc["nodes"][0]).intersection({"translation", "matrix", "rotation",
                                                     "scale", "children", "weights", "skin", "extensions"}),
            "non-identity geometry placement")
    require(len(doc["meshes"][0]["primitives"]) == len(doc["materials"]) == 1, "material/primitive count")
    prim = doc["meshes"][0]["primitives"][0]
    mat = doc["materials"][0].copy()
    mat.pop("name", None)
    require(prim.get("mode", 4) == 4 and prim.get("material") == 0 and not prim.get("targets")
            and set(prim["attributes"]) == {"POSITION", "NORMAL", "COLOR_0"}, "unexpected primitive")
    require(mat.get("alphaMode", "OPAQUE") == "OPAQUE" and not mat.get("doubleSided")
            and not mat.get("extensions") and not any("Texture" in k for k in mat)
            and not any("Texture" in k for k in mat.get("pbrMetallicRoughness", {})),
            "unexpected material texture, alpha, back-face policy")
    blocks = []

    def decode(accessor_index, type_shape, component, fmt, normalized=False):
        acc = doc["accessors"][accessor_index]
        bv = doc["bufferViews"][acc["bufferView"]]
        st = struct.Struct("<" + fmt)
        require(acc["type"] == type_shape and acc["componentType"] == component
                and bool(acc.get("normalized", False)) == normalized and not acc.get("sparse")
                and bv.get("buffer", 0) == 0 and bv.get("byteStride", st.size) == st.size,
                "unexpected accessor layout")
        n = acc["count"]
        a = acc.get("byteOffset", 0)
        b = bv.get("byteOffset", 0)
        end = b+a+n*st.size
        start = b+a
        require(0 < n <= 65535 and a >= 0 and b >= 0 and end <= b+bv["byteLength"]
                and end <= doc["buffers"][0]["byteLength"], "out-of-bounds accessor")
        blocks.append((start, end))
        return list(st.iter_unpack(raw[start:end]))

    attrs = prim["attributes"]
    positions = decode(attrs["POSITION"], "VEC3", 5126, "3f")
    normals = decode(attrs["NORMAL"], "VEC3", 5126, "3f")
    colors = decode(attrs["COLOR_0"], "VEC4", 5121, "4B", True)
    indices = [a[0] for a in decode(prim["indices"], "SCALAR", 5123, "H")]
    blocks.sort()
    require(all(blocks[i][1] <= blocks[i+1][0] for i in range(len(blocks)-1)), "overlapping geometry streams")
    require(len(positions) == len(normals) == len(colors) == record["vertices"]
            and len(indices) == 3 * record["triangles"] and len(indices) % 3 == 0
            and max(indices) < len(positions) and record["triangles"] <= record["triangle_cap"]
            and record["material_slots"] == 1, "buffer length, index, polygon or draw budget")
    require(all(math.isfinite(x) for p in positions + normals for x in p), "non-finite geometry")
    require(all(abs(sum(x*x for x in n)-1) < 0.003 for n in normals)
            and all(row[3] == 255 for row in colors), "invalid normals or opacity")
    tris = list(zip(indices[::3], indices[1::3], indices[2::3]))
    minimum_double_area = math.inf
    for i, j, k in tris:
        a,b,c = positions[i], positions[j], positions[k]
        u = tuple(y-x for x,y in zip(a,b))
        v = tuple(y-x for x,y in zip(a,c))
        w = (u[1]*v[2]-u[2]*v[1], u[2]*v[0]-u[0]*v[2], u[0]*v[1]-u[1]*v[0])
        area = math.sqrt(sum(x*x for x in w))
        minimum_double_area = min(minimum_double_area, area)
        require(area > 1e-9 and sum(w[a] * (normals[i][a]+normals[j][a]+normals[k][a])
                                   for a in range(3)) > 0, "degenerate triangle or normal/winding mismatch")
    minimum, maximum = bounds(positions)
    require(-0.04 <= minimum[1] <= 0.008 and maximum[1] > 0.12, "unexpected ground pivot")
    require(all(abs(v-w)<8e-6 for v,w in zip(minimum+maximum, record["min_m"]+record["max_m"])),
            "reported bounds mismatch")
    return {"points": positions, "tris": tris, "material": mat, "min": minimum, "max": maximum,
            "asset_bytes": len(blob), "binary_bytes": len(raw),
            "geometry_bytes": sum(end-start for start,end in blocks), "vertices": len(positions),
            "triangles": len(tris), "min_double_area": minimum_double_area,
            "git_blob": hashlib.sha1(("blob %d\0"%len(blob)).encode()+blob).hexdigest(),
            "sha256": hashlib.sha256(blob).hexdigest()}


def mask(points, tris):
    rows = [0] * GRID
    for i,j,k in tris:
        a,b,c = points[i], points[j], points[k]
        x0 = max(0, math.floor(min(a[0],b[0],c[0])))
        x1 = min(GRID-1, math.ceil(max(a[0],b[0],c[0])))
        y0 = max(0, math.floor(min(a[1],b[1],c[1])))
        y1 = min(GRID-1, math.ceil(max(a[1],b[1],c[1])))
        d0 = b[0]-a[0], b[1]-a[1]
        d1 = c[0]-b[0], c[1]-b[1]
        d2 = a[0]-c[0], a[1]-c[1]
        orientation = d0[0]*(c[1]-a[1])-d0[1]*(c[0]-a[0])
        if abs(orientation)<1e-10:
            continue
        sign = 1 if orientation>0 else -1
        for yy in range(y0,y1+1):
            y = yy+0.5
            row = rows[yy]
            for xx in range(x0,x1+1):
                bit = 1 << xx
                if row & bit:
                    continue
                x = xx+0.5
                if (sign*(d0[0]*(y-a[1])-d0[1]*(x-a[0])) >= 0
                        and sign*(d1[0]*(y-b[1])-d1[1]*(x-b[0])) >= 0
                        and sign*(d2[0]*(y-c[1])-d2[1]*(x-c[0])) >= 0):
                    row |= bit
            rows[yy] = row
    return rows


def seam_views(near, far):
    result = {}
    tilt = math.radians(TILT)
    for angle in AZIMUTHS:
        theta=math.radians(angle)
        c,s=math.cos(theta),math.sin(theta)
        def project(points):
            return [(c*x-s*z, math.cos(tilt)*y-math.sin(tilt)*(s*x+c*z)) for x,y,z in points]
        a,b = project(near["points"]),project(far["points"])
        x0,y0 = min(x for x,_ in a+b),min(y for _,y in a+b)
        side = max(max(x for x,_ in a+b)-x0, max(y for _,y in a+b)-y0)
        def normalize(points):
            return [(2+(x-x0)*(GRID-4)/side, 2+(y-y0)*(GRID-4)/side) for x,y in points]
        m,n = mask(normalize(a),near["tris"]),mask(normalize(b),far["tris"])
        intersect=sum((i&j).bit_count() for i,j in zip(m,n))
        union=sum((i|j).bit_count() for i,j in zip(m,n))
        require(union>0, "empty projected silhouette")
        result[str(angle)] = round(intersect/union, 4)
    return result


def section_radii(mesh):
    """Maximum radial extent intersecting each horizontal head-height plane."""
    result = {}
    for y in (0.10, 0.50, 1.20, 1.55, 1.70, 1.80, 2.00, 2.10):
        radial = 0.0
        count = 0
        for i,j,k in mesh["tris"]:
            p = mesh["points"]
            for a,b in ((p[i],p[j]), (p[j],p[k]), (p[k],p[i])):
                if (a[1]<y)==(b[1]<y):
                    continue
                s=(y-a[1])/(b[1]-a[1])
                radial=max(radial,math.hypot(a[0]+s*(b[0]-a[0]),a[2]+s*(b[2]-a[2])))
                count+=1
        result[format(y,".2f")]={"r_m":round(radial,4),"edge_hits":count}
    return result


def review_pair(name, near_blob, far_blob, inventory):
    require(name in PAIRS, "unknown model")
    claimed=inventory["assets"][name]
    n,f=(read_mesh(blob, claimed["lod"][lod]) for lod,blob in (("near",near_blob),("far",far_blob)))
    require(n["material"]==f["material"], "LOD material drift")
    score=seam_views(n,f)
    delta = [round(max(abs(n[p][i]-f[p][i]) for p in ("min","max")),5) for i in range(3)]
    proxy=claimed.get("proxy_hint")
    if proxy is not None:
        require(proxy["kind"]=="box" and len(proxy["size_m"])==len(proxy["center_m"])==3, "proxy shape")
        require(all(math.isfinite(x) and x>0 for x in proxy["size_m"]) and
                all(math.isfinite(x) for x in proxy["center_m"]), "proxy values")
    for row in (n,f):
        if name == "apricot":
            row["horizontal_sections"] = section_radii(row)
        row.pop("points")
        row.pop("tris")
        row["min"]=[round(x,5) for x in row["min"]]
        row["max"]=[round(x,5) for x in row["max"]]
    return {"model":name, "near":n,"far":f, "proxy":proxy,
            "extent_delta_m":delta, "mask_iou_by_azimuth":score,"mask_iou_min":min(score.values()),
            "triangles_saved_percent":round(100*(1-f["triangles"]/n["triangles"]),2)}


def segment_distance(p,a,b):
    v=(b[0]-a[0], b[1]-a[1])
    d=(p[0]-a[0], p[1]-a[1])
    t=max(0.0,min(1.0,(d[0]*v[0]+d[1]*v[1])/(v[0]*v[0]+v[1]*v[1])))
    return math.hypot(d[0]-t*v[0],d[1]-t*v[1])


def proposed_exterior(layout_bytes, apricot):
    """Static XZ proof only: actual terrain, other trees and player sweeps pending."""
    require(hashlib.sha256(layout_bytes).hexdigest()==LAYOUT_PIN,
            "placement notes need the exact #30 layout source")
    layout=layout_bytes.decode("utf-8")
    roads=[]
    for block in ("BASE_ROADS","RIDGE_ROADS"):
        section=re.search(r"const "+block+r" := \[(.*?)\n\]",layout,re.S)
        require(section is not None, "missing pinned roads")
        for name,width,points in re.findall(r'\{"id":"([^"]+)"[^}]*?"width":([0-9.]+),"points":\[(.*?)\]\}',section[1],re.S):
            polyline=[(float(x),float(z)) for x,_,z in
                      re.findall(r"Vector3\((-?[0-9.]+),(-?[0-9.]+),(-?[0-9.]+)\)",points)]
            roads.append((name,float(width),polyline))
    require(len(roads)==6, "incomplete authored road list")
    # Exact #30 RuralWorld's first slot = orchard(-405,720) + (-20,-16).
    root=(-425.0,704.0)
    exit_from=(-410.0,700.0)
    exit_to=(-418.0,701.0)
    dimensions=[max(abs(apricot[lod][side][axis])
                    for lod in ("near","far") for side in ("min","max"))+0.00001
                for axis in (0,2)]
    envelope=math.ceil(math.hypot(*dimensions)*1000)/1000
    clearance=[]
    for name,width,polyline in roads:
        distance=min(segment_distance(root,a,b) for a,b in zip(polyline,polyline[1:]))
        clearance.append((distance-width,name,distance,width))
    margin,name,distance,width=min(clearance)
    swept=segment_distance(root,exit_from,exit_to)
    return {"trunk_xz":root,"exterior_from_xz":exit_from,"exterior_to_xz":exit_to,
            "nearest_authored_road":name,"road_centre_m":round(distance,4),"road_half_width_m":width,
            "road_envelope_clearance_m":round(margin-envelope,4),"apricot_outer_radius_upper_m":envelope,
            "sweep_to_trunk_m":round(swept,4),"swept_capsule_radius_m":0.31,
            "swept_apricot_clearance_m":round(swept-envelope-0.31,4),
            "native_support_and_neighbor_clearance_verified":False}


def main():
    ap=argparse.ArgumentParser(description=__doc__)
    ap.add_argument("asset_dir",type=Path)
    ap.add_argument("--layout-source",type=Path,help="optional exact #30 rural_layout.gd for the static exterior proposal")
    args=ap.parse_args()
    with (args.asset_dir/"inventory.json").open("rb") as stream:
        raw=stream.read(128*1024+1)
    require(len(raw)<=128*1024,"inventory bound")
    inventory=json.loads(raw)
    require(inventory["license"]=="CC0-1.0" and inventory["units"]=="metres" and inventory["up"]=="+Y", "inventory profile")
    def fetch(name,lod):
        with (args.asset_dir/(name+"_"+lod+".glb")).open("rb") as stream:
            return stream.read(MAX_GLB+1)
    results=[review_pair(name,fetch(name,"near"),fetch(name,"far"),inventory) for name in PAIRS]
    require(all(row[lod]["material"]==results[0]["near"]["material"] for row in results for lod in ("near","far")),
            "pack material mismatch")
    result={"pairs":results}
    if args.layout_source is not None:
        with args.layout_source.open("rb") as stream:
            raw_layout=stream.read(128*1024+1)
        result["exterior"]=proposed_exterior(raw_layout,results[0])
    print(json.dumps(result,indent=2))


if __name__=="__main__":
    main()

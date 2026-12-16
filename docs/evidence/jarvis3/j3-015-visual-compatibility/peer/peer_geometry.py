"""Read-only geometry peer check for OROM LR-114 asset kits 008-012. No producer modules executed.

Usage: python peer_geometry.py path/to/staged-sibling-branch-trees
      or python peer_geometry.py path/to/directory-with-package-roots

Requires numpy. Counts are geometry-source costs only. The silhouette scores are
fixed orthographic diagnostics, not a frame rate, engine acceptance or art grade.
"""
import argparse, base64, hashlib, json, math
from collections import Counter, defaultdict
from pathlib import Path
import numpy as np

def verify(test, why):
    if not test:
        raise ValueError(why)

def floats(doc, buf, idx):
    """Read glTF 2.0 packed or strided binary32 attributes independently."""
    acc=doc["accessors"][idx]
    verify(acc["componentType"]==5126 and "sparse" not in acc, "float attributes only")
    components={"VEC3":3,"VEC4":4}[acc["type"]]
    view=doc["bufferViews"][acc["bufferView"]]
    validate_offset=view.get("byteOffset",0)+acc.get("byteOffset",0)
    stride=view.get("byteStride",components*4)
    verify(view["buffer"]==0 and acc["count"]>0 and stride >= 4*components and validate_offset % 4 == 0,"accessor")
    verify(validate_offset+(acc["count"]-1)*stride+4*components<=view.get("byteOffset",0)+view["byteLength"]<=len(buf),"range")
    a=np.ndarray(shape=(acc["count"],components),buffer=buf,offset=validate_offset,dtype="<f4",strides=(stride,4)).astype(float)
    verify(np.isfinite(a).all(),"finite")
    if "min" in acc or "max" in acc:
        verify(np.allclose(a.min(0),acc["min"], atol=1e-6) and np.allclose(a.max(0),acc["max"],atol=1e-6),"declared bounds")
    return a

def geometry(path, wind):
    doc=json.loads(path.read_bytes())
    verify(len(doc["buffers"])==len(doc["meshes"])==len(doc["nodes"])==1 and doc["nodes"][0].get("mesh")==0,"unique mesh")
    verify(not set(doc["nodes"][0]).intersection(("matrix","translation","rotation","scale","children")),"transformed geometry")
    verify(not any(doc.get(k) for k in ("images","samplers","textures","extensionsUsed","skins","animations")),"unexpected texture/extension/rig")
    raw=doc["buffers"][0]
    prefix="data:application/octet-stream;base64,"
    verify(raw["uri"].startswith(prefix),"nonembedded URI")
    buf=base64.b64decode(raw["uri"][len(prefix):], validate=True)
    verify(len(buf)==raw["byteLength"],"buffer length")
    pris=doc["meshes"][0]["primitives"]
    verify(1<=len(doc["materials"])<=2 and 1<=len(pris)<=2,"material/draw budget")
    closed=0; npts=0; open_up=0; total=[]; alpha=[]; coplanar_tint=0
    low_count=0; flat_down=0; shell_count=0
    for pi,prim in enumerate(pris):
        verify(prim.get("mode",4)==4 and "indices" not in prim,"expected triangle soup")
        mat=doc["materials"][prim["material"]]
        verify(mat.get("alphaMode","OPAQUE")=="OPAQUE" and not mat.get("doubleSided",False),"material status")
        att=prim["attributes"]
        xyz,nrm,col=[floats(doc,buf,att[k]) for k in ("POSITION","NORMAL","COLOR_0")]
        verify(len(xyz)==len(nrm)==len(col) and len(xyz)%3==0,"attribute count")
        verify((0<=col).all() and (col<=1).all(),"vertex range")
        tri=xyz.reshape(-1,3,3)
        face=np.cross(tri[:,1]-tri[:,0],tri[:,2]-tri[:,0])
        area=np.linalg.norm(face,axis=1)
        verify((area>1e-10).all(),"zero area")
        unit=face/area[:,None]
        verify(np.allclose(nrm,np.repeat(unit,3,axis=0),atol=2e-5),"normal agreement")
        # Geometrically weld for directed-edge cover, independent of face normals.
        verts,orders=np.unique(xyz,axis=0,return_inverse=True)
        ids=orders.reshape(-1,3)
        edges=defaultdict(list)
        for t,inds in enumerate(ids.tolist()):
            for x,y in zip(inds,inds[1:]+inds[:1]):
                edges[min(x,y),max(x,y)].append((t,x<y))
        neighbors=defaultdict(set)
        open_edges=0
        for occurrences in edges.values():
            if len(occurrences)==1:
                open_edges+=1
            else:
                verify(len(occurrences)%2==0 and sum(a[1] for a in occurrences)*2==len(occurrences),"non-orientable edge")
                for i,_ in occurrences:
                    for j,_ in occurrences:
                        if i!=j: neighbors[i].add(j)
                if len(occurrences)==2:
                    i,j=(x[0] for x in occurrences)
                    if np.dot(unit[i],unit[j])>.999999 and not np.allclose(col[3*i,:3],col[3*j,:3]):
                        coplanar_tint+=1
        if open_edges:
            verify(path.stem=="puddle" and pi==1 and np.min(unit[:,1])>.99999,"unintended boundary or down-facing water")
            open_up+=len(tri)
        else:
            pending=set(range(len(tri)))
            while pending:
                start=pending.pop(); work=[start]; island=[start]
                while work:
                    for i in neighbors[work.pop()]:
                        if i in pending:
                            island.append(i); work.append(i); pending.remove(i)
                vol=np.einsum("ij,ij->",tri[island,0],face[island])/6
                verify(vol>1e-11,"inward component")
                shell_count+=1
                lo=tri[island,:,1].min()
                base=np.isclose(tri[island,:,1],lo,atol=1e-7).all(axis=1)
                verify((unit[island,1][base]<-.999).all(),"bottom faces point up")
                flat_down+=int(sum(base))
                low_count+=int(np.isclose(lo,0,atol=1e-6))
            closed+=len(tri)
        alpha.append(col[:,3]); total.append(tri); npts+=len(xyz)
    mesh=np.concatenate(total); weights=np.concatenate(alpha)
    yy=mesh.reshape(-1,3)[:,1]; base=yy.min()
    verify(npts//3<=600 and base>=-1e-6,"triangle/ground budget")
    if wind:
        verify(np.max(np.abs(weights-(yy-base)/(yy.max()-base)))<1e-5,"wind ramp")
    else:
        verify((weights==1).all(),"unexpected opacity")
    return mesh, dict(triangles=npts//3,primitive_count=len(pris),shells_positive_volume=shell_count,
                      flat_bottom_triangles_down=flat_down,open_only_water_triangles_up=open_up,
                      ground_contact_components=low_count,min_y=round(float(base),5),
                      coplanar_color_seams=coplanar_tint,
                      max_abs_xz=round(float(np.abs(mesh[:,:,[0,2]]).max()),5),embedded_buffer_bytes=len(buf))

def mask(points):
    out=np.zeros((128,128),bool)
    for q in points:
        x0,y0=np.maximum(q.min(0).astype(int),0); x1,y1=np.minimum(q.max(0).astype(int)+1,128)
        y,x=np.ogrid[y0:y1,x0:x1]
        x=x+.5; y=y+.5
        cross=[(b[0]-a[0])*(y-a[1])-(b[1]-a[1])*(x-a[0]) for a,b in zip(q,np.roll(q,-1,axis=0))]
        out[y0:y1,x0:x1] |= np.logical_and.reduce([v>=0 for v in cross]) | np.logical_and.reduce([v<=0 for v in cross])
    return out

def silhouette(near,far):
    results=[]
    for az in (0,45,90,135):
        yaw=math.radians(az)
        for el in (0,30):
            pitch=math.radians(el)
            axes=np.array([[math.cos(yaw),0,-math.sin(yaw)],[-math.sin(pitch)*math.sin(yaw),math.cos(pitch),-math.sin(pitch)*math.cos(yaw)]]).T
            p,q=near@axes,far@axes
            both=np.concatenate((p,q)).reshape(-1,2)
            low=both.min(0); width=(both.max(0)-low).max()
            a,b=[mask((t-low)*(124/width)+2) for t in (p,q)]
            results.append((round(float((a&b).sum()/(a|b).sum()),3),az,el,round(float(b.sum()/a.sum()),3)))
    return dict(iou_min_az_elev_area_ratio=min(results),iou_mean=round(float(np.mean([r[0] for r in results])),3))

def audit(parent):
    result={}
    for number in range(8,13):
        folder,=parent.glob(f"j3-{number:03d}-*")
        asset=folder/"assets"/"jarvis3"/folder.name
        if not asset.is_dir(): asset=folder
        manifest=json.loads((asset/"manifest.json").read_bytes()); evidence={}; combined=0; geos={}
        for p in sorted(asset.iterdir()):
            if not p.is_file() or p.name=="manifest.json": continue
            data=p.read_bytes(); entry=manifest["files"][p.name]; combined+=len(data)
            verify(entry["bytes"]==len(data) and entry["sha256"]==hashlib.sha256(data).hexdigest(),"hash")
            if p.suffix==".gltf":
                try:
                    geo,rec=geometry(p,number==10)
                except Exception as err:
                    raise ValueError(str(p)+" / "+str(err)) from err
                verify(entry["triangles"]==rec["triangles"],"triangle mismatch")
                geos[p.stem]=geo
                evidence[p.name]=rec
        verify(combined<=524288,"bytes")
        scores={}
        for name,g in geos.items():
            if name.endswith("_near"):
                far=geos[name[:-5]+"_far"]; verify(len(far)<len(g),"LOD cost")
                scores[name[:-5]]=silhouette(g,far)
        result[folder.name]=dict(payload_bytes=combined,manifest_sha256=hashlib.sha256((asset/"manifest.json").read_bytes()).hexdigest(),geometry=evidence,lod_silhouettes=scores)
    return result

if __name__=="__main__":
    parser=argparse.ArgumentParser(description=__doc__); parser.add_argument("packages",type=Path)
    print(json.dumps(audit(parser.parse_args().packages),indent=2,sort_keys=True))

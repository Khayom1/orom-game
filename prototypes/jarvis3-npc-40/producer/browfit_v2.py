"""Offline hm08 groom reduction. No image/reference inputs. Requires NumPy and Pillow.
Sources: Mindfront (Sweden), CC0, MakeHuman eyebrows01 and eyelashes01.
Call replacement(v,rig) before translating/scaling. Use doubleSided, MASK=.33.
"""
import numpy as np
from pathlib import Path
from PIL import Image, ImageDraw
from rig import fit, DATA, parseobj
ROOT = Path(__file__).resolve().parent
REFS = ROOT/'refs'

def _skin_depth(q, v):
    # Orthographic front-most intersection on the actual morphed skin, not a plane.
    faces = parseobj(DATA/'3dobjs/base.obj','body')[2][:,:,0]
    tri = v[faces]
    keep = ((tri[:,:,:2].max(1)>=q.min(0)) & (tri[:,:,:2].min(1)<=q.max(0))).all(1)
    a,b,c = tri[keep].transpose(1,0,2)
    x,y = (q[:,None,:]-a[:,:2]).transpose(2,0,1)
    dx,dy,dz = (b-a).T; ex,ey,ez = (c-a).T
    det = dx*ey-dy*ex
    det[np.abs(det)<1e-14]=np.nan
    u = (x*ey-y*ex)/det; w = (y*dx-x*dy)/det
    z = np.where((u>=-1e-8)&(w>=-1e-8)&(u+w<=1+1e-8),a[:,2]+u*dz+w*ez,-np.inf).max(1)
    if not np.isfinite(z).all(): raise ValueError('brow patch extends beyond facial silhouette')
    return z

def _stream(x,uv,ids,path,rig):
    x=np.asarray(x,float); uv=np.asarray(uv,float); ids=np.asarray(ids,np.int32)
    faces=np.stack((ids,ids),axis=-1)
    w=np.zeros((len(x),len(rig.i))); w[:,rig.i['head']]=1
    if not np.isfinite(x).all() or not ((uv>=0)&(uv<=1)).all(): raise ValueError('invalid groom stream')
    return [x,uv,faces,w,path]

def _brows(v,rig,folder,num):
    path=REFS/f'eyebrows01/eyebrows/mindfront_eyebrows_{num:02d}'
    x,t,faces,w,d=fit(path,v,rig)
    # Triangular cross-sections in original strand topology. Project actual fibre paths
    # to two disjoint atlas rows; no portrait, source texture or copied face involved.
    rings=x.reshape(-1,3,3).mean(1)
    begin=faces[::6,0,0]//3; end=faces[::6,1,0]//3
    if not np.array_equal(begin+1,end): raise ValueError('unexpected fibre topology')
    W,H,S=512,128,5
    coverage=Image.new('L',(W*S,2*H*S)); pen=ImageDraw.Draw(coverage)
    pigment=Image.new('L',(W*S,2*H*S),52); shade=ImageDraw.Draw(pigment)
    # Root-indexed pseudorandom selection keeps both curves and fit deterministic.
    roots=np.setdiff1d(begin,end)
    ends=np.r_[roots[1:],len(rings)]
    gen=np.random.default_rng(1486+num)
    points=[]; uvs=[]; indices=[]
    for row,side in enumerate((-1,1)):
        ix=(rings[:,0]*side)>0
        xy=rings[ix,:2]; lo=xy.min(0)-[.011,.009]; hi=xy.max(0)+[.011,.009]
        uv=(rings[:,:2]-lo)/(hi-lo)
        px=np.column_stack((uv[:,0]*W,(row+1-uv[:,1])*H))*S
        for start,stop in zip(roots,ends):
            if not ix[start]: continue
            radial=uv[start,0] if side>0 else 1-uv[start,0]
            density=.64-.16*(radial<.15)-.20*(radial>.78)+.035*side
            if gen.random()>density: continue
            base=gen.uniform(33,72); width=gen.uniform(3.6,6.0)
            # Keep the curved gesture of the source hair. A tapered strand is dark at
            # the embedded root, warmer and finer towards the illuminated tip.
            curve=px[start:stop].copy()
            curve[-1]+=gen.normal(0,[9.,7.])
            if gen.random()<.025: curve[-1]+=gen.normal(0,[18.,12.])
            curve=np.clip(curve,[1,row*H*S+4],[W*S-2,(row+1)*H*S-5])
            for k,(a,b) in enumerate(zip(curve,curve[1:])):
                for f in range(3):
                    t=(k+(f+.5)/3)/(len(curve)-1)
                    p=(tuple(a+(b-a)*f/3),tuple(a+(b-a)*(f+1)/3))
                    wid=max(1,round(width*(1-.76*t**1.8)))
                    pen.line(p,fill=round(253-36*t),width=wid)
                    shade.line(p,fill=round(base+37*t+9*radial),width=wid)
        # 16 by 3 cells per side. Positive Z winding and per-eye asymmetry.
        nx,ny=16,3
        grid=np.array([(i/nx,j/ny) for j in range(ny+1) for i in range(nx+1)])
        p=lo+grid*(hi-lo)
        z=_skin_depth(p,v)+.010
        first=len(points)
        points.extend(np.column_stack((p,z)))
        uvs.extend(np.column_stack((grid[:,0],(row+1-grid[:,1])/2)))
        for j in range(ny):
            for i in range(nx):
                a=first+j*(nx+1)+i; b=a+nx+1
                indices.extend(((a,a+1,b+1),(a,b+1,b)))
    # Coverage and pigment are both rasterized exclusively from 3D strand paths.
    # Blend sparse fibres towards their warmer edge color before GPU alpha testing.
    # Quantized albedo + opacity limits package cost and gives bleed-safe mip colors.
    mask=np.array(coverage.resize((W,H*2),Image.Resampling.BOX),float)
    tone=np.array(pigment.resize((W,H*2),Image.Resampling.BOX),float)
    c=np.round(np.clip(tone-11+46*(1-mask/255),33,140)/6)*6
    c[mask==0]=54
    rgba=np.stack([c,c*.713,c*.553,np.round(mask/8)*7.9375],axis=-1)
    atlas=Image.fromarray(rgba.astype(np.uint8))
    dst=folder/f'mindfront_{num:02d}_brows_v2.png'; atlas.save(dst,optimize=True)
    return _stream(points,uvs,indices,dst,rig)

def _lashes(v,rig,folder):
    path=REFS/'eyelashes01/eyelashes/mindfront_eyelashes_03'
    x,t,faces,w,d=fit(path,v,rig)
    # Each eyelash has three visible rings and one buried root at the end of file.
    rings=x.reshape(-1,3,3).mean(1); n=len(rings)//4
    if n!=1044: raise ValueError('unexpected lash topology')
    shafts=rings[:3*n].reshape(n,3,3); roots=rings[3*n:]
    points=[]; uvs=[]; indices=[]
    for side in (-1,1):
        for lid,count in ((1,60),(-1,24)):
            active=(side*shafts[:,0,0]>0)&(lid*(roots[:,1]-shafts[:,0,1])>0)
            order=np.where(active)[0]
            order=order[np.argsort(shafts[order,0,0])]
            for j in order[((np.arange(count)+.5)*len(order)/count).astype(int)]:
                p,m,e=shafts[j]
                p=.72*p+.28*roots[j]
                tangent=e-p
                # Taper to a point; normals side-biased so the shafts read in profile.
                width=np.cross(tangent,[side*.27,lid*.69,1.])
                width*= (.0011 if lid==1 else .00077)/max(1e-11,np.linalg.norm(width))
                a=len(points); points.extend((p-width,p+width,m-.62*width,m+.62*width,e))
                uvs.extend(((.1,.1),(.9,.1),(.2,.52),(.8,.52),(.5,.9)))
                indices.extend(((a,a+1,a+3),(a,a+3,a+2),(a+2,a+3,a+4)))
    dst=folder/'mindfront_03_lashes.png'
    Image.new('RGBA',(4,4),(43,29,24,255)).save(dst,optimize=True)
    return _stream(points,uvs,indices,dst,rig)

def replacement(v,rig,folder=None,brow=11):
    """Produce pretransform, head-weighted geometry and private per-actor atlas."""
    if folder is None:
        import hashlib
        folder=ROOT/'groom'/hashlib.sha256(np.ascontiguousarray(v,'<f4').tobytes()).hexdigest()[:16]
    folder=Path(folder);folder.mkdir(parents=True,exist_ok=True)
    return {'Brows':_brows(v,rig,folder,brow),'Lashes':_lashes(v,rig,folder)}


from pathlib import Path
import json,numpy as np,sys,itertools,collections
BASE=Path('playable-seat-proof')
CELL=.075
# floor profile bounds are different: measure the installed shell's low
# horizontal surfaces, not the seat cushion or dashboard above.
FLOOR={"opel_astra_g":[.232,.235],"toyota_corolla_s_2012":[.350,.342],"bmw_m5_cs":[.270,.214]}

def ray_values(tris,p,axis):
    j,k=[x for x in range(3) if x!=axis];a=tris[:,0];u=tris[:,1]-a;v=tris[:,2]-a;w=p-a;d=u[:,j]*v[:,k]-u[:,k]*v[:,j]
    valid=abs(d)>1e-10;s=np.divide(w[:,j]*v[:,k]-w[:,k]*v[:,j],d,out=np.full(len(d),8.),where=valid);t=np.divide(u[:,j]*w[:,k]-u[:,k]*w[:,j],d,out=np.full(len(d),8.),where=valid)
    good=valid&(s>=-1e-6)&(t>=-1e-6)&((s+t)<=1+1e-6);return a[good,axis]+s[good]*u[good,axis]+t[good]*v[good,axis]

def seg_hit(p,q,tr):
    d=q-p;a=tr[:,0];ab=tr[:,1]-a;ac=tr[:,2]-a; h=np.cross(d,ac);det=np.einsum('ij,ij->i',ab,h); good=abs(det)>1e-12
    v=p-a;uu=np.divide(np.einsum('ij,ij->i',v,h),det,out=np.full(len(det),8.),where=good); k=np.cross(v,ab);vv=np.divide(np.einsum('ij,j->i',k,d),det,out=np.full(len(det),8.),where=good);tt=np.divide(np.einsum('ij,ij->i',ac,k),det,out=np.full(len(det),8.),where=good)
    return good&(uu>=-1e-7)&(vv>=-1e-7)&(uu+vv<=1+1e-7)&(tt>1e-5)&(tt<1-1e-5)

def reverse_segments_hit(tr,one):
    a,b,c=one;ab=b-a;ac=c-a;out=np.zeros(len(tr),dtype=bool)
    for i,j in [(0,1),(1,2),(2,0)]:
        p=tr[:,i];d=tr[:,j]-p;h=np.cross(d,ac);de=h@ab;good=abs(de)>1e-12;v=p-a;uu=np.divide(np.einsum('ij,ij->i',v,h),de,out=np.full(len(de),8.),where=good);k=np.cross(v,ab);vv=np.divide(np.einsum('ij,ij->i',d,k),de,out=np.full(len(de),8.),where=good);tt=np.divide(k@ac,de,out=np.full(len(de),8.),where=good)
        out|=good&(uu>=-1e-7)&(vv>=-1e-7)&(uu+vv<=1+1e-7)&(tt>1e-5)&(tt<1-1e-5)
    return out

def grid(tri):
    lo=tri.min(1);hi=tri.max(1);idx=np.where((hi[:,0]>=-.85)&(lo[:,0]<=.85)&(hi[:,1]>=-.3)&(lo[:,1]<=1.55)&(hi[:,2]>=-1.2)&(lo[:,2]<=1.35))[0];b={};
    low=np.maximum(np.floor(lo/CELL).astype(int),[-12,-5,-17]);high=np.minimum(np.floor(hi/CELL).astype(int),[12,21,19]);
    for i in idx:
        for k in itertools.product(*(range(a,b+1) for a,b in zip(low[i],high[i]))):b.setdefault(k,[]).append(i)
    return b,lo,hi

def near_candidates(tri,lookup,lo,hi,skin):
    mn=skin.min(0);mx=skin.max(0);a=np.floor(mn/CELL).astype(int);b=np.floor(mx/CELL).astype(int);l=[]
    for k in itertools.product(*(range(i,j+1) for i,j in zip(a,b))):l.extend(lookup.get(k,()))
    if not l:return np.empty(0,dtype=int)
    ix=np.unique(l);return ix[((lo[ix]<=mx+1e-7)&(hi[ix]>=mn-1e-7)).all(1)]

def run(tag):
    p=BASE/tag;x=json.load(open(p/'native-dump.json'));rows=[]
    for m in x['models']:
        model=m['id'];data=np.fromfile(p/(model+'-shell.f32'),dtype='<f4').reshape(-1,3,3).astype(float)-m['datum'];group_index=np.empty(len(data),dtype=int)
        for i,g in enumerate(m['groups']):st=g['offset_floats']//9;group_index[st:st+int(g['triangles'])]=i
        lookup,lo,hi=grid(data)
        for c in x['cases']:
            if not c['case'].startswith(model):continue
            a=np.fromfile(p/(c['case']+'.f32'),dtype='<f4').reshape(-1,4);v=a[:,:3].astype(float)-m['datum'];regions=a[:,3].astype(int);faces=np.fromfile(p/(c['case']+'.i32'),dtype='<i4').reshape(-1,3); feet=v[regions==5];floor=FLOOR[model][int(c['seat']>=2)];
            clear=[];sides=[];no_floor=0;no_side=0
            # Query actual low shell at every skinned shoe vertex. Use shell
            # triangles at that xz and select measured footwell-level planes.
            for point in feet:
                mask=(lo[:,0]<=point[0])&(hi[:,0]>=point[0])&(lo[:,2]<=point[2])&(hi[:,2]>=point[2])&(lo[:,1]<floor+.035)&(hi[:,1]>.05);y=ray_values(data[mask],point,1);hit=y[(y>.05)&(y<=floor+.035)]
                if len(hit):clear.append(point[1]-hit.max())
                else:no_floor+=1
                mask=(lo[:,1]<=point[1])&(hi[:,1]>=point[1])&(lo[:,2]<=point[2])&(hi[:,2]>=point[2]);vals=ray_values(data[mask],point,0)
                if len(vals):sides.append(min(point[0]-vals.min(),vals.max()-point[0]))
                else:no_side+=1
            rr=regions[faces]; use=np.isin(rr,[4,5]).any(1); crossings=collections.Counter(); sample=[]; hitfaces=0; groups=collections.Counter()
            for ix in np.where(use)[0]:
                tr=v[faces[ix]];cand=near_candidates(data,lookup,lo,hi,tr)
                if not cand.size:continue
                neigh=data[cand];hit=seg_hit(tr[0],tr[1],neigh)|seg_hit(tr[1],tr[2],neigh)|seg_hit(tr[2],tr[0],neigh)|reverse_segments_hit(neigh,tr)
                if not hit.any():continue
                hitfaces+=1
                area='shoe' if (rr[ix]==5).any() else 'calf';crossings[area]+=1
                for gidx in set(group_index[cand[hit]]):
                    g=m['groups'][gidx];name=g['group'].split('/')[-1]+'|'+g['source_material'];groups[area+' '+name]+=1
                    if len(sample)<12:sample.append([area,name,np.round(tr.mean(0),4).tolist()])
            row={'case':c['case'],'shoe_vertices':len(feet),'shoe_min_y_m':float(feet[:,1].min()),'shoe_max_y_m':float(feet[:,1].max()),'floor_clearance_min_m':float(min(clear)) if clear else None,'below_floor_vertices':sum(y<-.005 for y in clear),'floor_matches':len(clear),'floor_no_hit':no_floor,'side_clearance_min_m':float(min(sides)) if sides else None,'outside_side_vertices':sum(y<-.005 for y in sides),'side_no_hit':no_side,'skin_lower_face_count':int(use.sum()),'intersections_by_part':dict(crossings),'intersections_by_group':dict(groups),'samples':sample};rows.append(row)
            print(tag,c['case'], 'floor=',round(row['floor_clearance_min_m'],3) if clear else None,'below=',row['below_floor_vertices'], 'side=',round(row['side_clearance_min_m'],3) if sides else None, 'cross=',dict(crossings),dict(groups),flush=True)
    (p/'cabin-spatial.json').write_text(json.dumps(rows,indent=2,default=lambda item:item.item() if isinstance(item,np.generic) else str(item)))
if __name__ == "__main__":
    for tag in sys.argv[1:]:run(tag)

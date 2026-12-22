"""Build compact two-way journeys between real mapped household frontages (metres)."""
import bisect
import hashlib
import json
import math
from pathlib import Path
from collections import Counter
ROOT = Path(__file__).resolve().parents[2]
def read(name):
    return json.loads((ROOT/name).read_text())
def pick(*words):
    return int.from_bytes(hashlib.sha256(("OROM household ownership v1:" + "/".join(map(str,words))).encode()).digest()[:8],"big")
def polyline(road):
    pts=road["points"]
    return pts,[sum(math.dist(a,b) for a,b in zip(pts[:i],pts[1:i+1])) for i in range(len(pts))]
def station(home,road):
    pts,ds=polyline(road)
    i=home["segment"]; v=home["verge"]; a,b=pts[i:i+2]; length=ds[i+1]-ds[i]
    t=max(0,min(1,sum((v[k]-a[k])*(b[k]-a[k]) for k in (0,1))/length**2))
    return ds[i]+t*length
def lane(road,start,end):
    pts,ds=polyline(road); sign=1 if end>start else -1
    def pos(s):
        i=max(0,min(len(pts)-2,bisect.bisect_right(ds,s)-1))
        t=(s-ds[i])/(ds[i+1]-ds[i])
        return tuple(pts[i][k]+(pts[i+1][k]-pts[i][k])*t for k in (0,1))
    at=[start]+[d for d in (ds if sign==1 else ds[::-1]) if min(start,end)+0.25<d<max(start,end)-0.25]+[end]
    offset=min(1.4,.235*road['width_m']); out=[]
    for s in at:
        a,b=pos(max(0,s-.8)),pos(min(ds[-1],s+.8)); length=math.dist(a,b)
        if length==0: raise ValueError("degenerate road segment")
        x,z=pos(s); out.append([round(x-sign*(b[1]-a[1])/length*offset,2),round(z+sign*(b[0]-a[0])/length*offset,2)])
    return out
def distance(ps):
    return sum(math.dist(a,b) for a,b in zip(ps,ps[1:]))
def generate():
    homes=read("game/people/facade_homes.json")
    maps={}
    for name in ("yozgand","west-neighborhood","panj-quarter"):
        d=read("game/yozgand/"+name+".json")
        for r in d["roads"]+d.get("game_access",[]):
            maps[(dict(yozgand="yozgand",**{"west-neighborhood":"dehbaland","panj-quarter":"panj"})[name],r["id"])]=r
    locations={h["id"]:station(h,maps[h["zone"],h["road"]]) for h in homes}
    # 26+2 existing original Yozgand/Dehbaland owners, 32 and 40 others.
    models=["opel_astra_g","toyota_corolla_s_2012","vaz_2107","daewoo_nexia","lada_niva","mercedes_c_class_w202"]
    colors=["969f9c","bbb6a6","838991","765747","c8c5b4","7d898d","9b8d81","908d7d"]
    result={}; use=Counter()
    for zone,quota in (("yozgand",26),("dehbaland",32),("panj",40)):
        pool=[]
        for i,h in enumerate(homes):
            if h["zone"]!=zone: continue
            road=maps[zone,h["road"]]
            if road["width_m"]<4.5 or road.get("oneway"): continue
            src=locations[h["id"]]
            targets=[g for g in homes if g["zone"]==zone and g["road"]==h["road"] and 100<=abs(locations[g["id"]]-src)<=620]
            if targets:pool.append((i,h,road,src,targets))
        pool.sort(key=lambda a:pick(zone,a[1]["id"]))
        assert len(pool)>=quota,(zone,len(pool))
        for i,h,road,src,targets in pool[:quota]:
            target=min(targets,key=lambda g:(use[g['id']],pick(h['id'],g['id'])))
            use[target['id']]+=1
            dest=locations[target["id"]]; outward=lane(road,src,dest); back=lane(road,dest,src)
            serial=len(result)+2; key=h["id"]; owner=h["resident_id"]; speed=4.8 if zone=="panj" else 4.05
            # Reference a visiting household, not a fictional worker/company.
            # Early/late slots leave the other half of the day for existing walks.
            depart=(390 if pick(key,"shift")%2==0 else 810)+pick(key,"start")%160
            pause=28+pick(key,"stay")%39
            arr=depart+distance(outward)/speed; ret=arr+pause; home=ret+distance(back)/speed
            result[owner]=dict(address=1001+i,home_id=key,village=zone,destination=target["id"],road=h["road"],serial=serial,
                               model=models[pick(key,"model")%len(models)],tint=colors[pick(key,"paint")%len(colors)],
                               start=depart,arrival=round(arr,4),back=round(ret,4),finish=round(home,4),
                               out=outward,into=back)
    return result
if __name__=="__main__":
    out=generate();p=ROOT/"game/people/private_home_cars.json";p.write_text("{\n"+",\n".join(json.dumps(k)+":"+json.dumps(v,separators=(",",":")) for k,v in out.items())+"\n}\n")
    print(len(out),p.stat().st_size,dict(Counter(v["village"] for v in out.values())))

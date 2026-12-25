"""T98 five-door body refit against GM Poland 2007 Classic II technical sheet.
Published dimensions: 4110 × 1709 × 1425 mm; 2606 mm wheelbase.
Reference sheet: https://dixi-car.pl/doc/opel-astra-classic-dane.pdf#page=2
Calibrated side drawing: front/rear axle at x=139/496 px, ground y=210 px.
Photos: Thomas Doerfer's Opel Astra G 5-doors and Astra G Classic Heck, Commons.
Geometry is the repository's original Astra master and driving/distant asset,
not a copied photograph, scan, downloaded car or claim of certified dimensions.
"""
from hashlib import sha256
import copy
import math
from pathlib import Path
import struct
import json
import subprocess
from astra_tyre_bake import unpack, read

ROOT=Path(__file__).resolve().parents[1]
NEAR='b4fdd40fc6ba9e073fad9d2336fd1640e54a022477100a5b5c4a75730b05c235'
FAR='ff1259382111d113de0eef531fb97ff651ab5e9711c59bb0c80833fe0457e962'
MASTER='98375c3ab37fffa0cb99bce539d255121c6737f09a201c63bb28e609292f6bb7'
OUTER={'MonocoqueTrim','BonnetTrim','HatchTrim','DoorFRTrim','DoorFLTrim','DoorRRTrim','DoorRLTrim','WiperLTrim','WiperRTrim'}
# Native wheel hubs, door pivots and cabin transforms are never changed.
# At full driving distance restore the authoring master's smooth curved glass and
# headlamp covers from the same authoring master. No extra draws or new surfaces.
RESTORE={'Window','Lens'}
PAINT='db6fc0afb9f26206d0c929e7c1868135d94586e8fda3ed36e92efcaa84371525'
def dot(a,b):return sum(x*y for x,y in zip(a,b))
def mul(m,v):return tuple(dot(row,v) for row in m)
def transpose(m):return tuple(zip(*m))
def matmul(a,b):return tuple(tuple(dot(r,c) for c in transpose(b)) for r in a)
def add(a,b):return tuple(x+y for x,y in zip(a,b))
def sub(a,b):return tuple(x-y for x,y in zip(a,b))
def cross(a,b):return (a[1]*b[2]-a[2]*b[1],a[2]*b[0]-a[0]*b[2],a[0]*b[1]-a[1]*b[0])
def norm(a):
    t=math.sqrt(dot(a,a))
    return tuple(x/max(t,1e-30) for x in a)
def smooth(a,b,x):
    t=min(1.,max(0.,(x-a)/(b-a)));return t*t*(3-2*t)
def hermite(x,profile):
    if x<=profile[0][0]:return profile[0][1]
    if x>=profile[-1][0]:return profile[-1][1]
    ds=[(d-b)/(c-a) for (a,b),(c,d) in zip(profile,profile[1:])]
    tang=[0.]+[2*a*b/(a+b) if a*b>0 else 0. for a,b in zip(ds,ds[1:])]+[0.]
    for j,((a,b),(c,d)) in enumerate(zip(profile,profile[1:])):
        if x<=c:
            t=(x-a)/(c-a);return b+(d-b)*(3*t*t-2*t*t*t)+(c-a)*t*(1-t)*((1-t)*tang[j]-t*tang[j+1])

# Signed corrections of roof/deck contour measured on the official side
# elevation. The deck shelf sits higher, hatch glass diagonal slightly lower.
REAR=((1.10,0.),(1.30,-.017),(1.47,-.030),(1.63,-.024),(1.78,.006),(1.92,.045),(2.09,.047))

def shape(p):
    x,y,z=p; ax=abs(x)
    # Keep broad surfaces smooth. Match 1709-mm non-mirror body width, and a
    # mirror envelope near the 1967-mm engineering rear elevation.
    wheel_zone=0.
    for c in (-1.266,1.340):
        wheel_zone=max(wheel_zone,1-smooth(.321,.410,abs(z-c)))
    above_wheel=smooth(.607,.755,y);wheel_guard=1-wheel_zone*(1-above_wheel)
    lateral=smooth(.56,.79,ax)*smooth(.14,.30,y)*wheel_guard
    # Lamp, grille and bumper smoothly wrap away from the leading centreline.
    # Move the upper edge inward longitudinally, matching the slanted nose.
    front=1-smooth(-1.96,-1.54,z)
    front_hood=math.exp(-((z+1.38)/.40)**2)*smooth(.65,.75,y)*(1-smooth(.91,1.0,y))
    upper_front=smooth(.49,.74,y)*(1-smooth(.91,1.03,y))
    nose_recede=.035*front*upper_front*(1-.33*min(ax/.85,1.)**2)
    # The glasshouse belt is slightly higher in the drawing. Raise a broad,
    # continuous side band, not a sharp crease or separate cosmetic object.
    shoulder=.010*smooth(-1.44,-.76,z)*(1-smooth(.83,1.30,z))*smooth(.50,.73,ax)*math.exp(-((y-.835)/.255)**2)
    # Rear wheel remains absolutely untouched through the wheel-zone guard;
    # the pressed deck, taillight and rear glass move coherently across meshes.
    deck=hermite(z,REAR)*(smooth(.83,1.05,y)+(smooth(.63,1.01,y)-smooth(.83,1.05,y))*smooth(1.75,1.94,z))
    apron=.024*smooth(1.68,1.97,z)*smooth(.13,.21,y)*(1-smooth(.27,.44,y))
    mirror=(.008*smooth(.88,.99,ax)*smooth(.77,.90,y)*(1-smooth(1.0,1.08,y)))
    # Outer fenders have a very broad roll into the sill; don't make a dent.
    inward=.008*lateral+.003*lateral*math.exp(-((y-.28)/.15)**2)+mirror
    return (math.copysign(max(0.,ax-inward),x),
            y + (-.014*front*upper_front+.018*front_hood+shoulder+deck+apron)*wheel_guard,
            z+nose_recede*wheel_guard)

def histories(g):
    result={}
    def child(i,R,t):
        node=g['nodes'][i]; x,y,z,w=node.get('rotation',[0,0,0,1])
        A=((1-2*(y*y+z*z),2*(x*y-z*w),2*(x*z+y*w)),
           (2*(x*y+z*w),1-2*(x*x+z*z),2*(y*z-x*w)),
           (2*(x*z-y*w),2*(y*z+x*w),1-2*(x*x+y*y)))
        assert 'matrix' not in node and node.get('scale',[1,1,1])==[1,1,1]
        T=add(mul(R,node.get('translation',[0,0,0])),t);R=matmul(R,A)
        result[node['name']]=(node,R,T)
        for j in node.get('children',[]):child(j,R,T)
    for i in g['scenes'][g.get('scene',0)]['nodes']:child(i,((1,0,0),(0,1,0),(0,0,1)),(0,0,0))
    return result

def refit(data,level,master_data=None,paint_data=None):
    assert sha256(data).hexdigest()==(NEAR if level==1 else FAR)
    g,b=unpack(data); old=histories(g)
    if level==1:
        if master_data is None:
            master_data=subprocess.check_output(['zstd','-dc',str(ROOT/'prototypes/astra_studio/viewer/models/Astra.glb.zst')])
        assert sha256(master_data).hexdigest()==MASTER
        mg,mb=unpack(master_data); master=histories(mg)
        if paint_data is None:
            paint_data=subprocess.check_output(['zstd','-dc',str(ROOT/'prototypes/astra_studio/viewer/models/Astra_paint_fair.glb.zst')])
        assert sha256(paint_data).hexdigest()==PAINT
        pg,pb=unpack(paint_data);paint=histories(pg)
    else:master={};paint={}

    def append(rows,dim,kind):
        f=struct.Struct('<'+{5123:'H',5125:'I',5126:'f'}[kind]*dim)
        b.extend(b'\0'*(-len(b)%4));off=len(b)
        for r in rows:b.extend(f.pack(*r))
        vi=len(g['bufferViews']);g['bufferViews'].append(dict(buffer=0,byteOffset=off,byteLength=len(b)-off))
        i=len(g['accessors']);g['accessors'].append(dict(bufferView=vi,count=len(rows),componentType=kind,type={1:'SCALAR',2:'VEC2',3:'VEC3'}[dim]))
        return i
    def overwrite(i,rows):
        a=g['accessors'][i];v=g['bufferViews'][a['bufferView']]
        fmt=struct.Struct('<'+'f'*3);o=v.get('byteOffset',0)+a.get('byteOffset',0)
        assert a['componentType']==5126 and a['type']=='VEC3' and len(rows)==a['count']
        for j,r in enumerate(rows):fmt.pack_into(b,o+j*v.get('byteStride',fmt.size),*r)
        if 'min' in a:a['min']=list(map(min,zip(*rows)));a['max']=list(map(max,zip(*rows)))
    processed=set()
    for label,(n,R,t) in old.items():
        if 'mesh' not in n or not (label in OUTER or (level==2 and label=='AstraDistance')):continue
        i=n['mesh'];assert i not in processed; processed.add(i)
        inv=transpose(R)
        master_primitives={}
        if level==1:
            source=master[label][0]
            for p in mg['meshes'][source['mesh']]['primitives']:
                master_primitives[mg['materials'][p['material']]['name']]=p
        for p in g['meshes'][i]['primitives']:
            material=g['materials'][p['material']]['name']
            restore_paint=level==1 and material=='Enamel' and label in paint
            restore=level==1 and material in RESTORE and material in master_primitives
            if restore_paint or restore:
                if restore_paint:
                    n2,R0,t0=paint[label];q,=pg['meshes'][n2['mesh']]['primitives'];src,sbuf=pg,pb
                else:
                    q=master_primitives[material];R0,t0=master[label][1:];src,sbuf=mg,mb
                a=q['attributes'];P=read(src,sbuf,a['POSITION']);N=read(src,sbuf,a['NORMAL'])
                assert set(q['attributes'])<={'POSITION','NORMAL','TEXCOORD_0','TEXCOORD_1'}
                ids=read(src,sbuf,q['indices'])
                p['attributes']={}
            else:
                R0,t0=R,t
                a=p['attributes'];P=read(g,b,a['POSITION']);N=read(g,b,a['NORMAL'])
                assert 'TANGENT' not in a
            Ps=[];Ns=[]
            for v,normal in zip(P,N):
                w=add(mul(R0,v),t0);s=shape(w)
                delta=sub(s,w)
                # Exact normal transform using inverse-transpose of the local
                # deformation Jacobian. Never recalculate across hard seams.
                eps=1e-5
                if max(abs(x) for x in delta)<1.e-12:
                    n0=normal if R0==R else mul(inv,mul(R0,normal))
                else:
                    axes=[(eps,0.,0.),(0.,eps,0.),(0.,0.,eps)]
                    j=[tuple(v/(2*eps) for v in sub(shape(add(w,a)),shape(sub(w,a)))) for a in axes]
                    determinant=dot(j[0],cross(j[1],j[2]));assert determinant>.2
                    cols=[cross(j[1],j[2]),cross(j[2],j[0]),cross(j[0],j[1])]
                    n0=norm(mul(inv,mul(transpose(cols),mul(R0,normal))))
                Ps.append(v if max(abs(x) for x in delta)<1.e-12 and R0==R and t0==t else mul(inv,sub(s,t)));Ns.append(n0)
            if restore_paint or restore:
                p['attributes']['POSITION']=append(Ps,3,5126);p['attributes']['NORMAL']=append(Ns,3,5126)
                a=g['accessors'][p['attributes']['POSITION']]
                a['min']=list(map(min,zip(*Ps)));a['max']=list(map(max,zip(*Ps)))
                p['indices']=append(ids,1,5123 if len(Ps)<65536 else 5125)
            else:overwrite(a['POSITION'],Ps);overwrite(a['NORMAL'],Ns)
    if level==1:
        # No animations/skins in this static articulated GLB. Repack exactly
        # referenced buffers after replacement; inactive geometry does not ship.
        used=set()
        for mesh in g['meshes']:
            for p in mesh['primitives']:
                used.update(p['attributes'].values());used.add(p['indices'])
        aa={old:new for new,old in enumerate(sorted(used))}
        g['accessors']=[g['accessors'][i] for i in sorted(used)]
        for mesh in g['meshes']:
            for p in mesh['primitives']:
                p['attributes']={k:aa[v] for k,v in p['attributes'].items()}
                p['indices']=aa[p['indices']]
        views=sorted({a['bufferView'] for a in g['accessors']}|{i['bufferView'] for i in g['images']})
        remap={old:i for i,old in enumerate(views)}
        old_views=g['bufferViews'];packed=bytearray();vnew=[]
        for index in views:
            v=copy.deepcopy(old_views[index]);start=v.get('byteOffset',0)
            packed.extend(b'\0'*(-len(packed)%4));v['byteOffset']=len(packed)
            packed.extend(b[start:start+v['byteLength']]);vnew.append(v)
        for item in g['accessors']+g['images']:item['bufferView']=remap[item['bufferView']]
        g['bufferViews']=vnew;b=packed
    b.extend(b'\0'*(-len(b)%4))
    g['buffers'][0]['byteLength']=len(b)
    j=json.dumps(g,separators=(',',':')).encode();j+=b' '*(-len(j)%4)
    out=struct.pack('<4sIII4s',b'glTF',2,len(j)+len(b)+28,len(j),b'JSON')+j+struct.pack('<I4s',len(b),b'BIN\0')+b
    assert len(out)<=4_000_000,(level,len(out))
    return out

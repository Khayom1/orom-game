"""Deterministic original OROM visual samples. Python standard library only."""
import argparse, hashlib, json, math, random, struct, zlib
from pathlib import Path

BASE='b4b69a392ca76e466fcdce5cdce02d6bed38a5a1'
SLUGS=['lichen-swatch','dry-slope-debris','riparian-reeds','water-surface-details','weather-sky-samples','rural-ground-detail']
TRI={1:(192,48),2:(192,48),3:(160,40),6:(128,32)}
N=128
TAU=math.tau

def dump(x): return json.dumps(x,sort_keys=True,separators=(',',':'),allow_nan=False).encode()
def unit(v):
    n=math.sqrt(sum(x*x for x in v))
    if n<1e-10: raise ValueError('zero vector')
    return tuple(x/n for x in v)
def cross(a,b): return (a[1]*b[2]-a[2]*b[1],a[2]*b[0]-a[0]*b[2],a[0]*b[1]-a[1]*b[0])
def sub(a,b): return tuple(x-y for x,y in zip(a,b))
def dot(a,b): return sum(x*y for x,y in zip(a,b))
def rgb(v): return tuple(max(0,min(255,round(x))) for x in v)
def chunk(name,data): return struct.pack('>I',len(data))+name+data+struct.pack('>I',zlib.crc32(name+data))
def png(fn,alpha=False):
    channels=4 if alpha else 3
    rows=b''.join(b'\0'+bytes(v for ix in range(N) for v in fn((ix%(N-1))/(N-1),(iy%(N-1))/(N-1))) for iy in range(N))
    return b'\x89PNG\r\n\x1a\n'+chunk(b'IHDR',struct.pack('>IIBBBBB',N,N,8,6 if alpha else 2,0,0,0))+chunk(b'IDAT',zlib.compress(rows,9))+chunk(b'IEND',b'')

def noise(x,y,s):
    return (math.sin(TAU*(3*x+2*y)+s)+.60*math.sin(TAU*(7*x-5*y)+s*2)+.31*math.cos(TAU*(17*x+13*y)-s)+.19*math.sin(TAU*(41*x-29*y)+s*1.7))/2.1
def atlas(kind):
    if kind==1:
        def pix(x,y):
            a=noise(x,y,1); f=noise(x,y,6)
            mask=max(0,min(1,(f+.16*a-.13)*5)); grain=noise(x,y,3)*14
            return rgb(tuple(d+grain+mask*(l-d) for d,l in zip((101,98,93),(160,163,85))))
        return png(pix)
    if kind==2:
        return png(lambda x,y:rgb(tuple(c+19*noise(x,y,4)+9*math.sin(TAU*(y*9+x+noise(x,y,7)*.18)) for c in (151,124,95))))
    # The geometry establishes the bent profile. Painterly center veins and a
    # soft lip remain inside a conservative alpha-test silhouette.
    def blade(x,y):
        t=abs(x-.5); tip=max(.015,(1-y)**.55*(.46 if kind==3 else .41))
        a=max(0,min(255,round((tip-t)*3200))) if 0.02<y<.98 else 0
        vein=15*math.exp(-90*t)+8*noise(x,y,2)
        palette=(72+56*y,102+25*y,53-8*y) if kind==3 else (126+35*y,98+30*y,53+12*y)
        return (*rgb(c+vein for c in palette),a)
    return png(blade,True)

def tri(out,vs,uvs,center=None):
    n=unit(cross(sub(vs[1],vs[0]),sub(vs[2],vs[0])))
    if center is not None and dot(n,sub(vs[0],center))<0:
        vs=[vs[0],vs[2],vs[1]]; uvs=[uvs[0],uvs[2],uvs[1]]; n=tuple(-x for x in n)
    out.extend((p,n,t) for p,t in zip(vs,uvs))

def rock(out,c,radii,sides,layers,seed):
    rng=random.Random(seed); rx,ry,rz=radii; cx,cy,cz=c
    rings=[]
    for lev in range(layers):
        h=.10+(.76*lev/max(1,layers-1)); size=(.73,1,.63)[lev] if layers==3 else (.92,.68)[lev]
        rings.append([(cx+rx*size*math.cos(i*TAU/sides+.18*lev)*(1+rng.uniform(-.18,.18)),
                       cy+ry*(h+rng.uniform(-.055,.055)),
                       cz+rz*size*math.sin(i*TAU/sides+.18*lev)*(1+rng.uniform(-.18,.18))) for i in range(sides)])
    low=(cx,cy,cz); high=(cx+rx*.12,cy+ry,cz-rz*.11); center=(cx,cy+ry*.49,cz)
    def face(p,q,t):
        points=[p,q,t]; a=unit(cross(sub(q,p),sub(t,p))); k=max(range(3),key=lambda j:abs(a[j])); dims=[i for i in range(3) if i!=k]
        return tri(out,points,[tuple(.5+.38*(v[j]-center[j])/radii[j] for j in dims) for v in points],center)
    for i in range(sides):
        j=(i+1)%sides
        face(low,rings[0][i],rings[0][j])
        face(high,rings[-1][j],rings[-1][i])
        for a,b in zip(rings,rings[1:]):
            face(a[i],b[i],a[j]); face(a[j],b[i],b[j])

def blade(out,x,z,angle,height,width,bend,segments):
    dx,dz=math.cos(angle),math.sin(angle); lx,lz=-dz,dx
    def position(i,sign):
        t=i/segments; drift=bend*t*t
        return (x+dx*drift+sign*width*lx,height*t,z+dz*drift+sign*width*lz)
    for i in range(segments):
        a,b,c,d=position(i,-1),position(i,1),position(i+1,-1),position(i+1,1)
        t=i/segments; u=(i+1)/segments
        tri(out,[a,b,c],[(.04,1-t),(.96,1-t),(.04,1-u)])
        tri(out,[c,b,d],[(.04,1-u),(.96,1-t),(.96,1-u)])

def meshes(kind):
    result={}
    for v in range(1 if kind==1 else 3):
        for far in [False,True]:
            out=[]
            if kind==1:
                rock(out,(0,0,0),(0.76,.76,.57),8 if far else 13,2 if far else 3,31)
            if kind==2:
                layouts=[[(0,0,.36),(.39,.14,.23),(-.28,.16,.21),(.02,-.31,.17),(-.27,-.24,.12)],
                         [(0,0,.28),(-.38,.03,.24),(.42,.08,.20),(.12,-.24,.12),(.52,-.19,.14)],
                         [(0,0,.33),(.19,.29,.21),(-.24,-.22,.19),(-.14,.18,.15),(.28,-.24,.13)]]
                for i,(x,z,r) in enumerate(layouts[v][:3 if far else 5]):
                    rock(out,(x,0,z),(r,r*(.52+.10*v),r*.78),4 if far else 6,1 if far else 2,400+v*5+i)
            if kind in (3,6):
                rng=random.Random(7431+v*39+kind); n=(12+v*2 if kind==3 else 11+v*2)
                for i in range(n):
                    a=i*2.399963; radius=.03+(.19 if kind==3 else .30)*math.sqrt(i/n)
                    h=(.44+.11*v if kind==3 else .12+.035*v)*rng.uniform(.59,1.19)
                    w=(.039 if kind==3 else .071)*rng.uniform(.65,1.22)
                    b=(.14+.055*v if kind==3 else .20+.03*v)*rng.uniform(.7,1.25)
                    if far and i%2: continue
                    bx,bz=radius*math.cos(a),radius*math.sin(a)
                    blade(out,bx,bz,a,h,w,b,2 if far else 3)
                    if not far and i%3==0: blade(out,bx,bz,a+1.2,h*.77,w*.82,b*.66,2)
            result[f'variant_{v+1}_'+('far' if far else 'near')]=out
    return result

def glb(kind):
    bv=[]; acc=[]; binary=bytearray()
    def data(raw,target=None):
        while len(binary)%4: binary.append(0)
        b={'buffer':0,'byteOffset':len(binary),'byteLength':len(raw)}
        if target: b['target']=target
        bv.append(b); binary.extend(raw); return len(bv)-1
    def attribute(rows,mode):
        cols=len(rows[0]); n={'VEC3':3,'VEC2':2}[mode]; assert cols==n
        a={'bufferView':data(b''.join(struct.pack('<'+'f'*n,*v) for v in rows),34962),'componentType':5126,'type':mode,'count':len(rows),
           'min':[min(v[i] for v in rows) for i in range(n)],'max':[max(v[i] for v in rows) for i in range(n)]}
        acc.append(a);return len(acc)-1
    image=data(atlas(kind)); ms=[]; nodes=[]; scenes=[]
    mat={'name':'OROM original atlas','pbrMetallicRoughness':{'baseColorTexture':{'index':0},'metallicFactor':0,'roughnessFactor':.91},'alphaMode':'OPAQUE'}
    if kind in (3,6): mat.update(alphaMode='MASK',alphaCutoff=.48,doubleSided=True)
    for name,verts in meshes(kind).items():
        p,n,t=zip(*verts)
        ms.append({'name':name,'primitives':[{'mode':4,'material':0,'attributes':{'POSITION':attribute(p,'VEC3'),'NORMAL':attribute(n,'VEC3'),'TEXCOORD_0':attribute(t,'VEC2')}}]})
        nodes.append({'mesh':len(ms)-1,'name':name,'translation':[2.25*((len(ms)-1)//2),0,2.25*((len(ms)-1)%2)]})
    scenes=[{'name':'OROM_visual_samples','nodes':list(range(len(nodes)))}]
    doc={'asset':{'version':'2.0','generator':'OROM JARVIS 3 procedural samples'},'scene':0,'scenes':scenes,'nodes':nodes,'meshes':ms,'materials':[mat],
         'textures':[{'source':0,'sampler':0}],'samplers':[{'wrapS':10497,'wrapT':10497,'magFilter':9729,'minFilter':9987}],
         'images':[{'bufferView':image,'mimeType':'image/png'}],'bufferViews':bv,'accessors':acc,'buffers':[{'byteLength':len(binary)}]}
    js=dump(doc); js+=b' '*(-len(js)%4); binary+=b'\0'*(-len(binary)%4)
    return struct.pack('<4sII',b'glTF',2,28+len(js)+len(binary))+struct.pack('<I4s',len(js),b'JSON')+js+struct.pack('<I4s',len(binary),b'BIN\0')+binary

def detail(fn,variant):
    angle=(2,1) if variant==0 else (3,-2); a,b=angle
    def height(x,y):
        return .008*math.sin(TAU*(a*x+b*y+.125*math.sin(TAU*(x+3*y))))+.0024*math.cos(TAU*((b+4)*x-(a+3)*y))
    def normal(x,y):
        h=1/4096; dx=(height(x+h,y)-height(x-h,y))/(2*h);dy=(height(x,y+h)-height(x,y-h))/(2*h)
        return rgb((v*.5+.5)*255 for v in unit((-dx,-dy,1)))
    def foam(x,y):
        wave=math.sin(TAU*(a*x+b*y+.21*noise(x,y,variant+1)))
        g=max(0,min(255,round((wave+noise(x,y,4)*.55-.71)*570)))
        return (g,g,g)
    return png(normal if fn=='ripple' else foam)

def skies(name,cloud):
    low,high,pop={
        'clear':((194,214,226),(58,125,184),.65),
        'overcast':((182,188,188),(98,116,134),.25),
        'dusk':((236,153,113),(43,54,108),.43)}[name]
    def sample(x,y):
        # Sky is periodic horizontally, not vertically; input endpoint folds
        # in png(), so the physical bottom row is supplied by png_sky().
        t=(1-y)**1.25
        g=tuple(a+(b-a)*t for a,b in zip(low,high))
        p=noise(x,y*.63,3+pop); a=max(0,min(255,round((p-pop+.08)*440*(.45+.55*math.sin(math.pi*y)))))
        return (*rgb(g),a) if cloud else rgb(g)
    return png_sky(sample,cloud)
def png_sky(fn,alpha):
    rows=b''.join(b'\0'+bytes(v for ix in range(N) for v in fn((ix%(N-1))/(N-1),iy/(N-1))) for iy in range(N))
    return b'\x89PNG\r\n\x1a\n'+chunk(b'IHDR',struct.pack('>IIBBBBB',N,N,8,6 if alpha else 2,0,0,0))+chunk(b'IDAT',zlib.compress(rows,9))+chunk(b'IEND',b'')

def preview(i):
    if i==4:
        tex=['ripple_1.png','foam_1.png','ripple_2.png','foam_2.png']
    else:
        tex=[f'{k}_{n}.png' for n in ('clear','overcast','dusk') for k in ('sky','cloud')]
    def declaration(j): return f'[ext_resource type="Texture2D" path="./{tex[j]}" id="{j+1}"]'
    lines=['[gd_resource type="ShaderMaterial" load_steps=4 format=3]',
           declaration(0),declaration(1),'[ext_resource type="Shader" path="./preview.gdshader" id="shader"]','[resource]','shader = ExtResource("shader")','shader_parameter/detail_a = ExtResource("1")','shader_parameter/detail_b = ExtResource("2")']
    shader='''shader_type spatial;
render_mode unshaded, cull_disabled;
uniform sampler2D detail_a : repeat_enable, filter_linear;
uniform sampler2D detail_b : repeat_enable, filter_linear;
void fragment() {
    vec3 n = normalize(texture(detail_a, UV * 3.0).rgb * 2.0 - 1.0);
    float f = texture(detail_b, UV * 3.0).r;
    float reflection = clamp(dot(n, normalize(vec3(0.45, -0.25, 0.6))), 0.0, 1.0);
    ALBEDO = mix(vec3(0.032, 0.18, 0.24) + reflection * 0.13, vec3(0.84, 0.88, 0.83), f * 0.65);
}
''' if i==4 else '''shader_type spatial;
render_mode unshaded, cull_disabled;
uniform sampler2D detail_a : source_color, repeat_disable, filter_linear;
uniform sampler2D detail_b : source_color, repeat_disable, filter_linear;
void fragment() {
    vec3 sky = texture(detail_a, UV).rgb;
    vec4 cloud = texture(detail_b, UV);
    ALBEDO = mix(sky, mix(sky, vec3(0.86, 0.89, 0.92), 0.54), cloud.a);
}
'''
    n=len(tex)//2; out={'preview.gdshader':shader.encode()}
    for j in range(n):
        out[f'preview_{j+1}.tres']=('\n'.join([lines[0],declaration(2*j),declaration(2*j+1),lines[3],lines[4],lines[5],
           f'shader_parameter/detail_a = ExtResource("{2*j+1}")',f'shader_parameter/detail_b = ExtResource("{2*j+2}")'])+'\n').encode()
    return out

def assets(i):
    if i in TRI: return {'visual_samples.glb':glb(i)}
    if i==4: return {**{f'{k}_{j+1}.png':detail(k,j) for k in ('ripple','foam') for j in range(2)},**preview(i)}
    return {**{f'{k}_{v}.png':skies(v,k=='cloud') for k in ('sky','cloud') for v in ('clear','overcast','dusk')},**preview(i)}

def main():
    p=argparse.ArgumentParser(description=__doc__);p.add_argument('scope',type=int,choices=range(1,7));p.add_argument('directory',type=Path);arg=p.parse_args()
    path=arg.directory; path.mkdir(parents=True,exist_ok=True)
    output=assets(arg.scope)
    for n,b in output.items(): (path/n).write_bytes(b)
    manifest={'baseline':BASE,'scope':arg.scope,'provenance':'Original procedural mathematics and geometry; no downloaded assets, extracted game files, or external texture/model inputs.',
              'license':'Original work created for Khayom / OROM; no external asset permissions required. No separate third-party license asserted.',
              'files':{name:{'size':len(b),'sha256':hashlib.sha256(b).hexdigest()} for name,b in sorted(output.items())}}
    (path/'MANIFEST.json').write_bytes(json.dumps(manifest,indent=2,sort_keys=True).encode()+b'\n')
if __name__=='__main__':main()

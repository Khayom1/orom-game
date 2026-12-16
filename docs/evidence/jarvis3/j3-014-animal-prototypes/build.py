import base64, hashlib, json, math, re, struct
from pathlib import Path

PREFIX='data:application/octet-stream;base64,'
BUDGET={'bytes':512*1024,'triangles_per_mesh':600,'materials_per_mesh':2,'texture_pixels':0}
def jwrite(p,d):
 p.write_text(json.dumps(d,sort_keys=True,indent=2)+'\n',encoding='utf-8')
def cross(a,b,c):
 u=[b[i]-a[i] for i in range(3)]; v=[c[i]-a[i] for i in range(3)]
 return [u[1]*v[2]-u[2]*v[1],u[2]*v[0]-u[0]*v[2],u[0]*v[1]-u[1]*v[0]]
def gltf(path,slug,m,P,wind=False,ground=False):
 data=bytearray(); views=[]; access=[]; prim=[]; mats=[]
 def attr(values,name,components):
  span=len(data)
  data.extend(struct.pack('<'+'f'*(len(values)*components),*(x for v in values for x in v)))
  views.append(dict(buffer=0,byteOffset=span,byteLength=len(data)-span,target=34962))
  a=dict(bufferView=len(views)-1,componentType=5126,count=len(values),type='VEC'+str(components))
  if name=='POSITION':
   a.update(min=[min(row[i] for row in values) for i in range(components)],max=[max(row[i] for row in values) for i in range(components)])
  access.append(a); return len(access)-1
 ymax=max(v[1] for tris in m.parts.values() for tri in tris for v in tri)
 ymin=min(v[1] for tris in m.parts.values() for tri in tris for v in tri)
 # Vertex palette and wind bend weight (alpha, opaque material). One draw per mesh
 # except water surface uses its own roughness/draw; no textures or runtime shader.
 for wet in ([False,True] if ground and 'water' in m.parts else [False]):
  vert=[]; norm=[]; color=[]
  for key,tris in m.parts.items():
   if (ground and key=='water') != wet: continue
   for i,(a,b,c) in enumerate(tris):
    n=cross(a,b,c); mag=math.sqrt(sum(e*e for e in n))
    if mag<=1e-9: raise ValueError((slug,path.name,key,'degenerate'))
    vert.extend((a,b,c)); norm.extend([tuple(e/mag for e in n)]*3)
    factor=1.0 if ground and (wet or key in ("dust","wet")) else 1+(((i*13+len(key)*11)%9)-4)*.024
    rgb=tuple(round(max(0,min(1,((p*factor+.055)/1.055)**2.4)),6) for p in P[key])
    color.extend((*rgb,round((v[1]-ymin)/(ymax-ymin),6) if wind else 1.) for v in (a,b,c))
  if not vert: continue
  attrs={k:attr(v,k,n) for k,v,n in [('POSITION',vert,3),('NORMAL',norm,3),('COLOR_0',color,4)]}
  prim.append(dict(attributes=attrs,material=len(mats),mode=4))
  mats.append(dict(name='J3_opaque_water' if wet else 'J3_vertex_palette',alphaMode='OPAQUE',pbrMetallicRoughness=dict(roughnessFactor=.24 if wet else (.53 if ground and path.stem=='wet' else .92),metallicFactor=0)))
 canonical=slug.replace('-','_')+'__'+path.stem
 d=dict(asset=dict(version='2.0',generator='OROM J3 original mesh recipes'),scene=0,scenes=[{'nodes':[0]}],
        nodes=[dict(mesh=0,name=canonical)],meshes=[dict(name=canonical,primitives=prim)],accessors=access,
        bufferViews=views,buffers=[dict(byteLength=len(data),uri=PREFIX+base64.b64encode(data).decode())],materials=mats)
 path.write_text(json.dumps(d,sort_keys=True,separators=(',',':'))+'\n',encoding='utf-8')

def read_mesh(path):
 d=json.loads(path.read_text())
 if set(d)!={'asset','scene','scenes','nodes','meshes','accessors','bufferViews','buffers','materials'}: raise ValueError('unapproved glTF fields')
 if d['asset']['version']!='2.0' or len(d['nodes'])!=1 or len(d['buffers'])!=1 or len(d['meshes'])!=1: raise ValueError('mesh structure')
 if not d['buffers'][0]['uri'].startswith(PREFIX): raise ValueError('external URI')
 raw=base64.b64decode(d['buffers'][0]['uri'][len(PREFIX):],validate=True)
 if len(raw)!=d['buffers'][0]['byteLength']: raise ValueError('buffer size')
 def fetch(i,n):
  a=d['accessors'][i]; b=d['bufferViews'][a['bufferView']]; k=a['count']; o=b['byteOffset']
  if b['buffer'] or b['target']!=34962 or a['componentType']!=5126 or a['type']!='VEC'+str(n) or not 0<=o<=len(raw)-4*k*n or o%4 or k<=0 or b['byteLength']!=4*k*n: raise ValueError('accessor bounds')
  v=list(struct.iter_unpack('<'+'f'*n,raw[o:o+4*k*n]))
  if any(not math.isfinite(x) for t in v for x in t): raise ValueError('nonfinite')
  if n==3 and 'min' in a:
   for axis in range(3):
    if abs(min(x[axis] for x in v)-a['min'][axis])>1e-5 or abs(max(x[axis] for x in v)-a['max'][axis])>1e-5: raise ValueError('bad bounds')
  return v
 triangles=0; verts=[]; weights=[]
 if any(m['alphaMode']!='OPAQUE' or not 0<=m['pbrMetallicRoughness']['roughnessFactor']<=1 for m in d['materials']): raise ValueError('material')
 for p in d['meshes'][0]['primitives']:
  if p['mode']!=4 or p['material'] not in range(len(d['materials'])) or set(p['attributes'])!={'POSITION','NORMAL','COLOR_0'}: raise ValueError('primitive')
  a=p['attributes']; pl=fetch(a['POSITION'],3); nl=fetch(a['NORMAL'],3); c=fetch(a['COLOR_0'],4)
  if len(pl)%3 or len(pl)!=len(nl) or len(pl)!=len(c): raise ValueError('triangle list')
  for i in range(0,len(pl),3):
   nn=cross(*pl[i:i+3]); mag=math.sqrt(sum(e*e for e in nn))
   if mag<=1e-9 or any(sum(t[j]*nn[j]/mag for j in range(3))<.999 for t in nl[i:i+3]): raise ValueError('winding/normal')
  if any(not 0<=x<=1 for v in c for x in v): raise ValueError('vertex color / weight')
  verts.extend(pl); weights.extend(v[3] for v in c); triangles+=len(pl)//3
 if not 0<triangles<=BUDGET['triangles_per_mesh'] or not 0<len(d['materials'])<=BUDGET['materials_per_mesh']: raise ValueError('mesh budget')
 b=[[round(f(v[i] for v in verts),4) for i in range(3)] for f in (min,max)]
 return dict(triangles=triangles,materials=len(d['materials']),bounds=b,weight_range=[min(weights),max(weights)],canonical=d['meshes'][0]['name'])

def records(root):
 return {p.name:dict(sha256=hashlib.sha256(p.read_bytes()).hexdigest(),bytes=p.stat().st_size,**(read_mesh(p) if p.suffix=='.gltf' else {})) for p in sorted(root.iterdir()) if p.is_file() and p.suffix in ('.gltf','.tscn','.tres')}

def validate(root):
 d=json.loads((root/'manifest.json').read_text()); files=d['files']
 if d['budget']!=BUDGET or d['license']!='Original project contribution; no third-party payload' or not files or records(root)!=files: raise ValueError('manifest or hash')
 if len({v['canonical'] for v in files.values() if 'canonical' in v})!=len([v for v in files.values() if 'canonical' in v]): raise ValueError('canonical clash')
 if sum(v['bytes'] for v in files.values())>BUDGET['bytes']: raise ValueError('package budget')
 for p in root.iterdir():
  if p.is_file() and p.name!='manifest.json' and p.name not in files and not p.name.endswith('.import'): raise ValueError('unexpected shipped file')
  if p.suffix in ('.tscn','.tres'):
   t=p.read_text()
   for dep in re.findall(r'path="([^"]+)"',t):
    if dep.removeprefix('res://') not in files or not dep.startswith('res://'): raise ValueError('scene dependency escape')
 for k,v in files.items():
  if '_near.gltf' in k:
   f=files[k.replace('_near.','_far.')]
   if f['triangles']>=v['triangles']: raise ValueError('LOD reduction')
   nv,fv=v['bounds'],f['bounds']
   if any(abs(nv[0][i]-fv[0][i])>max(.08,(nv[1][i]-nv[0][i])*.43) or abs(nv[1][i]-fv[1][i])>max(.08,(nv[1][i]-nv[0][i])*.43) for i in range(3)): raise ValueError('LOD bounds diverged')
  if d['scope'].startswith('j3-010') and v.get('weight_range')!=[0.,1.]: raise ValueError('wind endpoint weights')
 return sum(row['bytes'] for row in files.values())

from math import cos,sin,tau,sqrt
from random import Random

P={'clay': (0.65, 0.49, 0.32), 'shade': (0.48, 0.31, 0.19), 'stone': (0.35, 0.34, 0.31), 'wood': (0.29, 0.17, 0.095), 'blue': (0.13, 0.35, 0.36), 'dark': (0.065, 0.05, 0.035), 'metal': (0.3, 0.32, 0.29), 'water': (0.2, 0.3, 0.27), 'sage': (0.42, 0.48, 0.31), 'juniper': (0.21, 0.32, 0.19), 'tips': (0.34, 0.42, 0.22), 'moss': (0.34, 0.32, 0.21), 'dust': (0.51, 0.42, 0.29), 'wet': (0.22, 0.17, 0.12), 'wool': (0.74, 0.66, 0.47), 'wing': (0.36, 0.35, 0.32), 'amber': (0.57, 0.36, 0.12), 'snow': (0.74, 0.79, 0.79)}
class Mesh:
 def __init__(self): self.parts={}
 def tri(self,c,a,b,d):
  self.parts.setdefault(c,[]).append((tuple(a),tuple(b),tuple(d)))
 def quad(self,c,a,b,d,e):
  self.tri(c,a,b,d); self.tri(c,a,d,e)
 def box(self,c,x,y,z,w,h,d):
  a,b=x-w/2,x+w/2; f,g=z-d/2,z+d/2; u,v=y,y+h
  p=[(a,u,f),(b,u,f),(b,u,g),(a,u,g),(a,v,f),(b,v,f),(b,v,g),(a,v,g)]
  for i,j,k,l in [(0,1,2,3),(4,7,6,5),(0,4,5,1),(3,2,6,7),(0,3,7,4),(1,5,6,2)]:
   self.quad(c,p[i],p[j],p[k],p[l])
 def lump(self,c,x,y,z,rx,ry,rz,n,seed,tilt=0):
  rng=Random(seed)
  ring=[(x+rx*cos(tau*i/n)*rng.uniform(.81,1.07),y+ry*rng.uniform(.28,.61),z+rz*sin(tau*i/n)*rng.uniform(.85,1.12)) for i in range(n)]
  for i in range(n):
   a,b=ring[i],ring[(i+1)%n]; self.tri(c,b,a,(x+tilt,y+ry,z)); self.tri(c,a,b,(x,y,z))
 def bar(self,c,a,b,w,d):
  # Rectangular rail along the XY segment at a constant Z.
  x,y,z=a; X,Y,Z=b; L=sqrt((X-x)**2+(Y-y)**2); u,v=-(Y-y)*w/(2*L),(X-x)*w/(2*L)
  p=[(x-u,y-v,z-d/2),(X-u,Y-v,Z-d/2),(X+u,Y+v,Z-d/2),(x+u,y+v,z-d/2),
     (x-u,y-v,z+d/2),(X-u,Y-v,Z+d/2),(X+u,Y+v,Z+d/2),(x+u,y+v,z+d/2)]
  for i,j,k,l in [(0,3,2,1),(4,5,6,7),(0,1,5,4),(3,7,6,2),(0,4,7,3),(1,2,6,5)]:
   self.quad(c,p[i],p[j],p[k],p[l])

def animals():
 bird=Mesh(); bird.lump('wing',0,.38,0,.22,.30,.44,10,442,-.03); bird.lump('wing',0,.49,-.25,.16,.25,.19,8,445)
 bird.lump('amber',0,.54,-.40,.073,.12,.15,5,446)
 tail=Mesh(); tail.lump('wing',0,0,.21,.15,.095,.38,8,448)
 wl=Mesh(); wl.lump('wing',.34,-.048,.04,.46,.17,.26,10,437,.12)
 for i in range(7): wl.lump('wing',.10+i*.11,-.02,.026*i,.17,.105,.27-i*.017,6,430+i)
 wr=Mesh()
 for c, tris in wl.parts.items():
  for a,b,d in tris: wr.tri(c,(-a[0],a[1],a[2]),(-d[0],d[1],d[2]),(-b[0],b[1],b[2]))
 sheep=Mesh(); sheep.lump('wool',0,.46,0,.42,.77,.71,12,621); sheep.lump('wool',0,.43,-.14,.38,.66,.55,10,618)
 head=Mesh(); head.lump('dark',0,0,-.14,.185,.33,.26,8,622)
 for x in (-.17,.17): head.lump('dark',x,.13,-.11,.13,.12,.075,6,623)
 leg=Mesh(); leg.box('dark',0,-.657,0,.102,.657,.12); leg.box('shade',0,-.68,0,.13,.082,.15)
 return dict(bird_body=bird,bird_tail=tail,bird_left_wing=wl,bird_right_wing=wr,sheep_body=sheep,sheep_head=head,sheep_leg=leg)

TASK=14
SLUG='j3-014-animal-prototypes'
recipe=animals

def scene(path, geometry, nodes, setup=None):
 ext='\n'.join(f'[ext_resource type="PackedScene" path="res://{g}.gltf" id="{i}"]' for i,g in enumerate(geometry,1))
 header=f'[gd_scene load_steps={1+len(geometry)+(1 if setup else 0)} format=3]\n\n'
 t=header+ext+'\n\n'
 if setup:
  bg,ambient,sun,fog,pitch=setup
  t+=f'''[sub_resource type="Environment" id="Env"]
background_mode = 1
background_color = Color{bg}
ambient_light_source = 2
ambient_light_color = Color{ambient}
ambient_light_energy = 0.85
fog_enabled = {str(fog).lower()}
fog_light_color = Color{bg}
fog_density = 0.075

'''
 t+='[node name="VisualReference" type="Node3D"]\n'
 if setup:
  t+=f'''
[node name="Environment" type="WorldEnvironment" parent="."]
environment = SubResource("Env")

[node name="Key" type="DirectionalLight3D" parent="."]
rotation_degrees = Vector3({pitch}, -28, 0)
light_energy = {sun}
shadow_enabled = false

[node name="Camera" type="Camera3D" parent="."]
position = Vector3(6, 4, 9)
rotation_degrees = Vector3(-20, 31, 0)
current = true
'''
 for name,parent,g,loc in nodes:
  body=f'instance=ExtResource("{geometry.index(g)+1}")' if g else 'type="Node3D"'
  t+=f'\n[node name="{name}" parent="{parent}" {body}]\nposition = Vector3{loc}\n'
 path.write_text(t,encoding='utf-8')

def extras(root,keys):
 if TASK==12:
  for n,col,r in [('dry',(.40,.32,.21),.93),('wet',(.24,.17,.119),.53),('puddle',(.19,.30,.26),.24)]:
   root.joinpath(n+'.tres').write_text(f'[gd_resource type="StandardMaterial3D" format=3]\n\n[resource]\nalbedo_color = Color{(*col,1)}\nroughness = {r}\n',encoding='utf-8')
 if TASK==13:
  for n,setup in [('day',((.49,.66,.79,1),(.83,.85,.84,1),1.0,False,-48)),('night',((.035,.07,.16,1),(.27,.38,.65,1),.26,False,-25)),('fog',((.53,.6,.63,1),(.63,.67,.66,1),.5,True,-40)),('ambient_fallback',((.48,.56,.59,1),(.71,.74,.73,1),0.,False,-40))]:
   scene(root/(n+'.tscn'),keys,[('Stage','.','reference_stage',(0,0,0))],setup)
 if TASK==14:
  poses=[('Bird','.','bird_body',(-1.15,.51,0)),('LeftWing','Bird','bird_left_wing',(.21,.55,0)),('RightWing','Bird','bird_right_wing',(-.21,.55,0)),('Tail','Bird','bird_tail',(0,.52,.32)),('Sheep','.','sheep_body',(1.05,0,0)),('Head','Sheep','sheep_head',(0,.68,-.52))]
  poses.extend((f'Leg{i}','Sheep','sheep_leg',(x,.68,z)) for i,(x,z) in enumerate((x,z) for x in (-.19,.19) for z in (-.30,.31)))
  scene(root/'pivot_rigs.tscn',keys,poses)

def build(root):
 root.mkdir(parents=True,exist_ok=True)
 meshes=recipe()
 for k,m in meshes.items(): gltf(root/(k+'.gltf'),SLUG,m,P,TASK==10,TASK==12)
 extras(root,list(meshes))
 jwrite(root/'manifest.json',dict(scope=SLUG,budget=BUDGET,license='Original project contribution; no third-party payload',files=records(root)))
 validate(root)

if __name__=='__main__':
 import argparse
 ap=argparse.ArgumentParser()
 ap.add_argument('directory',type=Path); ap.add_argument('--check',action='store_true')
 ar=ap.parse_args()
 if not ar.check: build(ar.directory)
 print(SLUG, validate(ar.directory))

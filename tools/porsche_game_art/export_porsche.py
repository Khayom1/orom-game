"""Exact approved WillItBlender 992.1 source -> two real wheel-aware game GLBs.
Run in Blender background on immutable premium donor. No rendering or source saving.
"""
import bpy,sys,pathlib,json,math,struct,hashlib,collections,time,gc
import numpy as np
from mathutils import Vector,Matrix
from mathutils.bvhtree import BVHTree
args=sys.argv[sys.argv.index('--')+1:];output=pathlib.Path(args[0]);texdir=pathlib.Path(args[1]);output.mkdir(parents=True,exist_ok=True);donor=pathlib.Path(bpy.data.filepath)
root=next(o for o in bpy.data.objects if o.type=='EMPTY' and o.name.startswith('992.1'))
I=root.matrix_world.inverted();D=bpy.context.evaluated_depsgraph_get()
def is_car(o):
 p=o.parent
 while p:
  if p==root:return True
  p=p.parent
 return False
objs=[o for o in bpy.data.objects if is_car(o) and o.type in ('MESH','CURVE') and not o.hide_render]
assert len(objs)>=22,(root.name,len(objs))
rot=np.array([[0,-1,0],[0,0,1],[-1,0,0]],dtype=np.float32)
C=np.array([.106,.351,.802]);AX=np.array([-.95066565,0,.31021723]);UP=np.array([.31021723,0,.95066565]);LAT=np.array([0,1,0]);
# Exact loaded visual axle radii are measured from the actual wheel donor, not nominal sidewall arithmetic.
wheelcent={};rawbounds={};prim0={};MATS={}
for o in objs:
 if o.type!='MESH':continue
 m=np.array(I@o.matrix_world);a=np.empty(len(o.data.vertices)*3,np.float32);o.data.vertices.foreach_get('co',a);p=a.reshape(-1,3)@m[:3,:3].T+m[:3,3]
 if not len(p):continue
 rawbounds[o.name]=[p.min(0).tolist(),p.max(0).tolist()]
 if o.name.startswith('Wheel  /'):
  axle='F' if 'Front' in o.name else 'R';side='L' if o.name.endswith('L') else 'R';wheelcent[axle+side]=(p.min(0)+p.max(0))/2
assert set(wheelcent)=={'FL','FR','RL','RR'}
print('SOURCE wheel centres', {k:v.tolist() for k,v in wheelcent.items()},flush=True)
# Source-space ray checks from native seat and footwell triangles.
seat=next(o for o in objs if o.name.startswith('11  •  Clubsport'));cock=next(o for o in objs if o.name.startswith('12  •  Cockpit'))
def bvh(o):
 e=o.evaluated_get(D);m=I@e.matrix_world;v=[m@p.co for p in e.data.vertices];f=[list(p.vertices) for p in e.data.polygons];return BVHTree.FromPolygons(v,f)
seatbv=bvh(seat);cockbv=bvh(cock);floorbv=bvh(next(o for o in objs if o.name.startswith('GT3 RS   |   Monocoque')))
seatgrid={}
for x in [-.80,-.70,-.60,-.50,-.40,-.30,-.20,-.10,0.0]:
 for y in [.25,.30,.35,.40,.45,.50,.55]:
  r=seatbv.ray_cast(Vector((x,y,.98)),Vector((0,0,-1)),.84)
  if r[0] is not None:seatgrid[f'{x:.2f},{y:.2f}']=round(float(r[0].z),4)
footgrid={}
for x in [.23,.33,.43,.53,.63]:
 for y in [.20,.26,.31,.36,.41,.46,.51]:
  hits=[q for t in (seatbv,cockbv,floorbv) if (q:=t.ray_cast(Vector((x,y,.43)),Vector((0,0,-1)),.35))[0] is not None]
  if hits:footgrid[f'{x:.2f},{y:.2f}']=round(max(float(q[0].z) for q in hits),4)
print('SEAT GRID',seatgrid,'FOOT GRID',footgrid,flush=True)
# Material approximation is explicit: near retains actual photo scans, far substitutes equivalent constant roughness/color at pixel-small coverage.
BASE={
 'white':((.86,.865,.845,1),.16,.24), 'ivory':((.72,.72,.68,1),.12,.25),
 'black':((.023,.026,.029,1),.12,.37),'dark':((.012,.014,.016,1),.0,.65),'rubber':((.023,.025,.027,1),.0,.76),
 'carbon':((.20,.21,.22,1),.32,.29),'metal':((.30,.32,.34,1),.86,.28),'wheel_black':((.047,.05,.056,1),.77,.26),
 'bright':((.59,.62,.65,1),.90,.20),'glass':((.59,.67,.72,.24),.0,.13),'lens':((.67,.71,.75,.30),.04,.12),
 'front_optic':((.69,.76,.82,1),.06,.25),'rear_optic':((.42,.013,.012,1),.08,.24),
 'red':((.34,.025,.022,1),.05,.39),'gold':((.58,.33,.058,1),.62,.31),'orange':((.64,.19,.025,1),.11,.40),
 'leather':((.24,.24,.24,1),.0,.52),'velour':((.23,.23,.23,1),.0,.78), 'thread':((.36,.37,.38,1),.0,.65),'screen':((.025,.034,.045,1),.0,.28),'mirror':((.79,.83,.87,1),.96,.065),'far_opaque':((1,1,1,1),.08,.47),'far_metal':((1,1,1,1),.76,.32)
}
tex_key={'carbon':'carbon','leather':'leather','velour':'velour'}
name_to_cat={
 'carrara':'white','ivory':'ivory','aero':'black','onyx':'black','graphite':'black','void':'dark','joint':'dark','ink':'dark','ink black':'dark','enamel':'black',
 'carbon':'carbon','tread':'rubber','embossing':'rubber','rubber':'rubber','rs black':'wheel_black','milled':'metal','gunmetal':'metal','heat-treated':'metal','burnished':'metal','disc':'metal','titanium':'metal','bright':'bright','optics':'bright','aurum':'gold','pccb':'gold','fire':'red','signal':'red','frit':'dark','screen':'screen','crystal':'lens','ice':'front_optic','drl':'front_optic','plasma':'front_optic'}
def category(o,mat):
 n=mat.name.lower() if mat else '';on=o.name.lower()
 if 'glass' in n and ('porsche' in n or n=='glass'):return 'glass'
 if 'laminated' in n:return 'glass'
 if 'silver-backed' in n or 'mirror optic' in n or 'optical silver' in n or 'traced silver' in n:return 'mirror'
 if 'physical porsche rotary' in n or 'physical dial' in n:return 'screen'
 if 'carmine' in n or 'red'==n:return 'red'
 if 'stitc' in n or 'thread' in n:return 'thread'
 if 'leather' in n or 'hide' in n:return 'leather'
 if 'race-tex' in n or 'velour' in n or 'suede' in n or 'brushed' in n and 'dash' in n:return 'velour'
 if 'carbon' in n or 'cfrp' in n:return 'carbon'
 if 'mirror' in on and ('bright' in n or 'silver' in n):return 'mirror'
 if on.startswith('05') and n in ('fire','signal'):return 'rear_optic'
 if on.startswith('07') and n in ('drl','ice','plasma'):return 'front_optic'
 if n in name_to_cat:return name_to_cat[n]
 if 'anodized' in n or 'metal' in n or 'magnesium' in n:return 'metal'
 if 'screen' in n or 'cluster' in n or 'dial marking' in n:return 'screen'
 if 'weather' in n or 'seal' in n:return 'rubber'
 return 'black'
# Actual source semantic allocation, lower on hidden monocoque, preserve near silhouette & hero cabin. Targets are triangle requests not claimed until measured.
near_targets={'01':13000,'02  /':4500,'02  •':6500,'03':12500,'05':12000,'06':7500,'07  /':2600,'07  •':5500,'08':10500,'09  /':6500,'09  •':3000,'10':2200,'11':12000,'12  /':10000,'12  •':10500,'GT3 RS   |':8500,'GT3 RS  /':1900,'Cup 2':3800,'Wheel  /':5600,'Brake  /':1200,'Full-grain black':3300}
far_targets={'01':4200,'02  /':1000,'02  •':1800,'03':2400,'05':2300,'06':1800,'07  /':600,'07  •':1000,'08':1700,'09  /':1200,'09  •':600,'10':300,'11':1100,'12  /':300,'12  •':650,'GT3 RS   |':2000,'GT3 RS  /':250,'Cup 2':650,'Wheel  /':1100,'Brake  /':280,'Full-grain black':300}

def target(o,far):
 for prefix,n in (far_targets if far else near_targets).items():
  if o.name.startswith(prefix):return n
 return 75 if far else 380

def parts_key(o):
 n=o.name
 if n.startswith(('Wheel  /','Cup 2','Brake  /')):
  code=('F' if 'Front' in n else 'R')+('L' if n.endswith('L') else 'R')
  return ('Porsche_Caliper_' if n.startswith('Brake  /') else 'Porsche_Wheel_')+code
 if n.startswith(('Full-grain black','Carmine 12','Hand sewn crossing','Panel join saddle')) or ('wheel' in n.lower() and ('stitch' in n.lower() or 'leather' in n.lower())):return 'Porsche_Steering'
 return 'Porsche_Body'

def local_node(k):
 if k.startswith(('Porsche_Wheel_','Porsche_Caliper_')):return wheelcent[k[-2:]]
 if k=='Porsche_Steering':return C
 return np.zeros(3)

def uv_for(p,n,cat,k):
 if cat not in tex_key:return np.zeros((len(p),2),dtype=np.float32)
 if k=='Porsche_Steering' and cat=='leather':
  q=p-C;u=np.arctan2(q@UP,q@LAT)/(2*np.pi);r=np.sqrt((q@UP)**2+(q@LAT)**2);v=np.arctan2(q@AX,r-.157)/(2*np.pi)
  # unwrap seam locally within triangle via typical repeat; corners on seam can use ±1 cycle.
  uv=np.stack((u*5.,v*1.25),axis=1);return uv.astype(np.float32)
 choose=np.argmax(np.abs(n),axis=1);s=.065 if cat=='carbon' else .27
 uv=np.empty((len(p),2),np.float32)
 for i,axes in [(0,(1,2)),(1,(0,2)),(2,(0,1))]:
  mask=choose==i;uv[mask]=p[mask][:,axes]/s
 return uv

def extract(o,far):
 # Source matrices and original meshes retained on disk. Work only on loaded Blender copy, ephemeral newly evaluated mesh.
 temp=None;temp_data=None
 if o.type=='CURVE':
  if far:return [] # actual sub-mm seam geometry below far angular resolution; close retains its physical source
  e0=o.evaluated_get(D);temp_data=bpy.data.meshes.new_from_object(e0);temp=bpy.data.objects.new('mobile temporary seam',temp_data);bpy.context.scene.collection.objects.link(temp);temp.matrix_world=o.matrix_world.copy();temp_data.calc_loop_triangles();n0=len(temp_data.loop_triangles)
  limits={'Carmine 12':450,'Dashboard physical':3800,'Dashboard restrained':650,'Hand sewn crossing':6200,'Panel join saddle':900,'Porsche left narrow':430,'Porsche right narrow':430}
  want=next((v for k,v in limits.items() if o.name.startswith(k)),250)
  if n0>want:
   mm=temp.modifiers.new('Mobile seam triangle budget','DECIMATE');mm.ratio=max(.001,want/n0);mm.use_collapse_triangulate=True
  bpy.context.view_layer.update();e=temp.evaluated_get(D);me=e.to_mesh();tm=True;mod=None
 else:
  o.data.calc_loop_triangles();n=len(o.data.loop_triangles);want=target(o,far)
  mod=None
  if n>want:
   mod=o.modifiers.new('Mobile triangle budget, source-only','DECIMATE');mod.decimate_type='COLLAPSE';mod.ratio=max(.001,min(1.,want/max(n,1)));mod.use_collapse_triangulate=True
   bpy.context.view_layer.update()
  e=o.evaluated_get(D);me=e.to_mesh();tm=True
 if me is None or not len(me.polygons):
  if me:e.to_mesh_clear()
  if mod:o.modifiers.remove(mod)
  return []
 me.calc_loop_triangles();n=len(me.loop_triangles)
 t=np.empty(n*3,np.int32);me.loop_triangles.foreach_get('loops',t);loops=t.reshape(-1,3)
 mi=np.empty(n,np.int32);me.loop_triangles.foreach_get('material_index',mi)
 p=np.empty(len(me.vertices)*3,np.float32);me.vertices.foreach_get('co',p);m=np.array(I@e.matrix_world);p=p.reshape(-1,3)@m[:3,:3].T+m[:3,3]
 vi=np.empty(len(me.loops),np.int32);me.loops.foreach_get('vertex_index',vi)
 nn=np.empty(len(me.loops)*3,np.float32)
 try:me.corner_normals.foreach_get('vector',nn)
 except Exception:
  vn=np.empty(len(me.vertices)*3,np.float32);me.vertices.foreach_get('normal',vn);nn=vn.reshape(-1,3)[vi].ravel()
 nn=nn.reshape(-1,3)@np.linalg.inv(m[:3,:3]);nn/=np.maximum(1e-10,np.linalg.norm(nn,axis=1)[:,None]);
 keys=np.full(n,parts_key(o),dtype='<U40')
 if o.name.startswith('12  /'):
  # Source GT wheel and gauge mesh comprises disconnected authored components. Classify contiguous components using actual wheel plane/axis and original radial envelope, never a cube substitute.
  parent=np.arange(len(p),dtype=np.int32)
  def find(i):
   while parent[i]!=i:parent[i]=parent[parent[i]];i=int(parent[i])
   return i
  vtri=vi[loops]
  for a,b,c in vtri:
   x=find(int(a));y=find(int(b));z=find(int(c));parent[y]=x;parent[z]=x
  labels=np.array([find(i) for i in range(len(p))]);qc=p-C;proj=qc@AX;rad=np.sqrt((qc@LAT)**2+(qc@UP)**2)
  for label in np.unique(labels):
   ix=np.nonzero(labels==label)[0]
   if len(ix)<3:continue
   # Genuine detached wheel controls, spokes, rim and hub; long steering column stays supported, gauges remain stationary.
   if proj[ix].mean()>-.075 and proj[ix].min()>-.155 and rad[ix].max()<.225 and proj[ix].max()<.13:
    keys[labels[vtri[:,0]]==label]='Porsche_Steering'
 geos=[]
 for node in np.unique(keys):
  for i in np.unique(mi[keys==node]):
   sel=loops[(keys==node)&(mi==i)].ravel();v=p[vi[sel]];norm=nn[sel]
   mat=me.materials[i] if i<len(me.materials) else None;cat=category(o,mat)
   # Grouped GLTF material atlas; no procedural shader recompilation on phone.
   uv=uv_for(v,norm,cat,node) if not far else np.zeros((len(v),2),np.float32)
   vv=(v-local_node(node))@rot.T;norm=norm@rot.T
   ar=np.column_stack((vv,norm,uv)).astype(np.float32)
   geos.append((node,cat,ar))
 e.to_mesh_clear()
 if temp is not None:
  bpy.data.objects.remove(temp,do_unlink=True)
  if temp_data.users==0:bpy.data.meshes.remove(temp_data)
  bpy.context.view_layer.update()
 if mod:o.modifiers.remove(mod);bpy.context.view_layer.update()
 return geos

class GLB:
 def __init__(self,far):self.far=far;self.buf=bytearray();self.g={'asset':{'version':'2.0','generator':'PANJ LIFE licensed source mesh mobile derivative'},'scene':0,'scenes':[{'nodes':[0]}],'nodes':[{'name':'Porsche_GT3_RS_992_1','children':[]}],'meshes':[],'materials':[],'bufferViews':[],'accessors':[],'buffers':[]};self.mats={};self.images={};self.count=0;self.draws=0;self.node_info={}
 def add(self,b,target=None):
  while len(self.buf)%4:self.buf.append(0)
  off=len(self.buf);self.buf.extend(b);r={'buffer':0,'byteOffset':off,'byteLength':len(b)}
  if target:r['target']=target
  self.g['bufferViews'].append(r);return len(self.g['bufferViews'])-1
 def accessor(self,a,ty,component,target):
  j=self.add(a.tobytes(),target);q={'bufferView':j,'componentType':component,'count':len(a),'type':ty}
  if ty=='VEC3' and target==34962 and len(a):q['min']=a.min(0).tolist();q['max']=a.max(0).tolist()
  self.g['accessors'].append(q);return len(self.g['accessors'])-1
 def texture(self,filename):
  if filename in self.images:return self.images[filename]
  data=(texdir/filename).read_bytes();assert len(data)>100
  i=self.add(data);g=self.g;g.setdefault('samplers',[{'magFilter':9729,'minFilter':9987,'wrapS':10497,'wrapT':10497}]);g.setdefault('images',[]).append({'name':filename,'bufferView':i,'mimeType':'image/png' if filename.endswith('.png') else 'image/jpeg'});g.setdefault('textures',[]).append({'sampler':0,'source':len(g['images'])-1});k=len(g['textures'])-1;self.images[filename]=k;return k
 def material(self,c):
  if c in self.mats:return self.mats[c]
  col,metal,rough=BASE[c];q={'name':'Porsche_'+c,'pbrMetallicRoughness':{'baseColorFactor':list(col),'metallicFactor':metal,'roughnessFactor':rough},'doubleSided':False,'emissiveFactor':[0,0,0]}
  if c in ('glass','lens'):q['alphaMode']='BLEND';q['doubleSided']=True
  if c in ('carbon','leather','velour'):
   if not self.far:
    q['pbrMetallicRoughness']['baseColorFactor']=[1,1,1,1];q['pbrMetallicRoughness']['baseColorTexture']={'index':self.texture(tex_key[c]+'_color.jpg')};q['normalTexture']={'index':self.texture(tex_key[c]+'_normal.png'),'scale':.8 if c=='leather' else .65}
   else:
    q['pbrMetallicRoughness']['baseColorFactor']={'carbon':[.032,.035,.038,1],'leather':[.026,.026,.026,1],'velour':[.041,.043,.047,1]}[c]
  if c=='white':q['extensions']={'KHR_materials_clearcoat':{'clearcoatFactor':.78,'clearcoatRoughnessFactor':.20}};self.g['extensionsUsed']=['KHR_materials_clearcoat']
  self.g['materials'].append(q);i=len(self.g['materials'])-1;self.mats[c]=i;return i
 def node(self,k,items):
  prim=[];tri_count=0;mins=[];maxs=[]
  if self.far:
   group=collections.defaultdict(list)
   for c,arrs in items.items():
    if c in ('glass','lens','front_optic','rear_optic'):group[c].extend(arrs);continue
    key='far_metal' if c in ('metal','bright','mirror','wheel_black') else 'far_opaque'
    col={'carbon':[.032,.035,.038,1],'leather':[.026,.026,.026,1],'velour':[.041,.043,.047,1]}.get(c,BASE[c][0])
    for a in arrs:group[key].append(np.column_stack((a,np.tile(col,(len(a),1)))).astype(np.float32))
   items=group
  for c,arrs in sorted(items.items()):
   ar=np.concatenate(arrs,axis=0)
   # Deduplicate exactly identical position/normal/UV tuples. Quantization only 1 µm and 1e-5 to share native vertices, no artistic shape change.
   ar[:,:3]=np.round(ar[:,:3],6);ar[:,3:]=np.round(ar[:,3:],5)
   unique,ind=np.unique(ar,axis=0,return_inverse=True);ind=ind.astype(np.uint16 if len(unique)<65536 else np.uint32)
   a0=self.accessor(unique[:,:3].copy(),'VEC3',5126,34962);a1=self.accessor(unique[:,3:6].copy(),'VEC3',5126,34962);a2=self.accessor(unique[:,6:8].copy(),'VEC2',5126,34962);a3=self.accessor(ind,'SCALAR',5123 if ind.dtype==np.uint16 else 5125,34963)
   attrs={'POSITION':a0,'NORMAL':a1,'TEXCOORD_0':a2}
   if c.startswith('far_'):attrs['COLOR_0']=self.accessor(unique[:,8:12].copy(),'VEC4',5126,34962)
   prim.append({'attributes':attrs,'indices':a3,'material':self.material(c),'mode':4});tri_count+=len(ar)//3;mins.append(unique[:,:3].min(0));maxs.append(unique[:,:3].max(0))
  j=len(self.g['meshes']);self.g['meshes'].append({'name':k,'primitives':prim});nid=len(self.g['nodes']);self.g['nodes'].append({'name':k,'mesh':j,'translation':(local_node(k)@rot.T).tolist()});self.g['nodes'][0]['children'].append(nid);self.count+=tri_count;self.draws+=len(prim);self.node_info[k]={'triangles':tri_count,'surfaces':len(prim),'local_bounds':[np.min(mins,axis=0).tolist(),np.max(maxs,axis=0).tolist()]}
 def write(self,p):
  self.g['buffers']=[{'byteLength':len(self.buf)}];s=json.dumps(self.g,separators=(',',':'),ensure_ascii=True).encode();s+=b' '*((-len(s))%4);self.buf.extend(b'\0'*((-len(self.buf))%4));total=12+8+len(s)+8+len(self.buf)
  with p.open('wb') as f:f.write(struct.pack('<4sII',b'glTF',2,total));f.write(struct.pack('<I4s',len(s),b'JSON'));f.write(s);f.write(struct.pack('<I4s',len(self.buf),b'BIN\0'));f.write(self.buf)
  return {'triangles':self.count,'surface_draws':self.draws,'materials':len(self.mats),'textures':len(self.images),'bytes':p.stat().st_size,'sha256':hashlib.file_digest(p.open('rb'),'sha256').hexdigest(),'nodes':self.node_info}
# Start each tier independently, preserve all source transforms and materials in the original film file.
qa={'source_file':donor.name,'source_sha256':hashlib.file_digest(donor.open('rb'),'sha256').hexdigest(),'source_root':root.name,'source_objects':len(objs),'source_bounds':rawbounds,'wheel_centres_source_m':{k:v.tolist() for k,v in wheelcent.items()},'wheel_eff_radius_m':{k:float(v[2]) for k,v in wheelcent.items()},'seat_native_grid_source_coordinates':seatgrid,'foot_native_grid_source_coordinates':footgrid,'steering_centre_godot_m':(C@rot.T).tolist(),'steering_axis_godot':(AX@rot.T).tolist(),'steering_leather_centerline_radius_m':.157,'steering_leather_section_radius_m':.018,'tiers':{}}
for far in (False,True):
 tier='far' if far else 'near';buckets=collections.defaultdict(lambda:collections.defaultdict(list));details=[];start=time.time()
 for o in objs:
  geos=extract(o,far)
  if not geos:continue
  count=sum(len(a)//3 for _,_,a in geos);details.append([o.name,count]);print(tier,o.name,count,flush=True)
  for k,c,a in geos:buckets[k][c].append(a)
  gc.collect()
 assert all('Porsche_Wheel_'+k in buckets and 'Porsche_Caliper_'+k in buckets for k in wheelcent),list(buckets)
 assert 'Porsche_Body' in buckets and 'Porsche_Steering' in buckets
 w=GLB(far)
 for k,q in sorted(buckets.items()):w.node(k,q)
 f=output/f'Porsche-GT3-RS-{tier}.glb';r=w.write(f);r['source_mesh_triangle_counts']=details;r['elapsed_s']=time.time()-start;qa['tiers'][tier]=r;print('WROTE',tier,r['triangles'],r['surface_draws'],r['bytes'],flush=True)
 del w,buckets;gc.collect()
assert qa['tiers']['far']['triangles']<qa['tiers']['near']['triangles']*.46
(output/'Porsche-GT3-RS.manifest.json').write_text(json.dumps(qa,ensure_ascii=False,indent=2));print('Verified two physically pivoted LOD tiers complete.',flush=True)

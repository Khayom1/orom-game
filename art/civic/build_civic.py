"""Original exterior-only spatial prototypes. Blender 4.x, metres, front faces −Y."""
import bpy, math, json, sys, random, os
from mathutils import Vector
from pathlib import Path
from collections import defaultdict
from math import pi

OUT=Path(__file__).resolve().parent
OUT.mkdir(exist_ok=True)
P={
    'lime':'eadcc7','cream':'e8cfa8','sand':'c4a68a','clay':'916c52','sill':'d6d2c5',
    'stone':'7c776e','dark':'282322','shade':'594c43','ivory':'fff0d6','glass':'497985',
    'glass_dim':'305469','teal':'26705f','blue':'2c5367','blue2':'436e7e','rust':'824c3d',
    'metal':'424d4d','roof':'496067','red':'ad4835','fabric':'b88d47','stripe':'e2d4a9',
    'earth':'aa9277','brick':'b09175','white':'ede5d3','leaf':'607e4c','olive':'556645',
}
def lin(c):return c/12.92 if c<=.04045 else ((c+.055)/1.055)**2.4
def rgba(f):return tuple(lin(int(f[i:i+2],16)/255) for i in (0,2,4))+(1,)
def mat(key):
    name="Civic_"+key
    if name in bpy.data.materials:return bpy.data.materials[name]
    m=bpy.data.materials.new(name);m.diffuse_color=rgba(P[key]);m.use_nodes=True
    bs=m.node_tree.nodes.get('Principled BSDF')
    bs.inputs['Base Color'].default_value=m.diffuse_color
    bs.inputs['Roughness'].default_value=0.28 if key.startswith('glass') else (.45 if key in ('metal','teal','blue','roof') else .82)
    bs.inputs['Metallic'].default_value=.27 if key in ('metal','roof') else .03
    return m

class Geo:
 def __init__(self):self.v=[];self.f=[];self.facekeys=[]
 def poly(self,v,f,k):
    i=len(self.v);self.v.extend(v);self.f.extend(tuple(i+j for j in p) for p in f);self.facekeys.extend([k]*len(f))
 def box(self,x,y,z,w,d,h,k):
    L,R=x-w/2,x+w/2; F,B=y-d/2,y+d/2; Z,T=z,z+h
    self.poly([(L,F,Z),(R,F,Z),(R,B,Z),(L,B,Z),(L,F,T),(R,F,T),(R,B,T),(L,B,T)],
             [(3,2,1,0),(4,5,6,7),(0,1,5,4),(1,2,6,5),(2,3,7,6),(3,0,4,7)],k)
 def roof(self,x,y,z,w,d,h,k):
    l,r=x-w/2,x+w/2;f,b=y-d/2,y+d/2;inset=d*.42
    self.poly([(l,f,z),(r,f,z),(r,b,z),(l,b,z),(l+inset,y,z+h),(r-inset,y,z+h)],
             [(0,1,5,4),(1,2,5),(2,3,4,5),(3,0,4),(3,2,1,0)],k)
 def ramp(self,x,y0,z0,w,length,height,k):
    l,r=x-w/2,x+w/2;y1=y0+length;z1=z0+height
    self.poly([(l,y0,z0),(r,y0,z0),(r,y1,z0),(l,y1,z0),(l,y0,z0+.045),(r,y0,z0+.045),(r,y1,z1),(l,y1,z1)],
             [(3,2,1,0),(4,5,6,7),(0,1,5,4),(1,2,6,5),(2,3,7,6),(3,0,4,7)],k)
 def lintel(self,x,y,z,w,k='sill'):
    self.box(x,y-.07,z,w,.23,.094,k)
 def window(self,x,y,z,w,h,frame='ivory',panes=2,grille=False):
    self.box(x,y-.034,z,w+.12,.089,h+.1,'shade')
    self.box(x,y-.076,z+.055,w-.085,.036,h-.07,'glass_dim')
    self.box(x,y-.096,z+h*.59,w-.13,.008,h*.34,'glass')
    for xx in (x-w/2,x+w/2):self.box(xx,y-.134,z,.055,.094,h,frame)
    for zz in (z,z+h-.045,z+.58*h):self.box(x,y-.135,zz,w,.094,.05,frame)
    for i in range(1,panes):self.box(x+w*(i/panes-.5),y-.137,z,.045,.1,h,frame)
    self.lintel(x,y,z-.12,w+.25)
    if grille:
       for i in range(1,6):self.box(x+w*(i/6-.5),y-.197,z+.1,.012,.022,h-.13,'metal')
 def window_back(self,x,y,z,w,h,frame='ivory',panes=2):
    n=len(self.v); f=len(self.f); self.window(x,y,z,w,h,frame,panes)
    self.v[n:]=[(a,2*y-b,c) for a,b,c in self.v[n:]]
    self.f[f:]=[tuple(reversed(row)) for row in self.f[f:]]
 def door(self,x,y,z,w,h,frame='metal',glass=True,mid=2):
    self.box(x,y-.043,z,w+.2,.085,h+.12,'shade')
    self.box(x,y-.088,z,w,.063,h,frame)
    for i in range(mid):
       xx=x+w*((i+.5)/mid-.5)
       if glass:
          self.box(xx,y-.13,z+.68,w/mid-.16,.035,h-.83,'glass_dim')
          self.box(xx,y-.152,z+h-.51,w/mid-.22,.01,.31,'glass')
       else:
          for j in range(1,13):self.box(xx,y-.13,z+j*(h/13),w/mid-.07,.026,.014,'shade')
       self.box(xx+w/(mid*2)-.13,y-.177,z+.96,.033,.06,.22,'sill')
 def steps(self,x,y,w,rise,n=3):
    for j in range(n):
      d=(n-j)*.28
      self.box(x,y-d/2,0,w,d,rise*(j+1)/n,'stone')
      self.box(x,y-d/2,rise*(j+1)/n,w+.08,d+.045,.027,'sill')
 def pillar(self,x,y,h,w=.43,col='sill',z=0):
    self.box(x,y,z,w+.18,w+.18,.22,'stone')
    self.box(x,y,z+.22,w,w,h-.42,col)
    self.box(x,y,z+h-.2,w+.14,w+.14,.2,'ivory')
 def canopy(self,x,y,z,w,d,k='teal',stripe=False):
    self.poly([(x-w/2,y,z+.18),(x+w/2,y,z+.18),(x+w/2,y-d,z-.04),(x-w/2,y-d,z-.04),
               (x-w/2,y,z+.24),(x+w/2,y,z+.24),(x+w/2,y-d,z+.02),(x-w/2,y-d,z+.02)],
              [(3,2,1,0),(4,5,6,7),(0,1,5,4),(1,2,6,5),(2,3,7,6),(3,0,4,7)],k)
    self.box(x,y-d,z-.14,w,.055,.14,k)
    if stripe:
       for j in range(9):
          xx=x+(j-4)*w/10
          self.box(xx,y-d-.031,z-.14,w/30,.013,.14,'stripe')
 def masonry(self,x,y,z,w,key,seed=5):
    rng=random.Random(seed)
    for j in range(3):
      pitch=.66
      start=x-w/2+.3+(j%2)*.24
      for i in range(max(0,int((w-.55)/pitch))):
        if (i+1)*pitch+.35>w or rng.random()<.22:continue
        self.box(start+i*pitch,y-.052,z+j*.155,rng.uniform(.43,.64),.022,.124,key if j%2 else 'shade')
 def finish(self,name):
    me=bpy.data.meshes.new(name+'_mesh');me.from_pydata(self.v,[],self.f);me.update()
    obj=bpy.data.objects.new(name,me);bpy.context.collection.objects.link(obj)
    keys=list(dict.fromkeys(self.facekeys))
    for k in keys:me.materials.append(mat(k))
    for poly,k in zip(me.polygons,self.facekeys):poly.material_index=keys.index(k)
    return obj

FONT=None
def sign(g,x,y,z,w,h,text,key='teal',size=None,col='ivory'):
    global FONT
    g.box(x,y-.025,z,w+.11,.075,h+.09,'stone')
    g.box(x,y-.074,z+.046,w,.035,h,key)
    # Raised readable Cyrillic stays geometry in the GLB, independent of fonts after import.
    cv=bpy.data.curves.new("Tajik_text","FONT")
    if FONT is None:
       font=Path('/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf')
       FONT=bpy.data.fonts.load(str(font)) if font.is_file() else bpy.data.fonts.get('Bfont')
    cv.font=FONT;cv.body=text;cv.size=size or h*.58;cv.align_x='CENTER';cv.align_y='CENTER'
    cv.extrude=.007;cv.resolution_u=3;cv.materials.append(mat(col))
    ob=bpy.data.objects.new("Sign_"+str(len(bpy.data.objects)),cv)
    bpy.context.collection.objects.link(ob);ob.rotation_euler.x=pi/2;ob.location=(x,y-.108,z+h/2+.035)
    bpy.context.view_layer.update()
    if ob.dimensions.x>w*.91:ob.scale*=w*.91/ob.dimensions.x
    for o in bpy.context.selected_objects:o.select_set(False)
    ob.select_set(True);bpy.context.view_layer.objects.active=ob
    bpy.ops.object.convert(target='MESH')

def bin_or_bollard(g,x,y,h,base='metal'):
    g.box(x,y,0,.28,.28,.16,'stone')
    g.box(x,y,.16,.11,.11,h-.16,base)
    g.box(x,y,h,.145,.145,.04,'fabric')

def market(g):
    # Three independent shop bays either side of a central, visually recessed gateway.
    g.box(0,.7,0,36,10,.23,'stone')
    g.box(0,-3.25,.23,36,2.62,.09,'sand')
    for side in (-1,1):
       for i in range(3):
          x=side*(5.48+5.0*i);y=-2.65; body=('cream','lime','sand')[i]
          g.box(x,1.65,.22,4.94,8.6,3.5,body)
          g.box(x,1.65,3.72,5.02,8.76,.14,'sill')
          g.box(x,1.65,3.86,5.02,8.72,.40,body)
          g.box(x,-2.68,.23,4.85,.11,.46,'clay')
          g.door(x+.45,y,.33,2.26,2.25,'shade',glass=False)
          g.window(x-1.37,y,1.15,1.3,1.38,'ivory',2)
          sign(g,x,y-.009,2.97,3.73,.51,(['МЕВА','САБЗАВОТ','НОН'] if side<0 else ['ХӮРОКВОРӢ','ЛИБОС','АСБОБ'])[i],
               ('blue','teal','rust')[i])
          g.canopy(x,y-.02,2.87,4.42,1.16,('teal','fabric','rust')[i],True)
          for px in (x-2.22,x+2.22):
             g.box(px,y-1.09,.31,.09,.105,2.45,'metal')
          # Roof vent and exterior sill, not open interior.
          g.box(x+.79,2.35,4.26,.66,.52,.33,'metal')
          g.box(x+.79,2.35,4.59,.76,.62,.08,'roof')
          g.window_back(x,5.95,1.13,1.40,1.20,'ivory',2)
    # Gate mass of plaster over block. Back wall deliberately closes the arcade for exterior-only use.
    for x in (-2.6,2.6):
       g.pillar(x,-3.13,4.7,.61,'lime',.32)
    g.box(0,-2.7,3.85,6.08,2.15,1.6,'clay')
    g.box(0,-2.75,5.46,6.32,2.35,.26,'sill')
    g.box(0,1.11,.21,5.02,6.1,3.69,'shade')
    g.door(0,-1.94,.27,4.64,3.24,'blue',False,2)
    g.steps(0,-4.27,5.08,.22,2)
    sign(g,0,-3.79,4.18,5.13,.86,'БОЗОРИ ПАНҶ','blue')
    g.box(0,-3.8,5.2,4.84,.11,.11,'fabric')
    for x in (-17.5,-3.9,3.9,17.5):bin_or_bollard(g,x,-4.31,.82)

def school(g):
    # Two-storey, approximately 308 square metre teaching block (not School No.1 or No.17).
    F=-5.5;W=28.;D=11.0
    g.box(0,0,0,W+.3,D+.3,.68,'clay')
    for z,d,key in ((.68,3.32,'cream'),(4,3.20,'lime')):
       g.box(0,0,z,W,D,d,key)
    for z,h in [(1.04,.09),(3.89,.12),(7.1,.15)]:
       g.box(0,0,z,W+.27,D+.27,h,'sill')
    g.roof(0,0,7.25,W+.9,D+.9,1.52,'roof')
    for x in [-11.2,-8.4,-5.6,-2.8,2.8,5.6,8.4,11.2]:
       for z in (1.66,4.74):
          g.window(x,F,z,1.79,1.79,'ivory',3,z<2)
          g.lintel(x,F,z+1.86,2.08,'white')
       g.masonry(x,F,.17,2.8,'brick',int((x+14)*10))
       g.window_back(x,-F,1.75,1.76,1.7,'ivory',2)
       g.window_back(x,-F,4.7,1.76,1.7,'ivory',2)
    g.box(0,F+.24,.65,4.9,.8,6.03,'clay')
    g.box(0,F-.82,0,5.9,2.43,.64,'sill')
    g.steps(0,F-2.04,4.95,.64,4)
    g.door(0,F-.25,.665,2.69,2.72,'blue',True)
    for x in (-2.44,2.44):g.pillar(x,F-1.81,3.56,.53,'ivory',.64)
    g.box(0,F-1.26,4.21,5.96,2.37,.35,'sill')
    sign(g,0,F-2.47,4.63,4.52,.69,'МАКТАБИ МИЁНА','blue')
    g.window(0,F-.25,5.49,2.6,1.22,'ivory',3)
    for x in (-13.8,13.8):
       for z in (1.66,4.74):g.box(x,-3.2,z,.25,1.34,1.65,'glass_dim')
    for x in (-10,10):
       g.box(x,-7.20,.05,2.7,.85,.29,'stone')
       g.box(x,-7.2,.34,2.54,.72,.12,'earth')
       for j in range(5):
          g.box(x+(j-2)*.45,-7.14,.46,.33,.29,.15,'leaf' if j%2 else 'olive')

def clinic(g):
    # Single-storey outpatient clinic typology, not the district hospital's recorded shell.
    W=22.4;D=9.6;Y=-D/2
    g.box(0,0,0,W+.22,D+.2,.56,'stone')
    g.box(0,0,.56,W,D,3.47,'lime')
    g.box(0,0,3.88,W+.15,D+.15,.17,'teal')
    g.box(0,0,4.04,W+.25,D+.31,.36,'sill')
    g.box(0,0,4.40,W+.39,D+.39,.09,'metal')
    # Roof equipment shield and passive ventilation cap.
    g.box(2.6,1.61,4.49,6.25,3.35,.83,'sand')
    g.box(2.6,1.61,5.32,6.36,3.41,.14,'sill')
    for i in range(7):g.box(.77+i*.54,-.085,4.62,.37,.06,.38,'metal')
    for x in (-9.15,-6.27,-3.5,4.0,7.11,9.4):
       g.window(x,Y,1.25,1.75,1.88,'ivory',2)
       g.lintel(x,Y,3.18,2.05,'sill')
       g.masonry(x,Y,.07,2.4,'brick')
       g.window_back(x,-Y,1.25,1.63,1.75,'ivory',2)
    # Covered check-in porch, 45 cm rise, visible steps and a long gradient approach.
    g.box(0,Y-.72,0,5.45,1.54,.56,'sill')
    g.steps(0,Y-1.48,2.82,.56,4)
    g.ramp(2.06,Y-7.7,0,1.28,6.22,.56,'sill')
    for side in (-1,1):
       x=2.06+side*.60
       for i in range(4):
          t=i/3
          g.box(x,Y-7.54+t*6.06,.56*t,.044,.045,.82,'metal')
       g.poly([(x-.023,Y-7.56,.78),(x+.023,Y-7.56,.78),(x+.023,Y-1.48,1.34),(x-.023,Y-1.48,1.34),
               (x-.023,Y-7.56,.82),(x+.023,Y-7.56,.82),(x+.023,Y-1.48,1.38),(x-.023,Y-1.48,1.38)],
              [(3,2,1,0),(4,5,6,7),(0,1,5,4),(1,2,6,5),(2,3,7,6),(3,0,4,7)],'metal')
    g.door(0,Y,.57,2.64,2.35,'teal',True)
    for x in (-2.47,2.47):g.pillar(x,Y-1.32,2.37,.35,'teal',.56)
    g.box(0,Y-.84,2.93,5.84,2.06,.26,'sill')
    g.box(0,Y-1.88,3.19,5.84,.16,.09,'teal')
    sign(g,0,Y-1.93,3.31,5.36,.55,'МАРКАЗИ САЛОМАТӢ','teal')
    sign(g,-6.24,Y,3.26,2.36,.36,'ҚАБУЛГОҲ','blue')
    for x in (-9.64,-7.74,7.68,9.51):
       g.box(x,Y-.99,.03,1.45,.69,.28,'stone')
       g.box(x,Y-.99,.31,1.34,.59,.06,'sand')
       for j in range(3):
          g.box(x+(j-1)*.36,Y-.98,.37,.29,.29,.15,('leaf','olive')[j%2])

def stage():
    sc=bpy.context.scene
    sc.render.engine='CYCLES'
    sc.cycles.samples=int(os.getenv('OROM_CIVIC_SAMPLES','24'))
    sc.cycles.use_denoising=False
    bpy.context.preferences.filepaths.save_version=0
    sc.render.resolution_x=900;sc.render.resolution_y=600
    sc.render.resolution_percentage=100
    sc.render.image_settings.file_format='JPEG'
    sc.render.image_settings.quality=94
    sc.view_settings.view_transform='AgX'
    world=bpy.data.worlds.new("Panj_simple_sky")
    sc.world=world;world.use_nodes=True
    world.node_tree.nodes['Background'].inputs['Color'].default_value=(.38,.49,.64,1)
    world.node_tree.nodes['Background'].inputs['Strength'].default_value=.40
    bpy.ops.mesh.primitive_plane_add(size=200,location=(0,0,-.02))
    o=bpy.context.object;o.name='Render_only_stucco_ground';o.data.materials.append(mat('earth'))
    # Soft exposure-preserving afternoon sun. Render is only Blender evidence, not the map/game.
    light=bpy.data.lights.new("Sunlight",'SUN'); ob=bpy.data.objects.new("Sunlight",light);sc.collection.objects.link(ob)
    ob.rotation_euler=Vector((.75,.48,-.98)).to_track_quat('-Z','Y').to_euler()
    light.energy=3;light.angle=.079;light.color=(1,.91,.80)
    cam_data=bpy.data.cameras.new('ProofCamera')
    cam=bpy.data.objects.new('ProofCamera',cam_data);sc.collection.objects.link(cam);sc.camera=cam
    return cam

def render_scene(model_file,build,view,tgt,view_scale):
    bpy.ops.object.select_all(action='SELECT');bpy.ops.object.delete(use_global=False)
    g=Geo();build(g);body=g.finish(model_file)
    bpy.ops.object.select_all(action='SELECT');bpy.context.view_layer.objects.active=body
    bpy.ops.object.join()
    body.data.calc_loop_triangles()
    tris=len(body.data.loop_triangles)
    assert tris>1200 and tris<40000,(model_file,tris)
    bpy.ops.export_scene.gltf(filepath=str(OUT/(model_file+'.glb')),export_format='GLB',
                              use_selection=True,export_texcoords=False,
                              export_yup=True,export_cameras=False,export_lights=False,export_animations=False)
    cam=stage()
    cam.location=view;cam.rotation_euler=(Vector(tgt)-Vector(view)).to_track_quat('-Z','Y').to_euler()
    cam.data.type='ORTHO';cam.data.ortho_scale=view_scale
    bpy.context.scene.render.filepath=str(OUT/(model_file+'.jpg'))
    bpy.ops.wm.save_as_mainfile(filepath=str(OUT/(model_file+'.blend')))
    if not os.getenv('OROM_CIVIC_EXPORT_ONLY'):bpy.ops.render.render(write_still=True)
    print('OROM_CIVIC_DONE',model_file,tris,list(body.dimensions),flush=True)
    return dict(model=model_file,triangles=tris,dimensions_m=list(body.dimensions),
                axis='glTF +Y up; front faces +Z; ground pivot at 0',
                proof='Blender localhost source render',classification='original exterior-only typology, not surveyed reconstruction')
if __name__=='__main__':
    work=[('panj_market',market,(15,-34,14),(0,0,1.65),41.8),
          ('panj_school',school,(15,-37,14),(0,0,3.28),33.5),
          ('panj_clinic',clinic,(13,-29,11),(0,-2.2,2),29)]
    wanted=sys.argv[sys.argv.index('--')+1:] if '--' in sys.argv else []
    data=[render_scene(*w) for w in work if not wanted or w[0] in wanted]
    if len(data)==3:(OUT/'asset_manifest.json').write_text(json.dumps(data,indent=2)+'\n')

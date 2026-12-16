#!/usr/bin/env python3
"""Author OROM's unbranded full-size 4x4, in metres, without downloaded geometry.

Run: blender -b -P tools/build_vehicle.py
The front is -Z in Godot. Groups are merged per moving assembly; named hinges
and wheel hubs remain independent. No Toyota badge or exact licensed model is
claimed. All geometry and materials are original OROM work (CC0-1.0).
"""
from pathlib import Path
import hashlib, json, math
import bpy
from mathutils import Vector, Matrix
ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'assets/vehicles'
OUT.mkdir(parents=True,exist_ok=True)
bpy.ops.object.select_all(action='SELECT');bpy.ops.object.delete(use_global=False)
for mat in list(bpy.data.materials): bpy.data.materials.remove(mat)
# Semantic model coordinates are Godot X/right, Y/up, Z/rear.
def p(v): return Vector((v[0],-v[2],v[1]))
M={}
def material(name,color,metal=0.,rough=.5,alpha=1.):
 m=bpy.data.materials.new(name);m.diffuse_color=(*color,alpha);m.use_nodes=True
 s=m.node_tree.nodes.get('Principled BSDF');s.inputs['Base Color'].default_value=(*color,alpha);s.inputs['Metallic'].default_value=metal;s.inputs['Roughness'].default_value=rough
 if alpha<1:
  s.inputs['Alpha'].default_value=alpha;m.surface_render_method='DITHERED';m.use_transparency_overlap=False
 M[name]=m
material('Pearl mineral paint',(.31,.39,.43),.65,.24)
material('Graphite trim',(.025,.031,.036),.12,.46)
material('Brushed alloy',(.54,.57,.57),.88,.24)
material('Tyre rubber',(.018,.020,.023),0.,.85)
material('Glass',(.14,.22,.27),.07,.10,.27)
material('Warm leather',(.44,.33,.22),0.,.63)
material('Dark leather',(.052,.044,.035),0.,.68)
material('Clear lamp reflector',(.78,.84,.83),.35,.17)
material('Red lamp',(.47,.012,.008),.10,.20)
material('Amber lamp',(.65,.19,.015),.04,.22)
material('Engine steel',(.11,.12,.12),.65,.41)
material('Screen glass',(.009,.025,.035),.1,.17)
G={}
PIVOTS={
 'Chassis':(0,0,0),'Cabin':(0,0,0),'FrontLights':(0,0,0),'RearLights':(0,0,0),
 'DoorFL':(-.988,.47,-.88),'DoorFR':(.988,.47,-.88),
 'DoorRL':(-.988,.47,.31),'DoorRR':(.988,.47,.31),
 'Hood':(0,.65,-.92),'Tailgate':(0,1.23,2.18),
 'WheelFL':(-1.,-.21,-1.45),'WheelFR':(1.,-.21,-1.45),
 'WheelRL':(-1.,-.21,1.45),'WheelRR':(1.,-.21,1.45),
 'Steering':(-.49,.63,-.48),'WiperL':(-.50,.67,-.90),'WiperR':(.24,.67,-.90)}
def finish(o,name,group,mat,smooth=False):
 o.name=name;o.data.materials.append(M[mat]);G.setdefault(group,[]).append(o)
 if smooth:
  for face in o.data.polygons:face.use_smooth=True
 return o

def mesh(name,verts,faces,group,mat,bevel=0.,smooth=False):
 d=bpy.data.meshes.new(name);d.from_pydata([p(v) for v in verts],[],faces);d.update()
 o=bpy.data.objects.new(name,d);bpy.context.collection.objects.link(o)
 finish(o,name,group,mat,smooth)
 if bevel:
  b=o.modifiers.new('manufactured edge radius','BEVEL');b.width=bevel;b.segments=2
  b.limit_method='ANGLE';b.angle_limit=.25
  bpy.context.view_layer.objects.active=o;bpy.ops.object.modifier_apply(modifier=b.name)
  n=o.modifiers.new('weighted corner normals','WEIGHTED_NORMAL');n.keep_sharp=True
  bpy.ops.object.modifier_apply(modifier=n.name)
 return o

def block(name,at,size,group,mat,bevel=.025,rot=None):
 # Build with semantic vertices, then optional axis-angle transform around center.
 a=Vector(at);h=Vector(size)*.5
 vs=[a+Vector((sx*h.x,sy*h.y,sz*h.z)) for sx,sy,sz in [(-1,-1,-1),(1,-1,-1),(1,1,-1),(-1,1,-1),(-1,-1,1),(1,-1,1),(1,1,1),(-1,1,1)]]
 if rot:
  ax,angle=rot;R=Matrix.Rotation(angle,3,Vector(ax));vs=[a+R@(v-a) for v in vs]
 fs=[(0,3,2,1),(4,5,6,7),(0,4,7,3),(1,2,6,5),(0,1,5,4),(3,7,6,2)]
 return mesh(name,vs,fs,group,mat,bevel)

def rod(name,a,b,r,group,mat,sides=12,r2=None):
 A=Vector(a);B=Vector(b);w=(B-A).normalized();u=w.cross(Vector((0,1,0)) if abs(w.y)<.95 else Vector((1,0,0))).normalized();v=w.cross(u)
 vs=[]
 for c,rad in [(A,r),(B,r if r2 is None else r2)]:
  for i in range(sides):vs.append(c+(u*math.cos(i*2*math.pi/sides)+v*math.sin(i*2*math.pi/sides))*rad)
 fs=[tuple(range(sides-1,-1,-1)),tuple(range(sides,2*sides))]
 fs += [(i,(i+1)%sides,(i+1)%sides+sides,i+sides) for i in range(sides)]
 return mesh(name,vs,fs,group,mat,0.,True)

def tube(name,points,r,group,mat,sides=8,closed=False):
 # Along a path; useful for continuous body seams, window seals and upholstery piping.
 pts=list(map(Vector,points));vs=[]
 for i,c in enumerate(pts):
  w=(pts[(i+1)%len(pts)]-pts[(i-1)%len(pts)]).normalized() if closed else (pts[min(i+1,len(pts)-1)]-pts[max(i-1,0)]).normalized()
  u=w.cross(Vector((0,1,0)) if abs(w.y)<.95 else Vector((1,0,0))).normalized();v=w.cross(u)
  for j in range(sides):vs.append(c+(u*math.cos(j*2*math.pi/sides)+v*math.sin(j*2*math.pi/sides))*r)
 fs=[]
 for i in range(len(pts) if closed else len(pts)-1):
  k=(i+1)%len(pts)
  for j in range(sides):fs.append((i*sides+j,i*sides+(j+1)%sides,k*sides+(j+1)%sides,k*sides+j))
 return mesh(name,vs,fs,group,mat,0.,True)

def steering_ring(name,center,radius,tube_radius,group,mat,segments,sides):
 # This ring alone lies in semantic XY. A fixed -Z cross-section axis avoids
 # the generic path frame's +/-Z flip; every original ring point is retained
 # up to a half-turn index permutation. Other tubes and body seams are unchanged.
 center=Vector(center);vertices=[];normals=[]
 for i in range(segments):
  angle=i*math.tau/segments;radial=Vector((math.cos(angle),math.sin(angle),0))
  circle=center+radial*radius
  for j in range(sides):
   phase=j*math.tau/sides
   normal=(Vector((0,0,-math.cos(phase)))-radial*math.sin(phase)).normalized()
   vertices.append(circle+normal*tube_radius);normals.append(normal)
 faces=[]
 for i in range(segments):
  k=(i+1)%segments
  for j in range(sides):faces.append((i*sides+j,i*sides+(j+1)%sides,k*sides+(j+1)%sides,k*sides+j))
 result=mesh(name,vertices,faces,group,mat,0.,True)
 result.data.normals_split_custom_set_from_vertices([p(normal) for normal in normals])
 return result

def panel(name,points,group,mat,thick=.035,bevel=.008):
 # Usually an X-side panel. Extrude into the cabin; window plane intentionally separate.
 vs=list(map(Vector,points));normal=(vs[1]-vs[0]).cross(vs[2]-vs[0]).normalized();n=len(vs)
 verts=vs+[v-normal*thick for v in vs];faces=[tuple(range(n-1,-1,-1)),tuple(range(n,2*n))]
 faces += [(i,(i+1)%n,(i+1)%n+n,i+n) for i in range(n)]
 return mesh(name,verts,faces,group,mat,bevel)

# Low frame, running boards and distinct front/rear bumpers. Body sides remain
# open around the four wheel wells; tyres do not intersect a solid cuboid.
block('ladder frame',(0,-.14,0),(1.55,.14,4.55),'Chassis','Graphite trim',.06)
block('floorpan',(0,-.05,.55),(1.86,.11,3.34),'Cabin','Dark leather',.05)
for s in [-1,1]:
 block('running board',(s*1.01,-.13,-.02),(.20,.13,1.92),'Chassis','Graphite trim',.05)
 for z in [-.62,-.32,-.02,.28,.58]:block('step grips',(s*1.075,-.058,z),(.09,.012,.10),'Chassis','Brushed alloy',.004)
 block('sill',(s*.96,.02,-.02),(.14,.18,1.95),'Chassis','Pearl mineral paint',.06)
 for zc in [-1.45,1.45]:
  # Broad rolled fender surface follows the upper half of the wheel arch.
  v=[];N=28
  for i in range(N+1):
   a=math.pi*i/N;y=-.21+.54*math.sin(a);z=zc+.54*math.cos(a)
   v.extend([(s*.97,y,z),(s*1.075,y+.032,z),(s*1.035,y+.155,z)])
  f=[]
  for i in range(N):
   for j in range(2):f.append((i*3+j,(i+1)*3+j,(i+1)*3+j+1,i*3+j+1))
  mesh('rolled wheel arch',v,f,'Chassis','Pearl mineral paint',0,True)
  tube('inner arch moulding',[(s*1.068,-.21+.535*math.sin(math.pi*i/N),zc+.535*math.cos(math.pi*i/N)) for i in range(N+1)],.025,'Chassis','Graphite trim',6)
  block('mud flap',(s*.97,-.29,zc+.46),(.25,.28,.045),'Chassis','Tyre rubber',.015)
 # Front/rear fender edge panels, not a central box crossing wheels.
 panel('nose fender',[(s*1.00,.50,-.94),(s*.99,.52,-2.03),(s*.90,.39,-2.39),(s*.93,-.08,-2.39),(s*1.015,-.12,-2.03),(s*1.035,.25,-1.99)],'Chassis','Pearl mineral paint',.055,.025)
 panel('tail quarter',[(s*.99,.51,1.45),(s*.97,.51,2.24),(s*.91,.25,2.42),(s*.91,-.09,2.42),(s*1.025,-.12,2.01),(s*1.035,.25,1.98)],'Chassis','Pearl mineral paint',.055,.025)
 # Vertical trim, high waist character line and body pillars.
 tube('chrome belt line',[(s*1.00,.55,-.88),(s*1.015,.55,.35),(s*.99,.55,2.22)],.016,'Chassis','Brushed alloy',8)
 # Pillars A, B and D.
 rod('A pillar',(s*.97,.56,-.91),(s*.82,1.20,-.48),.053,'Chassis','Pearl mineral paint',10)
 rod('B pillar',(s*.99,.54,.32),(s*.85,1.23,.28),.046,'Chassis','Graphite trim',10)
 rod('C pillar',(s*.98,.55,1.35),(s*.85,1.23,1.16),.043,'Chassis','Pearl mineral paint',10)
 rod('D pillar',(s*.96,.52,2.20),(s*.83,1.22,1.92),.062,'Chassis','Pearl mineral paint',10)
 # Fixed rear quarter windows.
 quarter=[(s*.985,.60,1.44),(s*.955,.60,2.10),(s*.836,1.17,1.87),(s*.861,1.17,1.25)]
 panel('quarter window',quarter,'Chassis','Glass',.009,0)
 tube('quarter rubber seal',quarter,.018,'Chassis','Graphite trim',6,True)
 # Roof rails, support pads, side mirror with inset reflective glass.
 tube('roof rail',[(s*.76,1.28,-.38),(s*.77,1.36,-.25),(s*.77,1.36,1.78),(s*.75,1.28,1.94)],.026,'Chassis','Brushed alloy',10)
 for z in [-.25,.72,1.76]:block('roof foot',(s*.77,1.29,z),(.09,.07,.16),'Chassis','Graphite trim',.02)
 group='DoorFL' if s<0 else 'DoorFR'
 rod('mirror stalk',(s*.99,.61,-.68),(s*1.20,.70,-.68),.033,group,'Graphite trim')
 block('mirror shell',(s*1.22,.71,-.64),(.24,.18,.22),group,'Pearl mineral paint',.07)
 block('mirror glass',(s*1.22,.71,-.52),(.18,.115,.012),group,'Brushed alloy',.035)
 block('mirror indicator',(s*1.30,.71,-.73),(.06,.023,.12),group,'Amber lamp',.008)
 # Chrome door handles and door sculpt, upper glass, seals, interior pockets.
 for rear in [False,True]:
  group=('DoorRL' if s<0 else 'DoorRR') if rear else ('DoorFL' if s<0 else 'DoorFR')
  z0,z1=(.35,1.38) if rear else (-.86,.29)
  bottom_start=z0+.025;bottom_end=z1-.04
  poly=[(s*.98,.055,bottom_start),(s*1.025,.12,bottom_end),(s*1.026,.40,z1),(s*.996,.535,z1),(s*.996,.535,z0),(s*1.025,.38,z0)]
  panel('formed door skin',poly,group,'Pearl mineral paint',.055,.025)
  tube('door lower styling crease',[(s*1.043,.16,z0+.08),(s*1.052,.18,z1-.12)],.012,group,'Brushed alloy')
  upper_z0=(.32 if rear else -.47);upper_z1=(1.15 if rear else .26)
  win=[(s*1.005,.585,z0+.035),(s*1.005,.585,z1-.035),(s*.856,1.18,upper_z1),(s*.847,1.18,upper_z0)]
  panel('side window',win,group,'Glass',.008,0)
  tube('window rubber edge',win,.018,group,'Graphite trim',6,True)
  # Separate thin window frame, flush feature line and lower draught seal.
  for i in [1,2,3]:rod('window frame',win[i],win[(i+1)%4],.022,group,'Pearl mineral paint',8)
  rod('door handle',(s*1.05,.455,z1-.29),(s*1.05,.455,z1-.08),.021,group,'Brushed alloy',12)
  block('handle well',(s*1.032,.447,z1-.19),(.018,.063,.28),group,'Graphite trim',.012)
  block('interior door card',(s*.94,.285,(z0+z1)/2),(.06,.41,z1-z0-.07),group,'Warm leather',.035)
  block('padded armrest',(s*.875,.33,(z0+z1)/2),(.16,.08,.55),group,'Dark leather',.035)
  block('window rocker',(s*.84,.375,(z0+z1)/2-.10),(.055,.018,.12),group,'Graphite trim',.006)
  rod('interior door release',(s*.90,.44,z0+.20),(s*.90,.44,z0+.36),.014,group,'Brushed alloy',8)
  block('door pocket',(s*.88,.10,(z0+z1)/2),(.10,.14,.53),group,'Dark leather',.03)
  for j in range(6):rod('speaker slot',(s*.904,.16,z0+.07+j*.019),(s*.904,.27,z0+.07+j*.019),.004,group,'Graphite trim',5)

# Curved, ribbed roof. Longitudinal cross sections avoid toy box highlights.
v=[];rows=[(-.51,.82,1.205),(-.32,.86,1.27),(.25,.875,1.29),(1.16,.87,1.29),(1.94,.84,1.245),(2.01,.81,1.205)]
for z,w,y in rows:
 for i in range(17):
  x=(i/8-1)*w;v.append((x,y+.045*(1-(x/w)**2),z))
f=[]
for j in range(len(rows)-1):
 for i in range(16):a=j*17+i;f.append((a,a+1,a+18,a+17))
mesh('arched roof press',v,f,'Chassis','Pearl mineral paint',0,True)
block('headliner',(0,1.205,.75),(1.59,.055,2.49),'Cabin','Warm leather',.06)
for s in [-1,1]:
 for z in [.10,1.12]:rod('grab handle',(s*.78,1.12,z-.10),(s*.78,1.12,z+.10),.017,'Cabin','Warm leather')
# Front screen and sweeping gasket.
wind=[(-.95,.61,-.91),(.95,.61,-.91),(.79,1.20,-.49),(-.79,1.20,-.49)]
panel('front windscreen',wind,'Chassis','Glass',.008,0);tube('windscreen gasket',wind,.025,'Chassis','Graphite trim',8,True)
# Convex, creased bonnet with perimeter return under opened lid.
v=[]
hoodrows=[(-2.34,.84,.44),(-2.20,.95,.53),(-1.73,.98,.59),(-1.17,.97,.65),(-.93,.94,.65)]
for z,w,y in hoodrows:
 for i in range(17):
  t=i/8-1;x=t*w;d=.042*(1-t*t)+.018*math.exp(-((abs(t)-.65)/.12)**2);v.append((x,y+d,z))
f=[]
for j in range(len(hoodrows)-1):
 for i in range(16):a=j*17+i;f.append((a,a+17,a+18,a+1))
hood=mesh('bonnet double crease',v,f,'Hood','Pearl mineral paint',0,True)
block('bonnet underside',(0,.51,-1.6),(1.61,.035,1.06),'Hood','Graphite trim',.12)
# Engine bay remains visible only after hood opens.
block('engine bay',(0,.08,-1.61),(1.68,.30,1.30),'Cabin','Graphite trim',.06)
block('engine cover',(0,.34,-1.45),(.68,.23,.71),'Cabin','Engine steel',.09)
for x in [-.24,-.12,0,.12,.24]:rod('engine ribs',(x,.467,-1.72),(x,.467,-1.20),.014,'Cabin','Brushed alloy')
block('air filter',(.62,.30,-1.49),(.33,.25,.51),'Cabin','Graphite trim',.05)
tube('intake hose',[(.53,.42,-1.45),(.40,.50,-1.55),(.17,.50,-1.57)],.055,'Cabin','Graphite trim',12)
block('battery',(-.59,.29,-1.75),(.32,.25,.35),'Cabin','Graphite trim',.03)
for x in [-.67,-.52]:rod('battery post',(x,.414,-1.75),(x,.44,-1.75),.022,'Cabin','Brushed alloy')
block('coolant bottle',(.57,.25,-2.02),(.24,.28,.22),'Cabin','Clear lamp reflector',.06)
rod('reservoir cap',(.57,.38,-2.02),(.57,.42,-2.02),.052,'Cabin','Graphite trim')
# Sculpted bumper grille, no badge. Five chrome slats and inset honeycomb bars.
block('front bumper',(0,-.035,-2.33),(1.94,.35,.30),'Chassis','Pearl mineral paint',.11)
block('grille dark recess',(0,.335,-2.315),(1.05,.43,.08),'Chassis','Graphite trim',.05)
for y in [.19,.275,.36,.445,.52]:block('grille alloy slat',(0,y,-2.363),(1.05,.036,.035),'Chassis','Brushed alloy',.013)
for x in [-.43,-.29,-.15,0,.15,.29,.43]:block('grille structural fins',(x,.34,-2.355),(.018,.38,.018),'Chassis','Graphite trim',.003)
block('lower intake',(0,-.065,-2.495),(1.08,.12,.024),'Chassis','Graphite trim',.03)
for x in [-.46,-.23,0,.23,.46]:block('lower intake ribs',(x,-.065,-2.512),(.020,.10,.01),'Chassis','Brushed alloy',.003)
for s in [-1,1]:
 block('headlamp surround',(s*.738,.405,-2.271),(.48,.28,.16),'Chassis','Graphite trim',.065)
 block('lamp clear lens',(s*.738,.405,-2.367),(.43,.224,.012),'FrontLights','Clear lamp reflector',.04)
 for x in [s*.65,s*.82]:
  rod('projector cup',(x,.415,-2.366),(x,.415,-2.405),.064,'FrontLights','Brushed alloy',20)
  rod('projector glass',(x,.415,-2.400),(x,.415,-2.413),.049,'FrontLights','Clear lamp reflector',20)
 block('white daytime light',(s*.74,.305,-2.399),(.34,.019,.015),'FrontLights','Clear lamp reflector',.006)
 block('fog recess',(s*.75,-.065,-2.43),(.21,.14,.07),'Chassis','Graphite trim',.04)
 rod('fog lens',(s*.75,-.064,-2.457),(s*.75,-.064,-2.474),.042,'FrontLights','Clear lamp reflector',20)
 rod('front tow lug',(s*.51,-.18,-2.38),(s*.51,-.18,-2.50),.031,'Chassis','Brushed alloy')
block('front plate',(0,.045,-2.516),(.48,.095,.012),'Chassis','Graphite trim',.01)
# Hinged tailgate including glass, inner panel, latch and cargo threshold.
back=[(-.92,.055,2.31),(.92,.055,2.31),(.95,.54,2.25),(.82,1.23,1.97),(-.82,1.23,1.97),(-.95,.54,2.25)]
panel('tailgate outer stamping',back,'Tailgate','Pearl mineral paint',.055,.015)
# Above panel is lower opaque body only; create an actual hole by replacing full
# skin with two belt/bottom pieces and two D border pieces, never hiding a window.
for o in list(G['Tailgate']):bpy.data.objects.remove(o,do_unlink=True)
G['Tailgate']=[]
block('tailgate lower panel',(0,.28,2.275),(1.84,.49,.075),'Tailgate','Pearl mineral paint',.06)
rearwin=[(-.88,.59,2.24),(.88,.59,2.24),(.775,1.18,2.00),(-.775,1.18,2.00)]
panel('heated rear glass',rearwin,'Tailgate','Glass',.009,0);tube('hatch glass seal',rearwin,.028,'Tailgate','Graphite trim',8,True)
for s in [-1,1]:rod('tailgate side',(s*.92,.51,2.25),(s*.81,1.22,1.97),.047,'Tailgate','Pearl mineral paint')
rod('tailgate top',(-.82,1.22,1.97),(.82,1.22,1.97),.043,'Tailgate','Pearl mineral paint')
for y in [.70,.80,.90,1.0]:rod('demister filament',(-.77,y,2.24-(y-.59)*.405),(.77,y,2.24-(y-.59)*.405),.0015,'Tailgate','Brushed alloy',4)
block('rear chrome garnish',(0,.47,2.323),(1.36,.064,.025),'Tailgate','Brushed alloy',.02)
block('hatch handle',(0,.43,2.342),(.24,.045,.03),'Tailgate','Graphite trim',.016)
block('rear plate',(0,.25,2.32),(.48,.16,.015),'Tailgate','Graphite trim',.01)
block('hatch inner liner',(0,.28,2.21),(1.73,.41,.025),'Tailgate','Dark leather',.06)
block('rear bumper',(0,-.045,2.36),(1.98,.31,.32),'Chassis','Pearl mineral paint',.09)
block('cargo sill',(0,.015,2.40),(1.5,.045,.23),'Chassis','Graphite trim',.025)
block('cargo mat',(0,.035,1.82),(1.70,.04,.72),'Cabin','Dark leather',.03)
for z in [1.55,1.66,1.77,1.88,1.99,2.10]:block('cargo mat ribs',(0,.058,z),(1.55,.012,.018),'Cabin','Graphite trim',.003)
for s in [-1,1]:
 block('tail lamp surround',(s*.886,.42,2.29),(.22,.41,.12),'Chassis','Graphite trim',.055)
 block('tail red lens',(s*.886,.48,2.365),(.17,.24,.018),'RearLights','Red lamp',.038)
 block('tail reverse lens',(s*.886,.30,2.365),(.16,.09,.018),'RearLights','Clear lamp reflector',.019)
 block('rear reflector',(s*.81,-.09,2.53),(.18,.038,.012),'RearLights','Red lamp',.01)
rod('exhaust tip',(.70,-.21,2.1),(.70,-.21,2.48),.045,'Chassis','Engine steel',16)

# Seats have separate cushion bolsters, inset stitched panels and headrests.
for row,z in [(0,.05),(1,1.14)]:
 for x in [-.49,.49]:
  block('seat pedestal',(x,.04,z),(.47,.17,.49),'Cabin','Graphite trim',.04)
  block('seat cushion',(x,.185,z-.12),(.58,.18,.61),'Cabin','Warm leather',.075)
  block('cushion insert',(x,.278,z-.12),(.34,.018,.43),'Cabin','Dark leather',.03)
  for side in [-1,1]:block('cushion bolster',(x+side*.245,.25,z-.13),(.10,.13,.53),'Cabin','Warm leather',.045)
  block('seat back',(x,.59,z+.16),(.59,.76,.15),'Cabin','Warm leather',.07,((1,0,0),-.14))
  block('back insert',(x,.59,z+.065),(.37,.53,.04),'Cabin','Dark leather',.04,((1,0,0),-.14))
  for side in [-1,1]:block('back bolster',(x+side*.245,.56,z+.055),(.10,.60,.13),'Cabin','Warm leather',.043,((1,0,0),-.14))
  for dx in [-.1,.1]:rod('head restraint rod',(x+dx,.91,z+.22),(x+dx,1.02,z+.22),.012,'Cabin','Brushed alloy')
  block('head restraint',(x,1.02,z+.21),(.36,.24,.14),'Cabin','Warm leather',.06)
  for dz in [-.24,-.12,0,.12]:rod('cushion stitching',(x-.15,.29,z+dz),(x+.15,.29,z+dz),.0018,'Cabin','Warm leather',4)
  for dy in [.40,.51,.62,.73]:rod('seatback stitching',(x-.15,dy,z+.025+.14*(dy-.59)),(x+.15,dy,z+.025+.14*(dy-.59)),.0018,'Cabin','Warm leather',4)
  # Retracted shoulder belt and visible latch; source model does not simulate cloth.
  side=-1 if x<0 else 1
  rod('belt webbing',(side*.84,1.07,z+.18),(side*.80,.13,z+.30),.015,'Cabin','Graphite trim',5)
  block('belt buckle',(x-side*.34,.22,z+.04),(.055,.12,.045),'Cabin','Graphite trim',.01)
  block('buckle release',(x-side*.34,.28,z+.04),(.038,.014,.029),'Cabin','Red lamp',.004)
# Detailed dash, console, steering assembly, analog needles supplied at runtime.
block('dashboard padded cowl',(0,.52,-.68),(1.70,.25,.39),'Cabin','Dark leather',.09)
block('dashboard lower fascia',(0,.31,-.66),(1.65,.24,.25),'Cabin','Warm leather',.055)
for x in [-.76,-.19,.19,.76]:
 block('dash vent surround',(x,.51,-.444),(.18,.13,.025),'Cabin','Brushed alloy',.02)
 block('dash vent dark core',(x,.51,-.426),(.15,.10,.012),'Cabin','Graphite trim',.012)
 for y in [.48,.51,.54]:block('vent louvre',(x,y,-.416),(.14,.008,.008),'Cabin','Engine steel',.002)
block('centre touchscreen',(0,.57,-.445),(.29,.18,.018),'Cabin','Screen glass',.025)
block('centre console',(0,.15,-.13),(.30,.31,.90),'Cabin','Dark leather',.05)
block('console brushed trim',(0,.314,-.16),(.27,.016,.68),'Cabin','Brushed alloy',.035)
block('gear gaiter',(0,.335,-.30),(.12,.035,.16),'Cabin','Graphite trim',.03)
rod('gear stalk',(0,.35,-.30),(0,.47,-.31),.018,'Cabin','Engine steel')
block('gear knob',(0,.48,-.31),(.075,.065,.10),'Cabin','Dark leather',.025)
for z in [-.05,.10]:rod('cup holder',(0,.324,z),(0,.34,z),.056,'Cabin','Graphite trim',20)
block('padded centre armrest',(0,.38,.30),(.31,.14,.27),'Cabin','Warm leather',.055)
block('instrument hood',(-.49,.60,-.60),(.46,.17,.21),'Cabin','Graphite trim',.06)
block('instrument screen',(-.49,.61,-.48),(.40,.13,.014),'Cabin','Screen glass',.025)
# Calibrated faces/rounded bezels/needles are shared runtime geometry behind the
# wheel at z=-.4705..-.4675 (game/vehicle_instruments.gd). Do not recreate the
# obsolete forward dial/tick geometry: it overlaps the steering controls.
rod('steering column',(-.49,.42,-.66),(-.49,.63,-.48),.045,'Cabin','Graphite trim')
# Steering group origin lies at the centre of the rim and rotates on local Z.
center=Vector(PIVOTS['Steering']);r=.19
steering_ring('leather steering rim',center,r,.022,'Steering','Dark leather',48,10)
block('wheel airbag',center,(.18,.11,.055),'Steering','Graphite trim',.035)
for a in [math.pi*.08,math.pi*.92,math.pi*1.5]:
 rod('steering spoke',center+Vector((math.cos(a)*.065,math.sin(a)*.065,0)),center+Vector((math.cos(a)*.178,math.sin(a)*.178,0)),.016,'Steering','Brushed alloy',8)
for dx in [-.112,.112]:block('wheel controls',center+Vector((dx,.017,.025)),(.04,.045,.012),'Steering','Graphite trim',.006)
rod('indicator stalk',(-.63,.57,-.52),(-.75,.57,-.47),.014,'Cabin','Graphite trim')
for x in [-.58,-.43]:block('pedal',(x,-.065,-.71),(.095,.025,.16),'Cabin','Graphite trim',.012,((1,0,0),.28))
# Rear-view mirror and reading lamp.
rod('mirror stem',(0,1.12,-.49),(0,1.02,-.42),.015,'Cabin','Graphite trim')
block('rear view mirror',(0,1.01,-.42),(.30,.09,.035),'Cabin','Graphite trim',.025)
block('rear view inset',(0,1.01,-.399),(.27,.065,.008),'Cabin','Brushed alloy',.02)
block('interior light',(0,1.17,.0),(.17,.025,.09),'Cabin','Clear lamp reflector',.02)
for name,sign in [('WiperL',-1),('WiperR',1)]:
 a=Vector(PIVOTS[name]);b=a+Vector((.39,.02,-.025))
 rod('wiper arm',a,b,.007,name,'Graphite trim',6)
 rod('wiper blade',b+Vector((-.16,.004,0)),b+Vector((.20,.004,0)),.013,name,'Graphite trim',6)

# High-profile tyres are revolved from a stepped cross-section. Sidewalls,
# shoulder blocks, five alloy spokes, brake discs/calipers and six lug nuts.
for group in ['WheelFL','WheelFR','WheelRL','WheelRR']:
 c=Vector(PIVOTS[group]);s=-1 if c.x<0 else 1
 prof=[(-.155,.29),(-.177,.33),(-.173,.39),(-.145,.427),(-.110,.44),(.11,.44),(.145,.427),(.173,.39),(.177,.33),(.155,.29)]
 vs=[];N=64
 for axial,rad in prof:
  for i in range(N):a=2*math.pi*i/N;vs.append(c+Vector((axial,rad*math.cos(a),rad*math.sin(a))))
 fs=[]
 for j in range(len(prof)-1):
  for i in range(N):k=(i+1)%N;fs.append((j*N+i,j*N+k,(j+1)*N+k,(j+1)*N+i))
 mesh('all terrain tyre',vs,fs,group,'Tyre rubber',0,True)
 # Low raised tread blocks change actual profile and rotate with the wheel.
 for i in range(38):
  a=2*math.pi*i/38
  for lane in [-1,0,1]:
   aa=a+lane*.025;pos=c+Vector((lane*.093,.442*math.cos(aa),.442*math.sin(aa)))
   block('tread lug',pos,(.074,.018,.042),group,'Tyre rubber',0.,((1,0,0),aa))
 ax=c.x+s*.181
 rod('brake disc',(ax-s*.08,c.y,c.z),(ax-s*.067,c.y,c.z),.25,group,'Engine steel',48)
 rod('rim backing',(ax-s*.04,c.y,c.z),(ax-s*.018,c.y,c.z),.29,group,'Graphite trim',48)
 for rad in [.286,.303]:
  tube('rim lip',[(ax,c.y+rad*math.cos(i*2*math.pi/64),c.z+rad*math.sin(i*2*math.pi/64)) for i in range(64)],.012,group,'Brushed alloy',8,True)
 rod('centre hub',(ax,c.y,c.z),(ax+s*.025,c.y,c.z),.079,group,'Brushed alloy',24)
 for i in range(6):
  a=i*2*math.pi/6
  for offset in [-.04,.04]:
   a1=a+offset;v=[(ax,c.y+.075*math.cos(a1-.16),c.z+.075*math.sin(a1-.16)),(ax+s*.018,c.y+.274*math.cos(a1-.07),c.z+.274*math.sin(a1-.07)),(ax+s*.018,c.y+.274*math.cos(a1+.07),c.z+.274*math.sin(a1+.07)),(ax,c.y+.075*math.cos(a1+.16),c.z+.075*math.sin(a1+.16))]
   panel('split alloy spoke',v,group,'Brushed alloy',.018,.005)
  yy=c.y+.054*math.cos(a);zz=c.z+.054*math.sin(a)
  rod('hex lug bolt',(ax+s*.027,yy,zz),(ax+s*.039,yy,zz),.009,group,'Brushed alloy',6)
 # Small sidewall ridges and original nonverbal tyre embossing.
 for i in range(16):
  a=2*math.pi*i/16
  rod('sidewall mould mark',(ax,c.y+.341*math.cos(a),c.z+.341*math.sin(a)),(ax,c.y+.365*math.cos(a),c.z+.365*math.sin(a)),.003,group,'Tyre rubber',5)

# Bake generated meshes, combine one object per articulation and preserve pivots.
for group,objects in G.items():
 bpy.ops.object.select_all(action='DESELECT')
 for o in objects:o.select_set(True)
 bpy.context.view_layer.objects.active=objects[0]
 bpy.ops.object.join();o=bpy.context.object;o.name=group
 bpy.context.scene.cursor.location=p(PIVOTS[group]);bpy.ops.object.origin_set(type='ORIGIN_CURSOR')
 # glTF permits direct per-vertex normals. Weighted normals were already baked.
 bpy.ops.object.transform_apply(location=False,rotation=True,scale=True)
triangles=0;surfaces=0
for o in bpy.context.scene.objects:
 if o.type=='MESH':
  o.data.calc_loop_triangles();triangles+=len(o.data.loop_triangles)
  surfaces+=len(set(poly.material_index for poly in o.data.polygons))
bpy.ops.export_scene.gltf(filepath=str(OUT/'sarband_4x4.glb'),export_format='GLB',export_animations=False,export_yup=True,export_normals=True,export_materials='EXPORT',export_texcoords=True)
raw=(OUT/'sarband_4x4.glb').read_bytes()
manifest={'asset':'Sarband 4x4','version':'0.5.0','type':'original authored unbranded full-size SUV','designer':'OROM project','license':'CC0-1.0','source':'tools/build_vehicle.py','notices':'No Toyota badge or proprietary geometry. Inspired by the proportions of a large 200-series-style SUV; not a licensed or exact Toyota model. Rear-view mirrors use static reflective materials, not render-to-texture.', 'metres':{'length':5.03,'width_body':2.15,'height_from_ground':1.99},'triangles':triangles,'material_surfaces':surfaces,'mesh_groups':list(G),'file':'sarband_4x4.glb','sha256':hashlib.sha256(raw).hexdigest(),'bytes':len(raw),'coordinate_system':'Godot +X right, +Y up, -Z forward; body origin about 0.65 m above level road','wheel_radius_m':.44,'wheelbase_m':2.9,'authored_pivots':PIVOTS}
(OUT/'manifest.json').write_text(json.dumps(manifest,indent=2)+'\n')
print('OROM_VEHICLE_ASSET',json.dumps({'triangles':triangles,'material_surfaces':surfaces,'bytes':len(raw)}))

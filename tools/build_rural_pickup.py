#!/usr/bin/env python3
"""Original unbranded four-seat rural pickup with a usable open cargo bed.
Run: blender -b -P tools/build_rural_pickup.py
All geometry/material design is original CC0 work, not a recolored SUV mesh.
"""
from pathlib import Path
import hashlib,json,math,sys,os
from mathutils import Vector
ROOT=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT/'tools'))
from rural_meshlib import Author

OUT=ROOT/'assets/rural_vehicle'
PIVOTS={
 'Chassis':(0,0,0),'Cabin':(0,0,0),'CargoBed':(0,0,0),'FrontLights':(0,0,0),'RearLights':(0,0,0),
 'DoorFL':(-.943,.47,-.88),'DoorFR':(.943,.47,-.88),'DoorRL':(-.943,.47,.31),'DoorRR':(.943,.47,.31),
 'Hood':(0,.65,-.92),'Tailgate':(0,.10,3.12),
 'WheelFL':(-.96,-.27,-1.55),'WheelFR':(.96,-.27,-1.55),'WheelRL':(-.96,-.27,1.80),'WheelRR':(.96,-.27,1.80),
 'Steering':(-.49,.63,-.48),'WiperL':(-.50,.67,-.90),'WiperR':(.24,.67,-.90),'CargoCrate':(0,0,0)}
A=Author(PIVOTS)
for args in [
 ('Utility enamel',(.56,.29,.095),.38,.34),('Work graphite',(.035,.041,.044),.06,.67),
 ('Galvanised steel',(.47,.51,.50),.72,.33),('Rubber',(.022,.025,.027),0,.9),
 ('Glass',(.13,.22,.25),.07,.12,.25),('Canvas seat',(.25,.29,.25),0,.91),
 ('Clear lamp reflector',(.76,.80,.72),.28,.24),('Red lamp',(.47,.015,.008),.08,.25),
 ('Wood crate',(.40,.28,.14),0,.88),('Screen glass',(.014,.025,.024),.05,.22)]:A.material(*args)
box,rod,tube,panel=A.box,A.rod,A.tube,A.panel

def steering_ring(name,center,radius,tube_radius,group,material,segments,sides):
 # Dedicated planar ring: keep the original point set, dimensions and material
 # while removing the generic path frame's half-turn switch. All other Author
 # tubes retain the unchanged rural_meshlib implementation.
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
 result=A.mesh(name,vertices,faces,group,material,smooth=True)
 result.data.normals_split_custom_set_from_vertices([Vector((normal.x,-normal.z,normal.y)) for normal in normals])
 return result

# Separate ladder rails, crossmembers and visible under-bed leaf springs.
for side in [-1,1]:
 box('ladder rail',(side*.61,-.19,.32),(.13,.17,5.10),'Chassis','Work graphite',.018)
 box('cab step',(side*.97,-.16,.13),(.18,.09,2.02),'Chassis','Galvanised steel',.02)
 for z in [-.52,-.18,.16,.50,.84]:box('step nonslip',(side*.99,-.108,z),(.12,.012,.13),'Chassis','Rubber',.003)
 for zc in [-1.55,1.80]:
  vertices=[];segments=22
  for i in range(segments+1):
   angle=math.pi*i/segments
   y=-.27+.49*math.sin(angle);z=zc+.49*math.cos(angle)
   vertices.extend([(side*.91,y,z),(side*1.025,y+.025,z),(side*.99,y+.15,z)])
  faces=[]
  for i in range(segments):
   for j in range(2):
    face=(i*3+j,(i+1)*3+j,(i+1)*3+j+1,i*3+j+1)
    faces.append(tuple(reversed(face)) if side>0 else face)
  A.mesh('rolled commercial wheel arch',vertices,faces,'Chassis','Utility enamel',smooth=True)
  tube('arch rubber lip',[(side*1.02,-.27+.482*math.sin(math.pi*i/segments),zc+.482*math.cos(math.pi*i/segments)) for i in range(segments+1)],.019,'Chassis','Rubber')
  box('mudflap',(side*.96,-.35,zc+.43),(.24,.27,.035),'Chassis','Rubber',.008)
 for layer in range(4):
  points=[(side*.60,-.31-layer*.015+(.10-layer*.012)*((i/6-1)**2),1.80+(i/6-1)*(.72-layer*.10)) for i in range(13)]
  tube('laminated rear spring',points,.012,'Chassis','Work graphite',4)
 rod('rear damper',(side*.58,-.30,1.77),(side*.70,.02,2.07),.038,'Chassis','Galvanised steel',10)
for z in [-1.80,-.55,.75,1.85,2.65]:box('frame crossmember',(0,-.19,z),(1.28,.13,.12),'Chassis','Work graphite',.01)
rod('rear axle',(-.94,-.28,1.80),(.94,-.28,1.80),.057,'Chassis','Work graphite',12)
box('differential',(0,-.28,1.80),(.31,.23,.30),'Chassis','Work graphite',.065)
rod('prop shaft',(0,-.21,-.40),(0,-.27,1.65),.032,'Chassis','Galvanised steel',10)

# The cabin stops behind the second row. There is no SUV rear roof or hatch.
box('cab floor',(0,-.055,.34),(1.79,.10,2.63),'Cabin','Work graphite',.035)
for side in [-1,1]:
 panel('front formed fender',[(side*.945,.53,-.94),(side*.94,.49,-2.03),(side*.86,.30,-2.37),(side*.88,-.10,-2.37),(side*.975,-.13,-2.06),(side*1.0,.19,-2.03)],'Chassis','Utility enamel',.055,.022)
 box('cab sill',(side*.924,.005,.23),(.12,.16,2.25),'Chassis','Utility enamel',.035)
 rod('windscreen pillar',(side*.934,.56,-.91),(side*.79,1.18,-.48),.052,'Chassis','Utility enamel')
 rod('middle pillar',(side*.944,.53,.32),(side*.825,1.22,.28),.043,'Chassis','Work graphite')
 rod('cab back pillar',(side*.94,.50,1.43),(side*.815,1.19,1.46),.055,'Chassis','Utility enamel')
 group='DoorFL' if side<0 else 'DoorFR'
 rod('utility mirror arm',(side*.94,.63,-.72),(side*1.16,.68,-.68),.025,group,'Work graphite')
 box('rectangular work mirror',(side*1.18,.70,-.63),(.22,.23,.13),group,'Work graphite',.035)
 box('mirror reflective inset',(side*1.18,.70,-.558),(.175,.18,.010),group,'Galvanised steel',.025)
 for rear in [False,True]:
  group=('DoorRL' if side<0 else 'DoorRR') if rear else ('DoorFL' if side<0 else 'DoorFR')
  z0,z1=(.35,1.38) if rear else (-.86,.29)
  panel('pressed pickup door',[(side*.935,.04,z0+.025),(side*.981,.10,z1-.035),(side*.986,.37,z1),(side*.951,.54,z1),(side*.951,.54,z0),(side*.984,.36,z0)],group,'Utility enamel',.05,.022)
  box('door side protection',(side*.994,.20,(z0+z1)*.5),(.025,.065,z1-z0-.16),group,'Work graphite',.008)
  upper0=.32 if rear else -.47;upper1=1.39 if rear else .26
  window=[(side*.957,.585,z0+.035),(side*.956,.585,z1-.035),(side*.821,1.17,upper1),(side*.820,1.17,upper0)]
  panel('cab side glass',window,group,'Glass',.008,0)
  tube('cab glass gasket',window,.017,group,'Work graphite',6,True)
  for i in [1,2,3]:rod('door upper rail',window[i],window[(i+1)%4],.021,group,'Utility enamel',8)
  box('recessed work handle',(side*.995,.44,z1-.20),(.028,.074,.24),group,'Work graphite',.015)
  rod('handle grip',(side*1.018,.444,z1-.28),(side*1.018,.444,z1-.10),.017,group,'Galvanised steel',8)
  box('durable door card',(side*.91,.28,(z0+z1)*.5),(.06,.40,z1-z0-.08),group,'Canvas seat',.025)
  box('door armrest',(side*.85,.34,(z0+z1)*.5),(.12,.07,.52),group,'Work graphite',.025)
  rod('inner release',(side*.865,.45,z0+.13),(side*.865,.45,z0+.29),.013,group,'Galvanised steel',8)
  box('map pocket',(side*.85,.105,(z0+z1)*.5),(.11,.14,.46),group,'Work graphite',.022)
  for i in range(5):rod('speaker slots',(side*.874,.15,z0+.08+i*.02),(side*.874,.25,z0+.08+i*.02),.0035,group,'Work graphite',4)

vertices=[]
rows=[(-.51,.79,1.18),(-.34,.83,1.25),(.25,.85,1.27),(1.31,.84,1.24),(1.49,.81,1.18)]
for z,width,y in rows:
 for i in range(15):
  t=i/7-1;vertices.append((t*width,y+.035*(1-t*t),z))
faces=[]
for row in range(len(rows)-1):
 for i in range(14):a=row*15+i;faces.append((a,a+15,a+16,a+1))
A.mesh('short curved pickup cab roof',vertices,faces,'Chassis','Utility enamel',smooth=True)
box('cab headliner',(0,1.19,.49),(1.55,.045,1.95),'Cabin','Canvas seat',.045)
wind=[(-.916,.61,-.91),(.916,.61,-.91),(.77,1.18,-.49),(-.77,1.18,-.49)]
panel('front screen',wind,'Chassis','Glass',.008,0);tube('screen seal',wind,.022,'Chassis','Work graphite',8,True)
box('cab rear bulkhead',(0,.28,1.50),(1.84,.58,.065),'Chassis','Utility enamel',.025)
back=[(-.79,.61,1.495),(.79,.61,1.495),(.77,1.14,1.48),(-.77,1.14,1.48)]
panel('fixed rear cab screen',back,'Chassis','Glass',.008,0);tube('rear screen seal',back,.022,'Chassis','Work graphite',6,True)
rod('rear screen sliding divider',(0,.62,1.505),(0,1.13,1.49),.016,'Chassis','Work graphite',6)

# Convex bonnet and utilitarian black bumper/grille with physical recesses.
hoodrows=[(-2.31,.82,.40),(-2.14,.91,.51),(-1.70,.94,.58),(-1.18,.94,.65),(-.93,.91,.65)]
vertices=[]
for z,width,y in hoodrows:
 for i in range(15):
  t=i/7-1;vertices.append((t*width,y+.037*(1-t*t)+.022*math.exp(-((abs(t)-.59)/.12)**2),z))
faces=[]
for row in range(len(hoodrows)-1):
 for i in range(14):a=row*15+i;faces.append((a,a+15,a+16,a+1))
A.mesh('pickup bonnet press',vertices,faces,'Hood','Utility enamel',smooth=True)
box('bonnet underside',(0,.49,-1.61),(1.56,.035,1.02),'Hood','Work graphite',.10)
box('engine bay tray',(0,.07,-1.61),(1.58,.25,1.25),'Cabin','Work graphite',.05)
box('diesel head cover',(0,.32,-1.53),(.54,.21,.79),'Cabin','Galvanised steel',.07)
for x in [-.18,-.09,0,.09,.18]:rod('engine cooling rib',(x,.438,-1.82),(x,.438,-1.25),.011,'Cabin','Work graphite',6)
box('air cleaner',(.55,.28,-1.56),(.31,.24,.48),'Cabin','Work graphite',.035)
tube('air inlet hose',[(.51,.40,-1.44),(.32,.49,-1.38),(.17,.45,-1.42)],.045,'Cabin','Work graphite',10)
box('battery',(-.55,.26,-1.77),(.29,.25,.33),'Cabin','Work graphite',.025)
for x in [-.62,-.48]:rod('battery terminal',(x,.39,-1.77),(x,.414,-1.77),.018,'Cabin','Galvanised steel',8)
box('steel utility bumper',(0,-.045,-2.34),(1.96,.27,.31),'Chassis','Work graphite',.075)
box('skid plate',(0,-.21,-2.26),(1.17,.13,.24),'Chassis','Galvanised steel',.025)
box('grille inset',(0,.34,-2.30),(1.05,.36,.07),'Chassis','Work graphite',.025)
for x in [-.42,-.28,-.14,0,.14,.28,.42]:box('grille vertical ribs',(x,.34,-2.343),(.035,.30,.025),'Chassis','Galvanised steel',.008)
for side in [-1,1]:
 box('headlight bezel',(side*.72,.39,-2.28),(.42,.24,.14),'Chassis','Work graphite',.04)
 box('rectangular headlight',(side*.72,.39,-2.357),(.35,.18,.014),'FrontLights','Clear lamp reflector',.025)
 for stripe in range(6):rod('headlight prism',(side*.72-.14+stripe*.055,.31,-2.37),(side*.72-.14+stripe*.055,.47,-2.37),.004,'FrontLights','Galvanised steel',4)
 rod('tow eye',(side*.48,-.12,-2.42),(side*.48,-.12,-2.53),.026,'Chassis','Galvanised steel',10)
box('number plate recess',(0,.025,-2.507),(.43,.105,.012),'Chassis','Work graphite',.008)

# Open cargo bed: ribbed floor, inner wheel tubs, stake pockets and tie-downs.
box('bed lower floor',(0,.065,2.33),(1.90,.12,1.55),'CargoBed','Utility enamel',.025)
for i in range(13):box('load floor rib',(-.81+i*.135,.133,2.33),(.055,.026,1.43),'CargoBed','Galvanised steel',.008)
for side in [-1,1]:
 panel('sculpted bed outer wall',[(side*.94,.05,1.57),(side*.96,.04,3.08),(side*.965,.54,3.08),(side*.94,.58,1.57)],'CargoBed','Utility enamel',.06,.024)
 box('bed inner liner',(side*.865,.35,2.33),(.055,.42,1.48),'CargoBed','Work graphite',.025)
 box('bed cap rail',(side*.935,.59,2.33),(.14,.065,1.61),'CargoBed','Galvanised steel',.022)
 box('internal wheel tub',(side*.77,.22,1.89),(.22,.29,.70),'CargoBed','Work graphite',.075)
 for z in [1.70,2.93]:
  tube('tie-down ring',[(side*.817,.43+.055*math.sin(i*math.tau/14),z+.055*math.cos(i*math.tau/14)) for i in range(14)],.010,'CargoBed','Galvanised steel',6,True)
  box('stake pocket',(side*.936,.58,z),(.08,.025,.14),'CargoBed','Work graphite',.008)
 # Cab protection arch leaves the rear screen unobstructed from inside.
 rod('bed protection upright',(side*.83,.15,1.63),(side*.83,1.24,1.63),.038,'CargoBed','Galvanised steel',10)
rod('protection top crossbar',(-.83,1.24,1.63),(.83,1.24,1.63),.038,'CargoBed','Galvanised steel',10)
box('bed front liner',(0,.33,1.59),(1.75,.42,.055),'CargoBed','Work graphite',.025)
box('tailgate formed lower panel',(0,.345,3.12),(1.82,.49,.075),'Tailgate','Utility enamel',.032)
box('tailgate inner liner',(0,.35,3.071),(1.69,.40,.025),'Tailgate','Work graphite',.018)
for i in range(9):box('tailgate emboss',(0,.19+i*.039,3.163),(1.37,.012,.012),'Tailgate','Utility enamel',.002)
box('tailgate cap',(0,.597,3.12),(1.88,.055,.13),'Tailgate','Galvanised steel',.018)
box('tailgate latch recess',(0,.49,3.171),(.27,.085,.015),'Tailgate','Work graphite',.012)
rod('tailgate grip',(-.10,.495,3.19),(.10,.495,3.19),.015,'Tailgate','Galvanised steel',8)
for x in [-.60,.60]:rod('tailgate hinge barrel',(x-.07,.10,3.12),(x+.07,.10,3.12),.025,'Tailgate','Galvanised steel',10)
box('rear steel bumper',(0,-.075,3.13),(1.98,.24,.27),'Chassis','Work graphite',.05)
box('rear step',(0,.06,3.24),(.75,.05,.28),'Chassis','Galvanised steel',.018)
for side in [-1,1]:
 box('vertical tail light housing',(side*.95,.35,3.09),(.15,.38,.12),'Chassis','Work graphite',.028)
 box('tail lamp red',(side*.95,.42,3.157),(.112,.20,.017),'RearLights','Red lamp',.018)
 box('reverse lamp',(side*.95,.26,3.157),(.112,.084,.017),'RearLights','Clear lamp reflector',.012)
rod('side exhaust tip',(.70,-.22,2.65),(.97,-.22,2.94),.038,'Chassis','Galvanised steel',12)

# Four distinct shaped canvas seats, ergonomic anchors shared with the player rig.
for row,z in [(0,.05),(1,1.14)]:
 for x in [-.49,.49]:
  box('seat mounting rail',(x,.02,z),(.43,.12,.50),'Cabin','Work graphite',.018)
  box('canvas cushion',(x,.185,z-.12),(.56,.18,.60),'Cabin','Canvas seat',.065)
  for sign in [-1,1]:box('seat bolster',(x+sign*.23,.25,z-.13),(.09,.115,.50),'Cabin','Canvas seat',.04)
  box('shaped canvas back',(x,.58,z+.16),(.56,.74,.15),'Cabin','Canvas seat',.065,((1,0,0),-.14))
  box('back insert',(x,.59,z+.070),(.35,.49,.025),'Cabin','Work graphite',.025,((1,0,0),-.14))
  for dx in [-.10,.10]:rod('headrest stalk',(x+dx,.91,z+.22),(x+dx,1.02,z+.22),.011,'Cabin','Galvanised steel',8)
  box('canvas headrest',(x,1.02,z+.21),(.34,.22,.13),'Cabin','Canvas seat',.05)
  for dz in [-.22,-.09,.04]:rod('canvas seam',(x-.16,.283,z+dz),(x+.16,.283,z+dz),.0018,'Cabin','Work graphite',4)
  side=-1 if x<0 else 1
  rod('retracted belt',(side*.81,1.07,z+.19),(side*.79,.13,z+.29),.013,'Cabin','Work graphite',5)
  box('belt buckle',(x-side*.32,.24,z+.05),(.05,.10,.04),'Cabin','Work graphite',.008)
  box('buckle button',(x-side*.32,.29,z+.05),(.035,.012,.025),'Cabin','Red lamp',.003)
box('work dashboard',(0,.51,-.68),(1.65,.25,.39),'Cabin','Work graphite',.075)
box('lower dash',(0,.30,-.65),(1.60,.24,.25),'Cabin','Canvas seat',.045)
for x in [-.73,-.17,.17,.73]:
 box('vent surround',(x,.51,-.444),(.16,.12,.025),'Cabin','Galvanised steel',.015)
 box('vent dark core',(x,.51,-.425),(.13,.09,.012),'Cabin','Work graphite',.008)
 for y in [.48,.51,.54]:box('vent louvre',(x,y,-.416),(.12,.007,.008),'Cabin','Galvanised steel',.002)
box('radio panel',(0,.55,-.445),(.25,.14,.014),'Cabin','Screen glass',.016)
for x in [-.12,.12]:rod('radio knob',(x,.49,-.43),(x,.49,-.405),.022,'Cabin','Work graphite',10)
box('transmission console',(0,.13,-.14),(.28,.27,.77),'Cabin','Work graphite',.035)
box('gear gaiter',(0,.28,-.29),(.12,.05,.14),'Cabin','Rubber',.025)
rod('manual lever',(0,.31,-.29),(0,.48,-.30),.016,'Cabin','Galvanised steel',10)
box('lever knob',(0,.48,-.30),(.07,.06,.08),'Cabin','Work graphite',.023)
rod('transfer selector',(.095,.27,-.09),(.095,.39,-.09),.012,'Cabin','Galvanised steel',8)
box('transfer knob',(.095,.40,-.09),(.045,.045,.06),'Cabin','Work graphite',.012)
box('instrument cowl',(-.49,.60,-.60),(.46,.17,.21),'Cabin','Work graphite',.05)
box('instrument panel',(-.49,.61,-.48),(.40,.13,.014),'Cabin','Screen glass',.016)
# Shared runtime calibrated instruments sit behind steering hardware at
# z=-.4705..-.4675; the obsolete forward discs/ticks must not be rebuilt.
rod('steering column',(-.49,.42,-.66),(-.49,.63,-.48),.042,'Cabin','Work graphite',10)
c=Vector(PIVOTS['Steering'])
steering_ring('rubber steering rim',c,.19,.021,'Steering','Work graphite',40,8)
box('steering centre',c,(.17,.10,.05),'Steering','Work graphite',.027)
for angle in [.10*math.pi,.90*math.pi,1.5*math.pi]:rod('wheel spoke',c+Vector((math.cos(angle)*.055,math.sin(angle)*.055,0)),c+Vector((math.cos(angle)*.17,math.sin(angle)*.17,0)),.015,'Steering','Galvanised steel',8)
for x in [-.58,-.43]:box('pedal',(x,-.06,-.71),(.09,.025,.15),'Cabin','Rubber',.009,((1,0,0),.28))
rod('mirror stem',(0,1.11,-.49),(0,1.02,-.42),.013,'Cabin','Work graphite',8)
box('rear view shell',(0,1.01,-.42),(.28,.085,.034),'Cabin','Work graphite',.018)
box('rear view surface',(0,1.01,-.400),(.25,.06,.008),'Cabin','Galvanised steel',.015)
box('cab reading lamp',(0,1.16,.03),(.16,.025,.085),'Cabin','Clear lamp reflector',.018)
for name in ['WiperL','WiperR']:
 a=Vector(PIVOTS[name]);b=a+Vector((.38,.02,-.025))
 rod('wiper arm',a,b,.0065,name,'Work graphite',6)
 rod('wiper blade',b+Vector((-.15,.004,0)),b+Vector((.19,.004,0)),.011,name,'Rubber',6)

# Steel utility wheels, high-profile tyres and actual rotating shoulder blocks.
for group in ['WheelFL','WheelFR','WheelRL','WheelRR']:
 c=Vector(PIVOTS[group]);side=-1 if c.x<0 else 1
 profile=[(-.14,.255),(-.157,.31),(-.14,.374),(-.105,.405),(.105,.405),(.14,.374),(.157,.31),(.14,.255)]
 vertices=[];n=48
 for axial,radius in profile:
  for i in range(n):angle=i*math.tau/n;vertices.append(c+Vector((axial,radius*math.cos(angle),radius*math.sin(angle))))
 faces=[]
 for j in range(len(profile)-1):
  for i in range(n):k=(i+1)%n;faces.append((j*n+i,j*n+k,(j+1)*n+k,(j+1)*n+i))
 A.mesh('rural all terrain tyre',vertices,faces,group,'Rubber',smooth=True)
 for i in range(30):
  angle=i*math.tau/30
  for lane in [-1,0,1]:
   a=angle+lane*.035
   box('tyre shoulder lug',c+Vector((lane*.083,.407*math.cos(a),.407*math.sin(a))),(.066,.016,.043),group,'Rubber',0,((1,0,0),a))
 x=c.x+side*.16
 rod('steel wheel disc',(x-side*.04,c.y,c.z),(x,c.y,c.z),.265,group,'Galvanised steel',36)
 tube('rolled wheel lip',[(x,c.y+.267*math.cos(i*math.tau/40),c.z+.267*math.sin(i*math.tau/40)) for i in range(40)],.010,group,'Galvanised steel',6,True)
 for i in range(8):
  a=i*math.tau/8;y=c.y+.19*math.cos(a);z=c.z+.19*math.sin(a)
  rod('steel ventilation recess',(x+side*.002,y,z),(x+side*.006,y,z),.033,group,'Work graphite',10)
 rod('wheel hub',(x,c.y,c.z),(x+side*.035,c.y,c.z),.07,group,'Galvanised steel',18)
 for i in range(6):
  a=i*math.tau/6;y=c.y+.049*math.cos(a);z=c.z+.049*math.sin(a)
  rod('wheel lug',(x+side*.035,y,z),(x+side*.046,y,z),.008,group,'Work graphite',6)

# Shared original crate geometry. Runtime MultiMesh renders only actual cargo.
for side in [-1,1]:
 for plank in range(3):
  box('crate side plank',(side*.275,.075+plank*.12,0),(.025,.09,.40),'CargoCrate','Wood crate',.004)
  box('crate end plank',(0,.075+plank*.12,side*.20),(.53,.09,.025),'CargoCrate','Wood crate',.004)
 for end in [-1,1]:box('crate corner',(side*.255,.19,end*.18),(.045,.38,.045),'CargoCrate','Wood crate',.004)
for plank in range(4):box('crate floor plank',(-.21+plank*.14,.018,0),(.12,.035,.39),'CargoCrate','Wood crate',.003)
for side in [-1,1]:box('crate lifting rail',(0,.405,side*.20),(.55,.04,.045),'CargoCrate','Wood crate',.004)

temporary=OUT/'rural_pickup_build.glb'
stats=A.export(temporary)
destination=OUT/'rural_pickup.glb'
os.replace(temporary,destination)
raw=destination.read_bytes()
manifest={
 'asset':'Dehqon utility pickup','creator':'OROM project','license':'CC0-1.0',
 'source':'tools/build_rural_pickup.py','helpers':'tools/rural_meshlib.py',
 'file':destination.name,'sha256':hashlib.sha256(raw).hexdigest(),'bytes':len(raw),
 'originality':'New original crew-cab pickup geometry with open ribbed cargo bed, short cab roof and downward tailgate; not an SUV recolor or exact manufacturer model.',
 'metres':{'length':5.80,'body_width':2.05,'wheelbase':3.35,'wheel_radius':.405,'cargo_inner_width':1.68,'cargo_inner_length':1.44},
 'mass_empty_kg':2250,'maximum_secured_cargo_kg':750,'seats':4,'authored_pivots':PIVOTS,
 'limits':'Procedural authored art. Mirrors are reflective surfaces, not live camera feeds. Cargo is visibly secured load with mass/centre-of-mass effect, not individual loose-body crates.',**stats}
(OUT/'manifest.json').write_text(json.dumps(manifest,indent=2)+'\n')
print('OROM_RURAL_PICKUP_ASSET',json.dumps(stats|{'bytes':len(raw),'sha256':manifest['sha256']}))

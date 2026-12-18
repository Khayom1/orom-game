"""Rebuild with blender -b -P build_wheels.py. All geometry is original, metres.
Local +X points towards the photographed outer face; Blender vehicle axes: X right,Y forward,Z up.
No photographs or reference images are copied into the source or asset."""
import bpy,bmesh,math,os,json
from math import sin,cos,pi,radians
from mathutils import Vector
from pathlib import Path
D=Path(__file__).resolve().parent
bpy.ops.wm.read_factory_settings(use_empty=True)
sc=bpy.context.scene; sc.unit_settings.system='METRIC'; sc.unit_settings.length_unit='METERS'
def mat(n,c,m=0,r=.45):
 a=bpy.data.materials.new(n); a.diffuse_color=(*c,1); a.use_nodes=True
 p=a.node_tree.nodes.get('Principled BSDF');p.inputs['Base Color'].default_value=(*c,1);p.inputs['Metallic'].default_value=m;p.inputs['Roughness'].default_value=r
 return a
silver=mat('Cast silver | enamel',(.49,.52,.535),.63,.29)
edge=mat('Light catching shoulder',(.58,.605,.61),.68,.26)
recess=mat('Cast return | shadow silver',(.265,.28,.29),.58,.39)
barrel=mat('Barrel | interior aluminium',(.23,.245,.254),.62,.42)
rubber=mat('Sidewall | charcoal elastomer',(.022,.0245,.0265),0,.64)
tread=mat('Tread | fresh friction rubber',(.027,.029,.030),0,.73)
groove=mat('Sipe floor',(.009,.011,.012),0,.78)
dark=mat('Recesses | graphite',(.042,.046,.049),.30,.45)
steel=mat('Steel | disc swept surface',(.30,.313,.317),.74,.33)
iron=mat('Cast brake iron',(.125,.139,.145),.50,.60)
lug=mat('Zinc plated fasteners',(.43,.455,.465),.77,.28)
capmat=mat('Cap | soft silver',(.385,.402,.411),.50,.33)
def mesh(name,v,f,mats,mi=None,smoo=False):
 me=bpy.data.meshes.new(name);me.from_pydata(v,[],f);me.materials.clear()
 for a in mats:me.materials.append(a)
 for i,p in enumerate(me.polygons):
  p.material_index=mi[i] if mi is not None else 0
  p.use_smooth=smoo if type(smoo)==bool else smoo[i]
 me.update(); bm=bmesh.new();bm.from_mesh(me);bmesh.ops.recalc_face_normals(bm,faces=bm.faces);bm.to_mesh(me);bm.free();me.update()
 o=bpy.data.objects.new(name,me);sc.collection.objects.link(o);return o
def activate(o):
 bpy.ops.object.select_all(action='DESELECT');o.select_set(True);bpy.context.view_layer.objects.active=o
def bevel(o,w=.0007,seg=2):
 activate(o);m=o.modifiers.new('Cast edge fillets','BEVEL');m.width=w;m.segments=seg;m.limit_method='ANGLE';m.angle_limit=.44
 bpy.ops.object.modifier_apply(modifier=m.name)
 for p in o.data.polygons:p.use_smooth=True
 n=o.modifiers.new('Area-weighted alloy normals','WEIGHTED_NORMAL');n.keep_sharp=True;n.weight=45;bpy.ops.object.modifier_apply(modifier=n.name)
def polar(x,r,a):return (x,r*sin(a),r*cos(a))
def lathe(n,profile,mats,mi=None,N=96,off=(0,0),start=0,end=2*pi,closed=True):
 # x / radius. Profile is closed on itself, e.g. a barrel cross-section.
 v=[];f=[];ix=[];K=len(profile);A=N if closed else N+1
 for k in range(A):
  a=start+(end-start)*k/N
  for x,r in profile:v.append((x,off[0]+r*sin(a),off[1]+r*cos(a)))
 for k in range(N):
  q=(k+1)%A
  for j in range(K):
   g=(j+1)%K;f.append((k*K+j,q*K+j,q*K+g,k*K+g));ix.append(mi[j] if mi else 0)
 if not closed:
  f.extend([tuple(range(K)),tuple((A-1)*K+j for j in reversed(range(K)))]);ix.extend([0,0])
 return mesh(n,v,f,mats,ix,True)
def merge(objs,n):
 activate(objs[0])
 for o in objs:o.select_set(True)
 bpy.ops.object.join(); o=bpy.context.object;o.name=n;o.data.name=n;return o
def cyl(n,x1,x2,rad,loc,mt,N=40):
 v=[];f=[]
 for x in (x1,x2):
  for k in range(N):v.append((x,loc[0]+rad*sin(2*pi*k/N),loc[1]+rad*cos(2*pi*k/N)))
 for k in range(N):g=(k+1)%N;f.append((k,g,N+g,N+k))
 f.extend([tuple(reversed(range(N))),tuple(range(N,2*N))]);return mesh(n,v,f,[mt],smoo=[True]*N+[False,False])
def oval(n,cy,cz,ry,rz,x,tube,mt,rot=0):
 v=[];f=[];N=40;K=6
 for j in range(N):
  a=2*pi*j/N;yy=ry*cos(a);zz=rz*sin(a)
  dy=rz*cos(a);dz=ry*sin(a);l=math.hypot(dy,dz);dy/=l;dz/=l
  for k in range(K):
   b=2*pi*k/K;y=yy+dy*tube*cos(b);z=zz+dz*tube*cos(b);v.append((x+tube*sin(b),cy+y*cos(rot)-z*sin(rot),cz+y*sin(rot)+z*cos(rot)))
 for j in range(N):
  for k in range(K):j1=(j+1)%N;k1=(k+1)%K;f.append((j*K+k,j1*K+k,j1*K+k1,j*K+k1))
 return mesh(n,v,f,[mt],smoo=True)
# Smooth buttressed side walls and closed rubber liner. Shape conforms to 205/55R16.
profile=[(-.0835,.2025),(-.092,.211),(-.095,.225),(-.100,.247),(-.1025,.266),(-.1016,.280),(-.099,.291),(-.094,.302),(-.085,.309),(-.073,.312),(-.050,.313),(.050,.313),(.073,.312),(.085,.309),(.094,.302),(.099,.291),(.1016,.280),(.1025,.266),(.100,.247),(.095,.225),(.092,.211),(.0835,.2025),(.077,.201),(-.077,.201)]
tireBase=lathe('Sidewall and tire carcass',profile,[rubber,groove], [0]*8+[1]*6+[0]*(len(profile)-14),112)
tireparts=[tireBase]
for side in (-1,1):
 for rr,ax,h,w in [(.2165,.094,.0009,.0018),(.2213,.0943,.00030,.00070),(.2840,.1005,.00038,.00105)]:
  p=[(side*(ax-.0005),rr-w),(side*(ax+h),rr-w*.4),(side*(ax+h),rr+w*.4),(side*(ax-.0005),rr+w)]
  tireparts.append(lathe('Mould line',p,[rubber],N=112))
# Original six-rib touring pattern. Grooves are voids between blocks; sipes are subtle narrow breaks.
v=[];f=[]; ix=[]; N=58
def crown(x):
 pts=[(0,.31595),(.04,.31555),(.060,.31485),(.076,.3133),(.087,.309),(.094,.303),(.099,.294)]
 x=abs(x)
 for (xa,ra),(xb,rb) in zip(pts,pts[1:]):
  if x<=xb:return ra+(rb-ra)*(x-xa)/(xb-xa)
 return .294
for i,(left,right) in enumerate([(-.097,-.0655),(-.0615,-.0315),(-.0275,-.0015),(.0015,.0275),(.0315,.0615),(.0655,.097)]):
 for j in range(N):
  for lo,hi in [(0,.46),(.49,1)]:
   S=4; startI=len(v)
   for q in range(S+1):
    u=q/S;x=left+(right-left)*u;bend=((u-.5)*.42 +(u-.5)**2*.22)*(-1 if i<3 else 1)
    phase=[.18,.68,.35,.85,.02,.48][i]
    a=2*pi*(j+phase+bend)/N
    for fr,dr in [(lo+.035,-.001),(lo+.050,0),(hi-.040,0),(hi-.020,-.001)]:
     aa=a+2*pi*fr/N; r=crown(x)+dr;v.append(polar(x,r,aa))
   for q in range(S):
    for k in range(3):
     b=startI+4*q+k; f.append((b,b+4,b+5,b+1));ix.append(0 if k==1 else 1)
   # underside intentionally omitted: block embedded into closed carcass
tireparts.append(mesh('Road tread',v,f,[tread,rubber],ix,True))
tire=merge(tireparts,'Tire_205_55_R16')
# The outer dish: tapered solid blades, subtly swept clockwise. Different return angles produce the
# characteristic slim diagonal rib beside an unbroken broad trapezoidal face, seen on both rear wheels.
# Calibrated against both near-side photographs: the spoke tips fan out 28–30 deg.
# The left edge is a narrow descending return (not an extra spoke); the slanted
# arris at 22–30% of the width stays crisp, and the opposite face is a single plane.
rings=[(.030,-36,36,.090),(.043,-36,36,.090),(.0575,-36,36,.084),(.067,-29,29,.080),(.081,-24,16,.082),(.095,-20,10,.087),(.120,-18.2,8.2,.0915),(.157,-18.4,8.4,.094),(.188,-19.2,9.4,.0947),(.207,-20,11.2,.0905)]
U=[0,.075,.255,.295,.72,.95,1]
# unify shared center vertices, avoid double faces along sector boundaries
v=[];f=[];ix=[]; smooth=[];ids={};K=len(U)
def vid(p):
 key=tuple(round(n,7) for n in p)
 if key not in ids:ids[key]=len(v);v.append(p)
 return ids[key]
def face(p,im,sm=True):
 if len(set(p))<3:return
 f.append(p);ix.append(im);smooth.append(sm)
for arm in range(5):
 vs=[]
 for r,lo,hi,x in rings:
  layers=[[],[]]
  for j,u in enumerate(U):
   w=min(max((r-.057)/.055,0),1)
   u2=u+(.11*w*(sin(pi*u)**2)*(1-(r-.057)/.15)) if j in (1,2,3) else u
   aa=radians(arm*72+lo+(hi-lo)*u2)
   edgeX=[-.021,-.017,.0070,.0040,.000,-.0038,-.0112][j]*w
   rearX=.0355+(.005 if r>.18 else 0)
   layers[0].append(vid(polar(x+edgeX,r,aa)))
   layers[1].append(vid(polar(rearX,r,aa)))
  vs.append(layers)
 for t in range(len(rings)-1):
  for side in (0,1):
   a=vs[t][side];b=vs[t+1][side]
   for j in range(K-1):face([a[j],a[j+1],b[j+1],b[j]],(1 if j==2 else 2 if j in (0,1,5) else 0) if side==0 else 2)
  if t>=2:
   for j in (0,K-1):face([vs[t][0][j],vs[t][1][j],vs[t+1][1][j],vs[t+1][0][j]],2)
 for t in (0,len(rings)-1):
  for j in range(K-1):face([vs[t][0][j],vs[t][0][j+1],vs[t][1][j+1],vs[t][1][j]],2)
cast=mesh('Five directional cast blades',v,f,[silver,edge,recess],ix,True)
# Permanent cutouts in the cast wheel center: five real through holes on 5 x 100 mm PCD.
wellpts=[(.05*sin(radians(72*k+21)),.05*cos(radians(72*k+21))) for k in range(5)]
cutters=[cyl('temporary cut',.020,.110,.0118,p,dark,32) for p in wellpts]; cutter=merge(cutters,'Temporary combined tooling')
activate(cast);bm=cast.modifiers.new('Five through bores','BOOLEAN');bm.object=cutter;bm.operation='DIFFERENCE';bm.solver='EXACT';bpy.ops.object.modifier_apply(modifier=bm.name);bpy.data.objects.remove(cutter,do_unlink=True);bevel(cast,.00052);cast.data.set_sharp_from_angle(angle=radians(30))
bar=lathe('Wheel rim and inner barrel',[(-.087,.203),(-.087,.209),(-.083,.213),(-.078,.212),(-.077,.203),(-.049,.197),(-.024,.190),(.031,.190),(.047,.1915),(.062,.196),(.078,.2005),(.086,.202),(.091,.205),(.092,.210),(.090,.2132),(.085,.2140),(.079,.2116),(.072,.205),(.056,.198),(.031,.194),(-.025,.197),(-.051,.203),(-.078,.208)], [barrel,silver,edge],[1,1,1,2,0,0,0,0,0,0,1,1,2,2,1,1,1,0,0,0,0,0,0],112)
cp=[cast,bar]
for p in wellpts:
 cp.append(lathe('Lug well shadow sleeve',[(.045,.0104),(.082,.0104),(.0834,.011),(.083,.01165),(.045,.01165)],[dark],N=28,off=p))
 # Lug nuts are nested down inside, not flat black decals.
 a=cyl('Hex lug',.054,.079,.0087,p,lug,6);bevel(a,.00065,2);cp.append(a)
 cp.append(lathe('Lug crown',[(.078,.0048),(.0802,.006),(.0798,.0074),(.0778,.0078)],[lug],N=16,off=p))
cp.append(lathe('Dust cap seam',[(.084,.028),(.091,.028),(.0918,.0297),(.0903,.031),(.084,.031)],[dark],N=56))
cp.append(lathe('Center cap face',[(.088,.00001),(.0938,.00001),(.0938,.014),(.0932,.023),(.0918,.0283),(.09,.029),(.088,.029)],[capmat],N=64))
cp.extend([oval('Badge outer ellipse',0,0,.014,.0095,.0943,.00112,edge),oval('Badge vertical ellipse',0,.0002,.0036,.0089,.0949,.00080,edge),oval('Badge transverse ellipse',0,.0039,.0095,.0038,.0949,.00078,edge)])
# Valve is inside the rim, in the same radial position as the bulb visible in the rear reference.
p=(.181*sin(radians(177)),.181*cos(radians(177)))
cp.append(cyl('Valve stem',.069,.083,.0033,p,rubber,12));cp.append(cyl('Valve cap',.082,.087,.0039,p,dark,12))
alloy=merge(cp,'FiveBlade_Alloy_Lugs_Valve')
# Front vented rotor behind the spokes; rear reference shows an uninterrupted tambour, not a caliper.
dp=[lathe('Rotor side wall',[(.010,.075),(.010,.137),(.014,.138),(.014,.077)],[iron,steel],[0,1,1,0],80),lathe('Outer rotor friction disc',[(.021,.075),(.021,.137),(.026,.138),(.027,.1368),(.027,.079)],[iron,steel],[0,0,1,1,0],96)]
dp+=[lathe('Brake hat',[(.011,.025),(.012,.084),(.025,.084),(.034,.077),(.042,.064),(.043,.025)],[iron],N=64)]
for j in range(24):
 a=2*pi*j/24;dp.append(lathe('Cooling vane',[(.014,.106),(.014,.136),(.021,.136),(.021,.106)],[iron],N=2,start=a,end=a+.055,closed=False))
rotor=merge(dp,'Front_disc_and_hat')
cal=lathe('Front_Caliper',[(.001,.112),(.001,.148),(.005,.155),(.024,.159),(.035,.155),(.044,.143),(.044,.123),(.036,.114)],[iron],N=15,start=radians(235),end=radians(299),closed=False);bevel(cal,.0024,3)
drum=lathe('Rear_drum',[(.001,.023),(.001,.132),(.006,.141),(.009,.143),(.014,.1425),(.015,.1405),(.027,.1393),(.03,.137),(.031,.116),(.037,.081),(.041,.069),(.041,.023)],[iron,steel],[0,0,1,0,1,1,0,1,1,1,1,0],96)
# Build linked children. Left geometry is oriented 180 degrees about Z, preserving normals and scale.
masters=[tire,alloy,rotor,cal,drum]; names=[o.name for o in masters]; prims=[o.data for o in masters]
for o in masters:bpy.data.objects.remove(o,do_unlink=True)
def empty(n,par=None):
 o=bpy.data.objects.new(n,None);sc.collection.objects.link(o);o.parent=par;o.empty_display_type='PLAIN_AXES';o.empty_display_size=.105;return o
def place(i,par,lab,sgn):
 o=bpy.data.objects.new(lab+'_'+names[i],prims[i]);sc.collection.objects.link(o);o.parent=par;o.rotation_euler.z=0 if sgn==1 else pi;return o
stations={}
for lab,track,y,side in [('FL',.75819,1.3005,-1),('FR',.75819,1.3005,1),('RL',.76073,-1.3005,-1),('RR',.76073,-1.3005,1)]:
 o=empty('WheelStation_'+lab);o.location=(track*side,y,.31595);o['steer_axis_native']='Z';o['nominal_tire']='205/55 R16';sp=empty('WheelSpin_'+lab,o);sp['rolling_axis_native']='X'; stations[lab]=o
 for ix in [0,1,2 if y>0 else 4]:place(ix,sp,lab,side)
 if y>0:place(3,o,lab,side)
# Save editable linked scene and interoperable PBR game geometry.
sc.world=bpy.data.worlds.new('Wheel studio');sc.world.use_nodes=True;sc.world.node_tree.nodes['Background'].inputs[0].default_value=(.25,.29,.34,1);sc.world.node_tree.nodes['Background'].inputs[1].default_value=.35
sc.render.engine='CYCLES';sc.cycles.samples=32;sc.cycles.use_denoising=False
sc.render.resolution_x=680;sc.render.resolution_y=680;sc.render.resolution_percentage=100
for screen in bpy.data.screens:
 for ar in screen.areas:
  if ar.type=='VIEW_3D':ar.spaces.active.region_3d.view_distance=5;ar.spaces.active.region_3d.view_location=(0,0,.316)
activate(stations['FR'])
bpy.context.preferences.filepaths.save_version=0
bpy.ops.wm.save_as_mainfile(filepath=str(D/'OROM_CorollaS_Wheels_R2.blend'),compress=True)
bpy.ops.export_scene.gltf(filepath=str(D/'OROM_CorollaS_Wheels_R2.glb'),export_extras=True,export_cameras=False,export_lights=False,export_animations=False,export_yup=True,export_all_influences=False)
# Original rendered scene, not a reference crop; camera not exported.
def light(n,loc,power,size,target):
 d=bpy.data.lights.new(n,'AREA');d.energy=power;d.shape='DISK';d.size=size;o=bpy.data.objects.new(n,d);sc.collection.objects.link(o);o.location=loc;o.rotation_euler=(Vector(target)-Vector(loc)).to_track_quat('-Z','Y').to_euler()
focus=Vector(stations['RR'].location)
for n,ofs,power,size in [('Large softbox',(.6,-.5,1.7),53,1.2),('Broad fill',(.9,1,.3),27,.9),('Edge light',(-.7,-.6,.65),65,.7)]:
 light(n,focus+Vector(ofs),power,size,focus)
def descendants(o):
 for c in o.children:
  yield c;yield from descendants(c)
for k,o in stations.items():
 if k!='RR':
  for c in descendants(o): c.hide_render=True
camd=bpy.data.cameras.new('wheel crop');cam=bpy.data.objects.new('wheel crop',camd);sc.collection.objects.link(cam);sc.camera=cam
cam.location=focus+Vector((1.29,.22,.19));cam.rotation_euler=(focus-cam.location).to_track_quat('-Z','Y').to_euler();camd.type='ORTHO';camd.ortho_scale=.74
sc.render.film_transparent=False;sc.render.filepath=str(D/'OROM_CorollaS_Wheel_Detail_R2.png');bpy.ops.render.render(write_still=True)
print('WHEEL BUILD COMPLETE')

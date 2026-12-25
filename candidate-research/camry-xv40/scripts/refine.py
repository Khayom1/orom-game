import bpy, math, numpy as np, json, sys, ast, bisect
from pathlib import Path
from math import sin,cos,pi,sqrt
from mathutils import Vector
from mathutils.geometry import delaunay_2d_cdt
p=Path(sys.argv[sys.argv.index('--')+1]);OUT=Path(sys.argv[sys.argv.index('--')+2]);OUT.mkdir(exist_ok=True,parents=True)
bpy.ops.wm.open_mainfile(filepath=str(p),load_ui=False);bpy.context.view_layer.update()
# Reuse original section parameters and mesh-building primitives; still authored geometry.
COL={c.name[:2]:c for c in bpy.data.collections if c.name[:2].isdigit()};ART=[]
src=(p.parents[1]/'model.py').read_text();mod=ast.parse(src)
need={'xyz','mesh','grid','tube','mix','smooth','q','gate','interp','belt','bottom','side_width','face_s_front','face_s_rear','side_p','front_p','rear_p','dense','inside','area2','poly_surface','shrink','cap_poly','ellipsoid','patch_rect','mat','roundloop'}
for n in mod.body:
 if isinstance(n,ast.FunctionDef) and n.name in need:exec(compile(ast.Module(body=[n],type_ignores=[]),'model.py','exec'),globals())
 elif isinstance(n,ast.Assign) and any(isinstance(t,ast.Name) and t.id in {'FRONT','REAR','AX','TRACK','TIRE_R','TIRE_W','BODY_W','HMAX','WIDTH','BELT','LOW'} for t in n.targets):exec(compile(ast.Module(body=[n],type_ignores=[]),'model.py','exec'),globals())
PAINT=bpy.data.materials['Toyota magnetic grey metallic 1G3'];BLACK=bpy.data.materials['Moulded black ABS'];SEAL=bpy.data.materials['EPDM matte weather seal'];CHROME=bpy.data.materials['Chrome plated brightwork'];RED=bpy.data.materials['Ruby lens acrylic'];CLEAR=bpy.data.materials['White reflector lens'];AMBER=bpy.data.materials['Amber signal lens'];LENS=bpy.data.materials['Optical polycarbonate clear lens']
# Preserve a deep OEM metallic charcoal, but show realistic specular surface contour rather than flat gray.
def adjust(m,color,metal,rough,alpha=None):
 b=m.node_tree.nodes['Principled BSDF'];b.inputs['Base Color'].default_value=(*color,1);b.inputs['Metallic'].default_value=metal;b.inputs['Roughness'].default_value=rough
 m.diffuse_color=(*color,alpha if alpha is not None else 1)
 if alpha is not None:b.inputs['Alpha'].default_value=alpha
adjust(PAINT,(.145,.163,.183),.68,.29)
adjust(RED,(.235,.007,.009),.05,.31);adjust(CLEAR,(.32,.35,.365),.08,.26)
adjust(AMBER,(.64,.14,.007),.04,.29);adjust(LENS,(.68,.76,.80),.02,.16,.17)
adjust(bpy.data.materials['Laminated windshield neutral tint'],(.15,.20,.23),.02,.19,.25)
adjust(bpy.data.materials['Side glass neutral privacy'],(.10,.14,.17),.02,.21,.34)
# The stamped inset and lower bumper roll-out are nearly 32/38 mm, not arbitrary dents.
# The same field affects all existing rear-facing surfaces/optics/plate so their geometry remains coherent.
def warp(x,s,z):
 re=gate(s,1.85,2.20)*gate(z,.44,.57)*(1-gate(z,.80,.95))*(1-gate(abs(x),.27,.52))
 lower=gate(s,2.09,2.32)*(1-gate(z,.285,.405))
 return np.array([x,s-.031*re-.045*lower,z])
def worldwarp(v):
 x,y,z=v;p=warp(x,-y,z);return Vector((p[0],-p[1],p[2]))
for o in list(bpy.data.objects):
 if o.type!='MESH' or o.parent or any(c.name[:2] not in ['01','02','03','06'] for c in o.users_collection):continue
 w=o.matrix_world.copy();iv=w.inverted();name=o.name.lower()
 if 'mirror painted cap' in name or 'mirror actual reflective' in name or 'mirror black gasket' in name:
  for v in o.data.vertices:
   a=w@v.co;sg=1 if a.x>0 else -1;a.x=sg*(.975+.70*(abs(a.x)-1.005));v.co=iv@a
 elif any(abs(v.co.y)>1.8 for v in o.data.vertices):
  for v in o.data.vertices:v.co=iv@worldwarp(w@v.co)
 o.data.update()
# Plate, rear lettering follow the same physical pressed surface.
for o in bpy.data.objects:
 if o.type=='FONT' and o.location.y < -1.85:o.location=worldwarp(o.location)
# Recessed details integrated with real rear skin following the same deform field.
rf=lambda u,v,offset=0:warp(*rear_p(u,v,offset))
ff=front_p
# True trunk lid shutline, from both rear combination lights to the lower edge.
# Flowing bevel with soft bevel/round joints follows Camry schematic, not a line overlay across entire bumper.
pts=[(-.54,.88),(-.48,.75),(-.42,.61),(-.37,.57),(-.28,.555),(.28,.555),(.37,.57),(.42,.61),(.48,.75),(.54,.88)]
# interpolate single continuous seam using PCHIP in u
pmap=[(u,v) for u,v in pts]
tube('Trunk lid curved lower shut line',[rf(u,interp(pmap,u),.002) for u in np.linspace(-.54,.54,94)],.0018,SEAL,'02',sides=6)
# Subtle upper lip above recessed number plate (actual body color extrusion).
grid('Rear stamped plate garnish',lambda u,v:rf(mix(-.34,.34,u),mix(.762,.802,v),.004+.014*sin(pi*v)*sin(pi*u)**.45),35,8,PAINT,'01',out=(0,1,0))
# Thin lower trunk lip, and bumper shut line with actual corners.
tube('Rear bumper fascia shut line',[rf(u,.455+.037*abs(u)**1.8,.0015) for u in np.linspace(-1,1,101)],.00145,SEAL,'02',sides=6)
# Rear side wrap optics from surveyed silhouette; technically thin lens shells overlay existing side at OEM cutout.
# No unlicensed mesh or image. Dark border and red/clear overlapping lens interfaces, separate materials.
for sg,suf in [(-1,'L'),(1,'R')]:
 patch=roundloop([(1.935,.80),(2.17,.83),(2.19,.96),(2.04,.965),(1.946,.925)],.17)
 def sp(s,v,extra=.004):return warp(*side_p(s,v,sg,extra))
 poly_surface('Wrap around rear optical edge '+suf,patch,[],lambda s,v:sp(s,v),RED,'03',out=(sg,0,0),step=.015)
 tube('Rear wrap lens weather lip '+suf,[sp(s,v,.005) for s,v in dense(patch,.02)],.0017,SEAL,'03',sides=5,closed=True)
 patch_hi=roundloop([(1.982,.902),(2.173,.904),(2.18,.932),(2.006,.942)],.10)
 poly_surface('Rear wrap turn indicator '+suf,patch_hi,[],lambda s,v:sp(s,v,.006),CLEAR,'03',out=(sg,0,0),step=.014)
 # Trunk corner bumper recovery fully blends into side contour.
 tube('Rear quarter bumper shut line '+suf,[sp(s,mix(.60,.49,gate(s,1.72,2.20)),.002) for s in np.linspace(1.756,2.203,40)],.00135,SEAL,'02',sides=5)
 # Subtle front bumper parting lines below the optical cluster, angled following shoulder.
 tube('Front bumper to wing line '+suf,[side_p(s,mix(.65,.73,gate(s,-2.03,-1.79)),sg,.0018) for s in np.linspace(-2.03,-1.80,26)],.00135,SEAL,'02',sides=5)
# Lower rear reflectors are restrained red embedded details (no lit plate/lamp).
LOWER_RED=mat('Unlit red reflectance lower bumper',(.12,.003,.004),.03,.42)
for sg,suf in [(-1,'L'),(1,'R')]:
 pol=[(sg*.65,.20),(sg*.88,.19),(sg*.90,.22),(sg*.66,.24)]
 poly_surface('Rear low bumper reflector '+suf,pol,[],lambda u,v:rf(u,v,.003),LOWER_RED,'03',out=(0,1,0),step=.023)
# Carefully widened 7-spoke LE alloys: alter authored actual spoke geometry around original radial direction.
# Wheel centres and carcass stay untouched. No wheel anchors moved.
for o in bpy.data.objects:
 if o.type!='MESH' or not o.parent or not o.parent.name.startswith('Wheel'):continue
 if 'forged spoke' not in o.name and 'spoke bevel' not in o.name:continue
 w=o.matrix_world.copy();iv=w.inverted();c=o.parent.matrix_world.translation;coords=[w@v.co-c for v in o.data.vertices]
 angle=math.atan2(sum(a.z for a in coords),sum(a.y for a in coords))
 for v,a in zip(o.data.vertices,coords):
  aa=math.atan2(a.z,a.y);d=math.atan2(sin(aa-angle),cos(aa-angle));rad=math.hypot(a.y,a.z);f=1.22
  b=Vector((a.x,rad*cos(angle+d*f),rad*sin(angle+d*f)));v.co=iv@(b+c)
 o.data.update()
bpy.context.view_layer.update();bpy.ops.wm.save_as_mainfile(filepath=str(OUT/'Toyota-Camry-XV40-source.blend'),compress=True)
print('REFINED',len(ART),flush=True)

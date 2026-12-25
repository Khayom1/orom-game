import bpy, math, numpy as np, json, sys, ast, bisect
from pathlib import Path
from math import sin,cos,pi,sqrt
from mathutils import Vector
from mathutils.geometry import delaunay_2d_cdt
p=Path(sys.argv[sys.argv.index('--')+1]);OUT=Path(sys.argv[sys.argv.index('--')+2]);OUT.mkdir(exist_ok=True,parents=True)
bpy.ops.wm.open_mainfile(filepath=str(p),load_ui=False);bpy.context.view_layer.update()
COL={c.name[:2]:c for c in bpy.data.collections if c.name[:2].isdigit()};ART=[]
need={'xyz','mesh','grid','tube','mix','smooth','q','gate','interp','belt','bottom','side_width','face_s_front','face_s_rear','side_p','front_p','rear_p','dense','inside','area2','poly_surface','shrink','cap_poly','ellipsoid','patch_rect','mat','roundloop','warp'}
for path in (p.parents[1]/'model.py',p.parents[1]/'refine.py'):
 for n in ast.parse(path.read_text()).body:
  if isinstance(n,ast.FunctionDef) and n.name in need:exec(compile(ast.Module(body=[n],type_ignores=[]),str(path),'exec'),globals())
  elif isinstance(n,ast.Assign) and any(isinstance(t,ast.Name) and t.id in {'FRONT','REAR','AX','TRACK','TIRE_R','TIRE_W','BODY_W','HMAX','WIDTH','BELT','LOW'} for t in n.targets):exec(compile(ast.Module(body=[n],type_ignores=[]),str(path),'exec'),globals())
RED=bpy.data.materials['Ruby lens acrylic'];CLEAR=bpy.data.materials['White reflector lens'];SEAL=bpy.data.materials['EPDM matte weather seal']
# Remove isolated side strip. Build a genuinely connected red combination optic over the rounded side/fascia corner.
for o in list(bpy.data.objects):
 if o.name.startswith(('Wrap around rear optical edge','Rear wrap lens weather lip','Rear wrap turn indicator')):bpy.data.objects.remove(o,do_unlink=True)
for sg,suf in [(-1,'L'),(1,'R')]:
 def wrap(t,w,offset=.004):
  # t=0 overlaps outer region of main tail optic, t=.34 equals true panel boundary.
  # v smoothly tapers toward the front tip, producing original XV40 rear light profile.
  v=mix(.733,.894,w);v+=gate(t,.35,1)*mix(.034,.012,w)
  if t<.34:
   u=sg*mix(.92,1,t/.34);return warp(*rear_p(u,v,offset))
  s=mix(face_s_rear(v),1.94,(t-.34)/.66);return warp(*side_p(s,v,sg,offset))
 grid('Joined rear combination corner '+suf,wrap,48,12,RED,'03',out=(sg,1,0))
 grid('Tail corner clear indicator band '+suf,lambda t,w:wrap(mix(.08,.98,t),mix(.58,.79,w),.0056),40,6,CLEAR,'03',out=(sg,1,0))
 # Genuine narrow rubber gasket tracing the only exterior perimeter (not the internal overlap).
 tube('Joined tail optical lower gasket '+suf,[wrap(t,0,.005) for t in np.linspace(.34,1,44)],.0016,SEAL,'03',sides=6)
 tube('Joined tail optical upper gasket '+suf,[wrap(t,1,.005) for t in np.linspace(.34,1,44)],.0016,SEAL,'03',sides=6)
# High-quality smooth normal continuity across separately editable paint panels and combination optical shell.
# The exact shape / vertex locations stay fixed; local section tangent is shared, not faceted across join.
for o in list(bpy.data.objects):
 if o.type!='MESH':continue
 nm=o.name.lower();kind=('face' if 'rear bumper and tail aperture' in nm else 'side' if 'rear quarter ' in nm else 'optical' if 'joined rear combination corner' in nm or 'tail corner clear indicator' in nm else '')
 if not kind:continue
 me=o.data;w=o.matrix_world.copy();rot=w.to_3x3();normal_rot=rot.inverted().transposed();invnormal=normal_rot.inverted();normals=[]
 for v in me.vertices:
  a=w@v.co;n=normal_rot@v.normal;n.normalize();sg=1 if a.x>0 else -1;s=-a.y
  if kind=='face':
   # The side station at each height has a slightly different width; use section at same v.
   vv=max(0,min(1,(a.z-.27)/.71));ux=abs(a.x)/max(.72,side_width(face_s_rear(vv),a.z));wt=gate(ux,.78,.985)
  elif kind=='side':wt=gate(s,1.98,2.15)
  else:wt=gate(abs(a.x),.68,.79)
  if wt>0:
   tar=Vector((sg*.918,-.398,n.z));tar.normalize();n=n.lerp(tar,wt);n.normalize()
  normals.append(invnormal@n)
 me.normals_split_custom_set_from_vertices(normals);me.update()
# Subtle upholstery normals should not alias into obvious zebra-like striping; retain physically correct, low amplitude detail.
for m in bpy.data.materials:
 if m.name in ('LE charcoal woven cloth','Charcoal soft interior moulding','Floor dark carpet'):
  for n in m.node_tree.nodes:
   if n.type=='NORMAL_MAP':n.inputs['Strength'].default_value=.12 if 'cloth' in m.name else .22
bpy.context.view_layer.update();bpy.ops.wm.save_as_mainfile(filepath=str(OUT/'Toyota-Camry-XV40-source.blend'),compress=True)

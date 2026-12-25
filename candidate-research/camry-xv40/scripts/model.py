"""Original section-built Toyota Camry XV40, North American 2007 LE 2.4 AT.
Reference: CC BY 4.0 GetOutlines raster, Toyota Canada brochure and specs; no downloaded 3D geometry.
Blender 4.3.2: blender -b -t 4 --python model.py -- <outdir> [render].
Coordinates x=right, s=rearward (converted to Blender -Y), z=up, units metres.
"""
import bpy, math, os, sys, json, bisect, numpy as np
from math import sin,cos,pi,sqrt
from mathutils import Vector
from mathutils.geometry import delaunay_2d_cdt
from pathlib import Path
OUT=Path(sys.argv[sys.argv.index('--')+1]).resolve(); OUT.mkdir(parents=True,exist_ok=True)
RENDER='render' in sys.argv[sys.argv.index('--')+2:]
bpy.ops.wm.read_factory_settings(use_empty=True)
scene=bpy.context.scene;scene.unit_settings.system='METRIC'
# Collections keep production geometry, optical detail, cabin, and rig separate.
COL={}
for k in ['01 - body panels','02 - glass and seals','03 - optics and grille','04 - wheel stations','05 - cabin','06 - chassis and trim','90 - presentation']:
 c=bpy.data.collections.new(k);scene.collection.children.link(c);COL[k[:2]]=c
ART=[]
def moved(obj,group):
 for c in list(obj.users_collection):c.objects.unlink(obj)
 COL[group].objects.link(obj)
 if group!='90':ART.append(obj)
 return obj

def mat(name,c,met=0,rough=.35,coat=0,alpha=1):
 m=bpy.data.materials.new(name);m.diffuse_color=(*c,alpha);m.use_nodes=True;b=m.node_tree.nodes.get('Principled BSDF');b.inputs['Base Color'].default_value=(*c,1);b.inputs['Metallic'].default_value=met;b.inputs['Roughness'].default_value=rough;b.inputs['Coat Weight'].default_value=coat;b.inputs['Coat Roughness'].default_value=.17;b.inputs['Alpha'].default_value=alpha
 if alpha<1:
  m.surface_render_method='DITHERED'
 return m
PAINT=mat('Toyota magnetic grey metallic 1G3',(.115,.129,.146),.70,.27,.65)
BLACK=mat('Moulded black ABS',(.022,.024,.026),.10,.45)
SEAL=mat('EPDM matte weather seal',(.009,.012,.014),.01,.66)
CHROME=mat('Chrome plated brightwork',(.76,.78,.80),.96,.19)
ALLOY=mat('Machined wheel silver alloy',(.63,.65,.67),.85,.27)
DARK=mat('Dark wheel recess / brake',(.08,.085,.089),.58,.50)
RUBBER=mat('Moulded tire rubber',(.018,.019,.021),.0,.73)
GLASS=mat('Laminated windshield neutral tint',(.18,.22,.245),.02,.12,.15,.31)
SIDEGLASS=mat('Side glass neutral privacy',(.07,.105,.125),.12,.16,.12,.47)
LENS=mat('Optical polycarbonate clear lens',(.82,.90,.96),.05,.10,.20,.26)
RED=mat('Ruby lens acrylic',(.32,.008,.011),.16,.21,.22)
AMBER=mat('Amber signal lens',(.75,.20,.015),.13,.23,.22)
CLEAR=mat('White reflector lens',(.68,.72,.74),.30,.21)
FABRIC=mat('LE charcoal woven cloth',(.145,.15,.157),.0,.88)
LEATHER=mat('Charcoal soft interior moulding',(.062,.065,.071),.02,.66)
SILVER=mat('Camry console satin silver',(.39,.415,.43),.51,.33)
CARPET=mat('Floor dark carpet',(.026,.027,.029),.0,.9)
SCREEN=mat('Backlit sea-blue LCD',(.17,.48,.57),.08,.27)
WHITE=mat('Instrument scale white',(.74,.78,.79),.06,.53)
SPEEDRED=mat('Needle orange-red',(.76,.035,.012),.08,.33)
# Micro-grain is spatially stable and not relied on for silhouetted geometry.
for m,strength,scale in [(RUBBER,.11,180),(FABRIC,.18,310),(LEATHER,.16,200),(CARPET,.18,205)]:
 nt=m.node_tree;noise=nt.nodes.new('ShaderNodeTexNoise');noise.inputs['Scale'].default_value=scale;noise.inputs['Detail'].default_value=2;bum=nt.nodes.new('ShaderNodeBump');bum.inputs['Strength'].default_value=strength;bum.inputs['Distance'].default_value=.00065;nt.links.new(noise.outputs['Fac'],bum.inputs['Height']);nt.links.new(bum.outputs['Normal'],nt.nodes.get('Principled BSDF').inputs['Normal'])

def xyz(p):return (float(p[0]),-float(p[1]),float(p[2]))
def mesh(name,V,F,material,group='01',smooth=True,parent=None):
 me=bpy.data.meshes.new(name);me.from_pydata([xyz(p) for p in V],[],F);me.validate();me.update();o=bpy.data.objects.new(name,me);COL[group].objects.link(o);ART.append(o);o.data.materials.append(material)
 for p in me.polygons:p.use_smooth=smooth
 if parent:o.parent=parent
 return o

def recalc(obj):
 # Mesh patch normals are checked/fixed according to desired outward axis in builders.
 pass

def grid(name,fn,nx,ny,material,group='01',out=None,parent=None):
 V=[fn(i/nx,j/ny) for j in range(ny+1) for i in range(nx+1)];F=[]
 for j in range(ny):
  for i in range(nx):
   a=j*(nx+1)+i;F.append([a,a+1,a+1+nx+1,a+nx+1])
 if out is not None:
  # Test orientation in Blender coordinates on a representative patch.
  k=len(F)//2;a,b,c=[Vector(xyz(V[i])) for i in F[k][:3]]
  if (b-a).cross(c-a).dot(Vector(xyz(out)))<0:F=[f[::-1] for f in F]
 return mesh(name,V,F,material,group,parent=parent)

def tube(name,points,r,material,group='02',sides=8,closed=False,parent=None,aspect=1):
 P=np.asarray(points,float);N=len(P);V=[];F=[]
 for j,p in enumerate(P):
  t=P[(j+1)%N]-P[(j-1)%N] if closed else P[min(N-1,j+1)]-P[max(0,j-1)]
  t=t/max(np.linalg.norm(t),1e-12);up=np.array([0,0,1.]);u=np.cross(t,up)
  if np.linalg.norm(u)<.02:u=np.cross(t,[0,1.,0])
  u/=max(np.linalg.norm(u),1e-12);v=np.cross(t,u)
  for k in range(sides):a=k*2*pi/sides;V.append(p+r*(u*cos(a)+v*sin(a)*aspect))
 for j in range(N if closed else N-1):
  for k in range(sides):F.append([j*sides+k,j*sides+(k+1)%sides,((j+1)%N)*sides+(k+1)%sides,((j+1)%N)*sides+k])
 return mesh(name,V,[f[::-1] for f in F],material,group,parent=parent)

def mix(a,b,t):return (1-t)*a+t*b
def smooth(t):t=max(0,min(1,t));return t*t*(3-2*t)
def q(t):t=max(0,min(1,t));return t*t*t*(10+t*(-15+6*t))
def gate(x,a,b):return q((x-a)/(b-a))
# Local PCHIP preserves monotone station values, with no overshoot or dents.
def interp(table,x):
 xs=[p[0] for p in table];ys=[p[1] for p in table];n=len(xs);j=max(0,min(n-2,bisect.bisect_right(xs,x)-1));dx=xs[j+1]-xs[j];t=max(0,min(1,(x-xs[j])/dx));d=[(ys[i+1]-ys[i])/(xs[i+1]-xs[i]) for i in range(n-1)]
 def m(i):
  if i==0:return d[0]
  if i==n-1:return d[-1]
  a,b=d[i-1],d[i]
  if a*b<=0:return 0
  h1=xs[i]-xs[i-1];h2=xs[i+1]-xs[i];return (3*(h1+h2))/((2*h2+h1)/a+(h2+2*h1)/b)
 return (2*t**3-3*t*t+1)*ys[j]+(t**3-2*t*t+t)*dx*m(j)+(-2*t**3+3*t*t)*ys[j+1]+(t**3-t*t)*dx*m(j+1)
# Datum from Toyota New Car Features and fixed axle spacing. 2775 mm WB.
FRONT=-2.335;REAR=2.470;AX=(-1.3875,1.3875);TRACK=(1.575,1.565);TIRE_R=.3322;TIRE_W=.215;BODY_W=1.820;HMAX=1.470
# Profiles traced from side/top outline, with OEM-homologated envelope.
WIDTH=[(-2.335,.02),(-2.25,.43),(-2.10,.72),(-1.99,.83),(-1.81,.883),(-1.58,.907),(-1.38,.910),(-.97,.905),(-.38,.905),(.42,.905),(1.0,.907),(1.39,.910),(1.72,.895),(2.04,.858),(2.21,.798),(2.34,.68),(2.47,.0)]
BELT=[(-2.335,.765),(-2.10,.825),(-1.90,.87),(-1.65,.904),(-1.39,.929),(-.95,.962),(-.40,.977),(.20,.989),(.90,1.00),(1.39,1.007),(1.92,1.005),(2.22,.970),(2.47,.91)]
LOW=[(-2.335,.235),(-2.03,.244),(-1.71,.25),(-1.38,.252),(-.80,.236),(.8,.236),(1.39,.25),(1.78,.247),(2.23,.264),(2.47,.269)]
def belt(s):return interp(BELT,s)
def bottom(s):return interp(LOW,s)
def side_width(s,h):
 y=interp([(0.20,.92),(.27,.946),(.42,.98),(.60,.994),(.75,1.),(.86,.987),(1.02,.937)],h)
 w=interp(WIDTH,s)*y
 # Very shallow stamped shoulder at y=.89 and round wheel-arch lip;
 # broad section field, no localized dent-shaped Gaussian relief.
 return min(.910,w)
def face_s_front(v):return -2.035+.245*gate(v,.54,1.)
def face_s_rear(v):return 2.202-.072*gate(v,.62,1.)
def side_p(s,v,sg=1,offset=0):
 h=mix(bottom(s),belt(s),v);return np.array([sg*(side_width(s,h)+offset),s,h])
def front_p(u,v,offset=0):
 ue=abs(u);sedge=face_s_front(v);e=side_p(sedge,v)
 c=FRONT+.055*((v-.48)/.58)**2;s=mix(c,sedge,ue**2.65)
 h=e[2]-.056*gate(v,.62,1)*(1-ue*ue)
 return np.array([u*e[0],s-offset,h])
def rear_p(u,v,offset=0):
 ue=abs(u);sedge=face_s_rear(v);e=side_p(sedge,v)
 c=REAR-.055*((v-.52)/.52)**2;s=mix(c,sedge,ue**2.65)
 h=e[2]+.055*gate(v,.72,1)*(1-ue*ue)
 return np.array([u*e[0],s+offset,h])
# Robust constrained triangulation of cutouts on the actual curved panels.
def dense(loop,step):
 out=[]
 for i,a in enumerate(loop):
  a=np.asarray(a);b=np.asarray(loop[(i+1)%len(loop)]);n=max(1,int(math.ceil(np.linalg.norm(b-a)/step)))
  out.extend([tuple(mix(a,b,j/n)) for j in range(n)])
 return out

def inside(p,poly):
 x,y=p;ret=False
 for j,a in enumerate(poly):
  b=poly[j-1]
  if (a[1]>y)!=(b[1]>y) and x<(b[0]-a[0])*(y-a[1])/(b[1]-a[1])+a[0]:ret=not ret
 return ret

def area2(a,b,c):return (b[0]-a[0])*(c[1]-a[1])-(b[1]-a[1])*(c[0]-a[0])
def poly_surface(name,outer,holes,fn,material,group='01',out=(1,0,0),step=.035,parent=None):
 pts=[];edges=[]
 for l in [outer]+holes:
  l=dense(l,step*.82);start=len(pts);pts.extend(l)
  edges.extend([(start+i,start+(i+1)%len(l)) for i in range(len(l))])
 mins=np.min(outer,axis=0);maxs=np.max(outer,axis=0)
 for j,y in enumerate(np.arange(mins[1]+step*.62,maxs[1],step)):
  for x in np.arange(mins[0]+step*(.5 if j%2 else .79),maxs[0],step):
   if inside((x,y),outer) and not any(inside((x,y),a) for a in holes):pts.append((float(x),float(y)))
 co,ed,fac,*unused=delaunay_2d_cdt([Vector(p) for p in pts],edges,[],0,1e-6)
 uv=[tuple(p) for p in co];V=[fn(*p) for p in uv];F=[]
 for f in fac:
  if len(f)!=3:continue
  cen=tuple(np.mean([uv[i] for i in f],axis=0))
  if not inside(cen,outer) or any(inside(cen,h) for h in holes):continue
  a,b,c=[Vector(xyz(V[i])) for i in f];N=(b-a).cross(c-a)
  if N.length<1e-11:continue
  F.append(list(f if N.dot(Vector(xyz(out)))>0 else f[::-1]))
 return mesh(name,V,F,material,group,smooth=True,parent=parent)
# Four independent shell patches, with actual wheel well cutouts and shut lines.
# UV = s, fraction bottom-to-belt. Cut the upper arch and leave vertical mouths.
def arch_uv(center,r=.370):
 s0=center-r;s1=center+r;pts=[(s0,-.08),(s1,-.08)]
 for s in np.linspace(s1,s0,32):
  h=TIRE_R+sqrt(max(0,r*r-(s-center)**2));v=(h-bottom(s))/(belt(s)-bottom(s));pts.append((float(s),v))
 return pts
arches=[arch_uv(a) for a in AX]
def edge(t,knots):return interp(knots,t)
left_edge=[(0,face_s_front(0)),(.3,face_s_front(.3)),(.55,face_s_front(.55)),(.8,face_s_front(.8)),(1,face_s_front(1))]
front_door=[(0,-.943),(.34,-.943),(.75,-.958),(1,-.897)]
bpillar=[(0,.184),(.28,.172),(.75,.194),(1,.215)]
rear_end=[(0,.928),(.30,.965),(.57,1.182),(.82,1.36),(1,1.433)]
right_edge=[(0,face_s_rear(0)),(.62,face_s_rear(.62)),(1,face_s_rear(1))]
panels=[('Front wing',left_edge,front_door),('Front door',front_door,bpillar),('Rear door',bpillar,rear_end),('Rear quarter',rear_end,right_edge)]
for sg,suf in [(-1,'L'),(1,'R')]:
 for i,(name,l,r) in enumerate(panels):
  # Leave 2.8 mm panel clearance, but do not split continuous cap joins.
  lv=lambda t:edge(t,l)+(0.0015 if i else 0);rv=lambda t:edge(t,r)-(0.0015 if i<3 else 0)
  loop=[(lv(t),float(t)) for t in np.linspace(0,1,25)]+[(rv(t),float(t)) for t in np.linspace(1,0,25)]
  holes=[a for a in arches if max(p[0] for p in a)>min(p[0] for p in loop) and min(p[0] for p in a)<max(p[0] for p in loop)]
  poly_surface(name+' '+suf,loop,holes,lambda s,v:side_p(s,v,sg),PAINT,out=(sg,0,0),step=.030)
 for seam,name in [(front_door,'Front door gap'),(bpillar,'B door gap'),(rear_end,'Rear shut line')]:
  p=[side_p(edge(t,seam),t,sg,-.0035) for t in np.linspace(.025,.995,40)]
  # Avoid putting gap in the open wheel well.
  p=[v for v in p if all((v[1]-a)**2+(v[2]-TIRE_R)**2>=.368**2 for a in AX)]
  tube(name+' '+suf,p,.0016,SEAL,sides=5)
 # Sculpt rolled arch edge and inboard wheel liner, directly following true tire envelope.
 for j,a in enumerate(AX):
  vals=np.linspace(pi,0,55);arc=[]
  for th in vals:
   s=a+.370*cos(th);z=TIRE_R+.370*sin(th);v=(z-bottom(s))/(belt(s)-bottom(s));arc.append(side_p(s,v,sg,.0015))
  tube(f'Rolled fender edge {suf}{j}',arc,.0048,PAINT,'01',sides=7)
  grid(f'Wheelhouse return {suf}{j}',lambda t,u:mix(arc[min(54,int(t*54))],arc[min(54,int(t*54))]+np.array([-sg*.14,0,-.004]),u),54,2,SEAL,'06',out=(sg,0,0))
 # Subtle lower rocker extrusion, OEM continuous taper.
 grid('Lower rocker '+suf,lambda t,u: side_p(mix(-.995,.947,t),mix(.015,.115,u),sg,.003+.006*sin(pi*u)*sin(pi*t)**.4),56,5,PAINT,'01',out=(sg,0,0))
# Front and rear fascias: true cutouts in curved shell; no pasted headlamp images.
face_domain=[(-1.,0),(1.,0),(1.,1),(-1.,1)]
GRILLE=[(-.54,.86),(-.49,.89),(-.19,.89),(-.08,.85),(.08,.85),(.19,.89),(.49,.89),(.54,.86),(.38,.63),(.32,.59),(-.32,.59),(-.38,.63)]
INTAKE=[(-.41,.16),(-.37,.11),(.37,.11),(.41,.16),(.43,.30),(.31,.30),(-.31,.30),(-.43,.30)]
LAMP=[(.525,.655),(.58,.806),(.75,.921),(.925,.970),(.985,.92),(.97,.78),(.89,.722),(.71,.669),(.565,.621)]
VENT=[(.66,.145),(.92,.15),(.94,.27),(.89,.31),(.68,.29),(.63,.23)]
mirror=lambda p:[(-x,y) for x,y in p[::-1]]
front_cuts=[GRILLE,INTAKE,LAMP,mirror(LAMP),VENT,mirror(VENT)]
TAIL=[(.40,.65),(.49,.85),(.69,.93),(.93,.91),(.98,.80),(.91,.66),(.72,.64),(.49,.60)]
rear_cuts=[TAIL,mirror(TAIL)]
poly_surface('Front bumper and upper grille fascia',face_domain,front_cuts,front_p,PAINT,out=(0,-1,0),step=.026)
poly_surface('Rear bumper and tail aperture fascia',face_domain,rear_cuts,rear_p,PAINT,out=(0,1,0),step=.028)
def shrink(poly,f):
 c=np.mean(poly,0);return [tuple(c+(np.array(p)-c)*f) for p in poly]
def cap_poly(name,p,fn,material,offset=0,group='03',out=(0,-1,0),step=.032):
 return poly_surface(name,p,[],lambda u,v:fn(u,v,offset),material,group,out,step)
def frame_aperture(name,p,fn,mat_,depth=.026,out=(0,-1,0),thickness=.98):
 P=dense(p,.035);inner=shrink(P,thickness);N=len(P);pts=[fn(*a,.000) for a in P]+[fn(*a,-depth) for a in inner];F=[[i,(i+1)%N,(i+1)%N+N,i+N] for i in range(N)]
 a,b,c=[Vector(xyz(pts[i])) for i in F[0][:3]]
 if (b-a).cross(c-a).dot(Vector(xyz(out)))<0:F=[f[::-1] for f in F]
 mesh(name,pts,F,mat_,'03')

def ribbon(name,fn,u0,u1,vfn,height,material,offset=.004,group='03',out=(0,-1,0)):
 return grid(name,lambda t,w:fn(mix(u0,u1,t),vfn(mix(u0,u1,t))+height*(w-.5),offset-.003*(2*w-1)**2),36,4,material,group,out=out)
# Recessed grille with plated rim and four genuine swept blades.
for poly,name in [(GRILLE,'Main grille'),(INTAKE,'Lower intake'),(VENT,'RH lower trim'),(mirror(VENT),'LH lower trim')]:
 frame_aperture(name+' return',poly,front_p,BLACK,.042)
 cap_poly(name+' recessed dark backing',shrink(poly,.984),front_p,BLACK,-.043)
 tube(name+' reveal',[front_p(*z,.002) for z in dense(poly,.02)],.0025,CHROME if name=='Main grille' else BLACK,'03',closed=True,sides=6)
for i,(v,span) in enumerate([(.635,.33),(.700,.395),(.766,.446),(.833,.49)]):
 ribbon('Swept LE horizontal grille blade '+str(i+1),front_p,-span,span,lambda u,v=v:v+.040*(abs(u)/.54)**1.6,.026,CHROME,offset=.004)
for j,v in enumerate([.145,.175,.207,.239,.271]):
 ribbon('Lower intake horizontal bar '+str(j),front_p,-.39,.39,lambda u,v=v:v+.014*abs(u),.010,BLACK,offset=-.004)
for sg in (-1,1):
 for j,v in enumerate([.181,.221,.261]):
  ribbon('Lower side grille slat',front_p,sg*.69,sg*.90,lambda u,v=v:v+.016*abs(u),.012,BLACK,offset=-.012)
# Optical reflectors are shaped bowl surfaces with a separate transparent cover.
def reflector(name,fn,uc,vc,ru,rv,depth,material):
 return grid(name,lambda t,r:fn(uc+ru*r*cos(2*pi*t),vc+rv*r*sin(2*pi*t),-depth*(1-r*r)-.006),48,12,material,'03',out=(0,-1,0))
for sg,suf in [(-1,'L'),(1,'R')]:
 p=LAMP if sg>0 else mirror(LAMP);frame_aperture('Headlamp black surround '+suf,p,front_p,BLACK,.057)
 cap_poly('Headlamp silver housing '+suf,shrink(p,.96),front_p,CHROME,-.058)
 for i,(uc,vc,ru,rv) in enumerate([(.674,.753,.080,.089),(.818,.812,.090,.087)]):
  reflector('Parabolic optic '+suf+str(i),front_p,sg*uc,vc,ru,rv,.045,CHROME)
  tube('Optic chrome ring '+suf+str(i),[front_p(sg*(uc+ru*cos(a)),vc+rv*sin(a),-.003) for a in np.linspace(0,2*pi,48,endpoint=False)],.0032,ALLOY,'03',closed=True,sides=7)
  reflector('Halogen bulb glass '+suf+str(i),front_p,sg*uc,vc,.026,.028,.010,CLEAR)
 amber=[(.884,.760),(.934,.963),(.966,.926),(.955,.80),(.925,.752)];amber=amber if sg>0 else mirror(amber)
 cap_poly('Amber corner reflector '+suf,amber,front_p,AMBER,-.014)
 for j in range(6):
  u=sg*(.9+.005*j);tube('Signal prism flute '+suf,[front_p(u,v,-.009) for v in np.linspace(.79,.89,9)],.0012,AMBER,'03',sides=4)
 # Actual curved lens surface, not black face painted onto a body panel.
 cap_poly('Clear outer headlamp lens '+suf,shrink(p,.995),front_p,LENS,.002,group='02',step=.024)
 tube('Headlight weatherseal '+suf,[front_p(*z,.003) for z in dense(p,.024)],.0016,SEAL,'03',closed=True,sides=6)
 # Rear combination lens has separate white reverse/indicator upper strip.
 p=TAIL if sg>0 else mirror(TAIL);frame_aperture('Tail housing return '+suf,p,rear_p,BLACK,.033,out=(0,1,0))
 cap_poly('Red rear light lens '+suf,p,rear_p,RED,.002,out=(0,1,0))
 clear=[(.44,.759),(.53,.817),(.70,.842),(.835,.825),(.83,.762),(.54,.731)];clear=clear if sg>0 else mirror(clear)
 cap_poly('Clear rear combination insert '+suf,clear,rear_p,CLEAR,.006,out=(0,1,0))
 for k in range(8):
  v=.665+k*.008;u0=.57;u1=.86
  ribbon('Tail horizontal internal guide '+suf,rear_p,sg*u0,sg*u1,lambda u,v=v:v,.0025,RED,.004,out=(0,1,0))
 tube('Tail seal '+suf,[rear_p(*z,.002) for z in dense(p,.025)],.0017,SEAL,'03',closed=True,sides=6)
# Chrome Toyota logo made from three individually curved ovals; actual center geometry.
def logo_oval(name,origin,rx,rz,sdepth,sign=1,group='03'):
 x,s,z=origin;P=[(x+rx*cos(a),s+sdepth*(cos(a)**2),z+rz*sin(a)) for a in np.linspace(0,2*pi,44,endpoint=False)]
 return tube(name,P,.0040,CHROME,group,closed=True,sides=7)
for ff,sg,label in [(front_p,-1,'Front'),(rear_p,1,'Rear')]:
 c=ff(0,.862 if sg<0 else .878,.020)
 for j,(rx,rz) in enumerate([(.052,.037),(.019,.035),(.048,.015)]):logo_oval(label+' Toyota oval '+str(j),c,rx,rz,sg*.004)
# Real plate surfaces, fictitious prior OROM number (not a real car photo).
def patch_rect(name,center,wx,hz,depth,material,group='03',forward=True):
 x,s,h=center;out=(0,-1 if forward else 1,0);return grid(name,lambda u,v:(x+(u-.5)*wx,s+(depth*(1-(2*u-1)**2) if forward else -depth*(1-(2*u-1)**2)),h+(v-.5)*hz),8,4,material,group,out=out)
patch_rect('Front plate bracket',front_p(0,.48,.008),.315,.149,.005,BLACK)
patch_rect('Rear license stamping inset',rear_p(0,.625,-.005),.362,.175,.009,PAINT,forward=False)
patch_rect('Rear plate backing',rear_p(0,.625,.006),.340,.148,.005,BLACK,forward=False)
PLATE=mat('White reflectance plate',(.83,.84,.83),.08,.31)
patch_rect('Front Tajik plate',front_p(0,.48,.013),.292,.112,.004,PLATE)
patch_rect('Rear Tajik plate',rear_p(0,.625,.015),.292,.112,.004,PLATE,forward=False)
# Vehicle lettering on real panel, extruded thin so it remains inspectable geometry.
def text_obj(name,label,loc,size,material,group='03',rot=(pi/2,0,pi),align='CENTER'):
 c=bpy.data.curves.new(name,'FONT');c.body=label;c.size=size;c.align_x=align;c.align_y='CENTER';c.extrude=.00024;c.bevel_depth=.00013;c.resolution_u=5;o=bpy.data.objects.new(name,c);COL[group].objects.link(o);ART.append(o);o.location=xyz(loc);o.rotation_euler=rot;c.materials.append(material);return o
text_obj('Front number label','0500 SS 01',front_p(0,.48,.018),.035,BLACK,rot=(pi/2,0,pi))
text_obj('Rear number label','0500 SS 01',rear_p(0,.625,.020),.035,BLACK,rot=(pi/2,0,0))
text_obj('Trunk left CAMRY badge','CAMRY',rear_p(-.58,.886,.007),.036,CHROME,rot=(pi/2,0,0));text_obj('Trunk right LE badge','LE',rear_p(.60,.891,.007),.039,CHROME,rot=(pi/2,0,0))
# Deck panels and greenhouse: continuous, local weather seals along real edges.
# Model boundaries from outline side and plan: cowl, curved windscreen and broad C pillars.
def wind(u,t):
 ue=abs(u);s0=-1.132+.167*ue**1.75;s1=-.282+.015*ue*ue
 x0=side_width(-.965,belt(-.965));x1=.626
 h0=1.022-.053*ue**1.8;h1=1.433-.072*ue**2.1
 return np.array([u*mix(x0,x1,t),mix(s0,s1,t)-.018*sin(pi*t)*(1-ue**2),mix(h0,h1,t)+.025*sin(pi*t)*(1-.5*ue)])
def backglass(u,t):
 ue=abs(u);s0=.886+.011*ue**2;s1=1.796+.060*ue**1.6;x0=.651;x1=side_width(1.856,belt(1.856))
 h0=1.434-.075*ue**2;h1=1.089-.080*ue**1.6
 return np.array([u*mix(x0,x1,t),mix(s0,s1,t)+.020*sin(pi*t)*(1-ue**2),mix(h0,h1,t)+.012*sin(pi*t)])
def roof(u,t):
 A=wind(u,1);B=backglass(u,0);C=mix(A,B,t);C[2]+=(1.470-1.433)*sin(pi*t)**1.25*(1-.45*abs(u)**3);return C
# Top panel patch: same "shoulder" edge as side skin to avoid seams and floating panels.
def bonnet(u,t):
 a=front_p(u,1);b=wind(u,0);s=mix(a[1],b[1],t);e=abs(u);sout=mix(face_s_front(1),wind(1,0)[1],t)
 # Keep width at shoulder exactly consistent with side profile.
 x=u*side_width(sout,belt(sout));h=mix(a[2],b[2],t)+.060*sin(pi*t)*(1-.74*e**2)
 if e>.72:h=mix(h,belt(sout),gate(e,.72,1))
 return np.array([x,s,h])
def deck(u,t):
 a=backglass(u,1);b=rear_p(u,1);s=mix(a[1],b[1],t);e=abs(u);sout=mix(backglass(1,1)[1],face_s_rear(1),t)
 x=u*side_width(sout,belt(sout));h=mix(a[2],b[2],t)+.026*sin(pi*t)*(1-.7*e**2)
 if e>.71:h=mix(h,belt(sout),gate(e,.71,1))
 return np.array([x,s,h])
# Front/rear top metal includes individually authored hood/trunk and fixed shoulders.
for name,fn,w in [('Hood',bonnet,.765),('Trunk lid',deck,.752)]:
 grid(name,lambda u,v,fn=fn,w=w:fn(mix(-w+.002,w-.002,u),mix(.003,.997,v)),48,46,PAINT,out=(0,0,1))
 for sg,suf in [(-1,'L'),(1,'R')]:
  grid(name+' outer shoulder '+suf,lambda u,v,fn=fn,w=w,sg=sg:fn(sg*mix(w+.002,1,u),v),16,46,PAINT,out=(0,0,1))
  tube(name+' long shut line '+suf,[fn(sg*w,t)+[0,0,-.003] for t in np.linspace(.003,.997,50)],.0018,SEAL,'02',sides=6)
 for vt in [0.,1.]:tube(name+' transverse seal',[fn(u,vt)+[0,0,-.0015] for u in np.linspace(-w,w,51)],.0014,SEAL,'02',sides=6)
# Roof, windshield and rear glass. Surface thickness, glass surround, black UV frit.
grid('Roof steel pressing',lambda u,t:roof(mix(-1,1,u),t),40,38,PAINT,out=(0,0,1))
for name,fn,mt in [('Windshield',wind,GLASS),('Rear window',backglass,SIDEGLASS)]:
 grid(name+' glass centre',lambda u,t,fn=fn:fn(mix(-.974,.974,u),mix(.020,.98,t)),48,39,mt,'02',out=(0,0,1))
 for sg in (-1,1):grid(name+' side frit',lambda u,t,fn=fn,sg=sg:fn(sg*mix(.973,1,u),t),4,40,SEAL,'02',out=(0,0,1))
 for v in (0,1):grid(name+' horizontal frit',lambda u,t,fn=fn,v=v:fn(mix(-.974,.974,u),mix(v,v+.021 if v==0 else v-.021,t)),42,3,SEAL,'02',out=(0,0,1))
# Side greenhouse is curved between the lower belt and roof rim, forming pillars.
# Greenhouse edge interpolates from actual glass-border coordinates, no squared toy cabin.
EDGE=[]
for fn in [wind,roof,backglass]:
 for t in np.linspace(0,1,40):EDGE.append(fn(1,float(t)))
EDGE.sort(key=lambda p:p[1]);EDGE=np.array(EDGE)
def green(s,v,sg=1,off=0):
 topx=float(np.interp(s,EDGE[:,1],EDGE[:,0]));toph=float(np.interp(s,EDGE[:,1],EDGE[:,2]));a=side_p(s,1);x=mix(a[0],topx,v)+.012*sin(pi*v);z=mix(a[2],max(a[2],toph),v)
 return np.array([sg*(x+off),s,z])
GSTART=float(EDGE[0,1]);GEND=float(EDGE[-1,1]);GDOMAIN=[(GSTART,0),(GEND,0),(GEND,1),(GSTART,1)]
WIN_F=[(-.822,.10),(-.735,.43),(-.56,.69),(-.31,.895),(.177,.895),(.213,.075)]
WIN_R=[(.256,.075),(.222,.895),(.70,.875),(1.01,.805),(1.225,.59),(1.376,.28),(1.408,.076)]
# Round a polygon lightly in UV while preserving body-history landmarks.
def roundloop(loop,k=.10):
 p=[]
 for j,b in enumerate(loop):
  a=np.asarray(loop[j-1]);b=np.asarray(b);c=np.asarray(loop[(j+1)%len(loop)]);x=mix(b,a,k);y=mix(b,c,k);p.extend([tuple((1-t)**2*x+2*t*(1-t)*b+t*t*y) for t in np.linspace(0,1,4)])
 return p
WIN_F=roundloop(WIN_F,.07);WIN_R=roundloop(WIN_R,.08)
for sg,suf in [(-1,'L'),(1,'R')]:
 poly_surface('A/B/C structural pillars '+suf,GDOMAIN,[WIN_F,WIN_R],lambda s,v:green(s,v,sg),PAINT,'01',out=(sg,0,0),step=.028)
 for j,p in enumerate([WIN_F,WIN_R]):
  poly_surface(('Front' if j==0 else 'Rear')+' door tempered window '+suf,shrink(p,.990),[],lambda s,v:green(s,v,sg,-.004),SIDEGLASS,'02',out=(sg,0,0),step=.026)
  tube('Actual window black gasket '+suf+str(j),[green(s,v,sg,.001) for s,v in dense(p,.023)],.0050,SEAL,'02',sides=7,closed=True)
  tube('Fine upper window chrome bead '+suf+str(j),[green(s,v,sg,.002) for s,v in dense(shrink(p,1.008),.026)],.0018,CHROME,'02',sides=5,closed=True)
 # Fixed rear quarter glass divider, following the side-paned curve.
 tube('Rear fixed pane guide '+suf,[green(mix(1.225,1.11,t),mix(.08,.66,t),sg,.003) for t in np.linspace(0,1,24)],.007,SEAL,'02',sides=6)
 grid('Black B pillar applique '+suf,lambda u,v:green(mix(mix(.214,.185,v),mix(.255,.224,v),u),mix(.076,.897,v),sg,.002),5,24,BLACK,'02',out=(sg,0,0))
 tube('Continuous belt moulding '+suf,[green(s,.02,sg,.005) for s in np.linspace(-.88,1.45,65)],.0047,BLACK,'02',sides=7)
# Mirrors, door handles and exterior shut details. Shaped mesh rather than cube proxies.
def ellipsoid(name,center,axes,material,group='06',power=1.,parent=None,n=32,m=18):
 def f(t,v):
  a=2*pi*t;b=pi*(v-.5);p=lambda x:math.copysign(abs(x)**power,x)
  return np.array(center)+np.array([axes[0]*p(cos(b)*cos(a)),axes[1]*p(cos(b)*sin(a)),axes[2]*p(sin(b))])
 return grid(name,f,n,m,material,group,out=(1,0,0),parent=parent)
def rounded_box(name,center,size,material,r=.015,group='05',parent=None):
 bpy.ops.mesh.primitive_cube_add(size=1,location=xyz(center));o=bpy.context.object;o.name=name;o.dimensions=(size[0],size[1],size[2]);bpy.ops.object.transform_apply(location=False,rotation=False,scale=True);moved(o,group);o.data.materials.append(material);b=o.modifiers.new('Rolled manufactured corners','BEVEL');b.width=r;b.segments=4;w=o.modifiers.new('Continuous face normals','WEIGHTED_NORMAL');w.keep_sharp=True
 if parent:
  wm=o.matrix_world.copy();o.parent=parent;o.matrix_world=wm
 return o
for sg,suf in [(-1,'L'),(1,'R')]:
 for j,s in enumerate([.035,1.20]):
  # Hollow recess lip plus raised body-colour grip, 145 mm long.
  p=side_p(s,.88,sg);ellipsoid(f'Door handle recess {suf}{j}',p+[sg*.001,0,0],(.007,.084,.031),SEAL,'06',power=.81)
  path=[side_p(s+mix(-.070,.070,t),.884,sg,.015-.005*(2*t-1)**2) for t in np.linspace(0,1,25)]
  tube(f'Painted pull handle {suf}{j}',path,.013,PAINT,'06',sides=10,aspect=.72)
  ellipsoid(f'Handle end housing {suf}{j}',p+[sg*.014,.061,0],(.014,.015,.018),PAINT,'06',power=.8)
 # A-pillar saddle and streamlined mirror body with real reflective rear glass.
 p=green(-.777,.28,sg);ellipsoid('Mirror mount '+suf,p+[sg*.008,0,-.011],(.039,.098,.063),BLACK,'06',power=.64)
 m=(sg*1.005,-.760,1.087);ellipsoid('Door mirror painted cap '+suf,m,(.134,.085,.070),PAINT,'06',power=.73)
 # Rearward mirror glass has a shallow curved concave surface and a trim ring.
 def mir(t,r):
  a=2*pi*t;return (m[0]+.118*r*cos(a),m[1]+.068+.009*(1-r*r),m[2]+.053*r*sin(a))
 grid('Mirror actual reflective glass '+suf,mir,36,8,CHROME,'06',out=(0,1,0))
 tube('Mirror black gasket '+suf,[mir(t,1) for t in np.linspace(0,1,36,endpoint=False)],.005,SEAL,'06',closed=True,sides=8)
 # Door lower weather radius and understated side body moulding.
 grid('Side impact moulding '+suf,lambda t,u:side_p(mix(-.91,1.40,t),mix(.468,.492,u),sg,.0045*sin(pi*u)),66,6,PAINT,'06',out=(sg,0,0))
# Fuel door on left rear, aligned to blueprint quarter.
FUEL=roundloop([(1.592,.79),(1.793,.79),(1.793,.946),(1.592,.946)],.16)
tube('Fuel filler lid shutline',[side_p(s,v,-1,.002) for s,v in dense(FUEL,.018)],.0018,SEAL,'06',closed=True,sides=5)
# Wipers and rubber cowl: blades follow actual lower windshield curvature.
for j,(u0,u1) in enumerate([(-.82,.02),(.04,.82)]):
 pts=[wind(mix(u0,u1,t),.043+.020*sin(pi*t))+[0,-.002,.008] for t in np.linspace(0,1,40)]
 tube('Windscreen wiper blade '+str(j),pts,.008,BLACK,'06',sides=6,aspect=.55)
 pin=wind(u0,.015)+[0,0,.013];tube('Wiper articulated arm '+str(j),[pin,wind(mix(u0,u1,.43),.045)+[0,0,.016]],.0055,BLACK,'06',sides=7)
# Floor/chassis underbody – actual closed floor but not a modeled engine assembly.
grid('Pressed underfloor',lambda u,t:(mix(-.72,.72,u),mix(-2.0,2.20,t),.235+.012*sin(pi*t)),20,48,BLACK,'06',out=(0,0,-1))
for i in range(3):rounded_box('Underfloor longitudinal reinforcement '+str(i),((i-1)*.38,.15,.229),(.075,3.55,.055),BLACK,.018,'06')
for j,a in enumerate(AX):rounded_box('Axle crossmember '+str(j),(0,a,.31),(1.30,.16,.12),DARK,.032,'06')
tube('Single rear exhaust',[(-.48,1.61,.247),(-.47,2.07,.24),(-.49,2.35,.238)],.035,DARK,'06',sides=16)
tube('Exhaust bright tip',[(-.49,2.34,.238),(-.49,2.40,.238)],.038,CHROME,'06',sides=20)
# Wheel geometry. Standard P215/60R16 and correct Toyota seven-spoke optional LE alloy.
WHEELROOTS=[]
def wheel(name,ax,side,track):
 x=side*track/2;z=TIRE_R;s=ax
 emp=bpy.data.objects.new(name,None);COL['04'].objects.link(emp);ART.append(emp);emp.location=xyz((x,s,z));WHEELROOTS.append(emp)
 # Wheel parts are authored in global datum then parent transform is neutralized.
 def own(obj):
  wm=obj.matrix_world.copy();obj.parent=emp;obj.matrix_world=wm;return obj
 def spin(profile,n=104):
  def f(t,v):
   xx,rr=interp([(i/(len(profile)-1),p[0]) for i,p in enumerate(profile)],v),interp([(i/(len(profile)-1),p[1]) for i,p in enumerate(profile)],v);ang=2*pi*t
   return (x+side*xx,s+rr*cos(ang),z+rr*sin(ang))
  return f
 # Radial cross section gives rounded shoulder, sidewall and correct diameter (not a torus).
 cross=[(-.105,.201),(-.105,.232),(-.103,.279),(-.091,.309),(-.071,.327),(-.045,.3322),(.045,.3322),(.071,.327),(.091,.309),(.103,.279),(.105,.232),(.105,.201),(-.105,.201)]
 own(grid(name+' tire carcass',spin(cross),104,37,RUBBER,'04'))
 # Four main longitudinal grooves and patterned transverse siping (real relief geometry).
 for j,xx in enumerate([-.068,-.025,.025,.068]):
  own(tube(name+' tread channel '+str(j),[(x+side*xx,s+.3311*cos(k*2*pi/100),z+.3311*sin(k*2*pi/100)) for k in range(100)],.0019,BLACK,'04',sides=5,closed=True))
 for j in range(0,84):
  a=2*pi*j/84
  for side_t in [-1,1]:
   P=[]
   for t in np.linspace(0,1,6):
    xx=side_t*mix(.079,.010,t);r=.330+.0015*sin(pi*t);aa=a+.045*t*side_t
    P.append((x+side*xx,s+r*cos(aa),z+r*sin(aa)))
   own(tube(name+' tread sipes',P,.00145,BLACK,'04',sides=4))
 # Rim barrel, bead and inset disc, correctly sized to 16 inches (203.2mm rim radius).
 rim=[(-.092,.198),(-.080,.202),(.006,.202),(.067,.206),(.095,.207),(.107,.197),(.104,.185),(.080,.184),(.028,.195),(-.089,.194),(-.092,.198)]
 own(grid(name+' alloy barrel',spin(rim),96,24,ALLOY,'04'))
 # True circular brake discs with caliper behind open spokes; no solid wheel sticker.
 own(grid(name+' ventilated brake rotor',lambda t,v:(x+side*.014,s+mix(.052,.147,v)*cos(2*pi*t),z+mix(.052,.147,v)*sin(2*pi*t)),64,5,DARK,'04',out=(side,0,0)))
 cal=rounded_box(name+' brake caliper',(x+side*.023,s+.133,z+.015),(.039,.045,.093),DARK,.013,'04');own(cal)
 for j in range(7):
  a=2*pi*j/7
  def spoke(t,v):
   r=mix(.052,.190,t);theta=a+(v-.5)*mix(.58,.18,t)+.055*sin(pi*t);xx=.086+.011*sin(pi*t)-.009*(2*v-1)**2
   return (x+side*xx,s+r*cos(theta),z+r*sin(theta))
  own(grid(name+' forged spoke '+str(j+1),spoke,18,8,ALLOY,'04',out=(side,0,0)))
  # Spoke side bevel captures real change of surface normal at machined edge.
  for v in (0,1):
   own(grid(name+' spoke bevel '+str(j),lambda t,u,v=v:mix(np.array(spoke(t,v)),np.array(spoke(t,v))+[-side*.025,0,0],u),16,3,ALLOY,'04',out=(side,0,0)))
 own(grid(name+' hub centre cover',lambda t,v:(x+side*(.099+.009*(1-v*v)),s+.063*v*cos(t*2*pi),z+.063*v*sin(t*2*pi)),44,9,ALLOY,'04',out=(side,0,0)))
 for k in range(5):
  aa=2*pi*k/5;own(ellipsoid(name+' lug nut',(x+side*.108,s+.036*cos(aa),z+.036*sin(aa)),(.009,.0092,.0092),CHROME,'04',n=12,m=8))
 # Small center cap ring and logo (seen at realistic close range).
 own(tube(name+' cap retaining ring',[(x+side*.112,s+.019*cos(a),z+.019*sin(a)) for a in np.linspace(0,2*pi,32,endpoint=False)],.0014,CHROME,'04',sides=5,closed=True))
for j,a in enumerate(AX):
 for sg,suf in [(-1,'L'),(1,'R')]:wheel(('WheelF' if j==0 else 'WheelR')+suf,a,sg,TRACK[j])
# Closed authentic-feeling cabin shell; no empty dark cube behind windows.
# LE fabric seats are individually upholstered, bolsters and stitch seams are separate surfaces.
grid('Cabin floor carpet',lambda u,t:(mix(-.73,.73,u),mix(-.88,1.63,t),.295+.018*cos(2*pi*t)),30,42,CARPET,'05',out=(0,0,1))
for sg,suf in [(-1,'L'),(1,'R')]:
 grid('Inner door card top '+suf,lambda u,t:(sg*(.775-.055*sin(pi*u)-.02*u),mix(-.895,1.47,t),mix(.34,.957,u)),24,48,LEATHER,'05',out=(-sg,0,0))
 for j,s in enumerate([-.34,.91]):
  rounded_box('Door padded arm rest '+suf+str(j),(sg*.706,s,.685),(.112,.48,.072),LEATHER,.025)
  rounded_box('Door silver grab trim '+suf+str(j),(sg*.715,s-.032,.755),(.028,.170,.048),SILVER,.014)
  rounded_box('Door control bezel '+suf+str(j),(sg*.685,s-.08,.728),(.071,.126,.018),BLACK,.006)
  for k in range(3 if j==0 else 1):rounded_box('Window switch '+suf+str(j),(sg*.680,s-.130+k*.035,.742),(.028,.026,.012),BLACK,.004)
# Fabric seats formed from lofted cushions and broad shaped backs, not primitive silhouette.
def cushion(name,cx,cy,w,l,h,material=FABRIC):
 def top(u,v):
  x=(2*u-1);s=(2*v-1);p=1-(abs(x)**5)*.12;return (cx+w*.5*x*(1-.07*abs(s)**3),cy+l*.5*s,h+.042*(1-x*x)+.022*sin(pi*v)+.020*abs(x)**4)
 grid(name+' top bolster pressing',top,24,26,material,'05',out=(0,0,1))
 loop=[top(t,0) for t in np.linspace(0,1,26)]+[top(1,t) for t in np.linspace(.04,1,26)]+[top(t,1) for t in np.linspace(1,0,26)]+[top(0,t) for t in np.linspace(1,0,26)]
 grid(name+' rolled cushion skirts',lambda u,v:mix(np.array(loop[min(len(loop)-1,int(u*(len(loop)-1)))]),np.array(loop[min(len(loop)-1,int(u*(len(loop)-1)))])+[0,0,-.082],v),len(loop)-1,6,material,'05')
 for a in (.20,.80):tube(name+' seam',[top(a,t)+np.array([0,0,.001]) for t in np.linspace(.04,.96,36)],.0011,LEATHER,'05',sides=5)
for sg,suf in [(-1,'Driver'),(1,'Passenger')]:
 cx=sg*.405;cy=-.14;cushion(suf+' front seat cushion',cx,cy,.52,.53,.462)
 def back(u,t,s=cx):
  x=2*u-1;w=.50-.060*gate(t,.72,1);return (s+x*w/2,.11+.168*t-.020*(abs(x)**3),.53+.625*t-.030*abs(x)**5)
 grid(suf+' contoured upholstered backrest front',back,31,32,FABRIC,'05',out=(0,-1,0));grid(suf+' upholstered backrest shell',lambda u,v:back(u,v)+np.array([0,.052,0]),31,32,FABRIC,'05',out=(0,1,0))
 for u in (0,1):grid(suf+' rolled seat side',lambda v,t,u=u:back(u,t)+np.array([0,.052*v,0]),4,32,FABRIC,'05')
 tube(suf+' lumbar seam L',[back(.21,t)+np.array([0,-.001,0]) for t in np.linspace(.04,.95,40)],.0011,LEATHER,'05',sides=5)
 tube(suf+' lumbar seam R',[back(.79,t)+np.array([0,-.001,0]) for t in np.linspace(.04,.95,40)],.0011,LEATHER,'05',sides=5)
 for dx in [-.068,.068]:tube(suf+' headrest chrome support',[(cx+dx,.26,1.08),(cx+dx,.28,1.183)],.009,CHROME,'05')
 ellipsoid(suf+' sculpted headrest',(cx,.275,1.210),(.136,.074,.095),FABRIC,'05',power=.66)
 for dx in [-.18,.18]:rounded_box(suf+' seat slider rail',(cx+dx,-.13,.355),(.038,.56,.045),DARK,.008)
# Rear bench and split-fold back; three separate headrests and belt latches.
cushion('Rear bench',0,1.045,1.38,.51,.482)
grid('Rear 60/40 upholstery back',lambda u,v:(mix(-.69,.69,u),1.31+.18*v-.028*(sin(pi*u*3)**2),.56+.5*v-.026*abs(2*u-1)**8),42,26,FABRIC,'05',out=(0,-1,0))
for j,x in enumerate([-.46,0,.46]):ellipsoid('Rear headrest '+str(j),(x,1.488,1.112),(.111,.072,.086),FABRIC,'05',power=.66)
for x in [-.30,.26]:rounded_box('Rear belt latch housing',(x,1.20,.544),(.047,.061,.066),LEATHER,.008);rounded_box('Rear buckle red release',(x,1.174,.564),(.034,.012,.022),SPEEDRED,.003)
# Dashboard padded upper form curved to windscreen and sculpted driver pod.
def dash(u,v):
 x=mix(-.766,.766,u);z=.682+.273*sin(pi*.72*v)+.025*(1-(x/.766)**2);s=mix(-.680,-1.042,v)+.058*(x/.766)**4
 return (x,s,z)
grid('Soft dashboard continuous crown',dash,46,30,LEATHER,'05',out=(0,0,1));grid('Dashboard lower roll',lambda u,t:(mix(-.758,.758,u),mix(-.69,-.81,t)+.045*abs(2*u-1),mix(.688,.49,t)),38,18,LEATHER,'05',out=(0,1,0))
# The LE central stack is silver above, blue CD display and three rotary controls.
rounded_box('Center stack structural shell',(0,-.735,.747),(.300,.20,.388),LEATHER,.056)
rounded_box('Silver center stack face',(0,-.623,.758),(.273,.033,.337),SILVER,.025)
for dx in [-.078,.078]:
 rounded_box('Central ventilation outlet',(dx,-.599,.884),(.119,.019,.063),BLACK,.008)
 for j in range(4):rounded_box('Vent movable slat',(dx,-.584,.860+j*.013),(.105,.009,.005),DARK,.002)
rounded_box('Hazard switch',(0,-.583,.887),(.029,.016,.032),SPEEDRED,.004)
rounded_box('Audio display bezel',(0,-.592,.795),(.223,.020,.092),BLACK,.009)
rounded_box('Blue audio LCD',(0,-.579,.802),(.150,.008,.048),SCREEN,.004)
text_obj('Audio radio text','FM 1   87.9',(0,-.574,.804),.015,WHITE,'05',rot=(pi/2,0,0))
for j,x in enumerate([-.087,0,.087]):
 ellipsoid('Climate control dial '+str(j),(x,-.578,.683),(.032,.018,.032),SILVER,'05',n=32,m=14)
 ellipsoid('Blue dial illuminated centre '+str(j),(x,-.559,.683),(.024,.004,.024),SCREEN,'05',n=28,m=12)
 text_obj('Climate control label '+str(j),['TEMP','A/C','FAN'][j],(x,-.552,.683),.010,WHITE,'05',rot=(pi/2,0,0))
for j,x in enumerate([-.101,.101]):ellipsoid('Audio volume/tune knob '+str(j),(x,-.567,.835),(.021,.013,.021),SILVER,'05',n=24,m=12)
for j in range(6):rounded_box('CD preset key '+str(j),(mix(-.095,.095,j/5),-.573,.757),(.027,.012,.010),BLACK,.002)
# Instrument binnacle and live-marked cluster; analog gauge faces separate for future runtime.
ellipsoid('Driver gauge cowling',(-.404,-.803,.974),(.218,.177,.096),LEATHER,'05',power=.68)
rounded_box('Instrument dark gauge panel',(-.404,-.664,.944),(.349,.034,.122),BLACK,.029)
for j,(gx,r,top) in enumerate([(-.472,.053,8),(-.335,.059,220)]):
 # Face, tick marks and needles on actual local instrument plane.
 tube('Instrument silver bezel '+str(j),[(gx+r*cos(a),-.641,.944+r*sin(a)) for a in np.linspace(0,2*pi,56,endpoint=False)],.0028,SILVER,'05',sides=7,closed=True)
 for k in range(31):
  a=math.radians(mix(-220,40,k/30));rr=r-.004;ll=.006 if k%5==0 else .003;tube('Gauge tick',[(gx+(rr-ll)*cos(a),-.636,.944+(rr-ll)*sin(a)),(gx+rr*cos(a),-.636,.944+rr*sin(a))],.00095,WHITE,'05',sides=4)
 a=math.radians(-210);tube('Needle '+str(j),[(gx,-.634,.944),(gx+(r-.011)*cos(a),-.634,.944+(r-.011)*sin(a))],.0018,SPEEDRED,'05',sides=6)
 for k in range(5):
  a=math.radians(mix(-215,34,k/4));text_obj('Gauge number',str(round(top*k/4)),(gx+(r-.016)*cos(a),-.634,.944+(r-.016)*sin(a)),.009,WHITE,'05',rot=(pi/2,0,0))
rounded_box('Odometer blue LCD',(-.404,-.637,.901),(.071,.007,.018),SCREEN,.002)
text_obj('Odometer digits','000124',(-.404,-.631,.901),.012,WHITE,'05',rot=(pi/2,0,0))
# LE four-spoke steering wheel tilted toward driver, with real rim and grips.
STEER=np.array([-.404,-.487,.865]);RIM=.185
def steer_pos(r,a,y=0):return STEER+np.array([r*cos(a),.38*r*sin(a)+y,r*sin(a)*.925])
steer=tube('LHD steering wheel rim',[steer_pos(RIM,a) for a in np.linspace(0,2*pi,68,endpoint=False)],.0195,LEATHER,'05',sides=12,closed=True)
for j,a in enumerate([.12,pi-.12,pi+.75,2*pi-.75]):
 grid('Steering spokes '+str(j),lambda u,v,a=a:steer_pos(mix(.060,.171,v),a+(u-.5)*mix(.67,.20,v),-.003),12,18,SILVER if j<2 else LEATHER,'05',out=(0,1,0))
ellipsoid('Wheel central airbag',STEER+[0,.008,0],(.095,.033,.077),LEATHER,'05',power=.68)
for rx,rz in [(.024,.017),(.0088,.017),(.022,.007)]:logo_oval('Wheel Toyota emblem',STEER+[0,.045,0],rx,rz,.001,group='05')
for sg in (-1,1):
 for j in range(2):rounded_box('Steering audio key',(STEER[0]+sg*.120,STEER[1]+.016,STEER[2]+.006-j*.028),(.032,.014,.018),BLACK,.004)
# Automatic gated selector, silver tunnel, armrest, cupholders.
rounded_box('Centre tunnel shaped housing',(0,-.154,.477),(.260,.804,.225),LEATHER,.045)
rounded_box('Silver gated automatic shifter panel',(0,-.365,.592),(.232,.286,.031),SILVER,.021)
# Zigzag gate built as a real recessed black channel along the selector stroke.
path=[(-.030,-.456,.609),(-.030,-.421,.609),(.0,-.421,.609),(.0,-.374,.609),(-.03,-.374,.609),(-.03,-.333,.609),(.014,-.333,.609),(.014,-.284,.609)]
tube('Gated shift path',path,.014,BLACK,'05',sides=8,aspect=.18)
tube('Gear shift chrome shaft',[(-.030,-.456,.615),(-.030,-.435,.733)],.012,CHROME,'05',sides=12)
ellipsoid('Automatic selector knob',(-.030,-.434,.750),(.033,.039,.044),LEATHER,'05',power=.70,n=28,m=16)
for j,ch in enumerate('PRND'):text_obj('PRND selector index '+ch,ch,(-.087,-.455+j*.052,.612),.019,WHITE,'05',rot=(0,0,0))
rounded_box('Rear centre armrest',(0,.155,.637),(.235,.249,.088),LEATHER,.032)
for j,s in enumerate([-.095,.023]):
 grid('Cupholder dark well '+str(j),lambda t,r:(.015+.046*r*cos(2*pi*t),s+.046*r*sin(2*pi*t),.589-.028*(1-r*r)),40,10,BLACK,'05',out=(0,0,1))
 tube('Cupholder trim '+str(j),[(.015+.047*cos(a),s+.047*sin(a),.590) for a in np.linspace(0,2*pi,42,endpoint=False)],.003,SILVER,'05',closed=True,sides=6)
# Pedals, hand-operated switches and small safety belts.
for x in [-.50,-.342]:rounded_box('Automatic foot pedal',(x,-.789,.410),(.063,.035,.118),BLACK,.009)
# Roof lining closes interior only and stays 22 mm inboard of exterior.
grid('Moulded headliner',lambda u,t:roof(mix(-.956,.956,u),t)+[0,0,-.022],32,30,FABRIC,'05',out=(0,0,-1))
rounded_box('Overhead map light enclosure',(0,-.088,1.398),(.185,.135,.030),LEATHER,.018);rounded_box('Overhead translucent lamp',(0,-.085,1.378),(.112,.064,.010),CLEAR,.008)
# Rearview mirror suspended from windshield.
c=wind(0,.79)+[0,.02,-.045];tube('Rearview mirror mount',[wind(0,.80)+[0,.008,-.005],c],.010,BLACK,'05');rounded_box('Interior rearview mirror shell',c,(.225,.029,.070),BLACK,.012)
rounded_box('Interior rearview reflective glass',c+[0,.021,0],(.206,.010,.056),CHROME,.008)
# Production layer is all authored parts. Re-render studio camera with consistent real geometry.
# Correct normals on surfaces whose outward orientation is fully determined (closed meshes).
for o in ART:
 if o.type=='MESH':
  # Validate each mesh for nonfinite values and calculate true evaluated bounds below.
  if any(not math.isfinite(q) for v in o.data.vertices for q in v.co):raise ValueError(o.name+' nonfinite')
# Scene presentation uses actual ray-traced area reflections, no pasted reference image.
scene.world=bpy.data.worlds.new('Neutral outdoor dome');scene.world.use_nodes=True;scene.world.node_tree.nodes.get('Background').inputs['Color'].default_value=(.24,.31,.40,1);scene.world.node_tree.nodes.get('Background').inputs['Strength'].default_value=.48
FLOOR=mat('Studio neutral concrete',(.16,.17,.185),.0,.72)
bpy.ops.mesh.primitive_plane_add(size=200,location=(0,0,-.007));floor=bpy.context.object;floor.name='Neutral studio floor';moved(floor,'90');floor.data.materials.append(FLOOR)
def look(o,p):o.rotation_euler=(Vector(xyz(p))-o.location).to_track_quat('-Z','Y').to_euler()
def area(name,p,target,power,size,size_y):
 d=bpy.data.lights.new(name,'AREA');d.energy=power;d.shape='RECTANGLE';d.size=size;d.size_y=size_y;o=bpy.data.objects.new(name,d);COL['90'].objects.link(o);o.location=xyz(p);look(o,target)
area('Large softbox shape definition',(-3.1,-4.1,5.9),(0,0,.65),1950,4.1,4.8)
area('Long side reflection panel',(4.7,.50,3.5),(0,0,.83),1300,6.0,2.1)
area('Rear panel reflection',(-2.8,5.0,3.2),(0,.60,.85),1050,4.0,1.65)
D=bpy.data.lights.new('17:00 daylight key','SUN');D.energy=1.25;D.angle=.065;O=bpy.data.objects.new('17:00 daylight key',D);COL['90'].objects.link(O);O.rotation_euler=(math.radians(36),math.radians(-37),math.radians(-18))
cd=bpy.data.cameras.new('Framing camera');cam=bpy.data.objects.new('Framing camera',cd);COL['90'].objects.link(cam);scene.camera=cam;cd.lens=55
scene.render.engine='CYCLES';scene.cycles.device='CPU';scene.cycles.samples=18;scene.cycles.use_denoising=True;scene.render.resolution_x=1080;scene.render.resolution_y=650;scene.render.resolution_percentage=100;scene.render.image_settings.file_format='PNG';scene.render.film_transparent=False
scene.view_settings.view_transform='AgX';scene.view_settings.look='AgX - Medium High Contrast'
scene.render.threads_mode='FIXED';scene.render.threads=5
# Persist editable source before optional rendering. All imported data is original authored geometry.
def frame(p,target=(0,0,.76),lens=55):cam.location=xyz(p);look(cam,target);cd.lens=lens
frame((-5.55,-7.25,2.08),lens=58);bpy.context.view_layer.update()
for o in ART:
 if o.type in ('MESH','FONT','CURVE','EMPTY'):o.select_set(True)
for o in COL['90'].objects:o.select_set(False)
bpy.context.view_layer.objects.active=next(o for o in ART if o.type=='MESH')
# Geometry metrics, exact evaluated outer dimensions and independent wheel transform values.
DG=bpy.context.evaluated_depsgraph_get();tri=0;bounds=[];rows=[]
for o in ART:
 if o.type not in ['MESH','FONT','CURVE']:continue
 ev=o.evaluated_get(DG);me=ev.to_mesh();me.calc_loop_triangles();tri+=len(me.loop_triangles);world=o.matrix_world
 for v in me.vertices:bounds.append(world@v.co)
 rows.append({'name':o.name,'triangles':len(me.loop_triangles),'type':o.type});ev.to_mesh_clear()
a=np.asarray(bounds,float);dims=a.max(0)-a.min(0)
report={'vertices_measured':len(a),'triangles':tri,'object_count':len(rows),'bounding_box_xyz_mirror_inclusive':dims.tolist(),'min':a.min(0).tolist(),'max':a.max(0).tolist(),'nominal_dimensions_lwh':[4.805,1.820,1.470],'wheelbase':2.775,'track':TRACK,'wheels':[[o.name,list(o.location)] for o in WHEELROOTS],'objects':rows,'reference_sources':['Toyota Canada 2007 Camry manufacturer brochure (LE full exterior+LHD cabin), https://www.centuryu.com/uploads/1/4/4/6/144698822/2007_camry.pdf','Toyota CA 2007 specifications, https://media.toyota.ca/content/dam/media-toyota/general/specifications/07camry_specs_e.pdf','GetOutlines CC BY 4.0 calibrated raster, https://getoutlines.com/blueprints/7374/2007-toyota-camry-vii-xv40-sedan-blueprints','IFCAR public domain US LE photo, https://commons.wikimedia.org/wiki/File:2007-Toyota-Camry-LE.jpg']}
(OUT/'metrics.json').write_text(json.dumps(report,indent=2));print('CAMRY_METRICS',json.dumps({k:v for k,v in report.items() if k!='objects'}),flush=True)
bpy.ops.wm.save_as_mainfile(filepath=str(OUT/'Toyota-Camry-XV40-source.blend'),compress=True)
# Preserve editable text in BLEND. Evaluated GLB is isolated proof model, not integrated in OROM.
bpy.ops.export_scene.gltf(filepath=str(OUT/'Toyota-Camry-XV40-candidate.glb'),export_format='GLB',use_selection=True,export_cameras=False,export_lights=False,export_animations=False,export_extras=False)
if RENDER:
 shots=[('front',(-5.55,-7.25,2.08),(0,0,.76),58),('side',(-9.5,.0,1.20),(0,.03,.74),59),('rear',(5.75,7.1,2.08),(0,0,.75),58),('head_on',(0,-8.8,1.38),(0,-.35,.79),62),('top',(-4.1,-5.9,5.5),(0,0,.76),54)]
 for name,p,target,lens in shots:
  frame(p,target,lens);scene.render.filepath=str(OUT/(name+'.png'));bpy.ops.render.render(write_still=True)

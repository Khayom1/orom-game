"""Focused reference review: coherent stamped bumper/hood/deck geometry, true new optics, LHD cabin crown and cluster.
Loads only isolated authored V6 master. No repository gameplay or third-party geometry."""
import bpy,math,numpy as np,sys,ast,bisect
from pathlib import Path
from math import sin,cos,pi,sqrt
from mathutils import Vector
from mathutils.geometry import delaunay_2d_cdt
p=Path(sys.argv[sys.argv.index('--')+1]);OUT=Path(sys.argv[sys.argv.index('--')+2]);OUT.mkdir(exist_ok=True,parents=True)
bpy.ops.wm.open_mainfile(filepath=str(p),load_ui=False);bpy.context.view_layer.update()
COL={c.name[:2]:c for c in bpy.data.collections if c.name[:2].isdigit()};ART=[]
need={'moved','xyz','mesh','grid','tube','mix','smooth','q','gate','interp','belt','bottom','side_width','face_s_front','face_s_rear','side_p','front_p','rear_p','dense','inside','area2','poly_surface','shrink','cap_poly','frame_aperture','reflector','ribbon','ellipsoid','rounded_box','patch_rect','mat','roundloop','logo_oval','text_obj','warp','wind','backglass','roof','bonnet','deck'}
for path in (p.parents[1]/'model.py',p.parents[1]/'refine.py'):
 for n in ast.parse(path.read_text()).body:
  if isinstance(n,ast.FunctionDef) and n.name in need:exec(compile(ast.Module(body=[n],type_ignores=[]),str(path),'exec'),globals())
  elif isinstance(n,ast.Assign) and any(isinstance(t,ast.Name) and t.id in {'FRONT','REAR','AX','TRACK','TIRE_R','TIRE_W','BODY_W','HMAX','WIDTH','BELT','LOW'} for t in n.targets):exec(compile(ast.Module(body=[n],type_ignores=[]),str(path),'exec'),globals())
PAINT=bpy.data.materials['Toyota magnetic grey metallic 1G3'];BLACK=bpy.data.materials['Moulded black ABS'];SEAL=bpy.data.materials['EPDM matte weather seal'];CHROME=bpy.data.materials['Chrome plated brightwork'];RED=bpy.data.materials['Ruby lens acrylic'];CLEAR=bpy.data.materials['White reflector lens'];AMBER=bpy.data.materials['Amber signal lens'];LENS=bpy.data.materials['Optical polycarbonate clear lens'];SILVER=bpy.data.materials['Camry console satin silver'];LEATHER=bpy.data.materials['Charcoal soft interior moulding'];WHITE=bpy.data.materials['Instrument scale white'];SCREEN=bpy.data.materials['Backlit sea-blue LCD'];SPEEDRED=bpy.data.materials['Needle orange-red'];DARK=bpy.data.materials['Dark wheel recess / brake']
PLATE=bpy.data.materials['White reflectance plate']
GRILLE_DARK=mat('LE graphite molded grille blades',(.055,.060,.066),.26,.34,.10)
OPTIC=mat('Optical machined silver reflector',(.72,.77,.80),.53,.24,.06)
REAR_WHITE=mat('Rear clear inner horizontal lens band',(.45,.48,.50),.18,.30,.05)
LOWER_MOLD=mat('LE interior silver grey lower moulding',(.21,.225,.238),.09,.58)
# Real rounded shell corners, no dents. Section field preserves x/z and outer joins and homological axle datum.
def ff(u,v,off=0):
 r=front_p(u,v,off);e=abs(u);sedge=face_s_front(v);c=FRONT+.055*((v-.48)/.58)**2;power=mix(3.65,5.25,gate(v,.42,.94));delta=(sedge-c)*(e**power-e**2.65)+.045*(1-gate(v,.0,.23))*(1-e**2);r[1]+=delta;return r

def rr(u,v,off=0):
 r=rear_p(u,v,off);e=abs(u);sedge=face_s_rear(v);c=REAR-.055*((v-.52)/.52)**2;power=mix(4.1,5.8,gate(v,.41,.94));r[1]+=(sedge-c)*(e**power-e**2.65);return warp(*r)
# All compound body joins recalculated together at hood and trunk front/rear ends.
def bonnet_new(u,t):
 a=bonnet(u,t);a[1]+=(ff(u,1)[1]-front_p(u,1)[1])*(1-t)**1.5
 # broad Camry central hood stamping and restrained twin shoulder creases taper into cowl; no damage-shaped relief.
 e=abs(u);crest=(.012*(1-e**2)+.0065*math.exp(-((e-(.68+.06*t))/.105)**2))*sin(pi*t)**1.2
 a[2]+=crest;return a

def deck_new(u,t):
 a=deck(u,t);a[1]+=(rr(u,1)[1]-rear_p(u,1)[1])*t**1.5;a[2]+=.012*sin(pi*t)*(1-abs(u)**2);return a
# Replace actual clear cut surfaces, no decals or shape masks.
remove_prefix=('Front bumper and upper grille fascia','Rear bumper and tail aperture fascia','Main grille','Lower intake','RH lower trim','LH lower trim','Swept LE horizontal grille blade','Lower side grille slat','Headlamp black surround','Headlamp silver housing','Parabolic optic','Optic chrome ring','Halogen bulb glass','Amber corner reflector','Signal prism flute','Clear outer headlamp lens','Headlight weatherseal','Tail housing return','Red rear light lens','Clear rear combination insert','Tail horizontal internal guide','Tail seal','Joined rear combination corner','Tail corner clear indicator','Joined tail optical','Rear low bumper reflector','Trunk lid curved lower shut line','Rear stamped plate garnish','Rear bumper fascia shut line','Rear quarter bumper shut line','Front bumper to wing line','Front Toyota oval','Rear Toyota oval','Front plate bracket','Rear license stamping inset','Rear plate backing','Front Tajik plate','Rear Tajik plate','Front number label','Rear number label','Trunk left CAMRY badge','Trunk right LE badge','Hood','Trunk lid')
for o in list(bpy.data.objects):
 if o.name.startswith(remove_prefix):bpy.data.objects.remove(o,do_unlink=True)
# Genuine reshaped panels, matching sections at physical corners with actual shutline gap.
for name,fn,w in [('Hood',bonnet_new,.765),('Trunk lid',deck_new,.752)]:
 grid(name,lambda u,v,fn=fn,w=w:fn(mix(-w+.002,w-.002,u),mix(.003,.997,v)),48,46,PAINT,out=(0,0,1))
 for sg,suf in [(-1,'L'),(1,'R')]:
  grid(name+' outer shoulder '+suf,lambda u,v,fn=fn,w=w,sg=sg:fn(sg*mix(w+.002,1,u),v),16,46,PAINT,out=(0,0,1))
  tube(name+' long shut line '+suf,[fn(sg*w,t)+[0,0,-.001] for t in np.linspace(.004,.996,64)],.0016,SEAL,'02',sides=6)
 for vt in [0.,1.]:tube(name+' transverse seal',[fn(u,vt)+[0,0,-.001] for u in np.linspace(-w,w,64)],.0016,SEAL,'02',sides=6)
GRILLE=roundloop([(-.54,.862),(-.49,.90),(-.19,.90),(-.08,.87),(.08,.87),(.19,.90),(.49,.90),(.54,.862),(.39,.63),(.32,.59),(-.32,.59),(-.39,.63)],.07)
INTAKE=roundloop([(-.43,.16),(-.36,.10),(.36,.10),(.43,.16),(.43,.285),(.30,.30),(-.30,.30),(-.43,.285)],.08)
LAMP=roundloop([(.475,.648),(.548,.806),(.728,.906),(.928,.957),(.986,.923),(.974,.801),(.885,.732),(.689,.665),(.526,.622)],.10)
VENT=roundloop([(.665,.146),(.923,.150),(.942,.264),(.886,.300),(.678,.284),(.629,.230)],.14)
TAIL=roundloop([(.390,.651),(.470,.852),(.665,.914),(.929,.909),(.995,.823),(.983,.728),(.873,.661),(.642,.628),(.485,.601)],.12)
mirror=lambda p:[(-x,y) for x,y in p[::-1]]
domain=[(-1.,0),(1.,0),(1.,1),(-1.,1)]
poly_surface('Front bumper and upper grille fascia',domain,[GRILLE,INTAKE,LAMP,mirror(LAMP),VENT,mirror(VENT)],ff,PAINT,out=(0,-1,0),step=.023)
poly_surface('Rear bumper and tail aperture fascia',domain,[TAIL,mirror(TAIL)],rr,PAINT,out=(0,1,0),step=.023)
# Three broad dark horizontal LE grille fins and fine restrained reflective perimeter.
for po,n in [(GRILLE,'Main grille'),(INTAKE,'Lower intake'),(VENT,'RH lower trim'),(mirror(VENT),'LH lower trim')]:
 frame_aperture(n+' return',po,ff,BLACK,.039);cap_poly(n+' recessed dark backing',shrink(po,.984),ff,BLACK,-.041)
 tube(n+' reveal',[ff(*z,.002) for z in dense(po,.017)],.0021,GRILLE_DARK if n=='Main grille' else BLACK,'03',closed=True,sides=7)
for i,(v,span) in enumerate([(.640,.335),(.710,.402),(.785,.457),(.858,.493)]):
 ribbon('Swept LE horizontal grille blade '+str(i+1),ff,-span,span,lambda u,v=v:v+.026*(abs(u)/.54)**1.45,.028,GRILLE_DARK,offset=.005)
 # Hairline metal accent is narrower than physical blade, as on factory trim.
 ribbon('LE grille fine leading edge '+str(i+1),ff,-span*.98,span*.98,lambda u,v=v:v+.026*(abs(u)/.54)**1.45+.007,.005,CHROME,offset=.006)
for j,v in enumerate([.126,.160,.197,.234,.271]):ribbon('Lower intake horizontal bar '+str(j),ff,-.40,.40,lambda u,v=v:v+.014*abs(u),.010,BLACK,offset=-.004)
for sg,suf in [(-1,'L'),(1,'R')]:
 for j,v in enumerate([.181,.221,.261]):ribbon('Lower side grille slat '+suf,ff,sg*.69,sg*.90,lambda u,v=v:v+.016*abs(u),.012,BLACK,offset=-.012)
 po=LAMP if sg>0 else mirror(LAMP);frame_aperture('Headlamp black surround '+suf,po,ff,BLACK,.058);cap_poly('Headlamp silver housing '+suf,shrink(po,.972),ff,OPTIC,-.059)
 # Authored full optical bowl geometry and realistic silver inner framing. Lens footprint recalibrated.
 for i,(uc,vc,ru,rv) in enumerate([(.642,.750,.092,.093),(.785,.816,.085,.083)]):
  reflector('Parabolic optic '+suf+str(i),ff,sg*uc,vc,ru,rv,.038,OPTIC)
  tube('Optic chrome ring '+suf+str(i),[ff(sg*(uc+ru*cos(a)),vc+rv*sin(a),-.0035) for a in np.linspace(0,2*pi,52,endpoint=False)],.0031,OPTIC,'03',closed=True,sides=7)
  reflector('Halogen bulb glass '+suf+str(i),ff,sg*uc,vc,.026,.028,.010,CLEAR)
 amber=roundloop([(.882,.771),(.932,.950),(.974,.923),(.960,.808),(.927,.755)],.14);amber=amber if sg>0 else mirror(amber)
 cap_poly('Amber corner reflector '+suf,amber,ff,AMBER,-.014)
 # Outer cover is actual smooth lens shell; no black projected texture covers the aperture.
 cap_poly('Clear outer headlamp lens '+suf,shrink(po,.995),ff,LENS,.003,group='02',step=.018)
 tube('Headlight weatherseal '+suf,[ff(*z,.0035) for z in dense(po,.019)],.0016,SEAL,'03',closed=True,sides=6)
 # Factory-like rear red carrier with true hole for narrower translucent clear band: no z-fighting overlapping red/white face.
 po=TAIL if sg>0 else mirror(TAIL);band=roundloop([(.444,.751),(.519,.808),(.696,.848),(.924,.845),(.962,.814),(.924,.784),(.676,.787),(.537,.763)],.10);band=band if sg>0 else mirror(band)
 frame_aperture('Tail housing return '+suf,po,rr,BLACK,.032,out=(0,1,0))
 poly_surface('Red rear light lens '+suf,po,[band],lambda u,v:rr(u,v,.0035),RED,'03',out=(0,1,0),step=.015)
 cap_poly('Clear rear combination insert '+suf,band,rr,REAR_WHITE,.0035,out=(0,1,0),step=.014)
 tube('Tail seal '+suf,[rr(*z,.002) for z in dense(po,.018)],.0018,SEAL,'03',closed=True,sides=6)
 # Same section parameter at rear face/side border; adjacent bands share exact edges, no overlapping ribbons.
 def wrap(t,w,off=.006):
  v=mix(mix(.735,.780,gate(t,.4,1.)),mix(.887,.900,gate(t,.4,1.)),w)
  if t<.26:return rr(sg*mix(.9805,1,t/.26),v,off)
  s=mix(face_s_rear(v),1.932,(t-.26)/.74);return warp(*side_p(s,v,sg,off))
 for name,v0,v1,mat_ in [('lower red',0,.46,RED),('clear',.46,.76,REAR_WHITE),('upper red',.76,1,RED)]:grid('Integrated rear wrap '+name+' '+suf,lambda u,v,a=v0,b=v1:wrap(u,mix(a,b,v)),48,7,mat_,'03',out=(sg,1,0))
 # understated lower reflector, genuine recess line and no lit colour.
 poly_surface('Rear low bumper reflector '+suf,[(sg*.65,.20),(sg*.88,.19),(sg*.90,.22),(sg*.66,.24)],[],lambda u,v:rr(u,v,.003),bpy.data.materials['Unlit red reflectance lower bumper'],'03',out=(0,1,0),step=.022)
# Reposition branding/plate/bracket on new curved skin, preserving physical front/rear shape.
for fn,sg,label in [(ff,-1,'Front'),(rr,1,'Rear')]:
 c=fn(0,.862 if sg<0 else .878,.017)
 for j,(rx,rz) in enumerate([(.052,.037),(.019,.035),(.048,.015)]):logo_oval(label+' Toyota oval '+str(j),c,rx,rz,sg*.004)
patch_rect('Front plate bracket',ff(0,.48,.008),.315,.149,.005,BLACK)
patch_rect('Rear license stamping inset',rr(0,.625,-.005),.362,.175,.009,PAINT,forward=False)
patch_rect('Rear plate backing',rr(0,.625,.006),.340,.148,.005,BLACK,forward=False)
patch_rect('Front Tajik plate',ff(0,.48,.013),.292,.112,.004,PLATE)
patch_rect('Rear Tajik plate',rr(0,.625,.015),.292,.112,.004,PLATE,forward=False)
text_obj('Front number label','0500 SS 01',ff(0,.48,.018),.035,BLACK,rot=(pi/2,0,pi));text_obj('Rear number label','0500 SS 01',rr(0,.625,.020),.035,BLACK,rot=(pi/2,0,0))
text_obj('Trunk left CAMRY badge','CAMRY',rr(-.58,.886,.007),.036,CHROME,rot=(pi/2,0,0));text_obj('Trunk right LE badge','LE',rr(.60,.891,.007),.039,CHROME,rot=(pi/2,0,0))
pmap=[(-.54,.88),(-.48,.75),(-.42,.61),(-.37,.57),(-.28,.555),(.28,.555),(.37,.57),(.42,.61),(.48,.75),(.54,.88)]
tube('Trunk lid curved lower shut line',[rr(u,interp(pmap,u),.002) for u in np.linspace(-.54,.54,94)],.0018,SEAL,'02',sides=6)
grid('Rear stamped plate garnish',lambda u,v:rr(mix(-.34,.34,u),mix(.762,.802,v),.004+.014*sin(pi*v)*sin(pi*u)**.45),35,8,PAINT,'01',out=(0,1,0))
tube('Rear bumper fascia shut line',[rr(u,.455+.037*abs(u)**1.8,.002) for u in np.linspace(-1,1,100)],.0018,SEAL,'02',sides=6)
# Native cabin fidelity: actual shaped 3-gauge cluster, true open cowling, broad silver centre stack, four-spoke airbag.
for o in list(bpy.data.objects):
 if o.name.startswith(('Driver gauge cowling','Instrument dark gauge panel','Instrument silver bezel','Gauge tick','Gauge number','Needle ','Odometer blue LCD','Odometer digits','Center stack structural shell','Silver center stack face','Wheel central airbag')):bpy.data.objects.remove(o,do_unlink=True)
# Sweeping upper instrument cover. Not a solid ellipsoid covering the gauges; physical open-front cavity.
def arch(t):
 x=mix(-.615,-.193,t);z=.925+.123*sin(pi*t)**.72;return np.array([x,-.661,z])
grid('LE molded instrument hood curved shell',lambda t,u:arch(t)+np.array([0,-.140*u,.025*sin(pi*u)]),60,12,LEATHER,'05',out=(0,0,1))
# Visible arched fascia with filled recessed black back, actual round gauge rims.
poly=[(-.611,.907),(-.605,.955),(-.565,1.014),(-.496,1.045),(-.404,1.057),(-.313,1.045),(-.243,1.014),(-.200,.955),(-.195,.907),(-.260,.904),(-.547,.904)]
poly=roundloop(poly,.09);poly_surface('LE arched instrument cluster actual face',poly,[],lambda x,z:(x,-.646+.012*abs((x+.404)/.21)**2,z),BLACK,'05',out=(0,1,0),step=.012)
for j,(gx,gz,r,top) in enumerate([(-.520,.975,.050,8),(-.404,.977,.066,220),(-.292,.972,.044,100)]):
 tube('Instrument silver bezel '+str(j),[(gx+r*cos(a),-.638,gz+r*sin(a)) for a in np.linspace(0,2*pi,60,endpoint=False)],.0022,SILVER,'05',sides=7,closed=True)
 for k in range(31 if j<2 else 17):
  count=30 if j<2 else 16;a=math.radians(mix(-221,41,k/count));ra=r-.004;l=.007 if k%5==0 else .0035;tube('Gauge tick '+str(j),[(gx+(ra-l)*cos(a),-.634,gz+(ra-l)*sin(a)),(gx+ra*cos(a),-.634,gz+ra*sin(a))],.00085,WHITE,'05',sides=5)
 a=math.radians(-214);tube('Needle '+str(j),[(gx,-.631,gz),(gx+(r-.014)*cos(a),-.631,gz+(r-.014)*sin(a))],.0018,SPEEDRED,'05',sides=7)
 ellipsoid('Needle pivot '+str(j),(gx,-.629,gz),(.006,.005,.006),BLACK,'05',n=14,m=8)
 for k in range(5):
  a=math.radians(mix(-216,34,k/4));text_obj('Gauge number '+str(j),str(round(top*k/4)),(gx+(r-.016)*cos(a),-.631,gz+(r-.016)*sin(a)),.009,WHITE,'05',rot=(pi/2,0,0))
rounded_box('Odometer blue LCD',(-.404,-.633,.927),(.054,.007,.014),SCREEN,.002);text_obj('Odometer digits','000124',(-.404,-.626,.927),.010,WHITE,'05',rot=(pi/2,0,0))
# Continuous Camry centre console silver face follows dashboard, curved taper around actual switches.
def stack(u,v):
 x=(u*2-1);half=mix(.127,.149,sin(pi*v*.83));z=mix(.610,.948,v);s=-.616+.016*(1-v)-.009*abs(x)**2;return (x*half,s,z)
grid('LE continuous tapered centre stack silver fascia',stack,28,32,SILVER,'05',out=(0,1,0))
for sg in (-1,1):grid('LE centre stack molded perimeter',lambda u,v,sg=sg:(sg*mix(abs(stack(1 if sg>0 else 0,v)[0]),abs(stack(1 if sg>0 else 0,v)[0])+.024,u),stack(1 if sg>0 else 0,v)[1]-.028*u,stack(1 if sg>0 else 0,v)[2]),6,32,LEATHER,'05',out=(0,1,0))
# Passenger glove box and lower dash body trim, side vents and controls.
for sg in (-1,1):
 # sculpted lower moulding with dash junction seam
 grid('Lower silver grey passenger/driver dash trim '+str(sg),lambda u,v:(sg*mix(.164,.755,u),mix(-.662,-.626,v)-.030*gate(u,.70,1),mix(.53,.675,v)+.015*sin(pi*u)),30,15,LOWER_MOLD,'05',out=(0,1,0))
 xc=sg*.660;rounded_box('Dashboard side vent housing '+str(sg),(xc,-.613,.875),(.128,.024,.104),SILVER,.011)
 rounded_box('Dashboard recessed air outlet '+str(sg),(xc,-.597,.875),(.106,.015,.083),BLACK,.007)
 for k in range(5):rounded_box('Side vent real movable slat '+str(sg),(xc,-.585,.842+k*.016),(.092,.008,.005),DARK,.002)
 rounded_box('Air outlet direction thumb tab '+str(sg),(xc+.013,-.578,.873),(.019,.005,.020),SILVER,.004)
# Actual glove box opening seam and recessed pull, separate molded lid.
glove=roundloop([(.184,.52),(.728,.52),(.733,.655),(.195,.655)],.12)
tube('Passenger glove box actual outline',[(x,-.619,z) for x,z in dense(glove,.024)],.0018,SEAL,'05',closed=True,sides=6)
rounded_box('Passenger glove box handle',(.460,-.602,.622),(.112,.014,.023),BLACK,.006)
# More faithful broad four-spoke steering airbag pad shape; retained existing rim and control placement.
STEER=np.array([-.404,-.487,.865]);air=roundloop([(-.100,-.055),(-.089,.058),(-.052,.080),(.052,.080),(.089,.058),(.100,-.055),(.057,-.083),(-.057,-.083)],.15)
def air_surface(x,z):return (STEER[0]+x,STEER[1]+.037+.012*(1-(x/.103)**2)*(1-(z/.088)**2),STEER[2]+z)
poly_surface('LE molded steering wheel broad airbag cover',air,[],air_surface,LEATHER,'05',out=(0,1,0),step=.013)
for sg in (-1,1):
 po=roundloop([(sg*.076,.055),(sg*.150,.066),(sg*.160,.016),(sg*.121,-.050),(sg*.081,-.047)],.12)
 poly_surface('LE silver steering side spoke moulding '+str(sg),po,[],lambda x,z:(STEER[0]+x,STEER[1]+.026+.012*(1-abs(x)/.17),STEER[2]+z),SILVER,'05',out=(0,1,0),step=.010)
# Preserve current wheel station anchors and actual all-source geometry. Reconcile source normals across curved fascia joins.
for o in list(bpy.data.objects):
 if o.type!='MESH':continue
 nm=o.name.lower();kind=('front' if 'front bumper and upper grille fascia' in nm else 'rear' if 'rear bumper and tail aperture fascia' in nm else 'sidefront' if 'front wing ' in nm else 'siderear' if 'rear quarter ' in nm else '')
 if not kind:continue
 me=o.data;w=o.matrix_world;nr=w.to_3x3().inverted().transposed();iv=nr.inverted();ls=[]
 for v in me.vertices:
  a=w@v.co;n=nr@v.normal;n.normalize();sg=1 if a.x>0 else -1;s=-a.y;vv=max(0,min(1,(a.z-.25)/.68))
  if kind=='front':wt=gate(abs(a.x)/max(.69,side_width(face_s_front(vv),a.z)),.83,.995);tar=Vector((sg*.905,.425,n.z))
  elif kind=='rear':wt=gate(abs(a.x)/max(.71,side_width(face_s_rear(vv),a.z)),.78,.985);tar=Vector((sg*.918,-.398,n.z))
  elif kind=='sidefront':wt=1-gate(s,-2.00,-1.85);tar=Vector((sg*.905,.425,n.z))
  else:wt=gate(s,1.98,2.15);tar=Vector((sg*.918,-.398,n.z))
  tar.normalize();n=n.lerp(tar,wt);n.normalize();ls.append(iv@n)
 me.normals_split_custom_set_from_vertices(ls);me.update()
# Keep text geometry efficient (new label objects were created in this focused revision).
for o in ART:
 if o.type=='FONT':o.data.extrude=0.;o.data.bevel_depth=0.;o.data.resolution_u=3
bpy.context.view_layer.update();bpy.ops.wm.save_as_mainfile(filepath=str(OUT/'Toyota-Camry-XV40-source.blend'),compress=True);print('V7 authored reinforcement objects',len(ART),flush=True)

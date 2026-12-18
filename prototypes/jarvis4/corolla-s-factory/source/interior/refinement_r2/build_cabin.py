"""Original, meter-scale Corolla S cabin. Blender 4.3+: blender -b -P build_cabin.py
Run artwork.py once first (Pillow/DejaVu). Local frames: X right, Y forward, Z up."""
import bpy, math, os, sys
from math import sin,cos,pi,sqrt,radians
from mathutils import Vector
from pathlib import Path
O=Path(__file__).resolve().parent
bpy.ops.wm.read_factory_settings(use_empty=True)
V=Vector; X=V((1,0,0));Y=V((0,1,0));Z=V((0,0,1))
def norm(q):return V(q).normalized()
def lin(c):return c/12.92 if c<.04045 else ((c+.055)/1.055)**2.4
M={}
def mat(k,rgb,rough=.6,metal=0.,file=None):
 m=bpy.data.materials.new('Cabin · '+k);m.use_nodes=True;b=m.node_tree.nodes.get('Principled BSDF')
 cl=tuple(lin(i/255) for i in rgb)+(1,);b.inputs['Base Color'].default_value=cl;b.inputs['Roughness'].default_value=rough;b.inputs['Metallic'].default_value=metal;m.diffuse_color=cl
 if file:
  im=bpy.data.images.load(str(O/file),check_existing=True);im.pack();im.filepath='//'+file;n=m.node_tree.nodes.new('ShaderNodeTexImage');n.image=im;m.node_tree.links.new(n.outputs['Color'],b.inputs['Base Color'])
 M[k]=m
for row in [('upper',(57,58,60),.78),('fascia',(55,56,58),.60),('lower',(41,41,42),.78),('rubber',(20,21,22),.83),('black',(33,34,36),.54),('shadow',(13,14,16),.83),('carpet',(36,36,38),.98),('cloth',(43,44,47),.94),('pipe',(64,65,67),.89),('leather',(39,40,42),.58),('stitch',(82,81,81),.9),('silver',(174,176,175),.34,.57),('chrome',(200,200,194),.22,.84),('steel',(90,91,92),.32,.64),('mirror',(134,147,153),.16,.87),('headliner',(159,158,153),.9),('visor',(149,147,142),.84),('ivory',(207,201,179),.52),('amber',(200,135,57),.56),('red',(187,59,40),.48),('gauge',(22,23,25),.49),('woven',(64,65,68),.97,0.,'cabin_woven.png'),('legends',(150,150,143),.64,0.,'cabin_instruments.png')]:mat(*row)
groups={};G=None
def group(name):
 global G;G=groups.setdefault(name,[[],[],[],[],[]])
def surface(vs,fs,m,smooth=True,uv=None):
 base=len(G[0]);G[0].extend(tuple(p) for p in vs)
 for f in fs:
  G[1].append(tuple(base+i for i in f));G[2].append(m);G[3].append(smooth);G[4].append([uv[i] if uv else (0,0) for i in f])
def strip(rings,m,smooth=True,tex=None,caps=True):
 n=len(rings[0]);vs=[p for ring in rings for p in ring];fs=[]
 for j in range(len(rings)-1):
  for i in range(n):
   k=(i+1)%n;b=j*n;fs.append((b+i,b+k,b+n+k,b+n+i))
 if caps:fs.extend([tuple(reversed(range(n))),tuple(range(len(vs)-n,len(vs)))])
 surface(vs,fs,m,smooth,tex)
def sp(x,p):return math.copysign(abs(x)**p,x)
def loop(c,u,v,w,h,p=4,N=36):
 c=V(c);return [c+u*(w*.5*sp(cos(2*pi*i/N),2/p))+v*(h*.5*sp(sin(2*pi*i/N),2/p)) for i in range(N)]
def panel(c,u,v,w,h,depth,m,p=5,b=.12,N=36):
 c=V(c);u=norm(u);v=norm(v);n=u.cross(v).normalized()
 rings=[loop(c+n*q*depth,u,v,w*sw,h*sh,p,N) for q,sw,sh in [(-.5,.97,.97),(-.36,1.,1.),(.16,1.,1.),(.40,1.-.025*b/.12,1.-.025*b/.12),(.5,1.-.05*b/.12,1.-.05*b/.12),(.5,.75,.75),(.5,.36,.36)]]
 strip(rings,m)
def path(points,r,m,N=7,closed=False):
 pts=[V(p) for p in points]
 if closed:pts.append(pts[0])
 rings=[]
 prev=None
 for i,v in enumerate(pts):
  if closed and i in (0,len(pts)-1): tang=norm(pts[1]-pts[-2])
  else:tang=norm(pts[min(i+1,len(pts)-1)]-pts[max(i-1,0)])
  if prev is None:
   h=Z if abs(tang.dot(Z))<.85 else X; a=norm(tang.cross(h))
  else:a=norm(prev-tang*prev.dot(tang))
  b=norm(tang.cross(a));prev=a
  rings.append([v+r*(a*cos(2*pi*j/N)+b*sin(2*pi*j/N)) for j in range(N)])
 strip(rings,m,True,caps=not closed)
def ring(c,u,v,w,h,r,m,p=2,N=52):
 path(loop(c,norm(u),norm(v),w,h,p,N),r,m,7,True)
def frame(c,rw,rh,tex,u=X,v=Z,oval=False,N=64):
 c=V(c);u=norm(u);v=norm(v);x0,y0,x1,y1=tex
 qs=[(0.,0.)]+([(cos(2*pi*i/N),sin(2*pi*i/N)) for i in range(N)] if oval else [(-1,-1),(1,-1),(1,1),(-1,1)])
 vs=[c+u*(rw*.5*x)+v*(rh*.5*y) for x,y in qs];uv=[((x0+(x+1)*.5*(x1-x0))/2048,1-(y0+(1-y)*.5*(y1-y0))/1024) for x,y in qs]
 surface(vs,[(0,i,1+i%(len(qs)-1)) for i in range(1,len(qs))],'legends',False,uv)
def lathe(c,u,v,profile,m,N=48):
 n=norm(u.cross(v));rings=[loop(V(c)+n*t,u,v,2*r,2*r,2,N) for t,r in profile];strip(rings,m)
def slab(points,n,thick,m):
 n=norm(n);a=[V(p)-.5*thick*n for p in points];b=[V(p)+.5*thick*n for p in points];strip([a,b],m,False)
def interp(a,b,n):return [a+(b-a)*i/n for i in range(n+1)]
# Scalloped wraparound instrument panel: longitudinal sections across the cabin.
group('01 • Upper dash and crash pad')
xs=interp(-.817,.817,52);rings=[]
for x in xs:
 t=abs(x/.71)**2; a=math.exp(-((x+.365)/.25)**4);zup=.987+.011*(1-t)+.008*a; near=.515+.095*t+.115*math.exp(-(x/.151)**8)
 rings.append([V((x,y,z)) for y,z in [(near,.84+.015*t),(near-.003,.905),(near+.012,.954),(near+.048,zup-.008),(near+.13,zup+.009),(.88-.03*t,zup+.013),(.96-.03*t,.958),(.914,.843)]])
strip(rings,'upper')
rings=[]
for x in xs:
 t=abs(x/.71)**2;near=.515+.095*t+.115*math.exp(-(x/.151)**8)
 rings.append([V((x,y,z)) for y,z in [(near,.83),(near-.002,.878),(near+.01,.914),(.885,.911),(.874,.53),(near+.105,.565),(near+.047,.65)]])
strip(rings,'lower')
# Rolled carpet firewall closes both deep footwells behind the pedals.
rings=[]
for x in xs:
 t=abs(x/.817)**2
 rings.append([V((x,y,z)) for y,z in [(.395,.296),(.616,.323),(.753,.405),(.810,.506),(.768,.638),(.724,.699),(.865,.684),(.884,.269)]])
strip(rings,'carpet')
# passenger glove door
frontV=norm((0,.28,1));F=norm(X.cross(frontV))
def front(c,w,h,d,m,p=6):panel(c,X,frontV,w,h,d,m,p)
# The glove compartment is a fitted insert in the existing curved lower fascia,
# not a second glovebox bolted in front of it. Reconstruct the actual front
# y contour at each x,z from the already-built upper/lower shell cross sections.
def glove_surface(x,z,proud=0):
 t=(x/.71)**2; near=.515+.095*t+.115*math.exp(-(x/.151)**8)
 def section(points):
  for (za,ya),(zb,yb) in zip(points,points[1:]):
   if z<=zb:return ya+(yb-ya)*max(0,(z-za)/(zb-za))
  return points[-1][1]
 low=section([(.565,near+.105),(.65,near+.047),(.83,near),(.878,near-.002),(.914,near+.010)])
 if z>=.84+.015*t:low=min(low,section([(.84+.015*t,near),(.905,near-.003),(.954,near+.012)]))
 return V((x,low-proud,z))
# A slightly upswept passenger end, not a generic rounded rectangle.
def glx(q,f=1,proud=.0028):
 h=sp(cos(q),2/9)*f;v=sp(sin(q),2/9)*f
 x=.373+h*(.209+.006*v)
 z=.779+v*.097+h*(-.002+.004*(1-v))
 return glove_surface(x,z,proud)
N=112;rings=[]
for radius in [.018,.16,.34,.57,.78,.91,.972,.991,1.]:
 rings.append([glx(2*pi*i/N,radius,.0025+.00065*(1-radius*radius)) for i in range(N)])
strip(rings,'lower',True,caps=False)
surface([glove_surface(.373,.779,.00315)]+rings[0],[(0,1+i,1+(i+1)%N) for i in range(N)],'lower',True)
# Black hairline is a narrow gap, not a raised rim or gasket.
rimouter=[glx(2*pi*i/N,1.014,.00265) for i in range(N)]
riminner=[glx(2*pi*i/N,.993,.00275) for i in range(N)]
strip([riminner,rimouter],'shadow',False,caps=False)
# Flush release cup: a small dark slot with one lower moulded pull lip.
lx,lz=.289,.703
ga=glove_surface(lx,lz,.0045);gu=norm(glove_surface(lx+.001,lz)-glove_surface(lx-.001,lz))
gv=norm(glove_surface(lx,lz+.001)-glove_surface(lx,lz-.001));gv=norm(gv-gu*gv.dot(gu));gn=norm(gu.cross(gv))
panel(ga,gu,gv,.074,.023,.0026,'shadow',7,b=.06,N=32)
panel(ga+gn*.0016-gv*.0038,gu,gv,.063,.009,.003,'lower',6,b=.06,N=32)
frame((.54,.558,.938),.074,.015,(1450,280,1700,328),X,frontV)
# defrost demisters and end side vents with vane wheel
for x in [-.638,.638]:
 for j in range(6):
  panel((x+(j-2.5)*.012,.795,.996-abs(x)*.007),X,Y,.006,.060,.003,'shadow',4,N=12)
 defvent=V((x,.563,.866));panel(defvent,X,frontV,.115,.128,.024,'fascia',5);panel(defvent+F*.016,X,frontV,.096,.088,.013,'shadow',5)
 for jj in range(5):panel(defvent+F*.025+frontV*(.016*(jj-2)),X,frontV,.091,.005,.009,'upper',6,N=16)
 panel(defvent+F*.033+frontV*.004,X,frontV,.027,.007,.008,'silver',4,N=12)
 front((x,.527,.798),.043,.012,.006,'shadow')
# main binnacle arches around the circular pair, extruded silhouette from behind
group('02 • Gauge binnacle and instrument faces')
cx=-.362
for side in [-1,1]:
 x=cx+side*.068
 rings=[]
 for j in range(37):
  t=radians(2+176*j/36);dx=cos(t);dz=sin(t)
  rings.append([V((x+dx*r,y+.05*dz,.935+dz*r)) for r,y in [(.102,.488),(.105,.50),(.115,.554),(.108,.622),(.081,.628),(.079,.559),(.095,.495)]])
 strip(rings,'upper')
u=X;v=norm((0,.17,1));n=norm(u.cross(v))
for g,offset in enumerate([-.068,.068]):
 c=V((cx+offset,.542,.939));r=.067
 lathe(c,u,v,[(-.010,r*.91),(-.001,r),(0.005,r),(.007,.954*r)],'chrome')
 lathe(c+n*.005,u,v,[(0,r*.945),(.002,r*.945)],'gauge')
 frame(c+n*.008,r*1.86,r*1.86,(g*400,0,(g+1)*400,400),u,v,True)
 ang=radians([203,210][g]);direction=u*cos(ang)+v*sin(ang);tangent=u*(-sin(ang))+v*cos(ang);C=c+n*.010
 slab([C-direction*.012+tangent*.0027,C+direction*.050,C-direction*.012-tangent*.0027],n,.001,'red')
 lathe(C,u,v,[(.0002,.007),(.004,.006)],'black',20)
# center stack sculpted trapezoid and brushed flanking rails
group('03 • Center stack audio and climate')
stack=[(.443,.325,.080),(.49,.335,.086),(.58,.360,.103),(.70,.410,.125),(.83,.471,.145),(.935,.535,.151),(.985,.576,.141),(1.007,.626,.116)]
def st(z):
 for i in range(len(stack)-1):
  a,b=stack[i:i+2]
  if a[0]<=z<=b[0]:
   t=(z-a[0])/(b[0]-a[0]);return (a[1]*(1-t)+b[1]*t,a[2]*(1-t)+b[2]*t)
 return stack[-1][1:]
def railpart(r0,r1,m,drop=0):
 rings=[]
 for z,yy,w in stack:
  a=w*r0;b=w*r1
  rings.append([V((a,yy+drop,z)),V((b,yy+drop,z)),V((b,yy+(.027 if r0!=-1 or r1!=1 else .089),z)),V((a,yy+(.027 if r0!=-1 or r1!=1 else .089),z))])
 strip(rings,m)
railpart(-1,1,'black');railpart(-1.12,-.89,'silver',-.004);railpart(.89,1.12,'silver',-.004)
# Arc over the paired outlets is part of the same pressed silver surround.
for i in range(24):
 x=-.124+i*(.248/23);q=x/.124;z=1.003-.012*abs(q)**4
 c=V((x,st(z)[0]-.006,z))
 panel(c,X,sv if 'sv' in globals() else norm((0,.51,1)),.014,.010,.010,'silver',3,N=12)
for s in [-1,1]:
 pts=[(s*w*1.085,y-.004,z) for z,y,w in stack];path(pts,.002,'chrome',5)
def at(x,z,lift=0):
 y,w=st(z);return V((x,y,z))+sn*lift
sv=norm((0,.51,1));sn=norm(X.cross(sv))
def spanel(x,z,w,h,d,m,lift=0,p=6):panel(at(x,z,lift),X,sv,w,h,d,m,p)
# twin center outlets / hazard
for s in [-1,1]:
 spanel(.069*s,.945,.106,.052,.014,'shadow',.008)
 for j in range(4):spanel(.069*s,.945+(j-1.5)*.0094,.099,.0045,.006,'upper',.018)
 spanel(.066*s,.944,.031,.007,.006,'silver',.024)
spanel(0,.946,.029,.050,.012,'steel',.013);spanel(0,.946,.023,.039,.009,'black',.020)
q=at(0,.946,.027);path([q+sv*.009,q-X*.008-sv*.006,q+X*.008-sv*.006,q+sv*.009],.0009,'red',5)
# radio and 2 independent crowned push knobs
spanel(0,.840,.249,.145,.021,'black',.001)
frame(at(0,.840,.015),.244,.137,(0,410,800,740),X,sv)
for x in [-.106,.106]:
 c=at(x,.885,.016)
 lathe(c,X,sv,[(0,.018),(.004,.017),(.006,.016),(.010,.014)],'silver',36)
 lathe(c,X,sv,[(.009,.014),(.014,.013)],'black',36)
for j,x in enumerate([-.079,0,.079]):
 c=at(x,.712,.002)
 lathe(c,X,sv,[(-.002,.038),(.004,.037),(.007,.034)],'shadow')
 lathe(c,X,sv,[(.007,.034),(.010,.032),(.011,.030)],'steel')
 frame(c+sn*.012,.060,.060,(800+j*200,0,1000+j*200,200),X,sv,True)
 lathe(c,X,sv,[(.013,.017),(.020,.016),(.024,.0135)],'black',36)
 pt=c+sn*.026;path([pt+sv*.005,pt+sv*.014],.0011,'ivory',5)
spanel(0,.605,.122,.025,.010,'shadow',.003)
frame(at(0,.605,.010),.105,.017,(1450,217,1800,267),X,sv)
spanel(0,.535,.162,.069,.010,'lower',.004)
# near-circular leather hoop, flattened underside, tapered spokes, steering badge
group('04 • Multifunction wheel, stalks and column')
wc=V((cx,.29,.862));wv=norm((0,.39,1));wn=norm(X.cross(wv))
def wp(x,z,y=0):return wc+X*x+wv*z+wn*y
panel(wp(0,0,-.095),X,wv,.106,.100,.135,'lower',3)
pts=[]
for i in range(100):
 a=2*pi*i/100;dx=cos(a);dz=sin(a);zz=(.5*(dz-.932+sqrt((dz+.932)**2+.028**2)))*.169
 pts.append(wp(.170*dx,zz,.004*max(0,dz)))
path(pts,.0148,'leather',12,True)
for s in [-1,1]:
 for j in range(19):
  a=radians((32+j*4) if s>0 else (146+j*4))
  def rimdetail(t):return wp(.17*cos(t),max(sin(t),-.932)*.169,.014)
  path([rimdetail(a),rimdetail(a+.019)],.0007,'stitch',4)
def wheelpatch(coords,rings,m):
 rings2=[]
 for sc,depth in rings:
  ax=sum(p[0] for p in coords)/len(coords);az=sum(p[1] for p in coords)/len(coords)
  rings2.append([wp(ax+(x-ax)*sc,az+(z-az)*sc,depth) for x,z in coords])
 strip(rings2,m)
for s in [-1,1]:
 wheelpatch([(s*x,z) for x,z in [(.049,.044),(.144,.063),(.161,.042),(.158,.012),(.151,-.014),(.056,-.030)]],[(.96,-.018),(1.,-.007),(.98,.007),(.90,.011)],'silver')
 wheelpatch([(s*x,z) for x,z in [(.036,-.071),(.072,-.067),(.067,-.110),(.048,-.151),(.018,-.157)]],[(.95,-.018),(1.,-.008),(.94,.005)],'black')
 wheelpatch([(s*x,z) for x,z in [(.084,.037),(.136,.049),(.144,.037),(.142,.006),(.085,.003)]],[(1.,.009),(1.,.014)],'black')
 frame(wp(s*.114,.026,.0155),.049,.034,(820+(0 if s<0 else 280),420,1094+(0 if s<0 else 280),589),X,wv)
hub=[(-.076,.045),(-.067,.063),(-.041,.072),(0,.074),(.047,.071),(.068,.062),(.076,.044),(.069,.012),(.056,-.042),(.043,-.089),(.030,-.103),(-.035,-.103),(-.047,-.091),(-.061,-.038),(-.072,.008)]
wheelpatch(hub,[(.84,-.024),(1.,-.002),(1.,.017),(.92,.034),(.72,.039)],'leather')
lc=wp(0,.037,.041);ring(lc,X,wv,.053,.034,.0024,'chrome');ring(lc+wv*.002,X,wv,.013,.028,.00165,'chrome');ring(lc+wv*.007,X,wv,.037,.0125,.00165,'chrome')
frame(wp(0,-.060,.033),.041,.009,(1450,280,1700,328),X,wv)
for s in [-1,1]:
 a=wp(s*.046,.002,-.069);b=wp(s*.189,.020,-.069);path([a,wp(s*.112,.010,-.07),b],.009,'black',12)
 path([wp(s*.155,.016,-.07),b],.014,'lower',14)
for j in range(3):panel((-.51+.076*j,.627,.427 if j<2 else .399),X,frontV,.055 if j<2 else .038,.062 if j<2 else .10,.017,'rubber',3)
# transmission tunnel, manual lever, boot, cupholders and parking brake
group('05 • Tunnel, manual gear selector and brake')
strip([loop((0,y,z),X,Z,w,h,4,28) for y,z,w,h in [(-.66,.388,.155,.10),(-.60,.429,.172,.145),(-.33,.454,.186,.160),(-.07,.453,.189,.17),(.14,.453,.197,.18),(.35,.443,.188,.17),(.43,.466,.168,.18)]],'lower')
panel((0,.162,.529),X,Y,.172,.247,.033,'steel',5)
panel((0,.175,.549),X,Y,.144,.171,.016,'shadow',4)
ring((0,.175,.557),X,Y,.139,.166,.002,'silver',4)
# polygonal sewn bellows: asymmetrical cinched, creased vinyl with four radial seams
boot=[]
for j,(z,w,h,oy) in enumerate([(.555,.135,.166,.175),(.560,.134,.162,.175),(.567,.124,.151,.175),(.579,.100,.113,.182),(.587,.107,.098,.189),(.611,.063,.060,.192),(.630,.049,.040,.194),(.643,.023,.025,.196)]):
 ringp=loop((0,oy,z),X,Y,w,h,3,36)
 for i,pt in enumerate(ringp):
  a=i*2*pi/36;pt.z+=.005*sin(4*a+j*.67)*sin(pi*j/7)
 boot.append(ringp)
strip(boot,'leather')
for i in [4,13,23,32]:path([l[i] for l in boot],.0011,'pipe',5)
lathe((0,.196,.639),X,Y,[(0,.014),(.007,.018),(.014,.014),(.028,.013),(.037,.015)],'chrome',36)
lathe((0,.196,.668),X,Y,[(0,.015),(.010,.022),(.024,.028),(.040,.028),(.050,.024),(.055,.016)],'leather',48)
frame((0,.196,.7235),.033,.033,(1450,0,1642,192),X,Y,True,40)
for yy in [-.12,-.238]:
 c=V((.015,yy,.538));lathe(c,X,Y,[(-.017,.032),(-.013,.040),(-.005,.043),(0,.043)],'black');lathe(c,X,Y,[(.0005,.034),(.001,.032)],'shadow')
panel((0,-.417,.549),X,Y,.173,.219,.080,'leather',4);ring((0,-.417,.584),X,Y,.147,.192,.0014,'pipe',4)
path([(-.080,-.24,.498),(-.087,-.16,.516),(-.091,-.04,.557)],.013,'black',12)
path([(-.089,-.14,.525),(-.095,-.028,.565)],.015,'leather',12)
# Sculpted seats, detailed inboard/outboard bolsters and depth-shaped two-direction patterned inserts
def pillow(c,u,v,w,h,d,m,p=3.3):
 c=V(c);u=norm(u);v=norm(v);n=norm(u.cross(v))
 rings=[];uv=[]
 for dd,sc in [(-.5,.83),(-.28,.98),(.02,1.),(.28,.98),(.45,.87),(.495,.66),(.5,.30)]:
  pts=loop(c+n*dd*d,u,v,w*sc,h*sc,p,38);rings.append(pts);uv+= [(pt.dot(u)*7,pt.dot(v)*7) for pt in pts]
 strip(rings,m,True,uv)
def faceinsert(c,u,v,w,h,d,m):
 c=V(c);u=norm(u);v=norm(v);n=norm(u.cross(v));vs=[];uv=[];fs=[];NX=12;NY=20
 for j in range(NY+1):
  yy=(j/NY-.5)*2;wf=w*.5*(1-.11*abs(yy)**6)
  for i in range(NX+1):
   xx=(i/NX-.5)*2;pt=c+u*(xx*wf)+v*(yy*h/2)+n*(d*(1-xx*xx)*(1-.4*yy*yy))
   vs.append(pt);uv.append((pt.dot(u)*8,pt.dot(v)*8))
   if j and i:
    k=j*(NX+1)+i;fs.append((k-NX-2,k-NX-1,k,k-1))
 surface(vs,fs,m,True,uv)
 for s in [-1,1]:
  pts=[]
  for j in range(18):
   yy=-1+2*j/17;pts.append(c+u*(s*.5*w*(1-.11*abs(yy)**6))+v*(yy*h*.5)+n*.001)
  path(pts,.0016,'pipe',5)
for side in [-1,1]:
 group(('06 • Driver' if side<0 else '07 • Passenger')+' seat and adjusters')
 x=side*.341; yy=-.097
 for ex in [-.145,.145]:
  panel((x+ex,yy,.332),X,Y,.023,.405,.028,'steel',5,N=16)
 pillow((x,yy,.427),X,Y,.461,.503,.129,'cloth')
 seatv=norm((0,1,.076));seatn=norm(X.cross(seatv))
 faceinsert((x,yy+.015,.486),X,seatv,.298,.416,.019,'woven')
 for ex in [-1,1]:
  pillow((x+ex*.184,yy,.486),X,seatv,.087,.427,.091,'cloth',2.8)
  pts=[V((x+ex*(.153+.009*cos(u*pi)),yy+u*.180,.526-.009*u*u)) for u in [-1,-.7,-.3,0,.3,.7,1]];path(pts,.0017,'pipe',5)
 v=norm((0,-.205,1));n=norm(X.cross(v));back=V((x,-.338,.753))
 pillow(back,X,v,.445,.518,.122,'cloth')
 faceinsert(back+n*.065,X,v,.274,.435,.012,'woven')
 for s in [-1,1]:
  bp=back+n*.057+X*s*.176;pillow(bp,X,v,.088,.474,.105,'cloth',2.7)
  path([bp+n*.040+X*s*.028+v*t for t in [-.17,-.06,.04,.16]],.0017,'pipe',5)
 for s in [-1,1]:path([(x+s*.065,-.393,.978),(x+s*.065,-.408,1.050)],.005,'chrome',9)
 pillow((x,-.412,1.099),X,v,.239,.175,.13,'cloth',3)
 buckle=V((x-side*.235,-.244,.476));panel(buckle,X,Z,.036,.057,.036,'black',4);panel(buckle+V((0,-.020,.014)),X,Z,.026,.022,.006,'red',4)
# rear bench, natural center split, complete fabric back, headrests
group('08 • Rear 60:40 bench and belts')
pillow((0,-.907,.477),X,Y,1.267,.482,.13,'cloth')
rv=norm((0,-.27,1));rn=norm(X.cross(rv));rb=V((0,-1.138,.762))
pillow(rb,X,rv,1.27,.478,.114,'cloth')
for x in [-.386,.386]:
 faceinsert((x,-.91,.539),X,Y,.327,.376,.012,'woven')
 faceinsert(rb+rn*.061+X*x,X,rv,.332,.392,.010,'woven')
 for s in [-1,1]:path([(x+s*.055,-1.192,.960),(x+s*.055,-1.216,1.035)],.004,'chrome',8)
 pillow((x,-1.213,1.056),X,rv,.220,.135,.105,'cloth',3)
for x in [-.146,.181]:path([rb+rn*.062+X*x-rv*.195,rb+rn*.064+X*x+rv*.194],.002,'pipe',5)
pillow((0,-1.201,1.013),X,rv,.179,.105,.075,'cloth',3)
# carpet, removable driver and passenger mats; shallow wheel-arch sill strips
group('09 • Floor, sills and carpet mats')
panel((0,-.24,.306),X,Y,1.35,2.04,.065,'carpet',5)
for s in [-1,1]:
 panel((s*.35,.188,.342),X,Y,.452,.58,.010,'rubber',5)
 ring((s*.35,.188,.348),X,Y,.436,.557,.002,'pipe',5)
 for j in range(12):panel((s*.35,.130+j*.024,.348),X,Y,.345,.005,.004,'lower',6,N=12)
 panel((s*.658,-.23,.383),X,Y,.084,1.74,.066,'lower',6)
# Hand-profiled fronts/rears use the two distinct owner photo door-card silhouettes:
# belt padding, inset silver release, front 4-gang / rear 1-gang window plate and pocket lip.
for side in [-1,1]:
 for frontdoor in [True,False]:
  group('10 • '+('Left' if side<0 else 'Right')+(' front door card' if frontdoor else ' rear door card'))
  a,b=(-.141,.755) if frontdoor else (-1.267,-.156); length=b-a
  def dc(t,z,inset=0):
   # Interior side is proud at waist, tapers away at each door tip.
   x=.696+.014*abs(2*t-1)**2+(.012 if not frontdoor else 0)
   return V((side*(x-inset),a+length*t,z))
  def doorprofile(coords,ins,m,d):
   fs=[dc(t,z,ins) for t,z in coords];slab(fs,(-side,0,0),d,m)
  def doorlayer(coords,layers,m):
   rings=[]
   mean=(sum(p[0] for p in coords)/len(coords),sum(p[1] for p in coords)/len(coords))
   for fac,ins in layers:rings.append([dc(mean[0]+(t-mean[0])*fac,mean[1]+(z-mean[1])*fac,ins) for t,z in coords])
   strip(rings,m)
  base=[(.018,.922),(.18,.931),(.44,.932),(.73,.931),(.963,.926),(.999,.901),(.985,.528),(.957,.437),(.91,.394),(.75,.379),(.29,.382),(.175,.404),(.12 if frontdoor else .22,.454),(.037 if frontdoor else .125,.580),(0,.776)]
  doorlayer(base,[(.98,-.032),(1.,-.018),(1.,.0),(.99,.012)],'lower')
  # Width of the interior padded sill closes the clearance to the separate exterior door skin.
  sills=[]
  for i in range(17):
   t=i/16; yy=a+length*t;zt=.928+.018*(-yy);xo=.808+.009*abs(yy)
   sills.append([dc(t,.918,.012),dc(t,.935,.010),V((side*xo,yy,zt)),V((side*(xo+.006),yy,zt-.026)),dc(t,.898,-.002)])
  strip(sills,'upper')
  cap=[(.005,.924),(.25,.939),(.72,.938),(.98,.934),(.99,.895),(.89,.882),(.62,.866),(.31,.847),(.009,.815)]
  doorlayer(cap,[(1.,.008),(.99,.018),(.94,.024)],'upper')
  biggest=[(.044,.813),(.34,.844),(.60,.856),(.58,.824),(.54,.788),(.57,.761),(.76,.751),(.85,.722),(.77,.666),(.52,.608),(.32,.583),(.13,.586),(.063,.627)]
  doorlayer(biggest,[(1.,.011),(.997,.016),(.96,.020)],'cloth')
  bezel=[(.365,.849),(.57,.874),(.778,.886),(.932,.885),(.916,.832),(.884,.779),(.803,.749),(.648,.754),(.475,.772),(.412,.796)]
  doorlayer(bezel,[(1.,.018),(.99,.027),(.91,.033)],'fascia')
  # black recess and silvery lever in its upper cradle
  sideu=Y if side<0 else -Y; sider=norm(sideu.cross(Z))
  h=dc(.772,.799,.037);panel(h,sideu,Z,.136,.052,.012,'shadow',3.4)
  pts=[dc(.719,.786,.047),dc(.743,.787,.057),dc(.791,.801,.059),dc(.816,.808,.052)]
  path(pts,.007,'chrome',10)
  panel(dc(.727,.796,.057),sideu,Z,.029,.029,.010,'silver',4,N=20)
  panel(dc(.727,.797,.063),sideu,Z,.012,.015,.008,'black',3,N=16)
  panel(dc(.732,.797,.068),sideu,Z,.005,.012,.003,'red',3,N=12)
  arm=[(.17,.603),(.20,.624),(.28,.642),(.39,.660),(.45,.682),(.48,.710),(.64,.745),(.732,.749),(.782,.737),(.77,.706),(.72,.686),(.56,.653),(.38,.619),(.213,.594)]
  doorlayer(arm,[(.98,.028),(1.,.054),(.97,.074)],'leather')
  plate=[(.20,.613),(.33,.638),(.42,.659),(.45,.684),(.48,.711),(.64,.743),(.733,.745),(.768,.735),(.755,.721),(.70,.704),(.57,.675),(.41,.642),(.27,.616),(.20,.607)]
  doorlayer(plate,[(1.,.0745),(.98,.080)],'silver')
  # door arm presents surfaces visible from both oblique rear and above
  if frontdoor and side<0:cnt=4
  else:cnt=1
  for q in range(cnt):
   t=.552+.060*(q//2) if cnt==4 else .602
   if cnt==4:t+=.020*(q%2)
   z=.666+(t-.48)*.224+(.013*(q%2) if cnt==4 else .010)
   panel(dc(t,z,.082),sideu,Z,.030,.013,.006,'shadow',3,N=20)
   panel(dc(t+.003,z+.002,.086),sideu,Z,.020,.008,.004,'black',3,N=16)
  if frontdoor and side<0:
   for q in [0,1]:
    panel(dc(.678+.033*q,.720,.084),sideu,Z,.021,.012,.006,'black',3,N=16)
  pocket=[(.26,.478),(.33,.496),(.5,.517),(.61,.534),(.77,.586),(.854,.611),(.922,.604),(.927,.561),(.89,.505),(.79,.471),(.61,.444),(.41,.434),(.29,.438)]
  doorlayer(pocket,[(1.,.015),(.95,.023)],'shadow')
  path([dc(t,z,.040) for t,z in [(.272,.463),(.357,.443),(.47,.445),(.63,.464),(.77,.497),(.87,.536),(.929,.588)]],.011,'lower',9)
  if frontdoor:
   cc=dc(.913,.454,.024);panel(cc,sideu,Z,.100,.099,.018,'black',3)
   for q in range(-3,4):
    panel(cc+sider*.010+Z*(q*.010),sideu,Z,.065*sqrt(1-(q/4)**2),.0025,.002,'lower',3,N=12)
# Headliner, visor pair, overhead console/lamp, restrained grab handles, mirror and trims.
group('11 • Headliner, visors, mirror and interior pillar trim')
roofsecs=[(-.771,.677,1.378),(-.68,.693,1.394),(-.55,.694,1.417),(-.36,.693,1.433),(-.09,.690,1.439),(.13,.687,1.426),(.235,.681,1.409),(.315,.677,1.384)]
roofrings=[]
for y,hw,z in roofsecs:
 middle=[V((hw*t,y,z-.038*abs(t)**2)) for t in interp(-1,1,22)]
 roofrings.append(middle+[p+Z*.010 for p in reversed(middle)])
strip(roofrings,'headliner')
for s in [-1,1]:
 # soft lower edge of A pillar; outer structural pillars and glass belong to exterior artist
 pts=[V((s*.674,.333,1.354)),V((s*.686,.466,1.288)),V((s*.703,.580,1.215)),V((s*.747,.712,1.116)),V((s*.783,.844,1.013))]
 rings=[]
 for i,p in enumerate(pts):
  t=i/4;rings.append(loop(p,X,Y,.045+.012*abs(2*t-1),.052,3,20))
 strip(rings,'headliner')
 # longitudinal headlining handles (two positions per vehicle side)
 for yy in [-.72,-.14]:
  pts=[(s*.594,yy-.06,1.337),(s*.576,yy-.059,1.328),(s*.570,yy-.046,1.321),(s*.570,yy+.048,1.321),(s*.576,yy+.060,1.328),(s*.594,yy+.061,1.337)]
  path(pts,.006,'visor',8)
 panel((s*.302,.25,1.377),X,Y,.354,.187,.019,'visor',6)
 panel((s*.30,.285,1.365),X,-Y,.174,.085,.005,'headliner',7)
 if s>0: frame((s*.294,.224,1.364),.115,.026,(1450,350,1900,441),X,-Y)
 # B-pillar trim and side safety belt
 path([(s*.751,-.142,.435),(s*.760,-.142,.904),(s*.717,-.142,1.211),(s*.700,-.142,1.352)],.017,'lower',9)
 ribbon=[V((s*.665,-.313,1.207)),V((s*.669,-.323,1.1)),V((s*.673,-.356,.88)),V((s*.674,-.380,.685)),V((s*.668,-.378,.438))]
 for i in range(len(ribbon)-1):
  a,b=ribbon[i:i+2];surface([a-Y*.019,a+Y*.019,b+Y*.019,b-Y*.019],[(0,1,2,3)],'cloth',False)
panel((0,.246,1.382),X,-Y,.117,.147,.025,'visor',4)
for s in [-1,1]:panel((s*.027,.245,1.366),X,-Y,.035,.064,.006,'ivory',4)
path([(0,.380,1.327),(0,.354,1.296),(0,.330,1.279)],.008,'black',8)
panel((0,.322,1.257),X,Z,.214,.066,.024,'rubber',4)
panel((0,.307,1.257),X,Z,.196,.052,.004,'mirror',4)
# Rear parcel shelf follows the shorter roof panel without masking the backlight.
group('12 • Parcel shelf and rear pillar edging')
R=[]
for y,w,z in [(-1.535,.681,.934),(-1.475,.706,.947),(-1.35,.719,.956),(-1.24,.694,.955),(-1.20,.663,.935)]:
 R.append([V((x*w,y,z-.022*abs(x)**2)) for x in interp(-1,1,18)]+[V((x*w,y,z-.032-.022*abs(x)**2)) for x in interp(1,-1,18)])
strip(R,'carpet')
for ss in [-1,1]:
 panel((ss*.496,-1.382,.948),X,Y,.186,.127,.010,'upper',3)
 for k in range(-4,5):panel((ss*.496,-1.382+k*.010,.954),X,Y,.151*sqrt(1-(k/6)**2),.0025,.0021,'shadow',3,N=12)
 path([(ss*.693,-.772,1.333),(ss*.723,-.95,1.282),(ss*.756,-1.135,1.19),(ss*.79,-1.32,1.075),(ss*.802,-1.484,.989)],.012,'headliner',9)
# Construct efficient one-draw-union per logical part with explicit UVs and no borrowed artwork.
import bmesh,json
collection=bpy.data.collections.new('OROM | Corolla S | Photo-spec cabin');bpy.context.scene.collection.children.link(collection)
for name,(verts,faces,materials,smooth,uvs) in groups.items():
 mesh=bpy.data.meshes.new(name);mesh.from_pydata(verts,[],faces);mesh.update()
 names=list(dict.fromkeys(materials))
 for m in names:mesh.materials.append(M[m])
 layer=mesh.uv_layers.new(name='CabinUV')
 for i,poly in enumerate(mesh.polygons):
  poly.material_index=names.index(materials[i]);poly.use_smooth=smooth[i]
  for l,uv in zip(poly.loop_indices,uvs[i]):layer.data[l].uv=uv
 bm=bmesh.new();bm.from_mesh(mesh);bmesh.ops.recalc_face_normals(bm,faces=bm.faces[:]);bm.to_mesh(mesh);bm.free();mesh.update()
 o=bpy.data.objects.new(name,mesh);collection.objects.link(o)
s=bpy.context.scene;s.unit_settings.system='METRIC';s.world=bpy.data.worlds.new('Cabin proof daylight');s.world.color=(.25,.25,.25)
s['purpose']='Photo-directed Corolla S interior only. Original geometry and hand-drawn raster legends; no source image pixels.'
s['quality']='No numeric factory similarity has been independently measured.'
bpy.context.preferences.filepaths.save_version=0
if '--quick' not in sys.argv:
 bpy.ops.wm.save_as_mainfile(filepath=str(O/'interior.blend'),compress=True)
 bpy.ops.export_scene.gltf(filepath=str(O/'interior.glb'),export_format='GLB',export_cameras=False,export_lights=False,export_yup=True,export_animations=False)
counts={ob.name:sum(len(p.vertices)-2 for p in ob.data.polygons) for ob in collection.objects}
(O/'cabin_geometry.json').write_text(json.dumps({'triangles':sum(counts.values()),'parts':counts},indent=2))
def track(o,pos):o.rotation_euler=(V(pos)-o.location).to_track_quat('-Z','Y').to_euler()
def light(name,pos,tar,power,size,color):
 dat=bpy.data.lights.new(name,'AREA');dat.energy=power;dat.shape='DISK';dat.size=size;dat.color=color
 obj=bpy.data.objects.new(name,dat);s.collection.objects.link(obj);obj.location=pos;track(obj,tar)
light('Soft sky through windshield',(0,1.3,1.67),(0,.25,.75),45,1.5,(.99,.99,1))
light('Left side daylight',(-1.35,-.30,1.28),(-.21,.30,.73),28,1.2,(.90,.95,1))
light('Passenger-side daylight',(1.25,-.30,1.24),(.07,.24,.71),37,1.4,(1,.96,.90))
light('Interior indirect soft fill',(0,-.52,1.19),(0,.59,.81),4,.58,(1,.99,.97))
cd=bpy.data.cameras.new('Review camera');cam=bpy.data.objects.new('Review camera',cd);s.collection.objects.link(cam);s.camera=cam;cd.clip_start=.022
s.render.engine='CYCLES';s.cycles.samples=40;s.cycles.use_denoising=False;s.render.resolution_x=1180;s.render.resolution_y=760;s.render.resolution_percentage=100
s.world.use_nodes=True; bg=s.world.node_tree.nodes.get('Background');bg.inputs[0].default_value=(.49,.53,.56,1);bg.inputs[1].default_value=.46
s.view_settings.view_transform='AgX';s.view_settings.look='AgX - Medium High Contrast'
def shoot(name,pos,tgt,lens):
 cam.location=pos;track(cam,tgt);cd.lens=lens;s.render.filepath=str(O/name);bpy.ops.render.render(write_still=True)
shoot('cabin_forward.png',(-.008,-.317,1.055),(-.008,.53,.885),16.5)
if '--detail' in sys.argv:shoot('cabin_instruments_detail.png',(-.326,-.19,1.082),(-.122,.50,.844),28)

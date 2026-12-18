"""Original hand-lofted OROM E140 S-style sedan exterior. Units m; Y+ nose."""
import bpy, math, os, sys, json
from math import sin,cos,pi,sqrt,exp,atan2
from mathutils import Vector
from pathlib import Path
D=Path(__file__).resolve().parent
bpy.ops.object.select_all(action='SELECT')
bpy.ops.object.delete(use_global=False)
def mat(n,rgb,metal=0,rough=.3,alpha=1,coat=0):
 m=bpy.data.materials.new(n);m.diffuse_color=(*rgb,alpha);m.use_nodes=True
 bs=m.node_tree.nodes.get('Principled BSDF')
 for k,v in [('Base Color',(*rgb,1)),('Metallic',metal),('Roughness',rough),('Alpha',alpha),('Coat Weight',coat),('Coat Roughness',.13)]:
  if k in bs.inputs:bs.inputs[k].default_value=v
 if alpha<1:
  if hasattr(m,'surface_render_method'):m.surface_render_method='BLENDED'
  elif hasattr(m,'blend_method'):m.blend_method='BLEND'
 return m
paint=mat('EXT | Magnetic gray metallic clearcoat',(.088,.105,.123),.58,.285,1,.7)
dark=mat('EXT | Textured black bumper polymer',(.014,.017,.021),.05,.44)
seal=mat('EXT | EPDM weatherstrip',(.008,.011,.014),0,.52)
gap=mat('EXT | Panel reveal',(.018,.021,.023),.08,.46)
glass=mat('EXT | Laminated pale blue glass',(.125,.24,.30),.26,.115,.26,.8)
bright=mat('EXT | Plated chrome',(.63,.69,.72),.91,.20)
silver=mat('EXT | Optical reflector',(.71,.75,.77),.78,.19)
mirror=mat('EXT | Mirror silver',(.56,.66,.68),.95,.1)
red=mat('EXT | Ruby lens',(.38,.005,.009),.18,.21,1,.76)
red2=mat('EXT | Light guide red',(.70,.016,.019),.15,.22,1,.8)
amber=mat('EXT | Amber corner reflector',(.78,.186,.013),.22,.25,1,.7)
clear=mat('EXT | Clear optical lens',(.55,.71,.81),.30,.115,.18,.8)
white=mat('EXT | Clear reverse optic',(.64,.69,.69),.46,.24)
def emit(n,verts,faces,m,flip=False,smooth=True):
 me=bpy.data.meshes.new(n); faces=[tuple(reversed(f)) for f in faces] if flip else faces
 me.from_pydata(verts,[],faces);me.materials.append(m);me.update()
 ob=bpy.data.objects.new(n,me);bpy.context.collection.objects.link(ob)
 if smooth:
  for p in me.polygons:p.use_smooth=True
 return ob
def grid(n,us,vs,fn,m,flip=False):
 us=list(us);vs=list(vs);p=[fn(i,j) for i in us for j in vs];k=len(vs)
 return emit(n,p,[(a*k+b,(a+1)*k+b,(a+1)*k+b+1,a*k+b+1) for a in range(len(us)-1) for b in range(k-1)],m,flip)
def span(a,b,n):return [a+(b-a)*i/n for i in range(n+1)]
def mix(a,b,t):return a+(b-a)*t
def edge(v):return max(0,min(1,v))
def sm(v):v=edge(v);return v*v*(3-2*v)
def tab(x,pts):
 if x<=pts[0][0]:return pts[0][1]
 for i in range(1,len(pts)):
  x1,y1=pts[i];x0,y0=pts[i-1]
  if x<=x1:
   t=(x-x0)/(x1-x0);return mix(y0,y1,t)
 return pts[-1][1]
def herm(x,pts):
 if x<=pts[0][0]:return pts[0][1]
 for i in range(1,len(pts)):
  b,q=pts[i];a,p=pts[i-1]
  if x<=b:
   ma=(q-pts[max(0,i-2)][1])/(b-pts[max(0,i-2)][0]);mb=(pts[min(i+1,len(pts)-1)][1]-p)/(pts[min(i+1,len(pts)-1)][0]-a)
   t=(x-a)/(b-a);return (2*t**3-3*t*t+1)*p+(-2*t**3+3*t*t)*q+(t**3-2*t*t+t)*(b-a)*ma+(t**3-t*t)*(b-a)*mb
 return pts[-1][1]
def curve(n,points,r,m,cyclic=False,sides=6):
 pts=[Vector(p) for p in points];p=[];f=[];N=len(pts)
 if N<2:return
 for i,c in enumerate(pts):
  tangent=(pts[(i+1)%N]-pts[(i-1)%N]) if cyclic else pts[min(N-1,i+1)]-pts[max(0,i-1)]
  if tangent.length<1e-9:tangent=Vector((0,1,0))
  t=tangent.normalized();base=Vector((0,0,1)) if abs(t.z)<.85 else Vector((1,0,0));u=t.cross(base).normalized();v=t.cross(u)
  for j in range(sides):
   a=2*pi*j/sides;p.append(tuple(c+r*(u*cos(a)+v*sin(a))))
 for i in range(N if cyclic else N-1):
  for k in range(sides):f.append((i*sides+k,i*sides+(k+1)%sides,((i+1)%N)*sides+(k+1)%sides,((i+1)%N)*sides+k))
 return emit(n,p,f,m)
yf,yr=2.218,-2.336
TW=[(yr,.793),(-2.03,.851),(-1.51,.878),(-1.31,.8815),(-.93,.872),(-.32,.862),(.22,.863),(.84,.871),(1.30,.8815),(1.62,.873),(1.93,.848),(yf,.791)]
BZ=[(yr,.935),(-2.10,.983),(-1.80,.988),(-1.52,.975),(-1.0,.964),(-.4,.947),(.18,.921),(.85,.905),(1.15,.883),(1.65,.839),(1.98,.795),(yf,.735)]
def belt(y):return herm(y,BZ)
def width(y):return herm(y,TW)
def floor(y):return .202+.045*sm((y-1.62)/.55)+.048*sm((-y-1.63)/.62)
def low(y):
 result=floor(y)
 for c in [-1.30,1.30]:
  d=abs(y-c);rad=.352
  # vertical leading and trailing returns blend to flat rocker over 22 mm
  if d<rad:result=max(result,.316+sqrt(max(0,rad**2-d*d)))
  elif d<rad+.021:result=max(result,mix(.316,floor(y),sm((d-rad)/.021)))
 return result
def xpos(y,z):
 h=belt(y);w=width(y)
 prof=[(.13,-.083),(.21,-.044),(.27,-.027),(.37,-.023),(.49,-.018),(.61,-.009),(h-.183,-.008),(h-.144,-.001),(h-.124,.000),(h-.097,-.010),(h-.073,-.018),(h-.026,-.031),(h,-.055)]
 prof=sorted(prof,key=lambda a:a[0]);return w+tab(z,prof)
def sy(y,x):
 return y-.313*sm((y-1.61)/(yf-1.61))*(abs(x)/.83)**3+.255*sm((-y-1.72)/(-yr-1.72))*(abs(x)/.83)**3
def side(y,z,s,off=0):
 x=xpos(y,z);return (s*(x+off),sy(y,x),z)
def feat(y,z,s,off=.0018):return side(y,z,s,off)
ys=sorted(set(span(yr,yf,156)+[c+d for c in [-1.30,1.30] for d in [-.373,-.366,-.353,-.352,-.351,-.348,.348,.351,.352,.353,.366,.373]]))
for s,S in [(1,'R'),(-1,'L')]:
 grid('Body side / pressed fenders '+S,ys,[0,.065,.11,.19,.25,.34,.41,.51,.60,.65,.69,.73,.77,.8,.825,.852,.88,.91,.94,.97,1],lambda y,t:side(y,mix(low(y),belt(y),t),s),paint,s<0)
 for c in [-1.30,1.30]:
  # wheelhouse return facing aperture, plus fine stamped body lip
  a=[c+.352*cos(t) for t in span(pi,0,56)]
  a=[c-.373,c-.365,c-.355]+a+[c+.355,c+.365,c+.373]
  grid('Wheel opening flange '+S,a,[0,1],lambda y,t:side(y,low(y)+.002,s,-.036*t),paint,s>0)
  grid('Wheelhouse cavity '+S,a,[0,.3,1],lambda y,t:side(y,low(y)+.007+.018*t,s,-.037-.191*t),dark,s>0)
  curve('Fender pressed lip '+S,[side(y,low(y)+.014,s,.0003) for y in a],.0023,paint)
 # aero rocker ridge: side S valance in front and below each door
 def skirt(y,t):
  shape=tab(t,[(0,-.031),(.22,-.008),(.40,.006),(.72,.012),(1,-.004)])
  z=mix(.157+.015*((y+.02)/.93)**2,.266+.031*((y+.02)/.93)**2,t)
  return side(y,z,s,shape+.031)
 grid('Molded S rocker skirt '+S,span(-.928,.929,36),[0,.22,.4,.72,1],skirt,paint,s<0)
# deck surfaces; width scales across and actual angular sweeps at fascia.
def deck(y,u):
 w=xpos(y,belt(y));x=u*w
 crown=(1-u*u)*(.033 if y>0 else .019)
 if y>.88: crown+=.012*exp(-((abs(u)-mix(.66,.53,edge((y-.88)/1.35)))/.073)**2)*sm((y-.88)/.22)
 # Match the bows of the glass bonding flanges at hood and parcel-shelf ends.
 bow=(.050*exp(-((y-1.0)/.22)**2) if y>0 else -.038*exp(-((y+1.57)/.22)**2))*(1-u*u)
 return x,sy(y,x)+bow,belt(y)+crown
hood0=1.00;trunk0=-1.57
grid('Stamped hood and fender crown',span(hood0,yf,48),span(-1,1,48),deck,paint,True)
grid('Stamped trunk deck and quarter tops',span(yr,trunk0,27),span(-1,1,42),deck,paint,True)
for s,S in [(1,'R'),(-1,'L')]:
 for n,b,e,fun in [('Hood cut line',hood0,yf,lambda y: .955-.36*sm((y-hood0)/(yf-hood0))),('Decklid cut line',yr,trunk0,lambda y:.73+.045*sm((y-yr)/(trunk0-yr)))]:
  P=[deck(y,s*fun(y)) for y in span(b,e,50)]
  curve(n+' '+S,[(x,yy,z+.0008) for x,yy,z in P],.0022,gap)
# Canopy parametrized continuously between sill and roof edge.
CZ=[(trunk0,.975),(-1.43,1.037),(-1.22,1.166),(-.98,1.294),(-.78,1.365),(-.55,1.402),(-.29,1.417),(-.04,1.419),(.18,1.405),(.36,1.363),(.50,1.295),(.69,1.17),(.87,1.013),(.94,.940),(hood0,.902)]
def roofedge(y):return max(belt(y)+.002,herm(y,CZ))
def cp(y,t,s,off=0):
 z=mix(belt(y),roofedge(y),t)
 x=xpos(y,belt(y))-.315*(z-belt(y))+.008*sin(pi*t)+off
 return (s*x,y,z)
def roof(y,u):
 x=cp(y,1,1)[0]*u
 crown=(1-u*u)*mix(.024 if y<0 else .033,.046,sm((roofedge(y)-1.05)/.30))
 # Bow the glass across its width at both bonding lines; central lower edge projects
 # farther over the cowl, while its corners blend into the A / C pillars.
 frontArc=.050*exp(-((y-1.0)/.42)**2)+.035*exp(-((y-.32)/.26)**2)
 rearArc=-.038*exp(-((y+1.57)/.37)**2)-.027*exp(-((y+.77)/.28)**2)
 return x,y+(frontArc+rearArc)*(1-u*u),roofedge(y)+crown
def cutroof(y): # windshield boundaries, moving outward around curved glazing corners
 return 1
for n,a,b,m in [('Rear backlight',trunk0,-.77,glass),('Roof pressing',-.77,.32,paint),('Windscreen',.32,hood0,glass)]:
 grid(n,span(a,b,38),span(-1,1,44),roof,m,True)
 if m==glass:
  for s in [-1,1]:
   grid(n+' ceramic outer frit',span(a,b,30),[.955,.979,1.0],lambda y,u: tuple(v+(0,0,.0008)[i] for i,v in enumerate(roof(y,s*u))),dark,s>0)
  for y in [a,b]:
   curve(n+' bonded edge',[roof(y,u) for u in span(-1,1,40)],.0067,seal)
for s,S in [(1,'R'),(-1,'L')]:
 # Lower belt and upper roof rail frame the actual glass; no closed opaque cabin behind.
 for n,start,end,tp in [('Rear',-1.29,-.19,[(-1.29,.061),(-1.24,.42),(-1.13,.67),(-.97,.814),(-.74,.886),(-.40,.909),(-.19,.909)]),('Front',-.096,.916,[(-.096,.909),(.14,.90),(.37,.865),(.62,.79),(.81,.66),(.882,.39),(.916,.13)])]:
  def ft(y):return tab(y,tp)
  def fl(y):return min(.13,.020/max(.08,roofedge(y)-belt(y)))
  Y=sorted(set(span(start,end,46)+[v[0] for v in tp]))
  for pn,f0,f1,m in [('sill',lambda y:0,lambda y:max(0,fl(y)-.018),paint),('lower seal',lambda y:max(0,fl(y)-.018),fl,seal),('glass',fl,ft,glass),('upper seal',ft,lambda y:min(1,ft(y)+.021),seal),('rail',lambda y:min(1,ft(y)+.021),lambda y:1,paint)]:
   grid(n+' '+pn+' '+S,Y,[0,.5,1],lambda y,t:cp(y,mix(f0(y),f1(y),t),s),m,s<0)
  for boundary in [start,end]:
   curve(n+' vertical channel '+S,[cp(boundary,t,s,.001) for t in span(fl(boundary),ft(boundary),12)],.0043,seal)
 for n,a,b,m in [('Sail C pillar',trunk0,-1.29,paint),('B pillar',-.19,-.096,dark),('A pillar front return',.916,hood0,paint)]:
  grid(n+' '+S,span(a,b,20),span(0,1,10),lambda y,t:cp(y,t,s),m,s<0)
 for a,b in [(trunk0,-.77),(.32,hood0)]:
  grid('Body-color pillar over roof edge '+S,span(a,b,35),([.833,.866,.928,1] if a<0 else [.892,.920,.969,1]),lambda y,u:tuple(v+(0,0,.002)[i] for i,v in enumerate(roof(y,s*u))),paint,s>0)
 curve('Beltline water sweep '+S,[cp(y,.018/max(.1,roofedge(y)-belt(y)),s,.002) for y in span(-1.27,.91,67)],.0047,dark)
 curve('Stamped rain gutter '+S,[roof(y,s*.949) for y in span(-.77,.32,36)],.0026,seal)
# grille and bumper are lofted crosswise using actual section-depth profile
def facep(x,z,front=True,d=0):
 end=yf if front else yr
 ww=xpos(end,z);u=x/ww
 centreprof=herm(z,[(.14,-.101),(.20,-.052),(.27,-.026),(.42,0),(.54,-.004),(.65,-.019),(.80,-.063),(.95,-.085)]) if front else herm(z,[(.15,-.14),(.26,-.084),(.4,0),(.53,-.006),(.60,-.047),(.72,-.079),(.87,-.1),(.96,-.135)])
 # Stamped license panel and integrated wraps are carved into the skin.
 if not front:
  edgeX=.224+.157*edge((z-.585)/.223)
  centreprof-=.061*sm((edgeX-abs(x))/.063)*sm((z-.585)/.035)*sm((.827-z)/.036)
  centreprof-=.022*sm((.63-abs(x))/.12)*sm((z-.198)/.050)*sm((.337-z)/.060)
 else:
  centreprof-=.022*sm((.096-abs(abs(x)-.704))/.031)*sm((z-.307)/.036)*sm((.516-z)/.043)
 y=sy(end,x)+(1 if front else -1)*(centreprof*(1-min(1,abs(u))**3)+d)
 return x,y,z
def endp(u,t,front):
 end=yf if front else yr;cut=.162 if front else .184
 ztop=deck(end,u)[2];z=mix(cut+.04*u**2,ztop,t);x=u*xpos(end,z)
 return facep(x,z,front)
for front,label in [(True,'Front'),(False,'Rear')]:
 if front:
  # Replace just the two fog-pocket neighborhoods in the bumper skin with cut openings.
  fa_us=sorted(set(span(-1,1,80)+[-.8,.8]));fa_vs=sorted(set(span(0,1,31)+[.185,.665]))
  fa_us=[u for i,u in enumerate(fa_us) if i==0 or u-fa_us[i-1]>1e-8]
  rectu=[u for u in fa_us if .8-1e-7<=u<=1.0];rectv=[t for t in fa_vs if .185-1e-7<=t<=.665+1e-7]
  pv=[endp(u,t,True) for u in fa_us for t in fa_vs];f=[];nv=len(fa_vs)
  for i in range(len(fa_us)-1):
   for j in range(nv-1):
    if abs((fa_us[i]+fa_us[i+1])/2)>.8 and .185<(fa_vs[j]+fa_vs[j+1])/2<.665:continue
    c=i*nv+j;f.append((c,c+nv,c+nv+1,c+1))
  emit('Front bumper skin with real fog apertures',pv,f,paint,True)
 else:
  grid(label+' bumper cover',span(-1,1,80),span(0,1,31),lambda u,t:endp(u,t,front),paint,front)
 # connect vertical bumper top to hood/trunk leading edge
 grid(label+' fascia rolled top',span(-1,1,54),[0,.35,.7,1],lambda u,t:tuple(mix(a,b,t) for a,b in zip(endp(u,1,front),deck(yf if front else yr,u))),paint,not front)

# Fascia return skirts flow continuously from the two bumper ends to the wheel openings.
for sign in [-1,1]:
 for fr,ya,yb in [(True,1.674,yf),(False,yr,-1.674)]:
  def bumperreturn(y,t):
   f=sm(((y-ya)/(yb-ya)) if fr else ((yb-y)/(yb-ya)))
   # end apron follows factory side valance with a finished return below the fender
   hem=(.168 if fr else .183)+.023*f+.013*(1-f)**2
   z=mix(hem,floor(y)+.034,t)
   extra=tab(t,[(0,-.022),(.24,-.001),(.51,.011),(.72,.006),(1,-.002)])+.005*f
   return side(y,z,sign,extra)
  grid(('Front' if fr else 'Rear')+' bumper-to-wheel side spat',span(ya,yb,33),[0,.24,.51,.72,1],bumperreturn,paint,sign<0)
# Fine exterior hardware. Rounded outlines are only geometry, not textures.
def rounded(poly,amount=.14,k=4):
 out=[];N=len(poly)
 for i,c in enumerate(poly):
  c=Vector(c);p=Vector(poly[i-1]);q=Vector(poly[(i+1)%N]);a=c+(p-c)*amount;b=c+(q-c)*amount
  for t in span(0,1,k):
   out.append(tuple(a*(1-t)**2+2*c*t*(1-t)+b*t*t))
 return out
def facepatch(n,poly,m,front=True,d=.005,bulge=.001,edge_r=None,edge_m=None):
 loop=rounded(poly);N=len(loop);ctr=tuple(sum(p[i] for p in loop)/N for i in range(2));p=[facep(*ctr,front,d+bulge)];f=[]
 for k,t in enumerate([.26,.55,.78,1]):
  for u,v in loop:p.append(facep(mix(ctr[0],u,t),mix(ctr[1],v,t),front,d+bulge*(1-t*t)))
  if k==0:
   for i in range(N):f.append((0,1+i,1+(i+1)%N))
  else:
   lo=1+(k-1)*N;hi=lo+N
   for i in range(N):f.append((lo+i,hi+i,hi+(i+1)%N,lo+(i+1)%N))
 ob=emit(n,p,f,m)
 if edge_r:curve(n+' perimeter',[facep(x,z,front,d+.0008) for x,z in loop],edge_r,edge_m or m,True)
 return ob
def symmetrical(half):return half+[(-x,z) for x,z in reversed(half) if abs(x)>1e-5]
def lineF(n,coords,r,m,front=True,d=.012):
 P=[]
 for i in range(len(coords)-1):
  a,b=coords[i:i+2]
  P.extend([facep(mix(a[0],b[0],t),mix(a[1],b[1],t),front,d) for t in span(0,1,5)[:-1]])
 P.append(facep(*coords[-1],front,d))
 return curve(n,P,r,m)
# Grille is a recessed V outline, dark backing, clipped diamond lattice and two sculpted wings.
grille=[(-.525,.725),(-.472,.603),(-.429,.540),(-.28,.518),(0,.505),(.28,.518),(.429,.540),(.472,.603),(.525,.725),(.24,.715),(0,.699),(-.24,.715)]
facepatch('Upper trapezoid grille cavity',grille,dark,True,.004,.0005,.007,paint)
def edgesx(z):return tab(z,[(.522,.08),(.537,.37),(.552,.429),(.612,.46),(.682,.49),(.713,.51)])
for slope in [-.68,.68]:
 for j in range(-22,23):
  aa=j*.043;coords=[]
  for z in span(.522,.710,47):
   x=aa+(z-.60)*slope
   if abs(x)<edgesx(z):coords.append(facep(x,z,True,.008))
  if len(coords)>1:curve('Diagonal sport grille lattice',coords,.00215,dark)
for s in [-1,1]:
 wing=[(.032,.597),(.095,.662),(.196,.683),(.457,.706),(.492,.712),(.469,.679),(.172,.640),(.112,.605),(.062,.585)]
 rib=[(.016,.577),(.15,.572),(.298,.589),(.441,.623),(.466,.653),(.45,.626),(.414,.590),(.263,.558),(.101,.548),(.025,.548)]
 for n,p in [('Upper sport grille wing',wing),('Lower sport grille rib',rib)]:facepatch(n,[(s*x,z) for x,z in p],paint,True,.019,.005)
def ovalF(n,x,z,rx,rz,m,front=True,d=.016,r=.003):
 return curve(n,[facep(x+rx*cos(a),z+rz*sin(a),front,d) for a in span(0,2*pi,48)[:-1]],r,m,True)
def badge(front,x,z,rx):
 rz=rx*.655;co=[(x+rx*cos(a),z+rz*sin(a)) for a in span(0,2*pi,42)[:-1]]
 facepatch('Manufacturer marque relief base',co,dark,front,.024,.004)
 for xx,zz,a,b in [(0,0,1,1),(0,.04,.285,.86),(0,.28,.77,.43)]:
  ovalF('Interlocking elliptical badge',x+xx*rx,z+zz*rz,rx*a,rz*b,bright,front,.033,.0034 if front else .0025)
badge(True,0,.632,.068)
# Large slightly arched lower opening from the US S nose, closed stock plate mount above it.
opening=[(-.605,.413),(-.577,.425),(-.343,.406),(0,.395),(.343,.406),(.577,.425),(.605,.413),(.615,.296),(.596,.278),(.25,.25),(0,.248),(-.25,.25),(-.596,.278),(-.615,.296)]
facepatch('Lower radiator intake',opening,dark,True,.005,.001,.006,seal)
for row in range(4):
 z=.273+.0385*row
 for part in range(1):
  P=[facep(x,z+.023*(abs(x)/.598)**2,True,.012) for x in span(-.596,.596,50)]
  curve('Slatted radiator opening',P,.0056,dark)
# generic rectangle plate bracket without a real plate or owner details
plate=[(-.225,.515),(.225,.515),(.225,.410),(-.225,.410)]
facepatch('Blank front numberplate plinth',plate,dark,True,.012,.0016,.0028,gap)
for x in [-.192,.192]:
 for z in [.430,.494]:ovalF('Front numberplate captive screw',x,z,.003,.003,bright,True,.018,.0015)
for s,S in [(1,'R'),(-1,'L')]:
 def sg(p):return [(s*x,z) for x,z in p]
 # Continuous OEM-style droplet: two rails meet at both pointed ends and are
 # lofted as a single formed shell. The same UV field carries the inset optics.
 A=[0,.12,.25,.42,.57,.655,.72,.815,.909,.972,1]
 def F(x,z,o):return Vector(facep(x,z,True,o))
 def W(y,z,o):return Vector(side(y,z,1,o))
 up=[F(.502,.551,.011),F(.531,.636,.020),F(.580,.711,.022),F(.659,.739,.029),
     F(.733,.739,.024),F(.769,.733,.019),W(2.106,.771,.013),
     W(1.932,.802,.013),W(1.752,.824,.009),W(1.634,.827,.007),W(1.589,.823,.007)]
 dn=[up[0],F(.547,.561,.013),F(.599,.580,.022),F(.672,.601,.028),
     F(.736,.635,.026),F(.775,.657,.022),W(2.103,.682,.014),
     W(1.928,.724,.012),W(1.751,.782,.010),W(1.632,.813,.008),up[-1]]
 def rail(vals,u):
  # Slope-limited cubic keeps the polycarbonate inside the stamping at both tips.
  k=next((i for i in range(1,len(A)) if u<=A[i]),len(A)-1)
  aa,bb=A[k-1],A[k];v0,v1=vals[k-1:k+1];x=(u-aa)/(bb-aa)
  m0=(v1-vals[max(0,k-2)])/(bb-A[max(0,k-2)]);m1=(vals[min(len(A)-1,k+1)]-v0)/(A[min(len(A)-1,k+1)]-aa)
  return (2*x**3-3*x*x+1)*v0+(-2*x**3+3*x*x)*v1+(x**3-2*x*x+x)*(bb-aa)*m0+(x**3-x*x)*(bb-aa)*m1
 def lensbasis(u):
  bend=sm((u-.43)/.43)*pi/2;return Vector((sin(bend),cos(bend),0))
 def lampuv(u,v,depth=0):
  zz=rail(dn,u).lerp(rail(up,u),v)
  crown=(.011+.007*exp(-((u-.66)/.20)**2))*sin(pi*v)*sin(pi*u)**.60
  zz+=lensbasis(u)*(crown+depth)
  return (s*zz.x,zz.y,zz.z)
 nn=82;mm=22
 def unified(n,fn,m):
  P=[fn(0,.50)];P+=[fn(i/nn,j/mm) for i in range(1,nn) for j in range(mm+1)];P+=[fn(1,.50)]
  faces=[(0,j+1,j+2) for j in range(mm)]
  for i in range(nn-2):
   a=1+i*(mm+1);b=a+mm+1
   for j in range(mm):faces.append((a+j,b+j,b+j+1,a+j+1))
  a=1+(nn-2)*(mm+1);b=len(P)-1
  faces.extend((a+j,b,a+j+1) for j in range(mm))
  return emit(n+' '+S,P,faces,m,s>0)
 unified('One molded wraparound clear headlamp lens',lampuv,clear)
 unified('Shaped black headlamp cassette',lambda u,v:lampuv(u,v,-.0060),dark)
 outline=[lampuv(u,.0,-.0006) for u in span(0,1,82)]+[lampuv(u,1.0,-.0006) for u in span(1,0,82)[1:-1]]
 curve('Single continuing headlamp gasket '+S,outline,.00185,seal,True)
 def lampoptic(n,u0,v0,ru,rv):
  p=[];f=[];N=36;M=6
  for l in range(M+1):
   rr=mix(.045,1,l/M)
   for k in range(N):
    a=2*pi*k/N
    p.append(lampuv(u0+ru*rr*cos(a),v0+rv*rr*sin(a),-.006+.0024*rr*rr+.00065*(k%2)*rr))
  for j in range(M):
   for k in range(N):f.append((j*N+k,j*N+(k+1)%N,(j+1)*N+(k+1)%N,(j+1)*N+k))
  emit(n+' fluted reflector '+S,p,f,silver,smooth=False)
  def circle(g,z):
   return [lampuv(u0+ru*g*cos(t),v0+rv*g*sin(t),z) for t in span(0,2*pi,44)[:-1]]
  curve(n+' reflector casing '+S,circle(1,-.0029),.0017,bright,True)
  curve(n+' bulb shield '+S,circle(.25,-.0028),.0032,white,True)
 lampoptic('Inner high beam',.325,.505,.102,.400)
 lampoptic('Main low beam',.516,.509,.103,.453)
 lampoptic('Outboard light optic',.724,.51,.090,.423)
 grid('Amber reflector inside swept clear lens '+S,span(.832,.989,32),[0,.14,.5,.86,1],lambda u,v:lampuv(u,mix(.10,.90,v),-.0029),amber,s<0)
 for u in span(.842,.975,15):
  curve('Inner amber reflector microprism '+S,[lampuv(u+.010*(v-.50),v,-.0023) for v in span(.18,.82,6)],.0009,amber)
 curve('Halogen lower reflector swage '+S,[lampuv(u,.119,-.0024) for u in span(.118,.822,46)],.0017,silver)

 # Cutout annulus matches the exact painted bumper grid vertex-for-vertex at the outer edge.
 # The inside is a skew-rounded quadrilateral with a 40 mm blind socket and black housing.
 pr=[(u,rectv[0]) for u in rectu[:-1]]
 pr.extend((rectu[-1],v) for v in rectv[:-1])
 pr.extend((u,rectv[-1]) for u in rectu[:0:-1])
 pr.extend((rectu[0],v) for v in rectv[:0:-1])
 def fg(u,t,d=0):
  x,y,z=endp(s*u,t,True)
  return x,y+d,z
 fc=(.905,.411)
 def fginner(a,scale=1):
  c=cos(a);sn=sin(a);p=4.4;dd=(abs(c)**p+abs(sn)**p)**(-1/p)
  return (fc[0]+(.072*c-.020*sn)*dd*scale,fc[1]+.143*sn*dd*scale)
 fog_a=[atan2((v-fc[1])/.238,(u-fc[0])/.10) for u,v in pr]
 def rings(n,loops,m):
  N=len(pr);V=[v for row in loops for v in row]
  f=[(i*N+j,i*N+(j+1)%N,(i+1)*N+(j+1)%N,(i+1)*N+j) for i in range(len(loops)-1) for j in range(N)]
  return emit(n+' '+S,V,f,m,s>0)
 fg_outer=[fg(u,v) for u,v in pr]
 fg_lip=[fg(*fginner(a,1.085),-.0005) for a in fog_a]
 fg_edge=[fg(*fginner(a,1.00),-.0055) for a in fog_a]
 fg_seat=[fg(*fginner(a,.98),-.0115) for a in fog_a]
 fg_mid=[fg(*fginner(a,.86),-.021) for a in fog_a]
 fg_btm=[fg(*fginner(a,.73),-.043) for a in fog_a]
 rings('Painted fog opening flange', [fg_outer,fg_lip,fg_edge,fg_seat],paint)
 rings('Recessed black fog socket wall',[fg_seat,fg_mid,fg_btm],dark)
 N=len(pr);P=[fg(*fc,-.047)]+fg_btm
 emit('Recessed black fog pocket back '+S,P,[(0,1+k,1+(k+1)%N) for k in range(N)],dark,s>0)
 curve('Inset molded fog surround '+S,fg_seat,.0013,seal,True)
 def fogoptic(r,a,delta):
  return fg(.910+r*.039*cos(a),.389+r*.051*sin(a),delta+.0050*r*r)
 circ=span(0,2*pi,48)
 grid('Fluted reflective fog bowl '+S,span(.013,1,8),circ,lambda r,a:fogoptic(r,a,-.032),silver)
 curve('Fog bowl polished lip '+S,[fogoptic(1,a,-.029) for a in circ[:-1]],.0029,bright,True)
 grid('Protected glass fog lens '+S,span(.010,1,7),circ,lambda r,a:fogoptic(r,a,-.025+.002*(1-r*r)),clear)
 for jj in range(8):
  curve('Fog lens optical moulding '+S,[fogoptic(.18+.60*q,pi*.074+jj*.39,-.024) for q in span(0,1,5)],.0008,white)
 # Keep the S lip under, not over, the physical fog aperture.
 spat=[(.614,.285),(.664,.296),(.748,.324),(.773,.330),(.782,.317),(.759,.268),(.709,.223),(.598,.203),(.448,.197),(.460,.214),(.572,.238)]
 facepatch('Aero bumper corner spat '+S,sg(spat),paint,True,.016,.007,.0025,paint)
 # Tail split across quarters and deck with lobed wrap and individual signal chambers
 tail=[(.377,.850),(.479,.861),(.603,.862),(.714,.854),(.77,.832),(.774,.773),(.744,.734),(.679,.719),(.607,.696),(.493,.702),(.386,.727)]
 facepatch('Rear combination lamp housing '+S,sg(tail),red,False,.009,.002,.004,gap)
 ovalF('Rear outboard circular Fresnel '+S,s*.673,.792,.061,.048,red2,False,.018,.0078)
 ovalF('Rear outboard inner prism '+S,s*.673,.792,.045,.031,red2,False,.020,.0034)
 facepatch('Reverse lamp diffuser '+S,sg([(.399,.810),(.482,.819),(.545,.817),(.567,.799),(.534,.773),(.407,.771)]),white,False,.018,.002)
 for i in range(9):
  x=.416+.014*i
  lineF('Reverse optics flute '+S,sg([(x,.776),(x+.010,.813)]),.0014,silver,False,.023)
 lineF('Trunk split through tail lamp '+S,sg([(.576,.699),(.586,.754),(.578,.857)]),.0027,gap,False,.03)
 # Wrap the tail lamp over the side quarter.
 rlo=[(yr,.746),(-2.23,.758),(-2.15,.779),(-2.08,.802),(-2.014,.837),(-1.968,.871)]
 rhi=[(yr,.836),(-2.25,.855),(-2.14,.872),(-2.04,.879),(-1.968,.877)]
 def rearwrap(y,t,offset=.005):
  return side(y,mix(tab(y,rlo),tab(y,rhi),t),s,offset+.002*sin(pi*t))
 YY=span(yr,-1.968,36)
 grid('Continuous ruby tail outer wing '+S,YY,span(0,1,8),rearwrap,red,s<0)
 for t in [0,1]:curve('Quarter lamp wrap seal '+S,[rearwrap(y,t,.003) for y in YY],.0023,gap)
 def rearcorner(t,u):
  aa=Vector(facep(s*(.765+.004*sin(pi*t)),mix(.747,.832,t),False,.011))
  bb=Vector(rearwrap(yr,t));v=aa.lerp(bb,u);v.x+=s*.004*sin(pi*u);return v
 grid('Continuous ruby tail corner transition '+S,span(0,1,12),span(0,1,9),rearcorner,red,s>0)
 grid('Rear side marker Fresnel '+S,span(-2.095,-2.004,15),span(.28,.73,5),lambda y,t:rearwrap(y,t,.007),red2,s<0)
 for tt in [.0,1.0]:
  curve('Tail corner seal '+S,[rearcorner(tt,u) for u in span(0,1,12)],.0026,gap)
 facepatch('Lower bumper rear reflector '+S,sg([(.669,.374),(.755,.393),(.758,.366),(.68,.338),(.662,.343)]),red2,False,.009,.003,.0023,dark)
 facepatch('Rear lower aero corner '+S,sg([(.476,.238),(.601,.261),(.733,.329),(.772,.366),(.766,.288),(.716,.233),(.542,.202)]),paint,False,.014,.005)
# Rear sculpted garnish, trunk lid embossing, license recess, and assembly lines
rearwell=[(-.372,.799),(.372,.799),(.284,.677),(.238,.613),(.208,.603),(-.208,.603),(-.238,.613),(-.284,.677)]
facepatch('Recessed deck license pocket',rearwell,paint,False,.005,.001,.004,paint)
facepatch('Blank rear plate backplate',[(-.205,.748),(.205,.748),(.205,.64),(-.205,.64)],dark,False,.010,.001)
garn=[(-.407,.844),(-.274,.83),(0,.826),(.274,.83),(.407,.844),(.395,.815),(.285,.80),(0,.791),(-.285,.80),(-.395,.815)]
facepatch('Chrome decklid garnish',garn,bright,False,.016,.003)
for sign in [-1,1]:
 grid('License pocket embossed return',span(.606,.798,28),[0,.25,.50,.75,1],lambda z,t:facep(sign*(.230+.148*edge((z-.606)/.192)+.017*t),z,False,.006+.0028*sin(pi*t)),paint,sign<0)
badge(False,0,.887,.040)
lineF('Painted decklid lower reveal',[(-.573,.720),(-.558,.627),(-.50,.590),(-.27,.580),(0,.578),(.27,.580),(.50,.590),(.558,.627),(.573,.72)],.0028,gap,False,.009)
for s in [-1,1]:
 # Deck wing feet and arched aerofoil. Broad blade, not an oversized racing wing.
 x=s*.514
 y=-2.070
 z=deck(y,x/xpos(y,belt(y)))[2]
 grid('Rear spoiler pedestal',span(-1,1,8),span(0,2*pi,16),lambda h,a:(x+.033*cos(a)*(1-.14*h),y+.037*sin(a)*(1-.20*h),mix(z,1.029+.002*cos(a),(h+1)*.5)),paint)
def wing(u,a):
 y=-2.119+.113*(abs(u)**2.7);length=.091*(1-.29*abs(u)**3);x=.701*u
 z=1.048-.027*abs(u)**2+.011*cos(a)-.010*abs(u)**8
 return x,y+length*cos(a),z+.020*sin(a)*(1-.30*abs(u)**2)
grid('Stock decklid aerofoil',span(-1,1,48),span(0,2*pi,16),wing,paint)
for s in [-1,1]:
 P=[wing(s,a) for a in span(0,2*pi,16)[:-1]];emit('Blade end cap',P,[tuple(range(len(P)))],paint)
for s in [-1,1]:
 def shoulder(y,t):
  z=belt(y)-.105+.022*t
  return side(y,z,s,.0003+.0008*sin(pi*t))
 grid('Shoulder die break',span(-1.94,1.51,125),[0,.28,.55,.82,1],shoulder,paint,s<0)
# Cowl and wipers occupy leading edge of the windscreen.
grid('Windshield cowl',span(.947,1.000,7),span(-.92,.92,52),lambda y,u:tuple(v+(0,0,.0030)[i] for i,v in enumerate(roof(y,u))),dark,True)
def onglass(y,u,h=.009):x,yy,z=roof(y,u);return x,yy,z+h
for y,a,b in [(.921,-.30,-.879),(.898,.62,-.085)]:
 curve('Wiper arm',[onglass(y+.027*t,mix(a,a+.201,t),.010) for t in span(0,1,10)],.0052,dark)
 curve('Curved rubber wiper blade',[onglass(y+.034*(t-.43)**2,mix(b,a+.29,t),.013) for t in span(0,1,20)],.0065,seal)
# Thin rear window heater traces; not an opaque texture plane.
for j in range(8):
 y=-1.422+j*.074
 curve('Backlight heater trace',[onglass(y,u,.00085) for u in span(-.88,.88,38)],.00046,mat('EXT | Frit printed conductor',(.14,.078,.038),.25,.44) if j==0 else bpy.data.materials['EXT | Frit printed conductor'])
def sampled_side(P,s,r=.0026,m=gap):
 pts=[]
 for (ay,az),(by,bz) in zip(P,P[1:]):
  for t in span(0,1,8)[:-1]:
   pts.append(side(mix(ay,by,t),mix(az,bz,t),s,.002))
 pts.append(side(P[-1][0],P[-1][1],s,.002))
 return curve('Door / panel shutline',pts,r,m)
for s,S in [(1,'R'),(-1,'L')]:
 for coords in [[(.94,belt(.94)),(.883,.797),(.813,.603),(.787,.393),(.777,.292),(.713,.26),(.29,.254),(-.09,.252),(-.139,.284),(-.155,.527),(-.155,.79),(-.146,belt(-.146))],[(-.146,.256),(-.57,.255),(-.736,.267),(-.812,.32),(-.843,.434),(-.914,.585),(-1.020,.712),(-1.15,.827),(-1.27,belt(-1.27))]]:
  sampled_side(coords,s)
 # Molded recess and arched grab handle; elliptical rounded cap at rear.
 for yc in [.009,-.938]:
  z=belt(yc)-.084
  pts=[];f=[];N=28;K=8
  for i in range(N+1):
   a=2*pi*i/N
   for k in range(K+1):
    q=2*pi*k/K;yy=yc+(.085+.008*cos(q))*cos(a);zz=z+(.026+.006*cos(q))*sin(a)
    pts.append(side(yy,zz,s,.001+.003*sin(q)))
  for i in range(N):
   for k in range(K):a=i*(K+1)+k;f.append((a,a+K+1,a+K+2,a+1))
  emit('Painted door handle cup '+S,pts,f,paint)
  def pull(v,a):
   yy=yc+v*.081;zz=z+.001+.008*(1-v*v)+.011*sin(a)*sqrt(max(.01,1-v*v))
   return side(yy,zz,s,.012+.021*(1-v*v)+.011*cos(a)*sqrt(max(.01,1-v*v)))
  grid('Pull handle '+S,span(-1,1,22),span(0,2*pi,12),pull,paint)
 # mirror assembly using aerodynamic shell and actual aft-facing glass
 base=rounded([(.667,.935),(.954,.910),(.866,1.062),(.818,1.089)],.12);pts=[side(y,z,s,.020) for y,z in base]
 emit('Mirror sail triangle '+S,pts,[tuple(range(len(pts)))],dark)
 # Factory mirror sits against the sail with a broad molded boot and black lower chin.
 def boot(v,a):
  return (s*mix(.802,.901,v),.774+.055*cos(a)*(1-.24*v),.982+.030*sin(a)+.019*v)
 grid('Molded mirror base '+S,span(0,1,12),span(0,2*pi,24),boot,dark)
 def mir(a,t):
  xx=.902+.112*cos(a)*t;zz=1.021+.065*sin(a)*t+.018*cos(a)*t
  yy=.710+.036*cos(a)*t+.031*sin(a)*t+.162*(1-t*t)
  return s*xx,yy,zz
 grid('Painted mirror cap '+S,span(0,2*pi,36),span(.025,1,12),mir,paint)
 loop=[mir(a,1) for a in span(0,2*pi,36)[:-1]]
 curve('Mirror bezel '+S,loop,.0065,dark,True)
 grid('Mirror lower trim '+S,span(pi+.13,2*pi-.17,22),span(.74,.996,5),lambda a,t:tuple(mir(a,t)[i]+(s*.00065,0,-.0016)[i] for i in range(3)),dark)
 grid('Mirror glass '+S,span(0,2*pi,36),span(.015,.973,6),lambda a,t:(s*(.902+.112*cos(a)*t),.708+.036*cos(a)*t+.031*sin(a)*t,1.021+.065*sin(a)*t+.018*cos(a)*t),mirror)
 # rear bumper to quarter gap
 sampled_side([(-1.963,.725),(-2.13,.700),(-2.28,.674),(yr,.665)],s)
# Fuel door on US left rear quarter; rear pipe with rolled chrome lip and visible black aperture.
fill=rounded([(-1.405,.729),(-1.592,.729),(-1.592,.852),(-1.405,.852)],.32,8)
p=[side(y,z,-1,.0025) for y,z in fill]
curve('Fuel door outline',p,.0018,gap,True)
def pipe(v,a):
 y=mix(-2.028,-2.285,v);return (.55+.039*cos(a),y,.187+.036*sin(a))
grid('Chrome exhaust pipe',span(0,1,6),span(0,2*pi,28),pipe,bright)
P=[pipe(1,a) for a in span(0,2*pi,32)[:-1]];curve('Rolled exhaust tip',P,.0038,bright,True)
emit('Exhaust bore',[(x,y+.004,z) for x,y,z in P],[tuple(range(len(P)))],dark)
# Rear bumper under-valance swage and subtle lettering mapped to actual deck curvature.
facepatch('Rear diffuser lower shadow',[(-.591,.298),(-.482,.288),(0,.274),(.482,.288),(.591,.298),(.557,.259),(.433,.246),(0,.235),(-.433,.246),(-.557,.259)],dark,False,.007,.0009)
for sign in [-1,1]:
 lineF('Lower aero swage',[(sign*.596,.304),(sign*.50,.298),(sign*.17,.288)],.0042,paint,False,.013)
def deck_text(word,xc,z,sz,material):
 # Convert a small sans-serif raised mark, then drape vertices on the rear deck metal.
 cv=bpy.data.curves.new(word+' marking','FONT');cv.body=word;cv.align_x='CENTER';cv.align_y='CENTER';cv.size=sz;cv.space_character=1.14;cv.extrude=.00045;cv.bevel_depth=.00018
 ob=bpy.data.objects.new('Deck badge '+word,cv);bpy.context.collection.objects.link(ob)
 bpy.ops.object.select_all(action='DESELECT');ob.select_set(True);bpy.context.view_layer.objects.active=ob;bpy.ops.object.convert(target='MESH');ob=bpy.context.object
 for v in ob.data.vertices:
  a,b,c=v.co.copy();v.co=facep(xc+a,z+b,False,.010+c)
 ob.data.materials.append(material)
deck_text('COROLLA',-.447,.890,.029,bright)
deck_text('S',.490,.893,.046,red2)
# Erase isolated coplanar-looking gaps at wheelwell: close the inner wall behind tire,
# keeping outer circumference clear of the separate wheel and suspension components.
for sign in [-1,1]:
 for yc in [-1.30,1.30]:
  P=[(sign*.590,yc+.354*cos(a),.316+.354*sin(a)) for a in span(0,pi,44)]
  P+=[(sign*.590,yc-.354,.182),(sign*.590,yc+.354,.182)]
  emit('Inner wheelhouse splash guard',P,[tuple(range(len(P)))],dark)
# Minimal underside: sealed central pan does not obstruct cabin or tire/wheel components.
grid('Underbody pan',span(-1.97,1.79,27),span(-1,1,15),lambda y,u:(u*(.525+.13*(1-abs(y)/2)),y,.147+.014*u*u+.014*(abs(y)/2)**2),dark)
# Combine repeated small components by material to keep the standalone game GLB efficient.
for name in ['Diagonal sport grille lattice','Backlight heater trace','Reverse optics flute','Slatted radiator opening','Door / panel shutline']:
 obs=[o for o in bpy.context.scene.objects if o.name.startswith(name)]
 if len(obs)>1:
  bpy.ops.object.select_all(action='DESELECT')
  for o in obs:o.select_set(True)
  bpy.context.view_layer.objects.active=obs[0];bpy.ops.object.join();bpy.context.view_layer.objects.active.name=name+' | batch'
bpy.ops.object.select_all(action='DESELECT')
# Keep axle centers/center section fixed and bring complete painted fascia and trim
# to the S-specific 179.3-in length (rather than 180-in L/LE).
for ob in bpy.context.scene.objects:
 if ob.type!='MESH':continue
 for vertex in ob.data.vertices:
  y=vertex.co.y
  if y>1.68:vertex.co.y=y-.02780717*sm((y-1.68)/(.56580717))
  elif y<-1.68:vertex.co.y=y+.00626561*sm((-y-1.68)/(.66226561))
sc=bpy.context.scene;sc.unit_settings.system='METRIC'
sc['Model']='2012 U.S. Corolla S geometric interpretation, no scanner or OEM CAD'
sc['Source dimensions']='US 2012 Toyota Corolla brochure, specifications page, S column; 179.3in length, 69.4in width, 57.7in height, 102.4in wheelbase'
bpy.context.preferences.filepaths.save_version=0
bpy.ops.wm.save_as_mainfile(filepath=str(D/'exterior.blend'))
bpy.ops.export_scene.gltf(filepath=str(D/'exterior.glb'),export_format='GLB',export_yup=True,export_cameras=False,export_lights=False)
obs=[o for o in sc.objects if o.type=='MESH']
V=[o.matrix_world@v.co for o in obs for v in o.data.vertices]
bounds=[[min(v[i] for v in V),max(v[i] for v in V)] for i in range(3)]
stats={'mesh_objects':len(obs),'triangles':sum(sum(len(p.vertices)-2 for p in o.data.polygons) for o in obs),'bounds_m':bounds,'note':'Mirror-inclusive width. Not factory CAD or a calibrated likeness score.'}
(D/'exterior_report.json').write_text(json.dumps(stats,indent=2))
print('EXTERIOR_REPORT',stats)


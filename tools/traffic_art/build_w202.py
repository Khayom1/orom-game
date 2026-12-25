#!/usr/bin/env python3
"""OROM-owned 1990s W202-inspired traffic art. Run python3 tools/traffic_art/build_w202.py OUTPUT.
Original lofts and wheels using project LR127 math; front optics from an adapted public-domain W202 photograph."""
import sys,math,struct,json,hashlib
import base64
from pathlib import Path
ROOT=Path(__file__).resolve().parents[2]
sys.path.insert(0,str(ROOT/'prototypes/jarvis3/j3-lr127-rural-fleet/lanes/art/tools'))
from mesh import Part,rgba,add,sub,scale,unit,cross,vecmix
OUT=Path(sys.argv[1]); OUT.mkdir(parents=True,exist_ok=True)
ID='mercedes_c_class_w202'
L,W,H,WB,R=4.490,1.720,1.427,2.690,.307
AX=(-1.438,1.252); TRACK=(1.499,1.464)
PAINT=rgba('#8C9EA8'); BUMP=rgba('#626e73'); DARK=rgba('#282b2c'); GASK=rgba('#202423'); CH=rgba('#a7aeb1'); BRIGHT=rgba('#d3d6d0'); RED=rgba('#9e1f22'); AMBER=rgba('#c77724')
STEEL=rgba('#899398'); CAB=rgba('#4e4d4b'); SEAT=rgba('#4e575a'); BLACK=rgba('#343332')
def col(h):return rgba(h)
def sat(t):return min(max(0.,t),1.)
def ls(a,b,n):return [a+(b-a)*i/n for i in range(n+1)]
def interp(knots,x):
 if x<=knots[0][0]:return knots[0][1]
 for (a,b),(c,d) in zip(knots,knots[1:]):
  if x<=c:return b+(d-b)*(x-a)/(c-a)
 return knots[-1][1]
def mk(names):return {k:Part() for k in names}
def arcmix(p,u,v):return vecmix(vecmix(p[0],p[1],u),vecmix(p[3],p[2],u),v)
def band(m,pts,a,b,c,n=None):
 for i in range(len(pts)-1):
  m.quad(a(pts[i]),a(pts[i+1]),b(pts[i+1]),b(pts[i]),c,n)
def tube(m,pts,r,c,s=5):
 for a,b in zip(pts,pts[1:]):
  v=unit(sub(b,a)); u=unit(cross(v, (0,1,0) if abs(v[1])<.86 else (0,0,1))); w=cross(u,v)
  def p(a,i):return add(a,add(scale(u,r*math.cos(i*2*math.pi/s)),scale(w,r*math.sin(i*2*math.pi/s))))
  for i in range(s):
   mid=scale(add(sub(p(a,i),a),sub(p(a,i+1),a)),.5);m.quad(p(a,i),p(a,i+1),p(b,i+1),p(b,i),c,mid)
def inset(m,p,c,th,direction):
 center=tuple(sum(q[j] for q in p)/len(p) for j in range(3));k=[vecmix(q,center,th) for q in p]
 for i in range(len(p)):m.quad(p[i],p[(i+1)%len(p)],k[(i+1)%len(k)],k[i],c,direction)
 return k
def roundpanel(m,p,c,normal,bevel=.085):
 poly=[]
 for n,pt in enumerate(p):
  prev=p[n-1];nxt=p[(n+1)%len(p)]
  poly+=[vecmix(pt,prev,bevel),vecmix(pt,nxt,bevel)]
 m.poly(poly,c,normal);return poly
# z is longitudinal; y measured from road. Rounded fender stationary traffic clearances.
def hw(z):return interp([(-L/2,.748),(-2.06,.806),(-1.72,.842),(-1.40,.855),(-.75,.858),(.22,.846),(1.23,.859),(1.74,.85),(2.03,.823),(L/2,.760)],z)
def belt(z):return interp([(-L/2,.722),(-2.04,.760),(-1.42,.803),(-.98,.853),(-.75,.858),(0,.841),(.61,.853),(1.27,.878),(1.63,.911),(1.99,.902),(L/2,.850)],z)
def zsurf(z,xx):return z+max((-.5-z)/1.745,0)**3*.112*abs(xx)**2.8 - max((z-.9)/1.345,0)**3*.15*abs(xx)**3
def arch(z):
 d=min(abs(z-a) for a in AX); rr=.336
 if d<=rr:return max(.219,.301+math.sqrt(max(0,rr*rr-d*d)))
 if d<=rr+.033:return .301-.082*(d-rr)/.033
 return .219
def sidepoint(z,u,s):
 wd=hw(z)*interp([(0,.914),(.11,.958),(.32,1),(.58,1.004),(.79,.998),(1,.965)],u);return (s*wd,arch(z)+(belt(z)-arch(z))*u,zsurf(z,1))
def hood(z,u):
 # Twin creases that start at the grill and fan into upper fenders.
 width=hw(z)*.965; f=max(0,min(1,(-.78-z)/.42)); crown=.048*(1-abs(u)**2)+.017*math.exp(-((abs(u)-(.42+.16*(z+L/2)/1.4))/.098)**2)*f
 return u*width,belt(z)+crown,zsurf(z,u)
def cabwin(s,z,y):
 taper=interp([(0.84,.830),(.88,.820),(1.08,.767),(1.29,.701),(1.38,.658)],y);taper*=1-.045*min(1,abs((z-.30)/1.23)**2)
 return (s*taper,y,z)
# Curved greenhouse windshield and backlight stay fully framed. Frames are physical painted/glazing boundaries.
def cabbody(parts,near):
 paint,t,g=parts['Enamel'],parts['Trim'],parts['Glazing']
 roofcoords=[(-.45,1.347),(-.33,1.386),(-.13,1.402),(.37,1.409),(.66,1.392),(.78,1.359)]
 for (a,h),(b,k) in zip(roofcoords,roofcoords[1:]):
  def rp(z,y,u):return (cabwin(1,z,y)[0]*u,y+.018*(1-u*u),z)
  for u,v in zip(ls(-1,1,8 if near else 4),ls(-1,1,8 if near else 4)[1:]):paint.quad(rp(a,h,u),rp(b,k,u),rp(b,k,v),rp(a,h,v),PAINT,(0,1,0))
 for s in (-1,1):
  # Side windows set in painted longitudinal panel: not just a dark quad outside solid doors.
  # Arrays ordered across vent/A, front window, B post, rear window, rear quarter/C pillar.
  bottom=[(-1.02,.857),(-.902,.854),(.18,.855),(.235,.855),(.812,.873),(.99,.879),(1.475,.897)]
  top=[(-.45,1.347),(-.377,1.348),(.155,1.39),(.205,1.391),(.66,1.361),(.73,1.337),(.78,1.359)]
  for i in range(6):
   P=[cabwin(s,*v) for v in [bottom[i],bottom[i+1],top[i+1],top[i]]]
   if i in [1,3,4]:
    inner=inset(t,P,CH,.045,(s,0,0));inner=inset(t,inner,GASK,.061,(s,0,0));g.poly(inner,rgba('#506366',.53) if near else rgba('#405052'),(s,.25,0))
   elif i==2:t.poly(P,GASK,(s,0,0))
   else:paint.poly(P,PAINT,(s,0,0))
  # Continuous frame over creased front and rear door window tops.
  tube(t,[cabwin(s,*q) for q in top],.008,CH,5)
  tube(t,[cabwin(s,*q) for q in bottom],.011,CH,5)
  # roof-side rail bridging roof arc and upper side window support
  rawtop=[(-.45,1.347),(-.377,1.348),(.155,1.39),(.205,1.391),(.66,1.361),(.73,1.337),(.78,1.359)]
  for a,b in zip(rawtop,rawtop[1:]):
   q=cabwin(s,*a);r=cabwin(s,*b);x=cabwin(s,a[0],interp(roofcoords,a[0]));y=cabwin(s,b[0],interp(roofcoords,b[0]));paint.quad(q,r,y,x,PAINT,(s,.5,0))
  # waist panel joins exact side sheet metal nodes to side glass bottom.
  for a,b in zip(bottom,bottom[1:]):paint.quad(sidepoint(a[0],1,s),sidepoint(b[0],1,s),cabwin(s,*b),cabwin(s,*a),PAINT,(s,0,0))
 for front in [True,False]:
  z0,y0,z1,y1=(-1.02,.857,-.45,1.347) if front else (1.475,.897,.78,1.359);sign=-1 if front else 1
  def pane(u,v):
   x,y,z=arcmix([cabwin(-1,z0,y0),cabwin(1,z0,y0),cabwin(1,z1,y1),cabwin(-1,z1,y1)],(u+1)*.5,v)
   z+=sign*.047*(1-u*u)*math.sin(math.pi*v); y+=.017*(1-u*u);return (x,y,z)
  xs=[-1,-.955,-.5,0,.5,.955,1];ys=[0,.067,.57,.946,1]
  for ii,(a,b) in enumerate(zip(xs,xs[1:])):
   for jj,(c,d) in enumerate(zip(ys,ys[1:])):
    edge=ii in [0,5] or jj in [0,3];m=t if edge else g;color=GASK if edge else (rgba('#51696b',.43) if near else rgba('#45565a'));m.quad(pane(a,c),pane(b,c),pane(b,d),pane(a,d),color,(0,.6,sign))
   # closed lower valance bridging deck and front/rear of glass.
   paint.quad(hood(z0,a),hood(z0,b),pane(b,0),pane(a,0),PAINT,(0,1,sign))
  if front and near: # W202 single sweeping windscreen wiper, parked.
   tube(t,[pane(-.06,.08),pane(.25,.135),pane(.73,.21)],.010,GASK,6)
def side_x(z,y):
 h=arch(z);return abs(sidepoint(z,max(0,min(1,(y-h)/max(.04,belt(z)-h))),1)[0])
def tire(m,near):
 N=32 if near else 16; T=.095
 def pt(x,r,th):return(x,r*math.cos(th),r*math.sin(th))
 def lathe(profile,c):
  for (x,r),(y,q) in zip(profile,profile[1:]):
   for j in range(N):
    a=j*math.tau/N;b=(j+1)*math.tau/N;d=((r-q),math.cos((a+b)/2)*(y-x),math.sin((a+b)/2)*(y-x));m.quad(pt(x,r,a),pt(x,r,b),pt(y,q,b),pt(y,q,a),c,d)
 lathe([(-T*.81,.184),(-T,.216),(-T*.979,.269),(-T*.80,.294),(-T*.63,R),(T*.63,R),(T*.8,.295),(T,.268),(T,.215),(T*.81,.184)],col('#27292a'))
 for s in [-1,1]:
  def at(x,r,a):return pt(s*x,r,a)
  def ring(r1,r2,d1,d2,c):
   for j in range(N):
    a=j*math.tau/N;b=(j+1)*math.tau/N;m.quad(at(d1,r1,a),at(d1,r1,b),at(d2,r2,b),at(d2,r2,a),c,(s,0,0))
  for a,b,x,y,c in [(0,.184,.054,.056,col('#3d4244')),(.167,.196,.075,.089,BRIGHT),(.195,.209,.089,.087,CH),(.208,.219,.087,.09,col('#37393a')),(0,.069,.095,.096,CH)]:ring(a,b,x,y,c)
  # 8-slot W202-style alloy wheel. Slots are open with brake disc behind.
  for j in range(8):
   a=j*math.tau/8; half=.13
   ring_pts=[at(.094,.060,a-.35),at(.085,.113,a-.295),at(.077,.173,a-half),at(.077,.176,a+.16),at(.085,.111,a+.248),at(.094,.060,a+.35)]
   m.poly(ring_pts,STEEL,(s,0,0))
   if near:
    m.quad(ring_pts[1],ring_pts[2],at(.064,.172,a-half),at(.065,.11,a-.295),DARK,(s,0,0))
  if near:
   for j in range(5):
    a=math.tau*j/5
    for k in range(6):
     def lug(i):
      a0=i*math.tau/6;return(s*.10,.044*math.cos(a)+.007*math.cos(a0),.044*math.sin(a)+.007*math.sin(a0))
     m.tri((s*.10,.044*math.cos(a),.044*math.sin(a)),lug(k),lug(k+1),DARK,(s,0,0))
   ring(.268,.271,.094,.094,col('#424345'))
def far_wheel(m):
 # Closed silhouette & depicted alloy flange; brake hardware and dual inner barrel not needed at distance.
 n=12; hw=.088
 def f(x,r,j):
  a=j*math.tau/n;return (x,r*math.cos(a),r*math.sin(a))
 for a,b in zip([(-hw,.253),(-.063,R),(.063,R)], [(-.063,R),(.063,R),(hw,.253)]):
  for j in range(n):
   v=(j+.5)*math.tau/n;m.quad(f(*a,j),f(*a,j+1),f(*b,j+1),f(*b,j),(col('#292b2e')),(0,math.cos(v),math.sin(v)))
 for side in [-1,1]:
  for j in range(n):
   for r1,r2,x1,x2,c in [(.253,.185,hw,hw,col('#2c2d2f')),(.185,.133,hw,hw*.94,CH)]:
    m.quad(f(side*x1,r1,j),f(side*x1,r1,j+1),f(side*x2,r2,j+1),f(side*x2,r2,j),c,(side,0,0))
   m.tri((side*.089,0,0),f(side*.081,.133,j),f(side*.081,.133,j+1),STEEL if j%2 else col('#60696c'),(side,0,0))
def clad(parts,near):
 p,t,g=parts['Enamel'],parts['Trim'],parts['Glazing']
 zs=set(ls(-L/2,L/2,32 if near else 7));zs.update([-1.02,1.475,-2.04,-1.42,-.98,-.75,0,.61,1.27,1.63,1.99]);zs.update(AX)
 for axle in AX:
  for j in range((20 if near else 8)+1):zs.add(axle+.336*math.cos(math.pi*j/(20 if near else 8)))
  for s in [-1,1]:zs.add(axle+s*.369)
 zs=sorted(zs);ux=[0,.11,.32,.58,.79,1.] if near else [0,.32,.79,1.]
 for a,b in zip(zs,zs[1:]):
  for s in (-1,1):
   for lo,hi in zip(ux,ux[1:]):
    p.quad(sidepoint(a,lo,s),sidepoint(b,lo,s),sidepoint(b,hi,s),sidepoint(a,hi,s),BUMP if lo<.115 else PAINT,(s,0,0))
   # Actual wheels inside geometric fender well with metal lip & continuous inner return.
   qa=sidepoint(a,0,s);qb=sidepoint(b,0,s)
   if max(arch(a),arch(b))>.234:
    f=lambda v:(v[0]-s*.068,v[1]-.008,v[2]);t.quad(qa,qb,f(qb),f(qa),col('#41484a'),(s,-1,0))
    f2=lambda v:(s*.485,v[1]-.027,v[2]);t.quad(f(qa),f(qb),f2(qb),f2(qa),col('#383b3a'),(s,-1,0))
   if near and max(arch(a),arch(b))<.48:
    def rail(z,dy):
     y=.494+dy;return(s*(side_x(z,y)+.006),y,zsurf(z,1))
    t.quad(rail(a,0),rail(b,0),rail(b,.027),rail(a,.027),col('#565e61'),(s,0,0))
  if b<=-1.02+.001 or a>=1.475-.001:
   xs=ls(-1,1,18 if near else 6)
   for u,v in zip(xs,xs[1:]):p.quad(hood(a,u),hood(a,v),hood(b,v),hood(b,u),PAINT,(0,1,0))
 # Solid undertray closes through view when peering from behind.
 t.box((0,.216,0),(1.04,.075,L*.91),col('#343637'))
 # Side panel lines shaped down and across doors; bent door handles/body-color rub mouldings.
 for s in [-1,1]:
  for pts in [[(-.66,.84),(-.67,.65),(-.70,.45),(-.64,.297),(-.50,.276),(.13,.276),(.225,.305),(.21,.65),(.18,.847)],
              [(.225,.306),(.76,.302),(.83,.386),(.86,.53),(.94,.68),(1.009,.856)]]:
   points=[(s*(side_x(z,y)+.0028),y,zsurf(z,1)) for z,y in pts]
   if near:tube(t,points,.0042,col('#42494b'),4)
  for z in [.055,.810]:
   def cup(y,z):return (s*(side_x(z,y)+.006),y,z)
   P=[cup(.721,z-.071),cup(.733,z-.088),cup(.761,z-.073),cup(.762,z+.061),cup(.738,z+.071),cup(.719,z+.06)];t.poly(P,DARK,(s,0,0))
   tube(t,[(s*(side_x(k,.75)+.014),.748,k) for k in [z-.060,z-.028,z+.054]],.012,CH,6)
  # Streamlined mirror cap: four perimeter rings, coloured crown, recessed reflective rear panel.
  base=(-.692,.916); t.box((s*.829,.917,-.663),(.095,.052,.086),DARK)
  pr=[(.79,.934,-.713,.011,.030),(.829,.950,-.720,.054,.094),(.893,.961,-.712,.064,.119),(.960,.961,-.704,.050,.095),(.985,.96,-.70,.026,.045)]
  def mir(a,j):
   x,y,z,h,k=a;an=math.tau*j/10;return(s*x,y+h*math.cos(an),z+k*math.sin(an))
  for a,b in zip(pr,pr[1:]):
   for j in range(10):
    k=j*math.tau/10;n=(s*.08,math.cos(k),math.sin(k));t.quad(mir(a,j),mir(a,j+1),mir(b,j+1),mir(b,j),CH if math.sin(k)>.50 else PAINT if math.cos(k)>-.14 else DARK,n)
  t.poly([mir(pr[-1],u) for u in range(10)],PAINT,(s,0,0))
 # Hood groove avoids fake flat texture; follows actual crowned sheet metal.
 for s in [-1,1]:
  if near:tube(t,[add(hood(z,s*(.86-.36*sat((-z-1.02)/1.22))),(0,.002,0)) for z in ls(-2.224,-1.035,13)],.0038,col('#50616a'),4)
 cabbody(parts,near)

# Bend the photo-derived optics over the existing negative-Z fascia. No extra mesh or
# material: ordinary trim samples a white swatch, optical faces alone receive local UVs.
def mapped_quad(t,Q,UV,normal):
 if not hasattr(t,'optuv'):t.optuv={}
 # Each optical position/normal has a unique white vertex for sampling.
 mark=len(t.ind); t.quad(*Q,(1.,1.,1.,1.),normal)
 for idx in t.ind[mark:]:
  pi=min(range(4),key=lambda j:sum((t.pos[idx][k]-Q[j][k])**2 for k in range(3)))
  t.optuv[idx]=UV[pi]
def tileUV(x,u,v):
 return ((x+.5+223*u)/512.,(16.5+103*v)/256.)
def optic_sheet(t,face,side,near):
 # u from fender to grille; v from top to bottom of the moulded W202 optic.
 top=[(0,.706,.682),(.10,.686,.710),(.26,.642,.718),(.61,.504,.736),(.87,.399,.740),(1,.357,.723)]
 bot=[(0,.729,.573),(.10,.704,.555),(.26,.639,.548),(.61,.501,.542),(.87,.401,.544),(1,.338,.555)]
 curvature=lambda u:math.sin(math.pi*u)
 def at(u,v):
  xt=interp([(a,b) for a,b,_ in top],u);xb=interp([(a,b) for a,b,_ in bot],u)
  yt=interp([(a,c) for a,_,c in top],u);yb=interp([(a,c) for a,_,c in bot],u)
  return face(side*(xt*(1-v)+xb*v),yt*(1-v)+yb*v,.035+.007*curvature(u)*math.sin(math.pi*v))
 us=sorted({*[a for a,_,_ in top],*ls(0.,1.,6 if near else 4)});vs=ls(0.,1.,2 if near else 1)
 rim=[at(u,0) for u in us]+[at(u,1) for u in reversed(us)]
 center=tuple(sum(q[i] for q in rim)/len(rim) for i in range(3))
 for a,b in zip(rim,rim[1:]+rim[:1]):
  outside=lambda q:(center[0]+(q[0]-center[0])*1.036,center[1]+(q[1]-center[1])*1.080,q[2]+.003)
  t.quad(outside(a),outside(b),b,a,GASK,(0,0,-1))
 for a,b in zip(us,us[1:]):
  for v,w in zip(vs,vs[1:]):
   uv=[(a,v),(b,v),(b,w),(a,w)]
   mapped_quad(t,[at(x,y) for x,y in uv],[tileUV(16,x,y) for x,y in uv],(0,0,-1))

 # The amber prism wraps continuously onto the fender. All points follow the
 # section of the *actual* bumper and wing; no isolated floating side polygon.
 stations=[-L*.5,-2.21,-2.17,-2.145] if near else [-L*.5,-2.145]
 tip_top=at(0,0);tip_bottom=at(0,1)
 for j,z in enumerate(stations):
  f=(z+L*.5)/(.100)
  top_y=.682-.021*f;bot_y=.573+.033*f
  p=lambda y:(side*(side_x(z,y)+.0035),y,zsurf(z,1))
  next_top,next_bottom=p(top_y),p(bot_y)
  mapped_quad(t,[tip_top,next_top,next_bottom,tip_bottom],[tileUV(16,u,v) for u,v in [(.01,0),(.17,0),(.17,1),(.01,1)]],(side,0,-.2))
  tip_top,tip_bottom=next_top,next_bottom

def grille_sheet(t,face,near):
 # Rectified mesh has a physical brow and louver depth, not a rectangle floating over the bumper.
 def at(u,v):
  w=.313*(1-v)+.274*v
  y=.764*(1-v)+.555*v
  return face((u*2.-1.)*w,y,.026+.005*(1-(2*u-1)**2)+(.0013*math.cos(16*math.pi*v) if near else 0))
 us=ls(0.,1.,2); vs=ls(0.,1.,16 if near else 2)
 for a,b in zip(us,us[1:]):
  for c,d in zip(vs,vs[1:]):
   uv=[(a,c),(b,c),(b,d),(a,d)]
   # Grille photograph is symmetric except for the real centre divider.
   mapped_quad(t,[at(x,y) for x,y in uv],[tileUV(272,x,y) for x,y in uv],(0,0,-1))

def fascia(parts,near):
 p,t=parts['Enamel'],parts['Trim']
 # A true curved face continuous with side/hood. Column z also varies across bumper levels.
 for front in (True,False):
  sign=-1 if front else 1; ze=sign*L*.5; half=hw(ze); ht=belt(ze); bot=.219
  def face(x,y,d=0):
   u=x/(half*.965)
   bump=.024*math.exp(-((y-.403)/.086)**2)-.033*max(0,(.33-y)/.15)
   return (x,y,zsurf(ze,u)+sign*(bump+d))
  for i,(u,v) in enumerate(zip(ls(-1,1,18 if near else 6),ls(-1,1,18 if near else 6)[1:])):
   def end(u,j):
    use=[0,.13,.31,.48,.69,.89,1][j]; body=sidepoint(ze,use,1)[0]*u;y=bot+(ht-bot)*use
    if j==6:return hood(ze,u)
    return face(body,y)
   for j in range(6):p.quad(end(u,j),end(v,j),end(v,j+1),end(u,j+1),BUMP if j<3 else PAINT,(0,0,sign))
  def flat(poly,d):return [face(x,y,d) for x,y in poly]
  def patch(poly,d,color):return roundpanel(t,flat(poly,d),color,(0,0,sign),.045)
  def ring(poly,d,w,c,fill):
   P=flat(poly,d);q=inset(t,P,c,w,(0,0,sign));q=[(x,y,z+sign*.001) for (x,y,z) in q];t.poly(q,fill,(0,0,sign));return q
  # Full width impact strip wrapping into returns; red lamps never emissive by default.
  us=ls(-.995,.995,22 if near else 5)
  for y0,y1,xscale,mat in [(.39,.478,1.01,BUMP),(.449,.464,1.015,CH),(.238,.263,.97,DARK)]:
   for ua,ub in zip(us,us[1:]):
    xa,xb=ua*half*xscale,ub*half*xscale
    t.quad(face(xa,y0,.021),face(xb,y0,.021),face(xb,y1,.020),face(xa,y1,.020),mat,(0,0,sign))
  # Recess and plates, deliberately no copied plate/logo artwork.
  plate_y=.418 if front else .648
  ring([(-.247,plate_y-.060),(.247,plate_y-.060),(.247,plate_y+.060),(-.247,plate_y+.060)],.047,.07,DARK,col('#d9d8c7'))
  for s in [-1,1]:patch([(s*.23,plate_y-.006),(s*.223,plate_y-.006),(s*.223,plate_y+.003),(s*.23,plate_y+.003)],.050,DARK)
  if front:
   # Full-width inset lower air channel with a shallow horizontal louver and small outboard fog inserts.
   patch([(-.674,.291),(-.627,.273),(.627,.273),(.674,.291),(.689,.344),(.657,.360),(-.657,.360),(-.689,.344)],.035,col('#252c2d'))
   for s0 in [-1,1]:
    patch([(s0*.217,.302),(s0*.608,.302),(s0*.638,.313),(s0*.219,.313)],.041,col('#6c7678'))
   # Elevated upright trapezoidal brightwork grille and W202 rectangular wraparound compound lamps.
   q=[(-.296,.543),(.296,.543),(.346,.752),(.325,.784),(-.325,.784),(-.346,.752)];ring(q,.020,.095,CH,col('#20272a'))
   grille_sheet(t,face,near)
   patch([(-.436,.289),(.436,.289),(.457,.349),(-.457,.349)],.023,DARK)
   if near:
    for j in range(9):
     x=-.398+j*.1;patch([(x,.293),(x+.014,.293),(x+.014,.344),(x,.344)],.025,BUMP)
   for s in [-1,1]:
    optic_sheet(t,face,s,near)
    patch([(s*.51,.309),(s*.644,.316),(s*.660,.347),(s*.507,.340)],.044,col('#788687'))
  else:
   for s in [-1,1]:
    # Signature triangular / vertically ribbed tail clusters flow from trunk into rear quarters.
    outline=[(.337,.631),(.435,.613),(.695,.615),(.758,.653),(.751,.829),(.701,.861),(.565,.830),(.426,.735)]
    ring([(s*x,y) for x,y in outline],.018,.080,GASK,RED)
    for n,(y,x,w,color) in enumerate([(.652,.401,.327,col('#af3230')),(.692,.433,.296,col('#c25d41')),(.727,.473,.257,col('#bbada0')),(.768,.520,.206,col('#9c1c24')),(.804,.568,.158,col('#ad242a'))]):
     patch([(s*x,y),(s*(x+w),y+.005),(s*(x+w),y+.017),(s*(x+.014),y+.020)],.023,color)
    # small side-facing tip continues the triangular shape, rather than tail lamps facing only aft.
    y=.735;P=[(s*side_x(1.989,.788),.788,1.989),(s*.811,.807,2.031),(s*.774,.817,2.110),(s*.773,.656,2.113),(s*.809,.681,2.015)]
    t.poly([(x+s*.003,y,z) for x,y,z in P],RED,(s,0,.48))
   if near:
    tube(t,[face(x,.789+.006*(1-(x/.30)**2),.013) for x in ls(-.28,.28,6)],.008,CH,6)
def cabin(parts,near):
 t=parts['Trim']
 # Soft surfaces, shaped with metric rings. Low-detail only retains cushion silhouette.
 def seat(x,y,z,w,depth):
  rings=[(.0,.83,.75,0),(.047,1,.94,.015),(.111,.93,1,.020)]
  def profile(r,j):
   h,a,b,off=r;v=math.tau*j/12;c=math.cos(v);s=math.sin(v);return(x+.5*w*a*math.copysign(abs(c)**.48,c),y+h,z+off+depth*.5*b*math.copysign(abs(s)**.47,s))
  for a,b in zip(rings,rings[1:]):
   for j in range(12):t.quad(profile(a,j),profile(a,j+1),profile(b,j+1),profile(b,j),SEAT,(math.cos(j*math.tau/12),.2,math.sin(j*math.tau/12)))
  t.poly([profile(rings[-1],u) for u in range(12)],col('#555e60'),(0,1,0))
  def headshape(w,h,z0,y0):
   for a,b in zip([(0,.82),(.16,.99),(.83,1),(1,.79)],[(.16,.99),(.83,1),(1,.79)]):
    def q(row,j):
     u,k=row;v=j*math.tau/12;cv=math.cos(v);sv=math.sin(v);return(x+w*.5*k*math.copysign(abs(cv)**.60,cv),y0+h*u,z0+(.028 if h<.2 else .1)*u+.065*k*math.copysign(abs(sv)**.62,sv))
    for j in range(12):t.quad(q(a,j),q(a,j+1),q(b,j+1),q(b,j),SEAT,(math.cos(j*math.tau/12),.1,math.sin(j*math.tau/12)))
   t.poly([q((1,.79),i) for i in range(12)],SEAT,(0,1,0))
  headshape(w,.41,z+.15,y+.063)
  if near:headshape(w*.59,.13,z+.252,y+.503)
 for s in [-1,1]:seat(s*.375,.403,.025,.46,.48);seat(s*.39,.420,.805,.53,.37)
 t.box((0,.352,.28),(1.39,.050,1.9),CAB)
 t.box((0,.759,-.765),(1.42,.135,.27),col('#424646'))
 if near:
  # original driver control silhouettes through the windshield, no instruction/physics.
  loop=[(-.375+.168*math.cos(k*math.tau/24),.777+.147*math.sin(k*math.tau/24),-.46+.068*math.sin(k*math.tau/24)) for k in range(25)]
  tube(t,loop,.016,DARK,6);t.box((-.375,.775,-.453),(.233,.078,.036),GASK)
  t.box((0,.486,.013),(.155,.119,.53),CAB);t.box((.019,.585,-.178),(.047,.107,.047),DARK)
def smooth_paint(part):
 # Average only compatible face normals at a shared vertex; hard fender/well edges remain sharp.
 from collections import defaultdict
 pts=defaultdict(set)
 for i,v in enumerate(part.pos):pts[v].add(part.norm[i])
 def normal(v,n):
  hits=[h for h in sorted(pts[v]) if sum(a*b for a,b in zip(h,n))>.895]
  return unit(tuple(sum(h[k] for h in hits) for k in range(3))) if hits else n
 part.norm=[normal(v,n) for v,n in zip(part.pos,part.norm)]
def export(near):
 body=mk(['Enamel','Trim','Glazing']);clad(body,near);fascia(body,near);
 if near:cabin(body,True)
 smooth_paint(body['Enamel']);w=Part(); (tire(w,True) if near else far_wheel(w))
 buf=bytearray();acc=[];views=[];materials=[]
 for name,metal,rough in [('Enamel',.38,.31),('Trim',.17,.43),('Glazing',.05,.20),('Wheel',.17,.53)]:
  mat={'name':name,'pbrMetallicRoughness':{'baseColorFactor':[1,1,1,1],'metallicFactor':metal,'roughnessFactor':rough}}
  if name=='Trim':mat['pbrMetallicRoughness']['baseColorTexture']={'index':0}
  if name=='Glazing' and near:mat.update(alphaMode='BLEND',doubleSided=True)
  materials.append(mat)
 def attr(vals,k,fmt,ctype,target):
  buf.extend(b'\x00'*(-len(buf)%4));start=len(buf);data=[x for v in vals for x in v] if k>1 else vals
  buf.extend(struct.pack('<'+str(len(data))+fmt,*data));views.append({'buffer':0,'byteOffset':start,'byteLength':len(buf)-start,'target':target})
  a={'bufferView':len(views)-1,'componentType':ctype,'type':{1:'SCALAR',2:'VEC2',3:'VEC3',4:'VEC4'}[k],'count':len(vals)}
  if k==4:a['normalized']=True
  if k==3:a.update(min=[min(x[i] for x in vals) for i in range(3)],max=[max(x[i] for x in vals) for i in range(3)])
  acc.append(a);return len(acc)-1
 def prim(part,mat):
  ci=attr([[max(0,min(255,round(a*255))) for a in q] for q in part.color],4,'B',5121,34962)
  spec={'attributes':{'POSITION':attr(part.pos,3,'f',5126,34962),'NORMAL':attr(part.norm,3,'f',5126,34962),'COLOR_0':ci},'indices':attr(part.ind,1,'H',5123,34963),'material':mat}
  if mat==1:spec['attributes']['TEXCOORD_0']=attr([part.optuv.get(i,(.50,.84)) for i in range(len(part.pos))],2,'f',5126,34962)
  return spec
 meshes=[{'name':'Body','primitives':[prim(part,i) for i,part in enumerate(body.values())]},{'name':'StampedAlloy','primitives':[prim(w,3)]}]
 nodes=[{'name':'Body','mesh':0}];wheels={}
 for i,ax in enumerate(AX):
  for s in [-1,1]:
   name='Wheel'+'FR'[i]+('L' if s<0 else 'R');loc=[s*TRACK[i]/2,R,ax];nodes.append(dict(name=name,mesh=1,translation=loc));wheels[name]=loc
 doc={'asset':{'version':'2.0','generator':'OROM original W202 traffic loft v1'},'scene':0,'scenes':[{'name':ID,'nodes':list(range(5))}],'nodes':nodes,'meshes':meshes,'materials':materials,'buffers':[{'byteLength':len(buf)}],'bufferViews':views,'accessors':acc}
 image=(Path(__file__).resolve().parent/'w202_optics.png').read_bytes()
 doc.update(images=[{'name':'Esprit optics','uri':'data:image/png;base64,'+base64.b64encode(image).decode()}],samplers=[{'magFilter':9729,'minFilter':9987,'wrapS':33071,'wrapT':33071}],textures=[{'source':0,'sampler':0}])
 meta=json.dumps(doc,separators=(',',':')).encode();meta+=b' '*(-len(meta)%4);buf.extend(b'\0'*(-len(buf)%4))
 data=struct.pack('<4sIII4s',b'glTF',2,len(meta)+len(buf)+28,len(meta),b'JSON')+meta+struct.pack('<I4s',len(buf),b'BIN\0')+buf
 lod='near' if near else 'far';file=OUT/(ID+'_'+lod+'.glb');file.write_bytes(data)
 counts={k:len(v.ind)//3 for k,v in body.items()};counts['Wheel_x4']=4*len(w.ind)//3
 return dict(lod=lod,triangles=sum(counts.values()),surface_triangles=counts,unique_materials=4,draw_surfaces=7,glb_bytes=len(data),sha256=hashlib.sha256(data).hexdigest(),wheels=wheels)
if __name__=='__main__':
 result={'id':ID,'dimensions_m':[W,H,L],'track_front_rear_m':TRACK,'wheel_radius_m':R,'axles_z_m':AX,'brake_lens_right_xyz_m':[.62,.736,2.170],'driver_seat_xyz_m':[-.375,.514,.025],'driver_base_xyz_m':[-.375,.004,-.435],'lods':[export(True),export(False)],'reference':'https://media.mercedes-benz.com/en/article/e8cd17bc-742d-4ef5-a784-7057c08b5975','provenance':'OROM body/wheels; optical photograph by Ben griffiths uk released to the public domain; rectification by OROM. No third-party full-body model.'}
 print(json.dumps(result,indent=2));(OUT/'w202_receipt.json').write_text(json.dumps(result,indent=2)+'\n')

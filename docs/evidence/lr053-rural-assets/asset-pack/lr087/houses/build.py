"""Original fictional low-valley homes for OROM LR-087. No external inputs."""
import hashlib
import json
from pathlib import Path
import math
import struct
import sys
from collections import defaultdict

HERE=Path(__file__).resolve().parent
PALETTE=dict(clay="#b89064",lime="#d8c9aa",ochre="#c5a375",stone="#796d5b",mortar="#95846a",
 dirt="#9f8560",flag="#bbb095",wood="#644e32",trim="#446b62",rust="#824b3d",zinc="#718785",
 grape="#537145",leaf="#627d46",glass="#426068",mat="#973b43",cream="#e1c78f",brick="#9d6b50",
 shade="#d1ae70",furrow="#766447")
def rgb(s):return tuple(int(s[i:i+2],16)/255 for i in (1,3,5))
def norm(a,b,c):
 u=[b[i]-a[i] for i in range(3)];v=[c[i]-a[i] for i in range(3)]
 n=(u[1]*v[2]-u[2]*v[1],u[2]*v[0]-u[0]*v[2],u[0]*v[1]-u[1]*v[0]); l=math.sqrt(sum(x*x for x in n))
 return tuple(x/l for x in n)
class Model:
 def __init__(self,far=False):
  self.far=far;self.faces=[];self.boxes=[];self.doors=[];self.plans=[];self.routes=[];self.x=0;self.z=0;self.turn=False
 def p(self,p):
  x,y,z=p
  return (self.x+z,y,self.z-x) if self.turn else (self.x+x,y,self.z+z)
 def quad(self,a,b,c,d,m,tag="shell",shade=1):
  co=tuple(max(0,min(1,x*shade)) for x in rgb(PALETTE[m]))
  for f in ((a,b,c),(a,c,d)):self.faces.append((tuple(self.p(p) for p in f),co,tag))
 def triangle(self,a,b,c,m,tag="roof"):
  self.faces.append(((self.p(a),self.p(b),self.p(c)),rgb(PALETTE[m]),tag))
 def proxy(self,a,b,kind):
  lo=self.p(a);hi=self.p(b)
  self.boxes.append(dict(min=list(map(min,lo,hi)),max=list(map(max,lo,hi)),kind=kind))
 def box(self,x,y,z,w,h,d,m,coll=None,tag="shell",tone=1):
  assert min(w,h,d)>0
  x1,y1,z1=x+w,y+h,z+d
  a,b,c,e=(x,y,z),(x1,y,z),(x1,y1,z),(x,y1,z)
  f,g,i,j=(x,y,z1),(x1,y,z1),(x1,y1,z1),(x,y1,z1)
  for q,sh in [((b,a,e,c),.84),((f,g,i,j),.98),((a,f,j,e),.85),((g,b,c,i),.91),((e,j,i,c),1.05),((a,b,g,f),.69)]:
   self.quad(*q,m,tag,sh*tone)
  if coll:self.proxy(a,(x1,y1,z1),coll)
 def roof(self,x0,x1,z0,z1,y,rise,roof):
  y1=y+rise; mid=(z0+z1)/2
  for a,b,c,d in [((x1,y,z0),(x0,y,z0),(x0,y1,mid),(x1,y1,mid)),
                  ((x0,y,z1),(x1,y,z1),(x1,y1,mid),(x0,y1,mid))]:self.quad(a,b,c,d,roof,"roof")
  self.triangle((x0,y,z0),(x0,y,z1),(x0,y1,mid),"clay")
  self.triangle((x1,y,z1),(x1,y,z0),(x1,y1,mid),"clay")
  self.box(x0-.015,y-.10,z0-.014,x1-x0+.03,.12,.065,"wood",tag="roof")
  self.box(x0-.015,y-.10,z1-.052,x1-x0+.03,.12,.065,"wood",tag="roof")
  self.box(x0,y1-.013,mid-.045,x1-x0,.064,.09,roof,tag="roof")
  if not self.far:
   for k in range(int((x1-x0)/.35)):
    x=x0+.10+k*.35
    for z in (z0,z1):
     q=(x,y+.013,z);r=(x+.03,y+.013,z);s=(x+.03,y1+.013,mid);t=(x,y1+.013,mid)
     self.quad(*( (q,r,s,t) if z==z1 else (r,q,t,s) ),roof,"roof",.82 if k%2 else 1.09)
 def wall(self,L,R,z,y,top,depth,material,openings):
  x=L
  for o in sorted(openings):
   a,b,bot,head,typ=o
   if a>x:self.box(x,y,z,a-x,top-y,depth,material,"wall")
   if bot>y:self.box(a,y,z,b-a,bot-y,depth,material,"wall")
   if head<top:self.box(a,head,z,b-a,top-head,depth,material,"wall")
   if typ=="window":
    self.box(a,bot,z+depth*.69,b-a,head-bot,.025,"glass","glazing")
    if not self.far:
     self.box(a-.05,bot-.065,z+depth-.025,b-a+.10,.07,.12,"trim")
     self.box(a-.045,head-.006,z+depth-.025,b-a+.09,.058,.12,"trim")
     self.box((a+b)/2-.026,bot,z+depth*.76,.052,head-bot,.045,"trim")
     self.box(a,bot+.47*(head-bot),z+depth*.76,b-a,.034,.045,"trim")
   x=b
  if x<R:self.box(x,y,z,R-x,top-y,depth,material,"wall")
 def house(self,id,origin,w,d,rise,coat,roof,layout,porch,rotate=False):
  self.x,self.z=origin;self.turn=rotate
  xl,xr,zl,zr=-w/2,w/2,-d/2,d/2
  k=.25; top=2.64
  self.box(xl,-.10,zl,w,.10,d,"stone","walkable_floor")
  rooms=[("рӯзгор",0)] if layout=="single" else [("меҳмонхона",-w*.25),("рӯзгор",w*.25)]
  self.box(xl,0,zl,w,top,k,coat,"wall")
  self.box(xl,0,zl+k,k,top,d-k,coat,"wall")
  self.box(xr-k,0,zl+k,k,top,d-k,coat,"wall")
  front=[]
  for n,(label,x) in enumerate(rooms):
   a,b=x-.52,x+.52
   front.append((a,b,0,2.16,"door"))
   if layout!="single" or w>=4.25:
    wx=x+(1.32 if n==0 else -1.32)
    front.append((wx-.32,wx+.32,.98,1.79,"window"))
   self.doors.append({"id":f"{id}_дар_{n+1}","room_tg":label,"width_m":1.04,
          "height_m":2.16,"threshold_y_m":0,"hinge":self.p((a,0,zr-.19)),
          "inward_direction":(1,0,0) if rotate else (0,0,-1),
          "leaf_pose":"static open illustrative mesh; replace for interaction"})
   self.routes.append([self.p((x,0,zr+.77)),self.p((x,0,zr+.30)),self.p((x,0,zr-.21)),self.p((x,0,.07))])
   door_tag="shell" if self.far else "door_"+id+str(n)
   self.box(a-.035,0,zr-1.14,.071,2.11,.96,"wood",coll="shown_open_door",tag=door_tag)
   if not self.far:
    self.box(a-.025,1.01,zr-1.05,.085,.048,.063,"cream",tag=door_tag)
    self.box(a-.05,2.155,zr-.025,b-a+.10,.082,.10,"trim")
    self.box(a-.06,0,zr-.022,.06,2.155,.10,"trim")
    self.box(b,0,zr-.022,.06,2.155,.10,"trim")
    self.box(a+.63,.015,zl+.49,.73,.047,1.30,"mat")
    self.box(a+.69,.065,zl+.57,.61,.014,.072,"cream")
    self.box(a+.69,.065,zl+1.57,.61,.014,.072,"cream")
    self.box(x-1.12,.01,zl+.38,.45,.50,1.00,"wood",coll="furniture")
  self.wall(xl+k,xr-k,zr-k,0,top,k,coat,front)
  if len(rooms)>1:self.box(-.07,0,zl+k,.14,top,d-2*k,coat,"partition")
  self.roof(xl-.28,xr+.28,zl-.22,zr+.22,top,rise,roof)
  self.proxy((xl,top,zl),(xr,top+.09,zr),"ceiling_volume")
  if porch:
   self.box(xl-.20,-.08,zr,w+.40,.08,1.18,"flag","walkable_floor")
   self.box(xl-.24,2.18,zr-.01,w+.48,.095,1.32,"wood",tag="roof")
   for xx in (xl+.08,xr-.20):
    self.box(xx,0,zr+1.04,.11,2.18,.11,"wood",coll="post")
   if not self.far:
    for i in range(1,math.floor(w/.51)):
     self.box(xl+.51*i,2.13,zr,.061,.08,1.24,"wood",tag="roof")
  if not self.far:
   for i in range(int(w/.41)):
    xx=xl+.09+i*.41
    self.box(xx,.027,zr+.007,.25,.16,.037,"stone",tone=(.83,1,.95,1.13)[i%4])
  self.plans.append({"id":id,"outline":[self.p((xl,0,zl)),self.p((xr,0,zr))],
     "rooms_tg":[r[0] for r in rooms],"rotation_y_deg":90 if rotate else 0,
     "roof_rise_m":rise,"entry_front":[1,0,0] if rotate else [0,0,1]})
  self.x=self.z=0;self.turn=False
def yard(m,width,depth,gate,wallm):
 xl,xr,zl,zr=-width/2,width/2,-depth/2,depth/2
 m.box(xl,-.17,zl,width,.10,depth,"dirt","walkable_floor")
 for bound in (xl,xr-.22):m.box(bound,-.07,zl,.22,1.40,depth,wallm,"yard_wall")
 for a,b in ((xl,gate-.83),(gate+.83,xr)):
  m.box(a,-.07,zr-.22,b-a,1.47,.22,wallm,"yard_wall")
  m.box(a,1.40,zr-.26,b-a,.075,.30,"stone")
 for x in (gate-.92,gate+.83):
  m.box(x,-.07,zr-.32,.09,1.64,.34,"wood","gate_post")
 if not m.far:
  for i in range(6):
   z=zr-.45-i*.58
   m.box(gate-.49,-.068,z,1.01,.040,.46,"flag",tone=[.88,1.07,1,.96][i%4])
 m.box(gate-.82,-.071,zr-1.60,.069,1.29,1.28,"wood",coll="shown_open_door",tag=("shell" if m.far else "courtyard_open_gate"))
 m.routes.append([(gate,0,zr+.20),(gate,0,zr-.38),(gate,0,zr-1.20)])
 m.doors.append(dict(id="дарвозаи_ҳавлӣ",width_m=1.66,height_m=None,threshold_y_m=-.07,hinge=(gate-.83,-.07,zr-.24),
                    inward_direction=(0,0,-1),leaf_pose="shown open; J1 owns interaction"))
def furnish(m,x,z,shade=False):
 m.box(x,.0,z,2,.34,.97,"wood","furniture")
 if not m.far:
  m.box(x+.06,.34,z+.07,1.88,.057,.83,"mat")
  for k in range(5):
   m.box(x+.15+k*.34,.397,z+.17,.043,.015,.63,"cream")
  m.box(x+.70,.413,z+.35,.67,.052,.29,"cream")
 if shade:
  for xx,zz in ((x-.24,z-.18),(x+2.14,z-.18),(x-.24,z+1.14),(x+2.14,z+1.14)):
   m.box(xx,0,zz,.09,2.30,.09,"wood","post")
  for k in range( (4 if m.far else 11) ):
   m.box(x-.30,2.26,z-.19+k*(.37 if m.far else .13),2.59,.095,.058,"wood",tag="roof")
  if not m.far:
   for j in range(7):
    m.box(x-.21+j*.36,2.31,z-.22,.07,.048,1.51,"grape",tag="roof")
def beds(m,x,z,w,n):
 for j in range(n):
  xx=x+j*(w+.30);m.box(xx,-.02,z,w,.101,1.96,"furrow","furniture")
  if not m.far:
   for i in range(9):
    zz=z+.13+i*.19
    m.box(xx+w*.34,.072,zz,w*.27,.09+.025*((i+j)%3),.15,("leaf" if j%2 else "grape"))

CONCEPTS={
 "gil_i_safed":("Ҳавлии сафед",(9.0,10.2),(0,-2.2,5.7,3.85,.94,"lime","rust","single",True),-1.15),
 "havlii_bogh":("Ҳавлии боғ",(11.6,12.4),(0,-2.82,8.5,4.43,1.21,"clay","zinc","double",True),0.05),
 "du_hujra":("Ду ҳуҷра, як ҳавлӣ",(13.5,13.8),(1.66,-3.35,6.38,4.07,.79,"ochre","rust","single",True),.52)
}
def make(key,far):
 m=Model(far);label,(w,d),(x,z,bw,bd,rise,clay,roof,layout,porch),gate=CONCEPTS[key]
 yard(m,w,d,gate,clay);m.house("асосӣ",(x,z),bw,bd,rise,clay,roof,layout,porch)
 if key=="gil_i_safed":
  furnish(m,1.49,2.3)
 elif key=="havlii_bogh":
  furnish(m,-4.30,1.9,True); beds(m,2.3,2.7,.66,3)
 else:
  m.house("канорӣ",(-4.26,-1.05),4.55,3.14,.56,"lime","zinc","single",False,True)
  beds(m,-4.42,2.5,.57,2);furnish(m,2.45,2.82,True)
 yard_route,*room_routes=m.routes
 path_from_gate=[yard_route[0],yard_route[1],yard_route[2]]
 m.routes=[yard_route]
 for i,route in enumerate(room_routes):
  px,_,pz=route[0]
  if key=="du_hujra" and i==1:
   turns=[(gate,0,.42),(-1.96,0,.42),(-1.96,0,pz)]
  else:
   yturn={"gil_i_safed":1.17,"havlii_bogh":1.23,"du_hujra":1.33}[key]
   turns=[(gate,0,yturn),(px,0,yturn)]
  m.routes.append(path_from_gate+turns+route)
 return m
def aligned(xs):return xs+b"\0"*((-len(xs))%4)
def pack_model(path,m):
 groups=defaultdict(list)
 for p,c,g in m.faces:groups[g if g.startswith("door_") or g=="courtyard_open_gate" else "compound"].append((p,c))
 blobs=bytearray();views=[];accessors=[]
 def add(data,typ,dtype,count,bounds=None):
  nonlocal blobs
  views.append({"buffer":0,"byteOffset":len(blobs),"byteLength":len(data),"target":34962})
  blobs+=aligned(data); a={"bufferView":len(views)-1,"componentType":dtype,"type":typ,"count":count}
  if bounds:a.update(bounds)
  accessors.append(a);return len(accessors)-1
 meshes=[];nodes=[]
 for tag,faces in groups.items():
  pos=[];nrs=[];clr=[]
  for p,c in faces:
   pos.extend(p);n=norm(*p)
   nrs.extend([n]*3);clr.extend([tuple(round((y**2.2)*255) for y in c)+(255,)]*3)
  packed=lambda seq:b"".join(struct.pack("<3f",*v) for v in seq)
  bounds={op:[f(p[i] for p in pos) for i in range(3)] for op,f in (("min",min),("max",max))}
  P=add(packed(pos),"VEC3",5126,len(pos),bounds);N=add(packed(nrs),"VEC3",5126,len(pos))
  C=add(bytes(y for c in clr for y in c),"VEC4",5121,len(pos));accessors[C]["normalized"]=True
  meshes.append({"name":tag,"primitives":[{"attributes":{"POSITION":P,"NORMAL":N,"COLOR_0":C},"material":0}]})
  nodes.append({"name":tag,"mesh":len(meshes)-1})
 doc={"asset":{"version":"2.0","generator":"OROM LR-087 original compound generator"},
      "scene":0,"scenes":[{"nodes":list(range(len(nodes)))}],"nodes":nodes,"meshes":meshes,
      "materials":[{"name":"OROM matte shared vertex palette","doubleSided":True,
         "pbrMetallicRoughness":{"metallicFactor":0,"roughnessFactor":.93}}],
      "buffers":[{"byteLength":len(blobs)}],"bufferViews":views,"accessors":accessors}
 head=json.dumps(doc,ensure_ascii=True,separators=(",",":")).encode();head+=b" "*((-len(head))%4)
 raw=struct.pack("<4sII",b"glTF",2,28+len(head)+len(blobs))+struct.pack("<I4s",len(head),b"JSON")+head+struct.pack("<I4s",len(blobs),b"BIN\0")+blobs
 path.write_bytes(raw)
 return {"file":path.name,"bytes":len(raw),"sha256":hashlib.sha256(raw).hexdigest(),
         "triangles":len(m.faces),"primitive_count":len(meshes),"material_count":1}
def run(out):
 out.mkdir(exist_ok=True,parents=True)
 result={"base":"bdf0be4a95eb6a95c1fbb5e8e80c29f03cfdd58c","unit":"metre","y_up":True,"main_front":"+Z","footprint_origin":"lot X/Z centre; indoor Y=0; yard Y=-0.07","shared_near_far_transform":{"translation":[0,0,0],"rotation_xyzw":[0,0,0,1],"scale":[1,1,1]},"license":"CC0-1.0",
 "budget":{"near_triangles":2700,"far_triangles":950,"near_primitives":4,"far_primitives":1},"integration":"NOT_TESTED","compounds":{}}
 for key,v in CONCEPTS.items():
  mn,mf=make(key,False),make(key,True);n=pack_model(out/(key+"_near.glb"),mn);f=pack_model(out/(key+"_far.glb"),mf)
  assert mn.doors==mf.doors and mn.plans==mf.plans and mn.routes==mf.routes
  mn_aabb=[(min(v[j] for p,_,_ in mn.faces for v in p),max(v[j] for p,_,_ in mn.faces for v in p)) for j in range(3)]
  mf_aabb=[(min(v[j] for p,_,_ in mf.faces for v in p),max(v[j] for p,_,_ in mf.faces for v in p)) for j in range(3)]
  result["compounds"][key]={"near_aabb_m":mn_aabb,"far_aabb_m":mf_aabb,"label_tg":v[0],"lot_m":v[1],"near":n,"far":f,
          "buildings":mn.plans,"entrances":mn.doors,"proxy_boxes":mn.boxes,
          "route_segments":mn.routes,"placeholder_accessibility":"flat shoe datum; not a code or navigation claim"}
 (out/"inventory.json").write_text(json.dumps(result,ensure_ascii=False,indent=2)+"\n",encoding="utf-8")
if __name__=="__main__":run(Path(sys.argv[1]) if len(sys.argv)>1 else HERE)

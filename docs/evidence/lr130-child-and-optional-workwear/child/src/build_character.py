#!/usr/bin/env python3
"""Deterministic original adult stylized villager mesh and glTF skin. Standard-library only."""
from collections import defaultdict
from hashlib import sha256
import json,runpy
from math import cos,sin,sqrt,pi
from pathlib import Path
from struct import pack

ROOT=Path(__file__).resolve().parent.parent
CONTRACT=ROOT/"src/rig-contract.json"
RIG_SHA="6e6517e70d5e2cb5b72d16c062c223b4c19efdd80fdeb08088f07250954c10a5"
AGE=runpy.run_path(str(ROOT/"src/create_age_rig.py"),run_name="original_age_profile")
PROFILE=AGE["profile"]()
KIND=PROFILE["art_category"];ELDER=KIND=="older_adult";CHILD=KIND=="grade_school_child"
TAU=2*pi
OUT=ROOT/"asset"/(PROFILE["id"]+".glb")
GEOMETRY=ROOT/"evidence/mesh-bounds.json"
def check(x,s):
    if not x:raise ValueError(s)
def add(a,b):return tuple(x+y for x,y in zip(a,b))
def sub(a,b):return tuple(x-y for x,y in zip(a,b))
def mul(a,k):return tuple(x*k for x in a)
def cross(a,b):return (a[1]*b[2]-a[2]*b[1],a[2]*b[0]-a[0]*b[2],a[0]*b[1]-a[1]*b[0])
def dot(a,b):return sum(x*y for x,y in zip(a,b))
def unit(a):
    v=sqrt(dot(a,a));check(v>1e-9,"nonzero model direction");return mul(a,1/v)
def avg(a,b,q):return tuple(x+(y-x)*q for x,y in zip(a,b))
def smooth(x,a,b):
    f=max(0.,min(1.,(x-a)/(b-a)));return f*f*(3-2*f)

# Palette values are linear PBR; all original material parameters and geometry, no borrowed assets.
MATERIALS={
 "Skin_Warm":((.53,.278,.168),.86,0),
 "Skin_Shaded":((.423,.186,.123),.91,0),
 "Skin_Lip":((.375,.126,.086),.91,0),
 "Nostril":((.165,.067,.043),.94,0),
 "Eye_Ivory":((.7,.65,.525),.57,0),
 "Eye_Iris":((.125,.074,.030),.56,0),
 "Eye_Pupil":((.020,.015,.012),.54,0),
 "Eye_Glint":((.88,.834,.72),.51,0),
 "Face_Brow":((.055,.029,.021),.91,0),
 "Hair_Base":((.042,.024,.018),.9,0),
 "Jacket_Teal":((.029,.122,.135),.90,0),
 "Jacket_Inset":((.041,.170,.180),.91,0),
 "Jacket_Seam":((.019,.080,.086),.95,0),
 "Jacket_Cuff":((.033,.102,.112),.97,0),
 "Shirt_Canvas":((.47,.381,.238),.98,0),
 "Weave_Ochre":((.535,.285,.098),.89,0),
 "Weave_Sand":((.660,.515,.258),.90,0),
 "Button_Wood":((.116,.059,.029),.81,0),
 "Trousers_Slate":((.052,.066,.091),.92,0),
 "Trousers_Seam":((.041,.047,.067),.98,0),
 "Shoe_Leather":((.087,.052,.036),.88,0),
 "Shoe_Sole":((.032,.028,.025),.98,0),
 "Shoe_Lace":((.519,.392,.245),.95,0),
 "Skin_Line":((.392,.190,.111),.94,0),
 "Groom_Silver":((.38,.351,.311),.91,0),
}
def tint(name,linear):
    _,r,m=MATERIALS[name]
    MATERIALS[name]=(linear,r,m)
PALETTES={
 "older_adult":{"Skin_Warm":(.51,.257,.153),"Hair_Base":(.230,.201,.164),"Face_Brow":(.18,.123,.099),
                "Jacket_Teal":(.273,.082,.042),"Jacket_Inset":(.341,.132,.072),
                "Jacket_Seam":(.137,.046,.029),"Jacket_Cuff":(.149,.063,.037),"Shirt_Canvas":(.375,.310,.213),
                "Weave_Ochre":(.496,.257,.103),"Weave_Sand":(.56,.436,.267),
                "Trousers_Slate":(.102,.108,.083),"Trousers_Seam":(.077,.081,.064),
                "Shoe_Leather":(.069,.045,.034),"Shoe_Lace":(.285,.212,.133)},
 "adolescent":{"Skin_Warm":(.535,.311,.194),"Skin_Shaded":(.424,.229,.144),"Face_Brow":(.048,.030,.025),
               "Hair_Base":(.052,.035,.026),"Jacket_Teal":(.095,.066,.161),"Jacket_Inset":(.110,.089,.192),
               "Jacket_Seam":(.055,.039,.100),"Jacket_Cuff":(.056,.045,.119),"Shirt_Canvas":(.291,.369,.344),
               "Weave_Ochre":(.210,.372,.308),"Weave_Sand":(.488,.604,.510),
               "Trousers_Slate":(.107,.112,.139),"Trousers_Seam":(.063,.069,.102),
               "Shoe_Leather":(.077,.094,.109),"Shoe_Sole":(.039,.040,.054),"Shoe_Lace":(.386,.453,.455)},
 "grade_school_child":{"Skin_Warm":(.585,.331,.211),"Skin_Shaded":(.520,.282,.177),"Face_Brow":(.065,.037,.023),
                "Skin_Line":(.440,.199,.104),"Hair_Base":(.083,.044,.026),
                "Jacket_Teal":(.052,.159,.283),"Jacket_Inset":(.075,.191,.330),
                "Jacket_Seam":(.028,.096,.178),"Jacket_Cuff":(.030,.091,.155),"Shirt_Canvas":(.34,.371,.433),
                "Weave_Ochre":(.638,.334,.057),"Weave_Sand":(.675,.510,.212),
                "Trousers_Slate":(.079,.103,.105),"Trousers_Seam":(.048,.063,.072),
                "Shoe_Leather":(.083,.120,.156),"Shoe_Sole":(.096,.095,.088),"Shoe_Lace":(.63,.57,.41)}
}
for material,linear in PALETTES[KIND].items():tint(material,linear)

class Art:
    def __init__(self,rig):
        self.rig=rig
        self.s={n:{"pos":[],"norm":[],"joints":[],"weights":[],"idx":[]} for n in MATERIALS}
        self.jnames=[x["name"] for x in rig["joints"]]
        self.joints={v:k for k,v in enumerate(self.jnames)}
        self.rest={x["name"]:tuple(x["rest_m"]) for x in rig["joints"]}
    def append(self,material,p,n,weight):
        m=self.s[material];i=len(m["pos"])
        w=weight(p) if callable(weight) else weight
        w=[(self.joints[j],v) for j,v in w if v>1e-7]
        w.sort(key=lambda item:(-item[1],item[0]))
        check(0<len(w)<=4,"bounded weight influences")
        u=sum(v for _,v in w)
        m["pos"].append(p);m["norm"].append(unit(n))
        m["joints"].append(tuple([j for j,_ in w]+[0]*(4-len(w))))
        m["weights"].append(tuple([v/u for _,v in w]+[0.]*(4-len(w))))
        return i
    def faces(self,material,triangles):
        s=self.s[material]
        for a,b,c in triangles:
            p,q,r=(s["pos"][i] for i in (a,b,c))
            n=cross(sub(q,p),sub(r,p));check(dot(n,n)>1e-15,"triangle area")
            goal=add(add(s["norm"][a],s["norm"][b]),s["norm"][c])
            s["idx"].extend((a,b,c) if dot(n,goal)>=0 else (a,c,b))
    def grid(self,material,rings,weight,cap=None,point_caps=False):
        # rings hold same-length arrays of (point, outward normal).
        rows=[[self.append(material,p,n,weight) for p,n in r] for r in rings]
        z=len(rows[0]);indices=[]
        for a,b in zip(rows,rows[1:]):
            for j in range(z):
                k=(j+1)%z
                indices.extend(((a[j],b[j],b[k]),(a[j],b[k],a[k])))
        if cap:
            for r,vec,pt in ((rings[0],cap[0],cap[2]),(rings[-1],cap[1],cap[3])):
                row=([self.append(material,p,vec,weight) for p,_ in r] if not point_caps else
                     (rows[0] if r is rings[0] else rows[-1]))
                i=self.append(material,pt,vec,weight)
                indices.extend((i,row[j],row[(j+1)%len(row)]) for j in range(z))
        self.faces(material,indices)
    def loft(self,material,profile,weight,segments=20,fixed_axis=None):
        # profile tuples (center_xyz, half-width across surface, half-depth).
        geometry=[];axes=[]
        for i,(p,r,z) in enumerate(profile):
            diff=sub(profile[min(i+1,len(profile)-1)][0],profile[max(i-1,0)][0])
            axis=unit(diff) if fixed_axis is None else fixed_axis;ref=(0.,0.,1.) if abs(axis[2])<.8 else (0.,1.,0.)
            u=unit(cross(axis,ref));v=unit(cross(u,axis));axes.append(axis)
            geometry.append([add(p,add(mul(u,r*cos(TAU*j/segments)),mul(v,z*sin(TAU*j/segments)))) for j in range(segments)])
        ring=[]
        for i,r in enumerate(geometry):
            plane=[]
            for j,pt in enumerate(r):
                along=sub(geometry[min(i+1,len(geometry)-1)][j],geometry[max(i-1,0)][j])
                angular=sub(r[(j+1)%segments],r[(j-1)%segments])
                n=cross(along,angular)
                if dot(n,sub(pt,profile[i][0]))<0:n=mul(n,-1)
                plane.append((pt,n))
            ring.append(plane)
        self.grid(material,ring,weight,(mul(axes[0],-1),axes[-1],profile[0][0],profile[-1][0]))
    def round(self,material,center,r,weight,n=16,m=8,angle=0):
        # Rotatable analytic ellipsoid; local in-plane angle in XY.
        g=[]
        ct=cos(angle);st=sin(angle)
        rotate=lambda p:(p[0]*ct-p[1]*st,p[0]*st+p[1]*ct,p[2])
        for i in range(1,m):
            h=-pi/2+pi*i/m
            ring=[]
            for j in range(n):
                a=TAU*j/n;t=(cos(a)*cos(h),sin(h),sin(a)*cos(h))
                ring.append((add(center,rotate(tuple(q*v for q,v in zip(r,t)))),rotate(tuple(v/q for q,v in zip(r,t)))))
            g.append(ring)
        down=rotate((0,-1,0));up=rotate((0,1,0))
        self.grid(material,g,weight,(down,up,add(center,mul(down,r[1])),add(center,mul(up,r[1]))),True)
    def line(self,material,points,w,weight,segments=5):
        self.loft(material,[(p,w,w) for p in points],weight,segments)
    def panel(self,material,points,weight):
        a=[self.append(material,p,(0,0,1),weight) for p in points]
        self.faces(material,[(a[0],a[i],a[i+1]) for i in range(1,len(a)-1)])

def only(a):return [(a,1.)]
def pair(a,b,v):return [(a,1-v),(b,v)]
def layer(yz):
    return [((0,y,z),rx,rz) for y,z,rx,rz in yz]
def profile_face(p,y,x,off=0):
    for a,b in zip(p,p[1:]):
        ya,za,ua,va=a;yb,zb,ub,vb=b
        if ya<=y<=yb:
            f=(y-ya)/(yb-ya);z=za+(zb-za)*f;u=ua+(ub-ua)*f;v=va+(vb-va)*f
            return (x,y,z+v*sqrt(max(.002,1-(x/u)**2))+off)
    raise ValueError((y,x,"expected profile surface"))

def model(r):
    a=Art(r)
    h=only("Head")
    body=[
     (.977,.003,.182,.105),(1.018,.003,.195,.113),(1.057,.000,.205,.112),
     (1.121,.001,.206,.113),(1.188,.004,.212,.120),(1.258,.006,.226,.122),
     (1.323,.005,.239,.128),(1.389,.001,.240,.124),(1.427,.000,.223,.114),
     (1.454,-.001,.182,.103),(1.479,.000,.121,.089),(1.493,.002,.083,.072)]
    if ELDER:
        body[0]=(.956,.004,.192,.111)
        body[1]=(1.018,.004,.203,.120)
        body[2]=(1.057,.001,.212,.119)
        body[3]=(1.121,.003,.214,.122)
    elif CHILD:
        body[0]=(.963,.002,.217,.127)
        body[1]=(1.018,.003,.220,.125)
        body[2]=(1.057,.001,.218,.122)
        body[3]=(1.121,.003,.223,.120)
        body[8]=(1.427,-.003,.203,.107)
        body[9]=(1.454,-.002,.148,.095)
        body[10]=(1.479,-.001,.103,.076)
        body[11]=(1.493,.001,.081,.062)
    else:
        body[0]=(.987,.003,.168,.099)
        body[1]=(1.018,.003,.186,.102)
        body[2]=(1.057,.001,.198,.103)
        body[8]=(1.427,-.004,.203,.106)
        body[9]=(1.454,-.002,.161,.092)
    def bweight(p):
        x,y,_=p
        if y<1.17:return pair("Hips","Spine",smooth(y,1.027,1.17))
        if y<1.342:return pair("Spine","Chest",smooth(y,1.17,1.342))
        side=".L" if x>=0 else ".R"
        s=.16*smooth(abs(x),.132,.234)*smooth(y,1.366,1.44)
        return pair("Chest","Shoulder"+side,s)
    a.loft("Jacket_Teal",layer(body),bweight,30)
    if not CHILD:
        a.loft("Jacket_Cuff",layer([(.980,.003,.182,.105),(.994,.004,.197,.115),(1.017,.004,.196,.116),(1.028,.003,.190,.111)]),bweight,30)
    seat=([(.878,-.015,.122,.071),(.906,-.003,.178,.097),(.951,.000,.191,.108),
           (1.004,.003,.181,.109),(1.035,.003,.151,.086)] if CHILD else
          [(.851,-.010,.169,.104),(.890,.000,.186,.112),(.964,.001,.187,.111),(1.004,.005,.180,.106),(1.035,.003,.146,.083)])
    a.loft("Trousers_Slate",layer(seat),
           lambda q:pair("Hips","Thigh"+(".L" if q[0]>=0 else ".R"),
                         .68*smooth(abs(q[0]),.025,.145)*(1-smooth(q[1],.851,.978))),24)
    j=lambda x,y,off=.004:profile_face(body,y,x,off)
    def path(mat,shape,size=.0025,bump=.004):
        a.line(mat,[j(x,y,bump) for x,y in shape],size,bweight)
    def panel(mat,xy,bump=.004):
        a.panel(mat,[j(x,y,bump) for x,y in xy],bweight)
    def contour_strip(material,sections,offset,across=4):
        # Tessellate directly on the known jacket surface instead of chords between four corners.
        rows=[]
        for y,x0,x1 in sections:
            rows.append([a.append(material,j(x0+(x1-x0)*k/across,y,offset),(0,0,1),bweight)
                         for k in range(across+1)])
        for r,t in zip(rows,rows[1:]):
            a.faces(material,[(r[k],t[k],t[k+1]) for k in range(across)]+
                             [(r[k],t[k+1],r[k+1]) for k in range(across)])
    if CHILD:
        # Muted-gold horizontal trim, central roomy pullover pocket and a modest crew collar.
        # Actual geometry follows the authored shell; no open adult placket or button row.
        stripe=[(1.295,-.189,.189),(1.307,-.190,.190),(1.320,-.191,.191),(1.334,-.190,.190),(1.346,-.188,.188)]
        contour_strip("Weave_Ochre",stripe,.011,10)
        contour_strip("Weave_Sand",[(1.298,-.175,.175),(1.301,-.180,.180)],.014,10)
        patch=[(1.061,-.110,.110),(1.072,-.132,.132),(1.083,-.140,.140),
               (1.104,-.135,.135),(1.131,-.123,.123),(1.147,-.112,.112)]
        contour_strip("Jacket_Inset",patch,.013,8)
        for side in (-1,1):
            path("Jacket_Seam",[(side*.140,1.079),(side*.127,1.109),(side*.111,1.145)],.003,.016)
        collar=[(1.468,.001,.120,.080),(1.480,.004,.103,.075),(1.489,.008,.089,.070),
                (1.495,.011,.082,.068),(1.499,.013,.078,.064)]
        # A soft neckline follows the neck only near the rim; the body of the shirt stays on Chest.
        collar_weight=lambda p:pair("Chest","Neck",.55*smooth(p[1],1.466,1.545))
        a.loft("Jacket_Cuff",layer(collar),collar_weight,26)
        liner=[(1.497,.012,.077,.064),(1.501,.013,.078,.064),(1.505,.014,.075,.061)]
        a.loft("Shirt_Canvas",layer(liner),collar_weight,26)
    elif ELDER:
        neck_sections=((1.390,.008),(1.411,.027),(1.434,.050),(1.454,.062),(1.474,.074),(1.486,.080))
        lapel_sections=((1.373,.032,.010),(1.393,.039,.024),(1.420,.058,.035),
                        (1.440,.075,.035),(1.460,.091,.033),(1.479,.087,.021))
    else:
        neck_sections=((1.339,.019),(1.362,.027),(1.388,.035),(1.412,.046),(1.441,.048),
                       (1.461,.050),(1.474,.050),(1.481,.054))
        lapel_sections=((1.349,.024,.007),(1.367,.029,.016),(1.396,.039,.018),
                        (1.422,.052,.028),(1.449,.057,.023),(1.469,.061,.021),(1.482,.066,.018))
    if not CHILD:
        contour_strip("Shirt_Canvas",[(y,-u,u) for y,u in neck_sections],.015)
        for side in (-1,1):
            contour_strip("Jacket_Inset",[(y,side*x,side*(x+u)) for y,x,u in lapel_sections],.015)
            path("Jacket_Seam",[(side*(x+.40*u),y) for y,x,u in lapel_sections],.0018,.018)
            path("Jacket_Inset",[(side*.170,1.064),(side*.193,1.213),(side*.201,1.329)],.0025)
        path("Jacket_Seam",[(.008,y) for y in (1.002,1.056,1.139,1.208,1.264,1.303,1.343)],.004,.008)
        if ELDER:
            for y in (1.056,1.147,1.238,1.329):
                pt=j(.020,y,.010)
                a.round("Button_Wood",pt,(.009,.009,.005),bweight,12,6)
                a.round("Weave_Sand",add(pt,(0,0,.0047)),(.003,.0018,.0011),bweight,8,4)
            contour_strip("Jacket_Inset",[(1.171,.110,.158),(1.185,.092,.173),
                                        (1.206,.091,.176),(1.235,.092,.177)],.013)
            path("Weave_Ochre",[(.093,1.235),(.122,1.235),(.150,1.235),(.174,1.235)],.0034,.019)
        else:
            path("Weave_Sand",[(0,y) for y in (1.027,1.051,1.099,1.163,1.226,1.281,1.342)],.002,.012)
            a.round("Weave_Ochre",j(.003,1.29,.012),(.0045,.009,.004),bweight,10,5)
            for side in (-1,1):
                path("Weave_Ochre",[(side*.174,1.080),(side*.151,1.096),(side*.120,1.111)],.004,.010)
            contour_strip("Jacket_Inset",[(1.268,-.160,-.105),(1.276,-.164,-.103),
                                        (1.294,-.163,-.104),(1.305,-.158,-.110)],.012)
            path("Weave_Sand",[(-.153,1.282),(-.142,1.286),(-.125,1.286),(-.114,1.282)],.002,.017)
    # Neck joins the collar without needing any second rig.
    neck=([(1.471,.001,.060,.052),(1.486,.004,.065,.055),(1.509,.007,.064,.057),
           (1.536,.013,.064,.061),(1.568,.020,.065,.061),(1.581,.022,.069,.061)] if CHILD else
          [(1.449,.000,.065,.056),(1.473,.000,.066,.059),(1.503,.001,.061,.063),(1.549,.002,.067,.063),(1.582,.005,.072,.064)])
    a.loft("Skin_Warm",layer(neck),
           lambda q:pair("Neck","Head",smooth(q[1],1.507,1.573)),18)

    for side,name in ((1,".L"),(-1,".R")):
        def along(x,y,z):return (side*x,y,z)
        def limb(data):return [(along(x,y,z),rx,rz) for x,y,z,rx,rz in data]
        def armw(p):
            x=abs(p[0])
            if x<.250:return pair("Shoulder"+name,"UpperArm"+name,smooth(x,.174,.250))
            if x<.525:return pair("UpperArm"+name,"Forearm"+name,smooth(x,.370,.462))
            return pair("Forearm"+name,"Hand"+name,smooth(x,.550,.581)*.72)
        a.loft("Jacket_Teal",limb([
         (.136,1.387,-.002,.070,.074),(.169,1.399,-.001,.079,.075),
         (.201,1.402,0,.085,.083),(.232,1.398,.001,.084,.084),(.274,1.376,.003,.080,.078),
         (.336,1.334,-.002,.070,.061),(.386,1.303,-.008,.063,.053),(.427,1.276,-.008,.061,.054),
         (.483,1.245,-.005,.058,.050),(.533,1.211,.003,.051,.044),(.553,1.198,.003,.042,.041)]),armw,18)
        a.loft("Jacket_Cuff",limb([
         (.526,1.216,.001,.050,.046),(.537,1.207,.004,.054,.049),
         (.556,1.197,.005,.047,.045),(.570,1.188,.007,.043,.039)]),armw,16)
        hw=lambda q:pair("Forearm"+name,"Hand"+name,smooth(abs(q[0]),.542,.581))
        a.loft("Skin_Warm",limb([
         (.560,1.195,.007,.034,.033),(.585,1.179,.008,.030,.029),
         (.608,1.163,.011,.036,.026),(.638,1.144,.011,.035,.025),
         (.664,1.128,.010,.027,.020),(.675,1.125,.012,.013,.012)]),hw,14)
        a.round("Skin_Warm",along(.611,1.143,.039),(.028,.014,.019),hw,12,6,side*.82)
        for i in range(3):
            a.round("Skin_Shaded",along(.645+.007*i,1.144-.005*i,.032),(.011,.0019,.0024),hw,9,4,side*-.59)
    for side,name in ((1,".L"),(-1,".R")):
        def along(x,y,z):return (side*x,y,z)
        def leg(data):return [(along(x,y,z),rx,rz) for x,y,z,rx,rz in data]
        def lw(p):
            y=p[1]
            if y>.81:return pair("Hips","Thigh"+name,1-.9*smooth(y,.827,.962))
            return pair("Shin"+name,"Thigh"+name,smooth(y,.464,.606))
        a.loft("Trousers_Slate",leg([
         (.130,.125,.010,.070,.066),(.130,.154,.014,.078,.070),(.130,.241,.010,.076,.070),
         (.129,.370,.014,.083,.078),(.128,.472,.017,.088,.084),(.128,.532,.019,.090,.084),
         (.127,.592,.016,.092,.088),(.121,.708,.005,.103,.098),(.115,.820,.003,.109,.105),
         (.109,.914,-.001,.110,.104),(.106,.977,-.002,.090,.087)]),lw,20)
        a.loft("Trousers_Seam",leg([
         (.130,.129,.012,.072,.068),(.130,.137,.012,.076,.070),
         (.130,.153,.013,.078,.071),(.130,.162,.013,.077,.069)]),lw,18)
        sw=lambda q:pair("Foot"+name,"Toe"+name,smooth(q[2],.081,.151))
        a.loft("Shoe_Sole",leg([
         (.130,.009,.066,.074,.153),(.130,.019,.068,.082,.162),(.130,.037,.064,.082,.159),(.130,.044,.061,.075,.150)]),sw,24,(0,1,0))
        a.loft("Shoe_Leather",leg([
         (.130,.028,.065,.076,.152),(.130,.048,.064,.076,.155),(.130,.068,.054,.073,.146),
         (.130,.092,.021,.066,.117),(.130,.110,.013,.062,.097),(.130,.142,.009,.057,.063),(.130,.153,.010,.056,.054)]),sw,24,(0,1,0))
        for z,y in ((.062,.136),(.084,.125),(.102,.114)):
            a.line("Shoe_Lace",[along(.101,y,z-.004),along(.130,y+.008,z),along(.157,y,z+.004)],.0035,sw,5)

    head=[
        (1.550,.018,.044,.043),(1.570,.027,.059,.056),(1.596,.018,.077,.074),
        (1.622,.009,.090,.088),(1.646,.001,.097,.096),(1.670,.001,.101,.094),
        (1.697,-.002,.100,.094),(1.720,-.008,.097,.093),(1.743,-.009,.083,.077),
        (1.763,-.014,.060,.056),(1.775,-.017,.034,.035),(1.781,-.017,.017,.019)]
    if CHILD:
        head=[
          (1.550,.025,.049,.041),(1.569,.028,.061,.055),(1.591,.022,.070,.075),
          (1.615,.016,.085,.089),(1.642,.009,.106,.100),(1.669,.005,.108,.104),
          (1.692,.004,.106,.105),(1.718,.000,.104,.100),(1.739,-.006,.092,.084),
          (1.757,-.011,.075,.064),(1.772,-.014,.043,.041),(1.781,-.016,.017,.019)]
    elif ELDER:
        head=[
          (1.550,.025,.049,.047),(1.570,.031,.064,.057),(1.596,.020,.079,.077),
          (1.622,.012,.096,.094),(1.646,.003,.104,.102),(1.670,-.001,.103,.096),
          (1.697,-.004,.100,.091),(1.720,-.011,.096,.089),(1.743,-.016,.079,.077),
          (1.763,-.021,.058,.052),(1.775,-.024,.036,.033),(1.781,-.024,.013,.016)]
    else:
        head=[
          (1.550,.023,.039,.038),(1.570,.027,.057,.056),(1.596,.015,.071,.070),
          (1.622,.011,.088,.088),(1.646,.003,.101,.101),(1.670,.001,.105,.102),
          (1.697,-.002,.101,.098),(1.720,-.004,.100,.096),(1.743,-.009,.087,.079),
          (1.763,-.015,.063,.054),(1.775,-.016,.038,.038),(1.781,-.017,.014,.017)]
    skin=a.s["Skin_Warm"]
    scalp_index_start=len(skin["idx"])
    a.loft("Skin_Warm",layer(head),h,32)
    scalp_triangles=[tuple(skin["pos"][i] for i in skin["idx"][k:k+3])
                     for k in range(scalp_index_start,len(skin["idx"]),3)]
    f=lambda x,y,off=.005:profile_face(head,y,x,off)
    for side in (-1,1):
        a.round("Skin_Warm",(side*(.106 if CHILD else .103),1.651,.001),
                (.021,.031,.020) if CHILD else (.023,.037,.022),h,15,8,side*-.19)
        a.round("Skin_Shaded",(side*(.113 if CHILD else .111),1.649,.017),(.011,.021,.010) if CHILD else (.012,.024,.011),h,12,6,side*-.17)
        a.round("Skin_Warm",(side*(.110 if CHILD else .108),1.634,.021),(.010,.011,.010),h,10,5)
        x=side*.047
        a.round("Eye_Ivory",f(x,1.682,-.001),(.029,.013,.015) if CHILD else (.028,.0114,.014),h,16,8,side*.065)
        a.round("Eye_Iris",f(x,1.681,.0118),(.0093,.0107,.004),h,13,7)
        a.round("Eye_Pupil",f(x,1.681,.0152),(.0046,.006,.0012),h,12,6)
        a.round("Eye_Glint",f(x-.0026,1.685,.016),(.0019,.0019,.001),h,10,4)
        a.line("Face_Brow",[f(side*i,y,.008) for i,y in ((.025,1.687),(.041,1.693),(.058,1.692),(.073,1.684))],.0025,h,6)
        a.line("Face_Brow",[f(side*i,y,.005) for i,y in ((.024,1.713),(.035,1.717),(.054,1.718),(.072,1.713))],.0036,h,7)
    if CHILD:
        a.round("Skin_Warm",f(0,1.669,-.014),(.014,.024,.022),h,18,9)
        a.round("Skin_Warm",f(0,1.652,-.003),(.0185,.0125,.020),h,18,9)
    elif ELDER:
        a.round("Skin_Warm",(0,1.666,.091),(.020,.037,.0295),h,18,9)
        a.round("Skin_Warm",(0,1.650,.112),(.024,.016,.027),h,18,9)
    else:
        a.round("Skin_Warm",(0,1.665,.088),(.015,.027,.0210),h,18,9)
        a.round("Skin_Warm",(0,1.651,.104),(.020,.013,.021),h,18,9)
    for side in (-1,1):
        near=f(side*.010,1.647,.009) if CHILD else (side*.013,1.643,.116)
        a.round("Nostril",near,(.0036,.0018,.0022) if CHILD else (.0048,.0023,.0022),h,10,4)
    mouth=([(-.021,1.609),(-.011,1.605),(0,1.604),(.011,1.605),(.022,1.608)] if CHILD else
           [(-.026,1.605),(-.014,1.602),(0,1.602),(.013,1.603),(.025,1.608)])
    a.line("Skin_Lip",[f(x,y,.006) for x,y in mouth],.0027,h,7)
    a.line("Skin_Shaded",[f(x,y,.0046) for x,y in ((-.014,1.597),(0,1.596),(.014,1.599))],.0026,h,6)
    if ELDER:
        for side in (-1,1):
            a.round("Groom_Silver",f(side*.015,1.619,.006),(.019,.0053,.005),h,14,7,side*-.21)
            a.line("Skin_Line",[f(side*x,y,.003) for x,y in ((.034,1.668),(.048,1.664),(.063,1.665))],.0016,h,6)
            a.line("Skin_Line",[f(side*x,y,.003) for x,y in ((.079,1.684),(.087,1.680),(.089,1.676))],.0016,h,6)
        for y in (1.728,1.738):
            a.line("Skin_Line",[f(x,y+.002*abs(x)*10,.003) for x in (-.037,-.019,0,.019,.037)],.0013,h,6)
    elif CHILD:
        for side in (-1,1):
            for u,y in ((.053,1.640),(.064,1.644),(.070,1.635)):
                a.round("Skin_Line",f(side*u,y,.0031),(.0027,.0018,.00135),h,9,4)
    else:
        for side in (-1,1):
            a.round("Skin_Shaded",f(side*.060,1.639,.003),(.006,.0027,.0014),h,9,4)
    # The original baseline groom is tailored per shape, not a modular new hair option.
    # Solve its actual radial clearance against the original unmodified head shell.
    def skin_radius(y,cz,dx,dz):
        hits=[]
        for tri in scalp_triangles:
            if not min(q[1] for q in tri)<y<max(q[1] for q in tri):continue
            seg=[]
            for p,q in zip(tri,tri[1:]+tri[:1]):
                if (p[1]-y)*(q[1]-y)>=0:continue
                f=(y-p[1])/(q[1]-p[1])
                seg.append((p[0]+f*(q[0]-p[0]),p[2]+f*(q[2]-p[2])-cz))
            if len(seg)!=2:continue
            ax,az=seg[0];bx,bz=seg[1];ex,ez=bx-ax,bz-az
            slope=ex*dz-ez*dx
            if abs(slope)<1e-12:continue
            t=-(ax*dz-az*dx)/slope
            if -.0000001<=t<=1.0000001:
                rho=(ax+t*ex)*dx+(az+t*ez)*dz
                if rho>0:hits.append(rho)
        check(bool(hits),"positive exact head-shell cross-section")
        return max(hits)
    bowl=[];m=32
    for step in range(1,13):
        t=step/12;ring=[]
        for i in range(m):
            theta=TAU*i/m;dx,dz=cos(theta),sin(theta)
            forward=(1+dz)/2
            if ELDER:
                leatherline=1.614+.132*forward**.69+.026*abs(dx)**5+.011*dx*forward
            elif CHILD:
                # Short playful fringe with uneven small scallops, not an adult profile rescale.
                leatherline=1.606+.117*forward**.80+.022*abs(dx)**6+.007*cos(5*theta+.32)*forward**2
            else:
                leatherline=1.593+.132*forward**.79+.025*abs(dx)**6-.020*dx*forward
            y=1.780-t*(1.780-leatherline)
            center_z=-.014
            surface=skin_radius(y,center_z,dx,dz)
            extra=(.009+.014*(1-t)+.004*(sin(4*theta+.8+2*t)**2)*(1-t))
            if CHILD:extra+=.0065*cos(5*theta+.25)**2*forward*(1-t)**.8
            elif not ELDER:extra+=.009*(1+dx)*forward*(1-t)**.9
            rr=surface+extra
            point=(rr*dx,y,center_z+rr*dz)
            normal=(dx*max(.16,t),1.05*(1-t)**1.15,dz*max(.16,t))
            ring.append((point,normal))
        bowl.append(ring)
    # Top finishes smoothly; lower open hem follows scalp without obscuring ears and eyes.
    rows=[[a.append("Hair_Base",p,n,h) for p,n in row] for row in bowl]
    crown=a.append("Hair_Base",(0,1.7945,-.019),(0,1,0),h)
    a.faces("Hair_Base",[(crown,rows[0][j],rows[0][(j+1)%m]) for j in range(m)])
    for row,n in zip(rows,rows[1:]):
        a.faces("Hair_Base",[(row[j],n[j],n[(j+1)%m]) for j in range(m)]+
                                 [(row[j],n[(j+1)%m],row[(j+1)%m]) for j in range(m)])
    # Retarget the authored geometry and the rest skeleton with the same nonuniform care.
    # Normals are transformed by the inverse transpose of each point's numerical Jacobian.
    mapping=AGE["remap"]
    eps=.00006
    for part in a.s.values():
        normals=[];positions=[]
        for p,n in zip(part["pos"],part["norm"]):
            def dx(axis):
                q=tuple(eps*(1 if i==axis else 0) for i in range(3))
                return mul(sub(mapping(add(p,q),PROFILE),mapping(sub(p,q),PROFILE)),.5/eps)
            x,y,z=(dx(i) for i in range(3))
            co=(cross(y,z),cross(z,x),cross(x,y))
            check(dot(x,co[0])>0,"shape mapping preserves orientation")
            normals.append(unit(tuple(sum(n[i]*co[i][k] for i in range(3)) for k in range(3))))
            positions.append(mapping(p,PROFILE))
        part["norm"],part["pos"]=normals,positions
    return a

def matdef(name):
    c,r,metal=MATERIALS[name]
    return {"name":name,"pbrMetallicRoughness":{"baseColorFactor":[*c,1],"roughnessFactor":r,"metallicFactor":metal}}
def floats(seq):return pack("<"+"f"*len(seq),*seq)
def gltf(a):
    binary=bytearray();views=[];access=[]
    def append(data,n,component,dtype,target=None,low=None,high=None):
        binary.extend(b"\0"*((-len(binary))%4))
        urn={"buffer":0,"byteOffset":len(binary),"byteLength":len(data)}
        if target:urn["target"]=target
        views.append(urn);binary.extend(data)
        row={"bufferView":len(views)-1,"componentType":component,"count":n,"type":dtype}
        if low is not None:row.update(min=list(low),max=list(high))
        access.append(row)
        return len(access)-1
    details={}
    prim=[]
    def flat(xs):return [x for v in xs for x in v]
    def bnds(xs,fn):return [fn(v[i] for v in xs) for i in range(3)]
    materials=[n for n,v in a.s.items() if v["pos"]]
    for i,n in enumerate(materials):
        s=a.s[n];ps=s["pos"];l=len(ps);idx=s["idx"]
        low=bnds(ps,min);high=bnds(ps,max)
        check(l<65536,"mobile 16-bit indexable primitive")
        prim.append({"attributes":{
          "POSITION":append(floats(flat(ps)),l,5126,"VEC3",34962,low,high),
          "NORMAL":append(floats(flat(s["norm"])),l,5126,"VEC3",34962),
          "JOINTS_0":append(bytes(flat(s["joints"])),l,5121,"VEC4",34962),
          "WEIGHTS_0":append(floats(flat(s["weights"])),l,5126,"VEC4",34962)},
          "indices":append(pack("<"+"H"*len(idx),*idx),len(idx),5123,"SCALAR",34963),
          "material":i,"mode":4})
        details[n]={"vertices":l,"triangles":len(idx)//3,"min":low,"max":high}
    nodes=[{"name":"Character","children":[1,2]},
           {"name":"Rig","children":[]},
           {"name":"VillagerMesh","mesh":0,"skin":0}]
    lookup={n["name"]:i for i,n in enumerate(nodes)}
    rest={"Rig":(0,0,0)}
    for j in a.rig["joints"]+a.rig["slots"]:
        n=j["name"];p=j["parent"];ab=j["rest_m"]
        row={"name":n,"translation":list(sub(ab,rest[p]))}
        if n.startswith("Anchor_"):row["extras"]={"role":"art_attachment_datum"}
        lookup[n]=len(nodes)
        nodes[lookup[p]].setdefault("children",[]).append(len(nodes))
        nodes.append(row);rest[n]=ab
    jnames=a.jnames
    matrices=[]
    for n in jnames:
        x,y,z=a.rest[n];matrices.extend((1,0,0,0,0,1,0,0,0,0,1,0,-x,-y,-z,1))
    inverse=append(floats(matrices),len(jnames),5126,"MAT4")
    tree={"asset":{"version":"2.0","generator":"OROM LR130 original procedural author",
             "extras":{"rig_contract_sha256":RIG_SHA,"no_external_assets":True,
                       "age_profile":PROFILE["id"],"art_category":KIND,
                       "scope":"original separate age-proportion art; no stock or gameplay"}},
          "scene":0,"scenes":[{"name":PROFILE["id"],"nodes":[0]}],"nodes":nodes,
          "meshes":[{"name":PROFILE["id"],"primitives":prim}],
          "skins":[{"name":"OriginalProportionSkin","inverseBindMatrices":inverse,"skeleton":lookup["Hips"],
                    "joints":[lookup[n] for n in jnames]}],
          "materials":[matdef(n) for n in materials],
          "accessors":access,"bufferViews":views,"buffers":[{"byteLength":len(binary)}]}
    payload=json.dumps(tree,sort_keys=True,separators=(",",":"),allow_nan=False).encode("ascii")
    payload+=b" "*((-len(payload))%4);binary.extend(b"\0"*((-len(binary))%4))
    body=pack("<II",len(payload),0x4e4f534a)+payload+pack("<II",len(binary),0x004e4942)+binary
    return pack("<III",0x46546c67,2,12+len(body))+body,details

def main():
    raw=CONTRACT.read_bytes();check(sha256(raw).hexdigest()==RIG_SHA,"exact immutable rest contract")
    a=model(json.loads(raw));glb,parts=gltf(a)
    OUT.write_bytes(glb)
    sums={k:sum(x[k] for x in parts.values()) for k in ("vertices","triangles")}
    cloud=[pt for s in a.s.values() for pt in s["pos"]]
    notice={"schema":"orom.lr130.original-character-bounds/1","glb_sha256":sha256(glb).hexdigest(),
            "glb_bytes":len(glb),"assets_borrowed":0,"bounds_m":{"min":[min(p[i] for p in cloud) for i in range(3)],
                                                        "max":[max(p[i] for p in cloud) for i in range(3)]},
            "per_material":parts,"totals":sums}
    GEOMETRY.write_text(json.dumps(notice,sort_keys=True,indent=2,allow_nan=False)+"\n")
    print(json.dumps({"sha256":notice["glb_sha256"],"bytes":len(glb),"bounds_m":notice["bounds_m"],**sums},sort_keys=True))
if __name__=="__main__":main()

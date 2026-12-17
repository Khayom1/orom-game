"""OROM • Chashmasor clinic. Small-object set dressing, soft goods, aperture details.
No game trigger, treatment advice, real-world medical record or protected emblem.
"""
import math,random
from math import pi,sin,cos
from PIL import Image,ImageDraw,ImageFilter
import numpy as np
import interior as A
Z=A.S
H=Z+384
def register():
    slots={
        'wovenA':(0,0,384,162),'wovenB':(384,0,768,162),'wovenC':(768,0,1152,162),
        'wallposter':(1152,0,1408,362),'optotype':(1408,0,1536,199),
        'ornament':(0,162,576,234),'paperwork':(576,162,744,384),
        'screen':(744,162,994,308),'tilework':(994,162,1152,321),
        'board_0':(0,234,168,310),'board_1':(168,234,336,310),'board_2':(336,234,504,310),
        'register':(0,310,480,384),'leaflet':(1408,199,1536,384),
        'pin':(744,308,994,384),'shade':(994,321,1152,384),
    }
    A.ATLAS.update({k:(a,Z+b,c,Z+d) for k,(a,b,c,d) in slots.items()})
def jacquard(w,h,palette,lge=False):
    # One continuous hand-drawn stepped vine traced with warm wool yarn.
    ink,body,line,petal,sun=palette;r=random.Random(266)
    im=Image.new('RGB',(w*2,h*2),body);d=ImageDraw.Draw(im,'RGBA')
    def diamond(u,v,a,b,col):
        d.polygon([(u,v-b),(u+a,v),(u,v+b),(u-a,v)],fill=col)
    for s in (0,1):
        for y,c,t in [(7,ink,7),(17,sun,3),(26,petal,4),(33,ink,2)]:
            p=y if s==0 else h*2-y; d.line((0,p,w*2,p),c,width=t)
    tile=120 if lge else 96
    for i in range(int(2*w/tile)+1):
        x=i*tile; y=h
        for a,b,c in [(tile*.48,h*.69,ink),(tile*.414,h*.59,line),(tile*.34,h*.492,body),(tile*.26,h*.36,petal),(tile*.15,h*.215,ink),(tile*.082,h*.122,sun)]:
            diamond(x,y,a,b,c)
        for s in (-1,1):
            for q in (-1,1):diamond(x+s*tile*.48,y+q*h*.286,tile*.084,h*.107,petal)
    for j in range(h*2):
        if j%5 in (2,3): d.line((0,j,w*2,j),(12,8,6,r.randrange(12,40)),width=1)
    for m in range(800):
        u=r.randrange(w*2);v=r.randrange(h*2);d.line((u,v,u+3,v+1),(240,216,183,r.randint(20,57)))
    return im.resize((w,h),Image.Resampling.LANCZOS)
def decals(put):
    pals=[('#753f36','#bc6946','#f5d9a6','#284f54','#ebb879'),
          ('#193c45','#39817d','#c7d7b8','#dca96d','#ffe6b4'),
          ('#37435a','#677d95','#d2ccc0','#dfc4a2','#b76447')]
    for j in range(3):
        # Soft blanket in dark warm ochre, jade and washed denim.
        im=jacquard(384,162,pals[j],True)
        y,x=np.mgrid[:162,:384];a=np.array(im,dtype='f')
        v=np.cos(x*.067+np.sin(y*.072))*9+np.cos(x*.153+y*.034)*4
        a+=v[:,:,None];put('woven'+'ABC'[j],Image.fromarray(np.uint8(a.clip(0,255))))
        bg=['#a55f43','#316961','#455f7b'][j]
        im=Image.new('RGB',(336,152),bg);d=ImageDraw.Draw(im)
        d.rounded_rectangle((11,10,325,142),12,outline='#f7e7c3',width=4)
        A.label(d,237,70,f'0{j+1}',84,'#fff9de',True)
        A.pulse_path(d,86,77,.74,'#fce6c4',5)
        put('board_'+str(j),im)
    put('ornament',jacquard(576,72,('#173e42','#276260','#dcc094','#e6ac65','#f8dfb4')))
    # Pocket schedule and blank forms: no fabricated person details.
    for k,title,sub,c in [('paperwork','БЕМОРХОНА','Чашмасор','#276361'),('leaflet','САЛОМАТӢ','Чашмасор','#9e5e38')]:
        im=Image.new('RGB',(336,444),'#f7edd8');d=ImageDraw.Draw(im)
        d.rectangle((0,0,336,108),fill=c);A.label(d,168,46,title,39,'#f9f0d9',True,maxw=287);A.label(d,168,83,sub,27,'#f3d5a8',True)
        if k=='leaflet':
            d.ellipse((64,161,272,369),fill='#2f6460');A.pulse_path(d,168,265,1.22,'#ffe2af',8)
        else:
            for i in range(8):
                y=155+i*32;d.line((75,y,302,y),'#8da298',2);d.rectangle((32,y-18,53,y),outline=c,width=2)
        put(k,im)
    im=Image.new('RGB',(512,724),'#f2ead5');d=ImageDraw.Draw(im)
    d.rectangle((0,0,512,130),fill='#226661')
    A.label(d,256,57,'САЛОМАТӢ',60,'#ffefcd',True,maxw=444)
    A.label(d,256,106,'ЧАШМАСОР',25,'#b3d3bd',True,maxw=364)
    # Abstract cutaway botanical print: branches and leaves; decorative, no diagnosis.
    d.ellipse((44,184,470,610),fill='#ccdfd2',outline='#afc2ab',width=5)
    d.ellipse((89,227,424,562),fill='#e0b470')
    for side in (-1,1):
        d.line([(256,556),(256+side*35,433),(256+side*100,348)],fill='#26535b',width=9)
        for i in range(5):
            y=433-34*i; x=256+side*(35+18*i)
            if side>0:d.polygon([(x,y),(x+20,y-33),(x+79,y-40),(x+52,y-4)],fill='#316b5c' if i%2 else '#225255')
            else:d.polygon([(x,y),(x-21,y-41),(x-67,y-46),(x-41,y-3)],fill='#327268' if i%2 else '#225255')
    d.polygon([(256,480),(187,393),(197,364),(227,356),(256,378),(282,354),(313,364),(324,395)],fill='#a6533e')
    d.line((256,377,256,259),'#27534d',8)
    d.polygon([(256,207),(229,241),(256,294),(282,243)],fill='#194c4b')
    A.pulse_path(d,256,655,1.55,'#226661',7);put('wallposter',im)
    im=Image.new('RGB',(256,398),'#f9f4e6');d=ImageDraw.Draw(im)
    for n,(y,t,z) in enumerate([(60,'E',88),(134,'H C',52),(195,'O N K',39),(244,'T O Z C',31),(291,'A V H N K',26),(331,'N E P T C H',21)]):
        A.label(d,128,y,t,z,'#183438',True,maxw=220)
    d.line((27,309,224,309),'#387b70',4);d.line((27,355,224,355),'#b95847',4);put('optotype',im)
    im=Image.new('RGB',(500,292),'#14343b');d=ImageDraw.Draw(im)
    A.label(d,250,68,'ЧАШМАСОР',47,'#a7cfc1',True,maxw=405)
    A.pulse_path(d,250,180,1.83,'#e5bd83',8);put('screen',im)
    im=Image.new('RGB',(158,159),'#87afa5');d=ImageDraw.Draw(im)
    for i in range(6):
        for j in range(6):
            c=('#d3dfc9','#cadbce','#d6ddce','#b5d1c8','#b8d6cf')[(i*i+2*j+3*i*j)%5]
            d.rectangle((26*i+1,26*j+1,26*i+25,26*j+25),fill=c);d.line((26*i+2,26*j+4,26*i+23,26*j+4),'#f2f7e7',2)
    put('tilework',im)
    for k,t in [('register','БАҚАЙДГИРӢ'),('pin','ИТТИЛООТ'),('shade','∗')]:
        im=Image.new('RGB',(720,143),'#235557');d=ImageDraw.Draw(im)
        d.rectangle((12,11,707,132),outline='#e9cc9d',width=3)
        A.label(d,360,71,t,78,'#f4ead0',True,maxw=627)
        put(k,im)

def shades(g):
    # Drawn reed shades over the front clerestories. A dark key below a warm valance.
    for i,(x,y,a,w,h) in enumerate([(x,-4.304,pi,2.046,h) for x,h in zip((-6.35,-3.2,3.2,6.35),(.511,.673,.385,.537))]+
                                  [(-7.624,-2.19,pi/2,1.966,.506),(7.624,-2.19,-pi/2,1.966,.654)]):
        g.pose(x,y,0,a)
        g.box((0,-.018,2.7),(w+.087,.079,.083),'walnut',buried=(4,2))
        g.box((0,-.021,2.67-h*.5),(w,.018,h),'blind',buried=(2,))
        g.front(0,-.034,2.67-h+.056,w-.009,.092,'ornament')
        g.box((0,-.024,2.664-h),(w+.016,.042,.027),'birch')
        g.rod((w*.477,-.049,2.67),(w*.477,-.049,1.916),.005,'rim',4,caps=False)
    # Frosted clerestory silk gathered at the rear split sash reveals.
    for n,(x,h) in enumerate(((-5.9,.505),(-2.10,.63),(2.1,.423),(5.9,.594))):
        g.pose(x,4.27,0)
        g.front(0,-.032,2.68-h+.049,2.024,.067,'ornament')
        for side in [-1,1]:
            # One tucked side drape, a rolled hem and a narrow bronze tie-back.
            if (side==1 and n%2==1) or (side==-1 and n%2==0):continue
            prev=[]
            for i in range(18):
                t=i/17
                pts=[]
                for y,s,z in [(0,.253,.861),(.11,.216,1.17),(.4,.162,1.58),(.84,.348,2.23),(1.,.363,2.697)]:
                    u=side*(1.035-s*t)
                    v=-.076-(.038+.009*y)*cos(t*7.41*pi+.24*sin(t*7+z*6))
                    pts.append((u,v,z+.012*sin(t*pi*7+n)))
                row=g.add(pts)
                if i:
                    for j in range(4):
                        g.face([prev[j],row[j],row[j+1],prev[j+1]],'linen',[(t-1/17,j/4),(t,j/4),(t,(j+1)/4),(t-1/17,(j+1)/4)],True)
                prev=row
            g.box((side*.953,-.137,1.57),(.193,.023,.058),'brass')
def linens(g):
    for i,x in enumerate((1.45,3.85,6.25)):
        g.pose(x,2.965,0)
        # A front bed marker is real low relief, not a floating label.
        g.box((0,-1.105,.644),(.31,.023,.149),'steel',buried=(2,))
        g.front(0,-1.118,.644,.301,.142,'board_'+str(i))
        for s in (-1,1):
            g.box((s*.345,-1.099,.53),(.089,.01,.019),'jade',buried=(2,))
            g.box((s*.345,-1.099,.562),(.089,.01,.012),'jade',buried=(2,))
        # A removable runner takes the crown and loose folded edge of a duvet.
        prev=[]
        a=(-.635,-.56,-.678)[i]
        for j in range(25):
            t=j/24;u=2*t-1;xx=u*.523
            row=[]
            for k in range(6):
                v=k/5;yy=a+.422*(v-.5)+sin(t*3.71+.4*v+i*2)*.023
                l=abs(u)
                zz=.734+.006*sin(t*35.6+v*2.5+i)+.004*cos(t*29-v*4.4)-.021*l*l-.179*(max(0,l-.824)/.176)**1.63
                if k in (0,5):zz-=.004
                row.append((xx,yy,zz))
            ids=g.add(row)
            for k in range(5):
                if not j:continue
                g.face([prev[k],ids[k],ids[k+1],prev[k+1]],'woven'+'ABC'[i],[(t-1/24,k/5),(t,k/5),(t,(k+1)/5),(t-1/24,(k+1)/5)],True)
            prev=ids
        # Bedside sconces mounted to the solid piers and a shallow satin headwall.
        g.pose([.552,3.855,7.236][i],4.375,0)
        g.box((0,-.014,1.727),(.664,.025,1.434),'oak',buried=(2,))
        g.front(0,-.029,1.727,.636,1.395,'slats')
        g.box((0,-.047,2.03),(.51,.05,.249),'jade',buried=(2,))
        g.front(0,-.075,2.03,.493,.228,'board_'+str(i))
        g.box((0,-.084,1.823),(.604,.162,.033),'brass',buried=(2,))
        g.box((0,-.069,1.59),(.605,.081,.028),'birch',buried=(2,))
        for s in (-1,1): g.box((s*.325,-.032,1.727),(.027,.033,1.442),'birch',buried=(2,))
        # Patient call-pull article, routed clear of walkable geometry.
        x0=.135 if i!=2 else -.135
        pts=[(x0,-.061,1.48),(x0+.035,-.086,1.38),(x0+.026,-.09,1.19),(x0+.01,-.102,1.08)]
        for a,b in zip(pts,pts[1:]): g.rod(a,b,.006,'navy',4,caps=False)
        g.rod(pts[-1],(x0+.01,-.102,1.019),.021,'apricot',6)
    g.pose(5.081,-.075,0,pi)
    g.front(0,-.054,1.782,1.37,.519,'ornament')
    for j,x in enumerate((3.466,6.697)):
        g.pose(x,-.075,0,pi)
        A.plaque(g,0,0,1.845,.69,.970,'wallposter' if j==0 else 'orchard','oak')
def exam(g):
    # Rotating examination lamp with a suspended parallel arm above the couch.
    g.pose(-7.671,3.729,0,pi/2)
    g.box((0,-.043,1.975),(.321,.084,.895),'jade',buried=(2,))
    g.box((0,-.093,1.978),(.217,.053,.756),'mint',buried=(2,))
    g.rod((0,-.14,1.58),(0,-.14,2.34),.025,'chrome',8)
    g.rod((0,-.14,2.054),(0,-.14,2.198),.059,'steel',9)
    arm=[(0,-.14,2.122),(-.24,-.82,2.305),(-.364,-1.536,1.988)]
    for i,(p,q) in enumerate(zip(arm,arm[1:])):
        for s in (-1,1):g.rod((p[0],p[1],p[2]+.052*s),(q[0],q[1],q[2]+.052*s),.018,'chrome' if s>0 else 'steel',6,caps=False)
        g.rod((q[0]-.048,q[1],q[2]),(q[0]+.048,q[1],q[2]),.087,'salt',10)
        g.rod((q[0]-.059,q[1],q[2]),(q[0]+.059,q[1],q[2]),.039,'jade',8)
    a,b,c=arm[-1]
    g.rod((a,b,c),(a,b,c-.137),.029,'nickel',7,caps=False)
    g.rod((a,b,c-.128),(a-.087,b-.021,c-.305),.086,'jade',18,.254,caps='start')
    g.rod((a-.087,b-.021,c-.305),(a-.105,b-.025,c-.344),.257,'chrome',18,.244,caps=False)
    g.rod((a-.105,b-.025,c-.344),(a-.117,b-.028,c-.366),.241,'glow',18,.222,caps='end')
    for p,q in [((a-.11,b+.21,c-.27),(a-.11,b+.31,c-.25)),((a-.11,b+.31,c-.25),(a+.04,b+.31,c-.23))]:
        g.rod(p,q,.018,'chrome',6)
    # Glazed splashback below the mirror, inset shelf with small cups.
    g.pose(-7.683,.823,0,pi/2)
    g.front(0,-.013,1.016,1.154,.314,'tilework')
    g.front(-.144,-.053,1.506,.722,.492,'tilework')
    g.box((-.144,-.055,1.529),(.579,.009,.334),'sheen',buried=(2,))
    g.pose(-3.957,4.372,0)
    A.plaque(g,0,0,1.221,.445,.641,'optotype','rim')
    g.pose(-7.68,3.375,0,pi/2)
    A.plaque(g,.012,-.036,1.236,.506,.694,'wallposter','oak')
    # Dark leather document pad and a pin, monitor pedestal wire, angled itinerary card.
    g.pose(-3.4,2.476,0)
    g.box((.286,-.069,.799),(.41,.236,.009),'navy',buried=(5,))
    g.box((.263,-.073,.806),(.153,.21,.004),'frost','paperwork',buried=(5,))
    g.box((.257,.017,.811),(.066,.023,.005),'nickel',buried=(5,))
    g.rod((.377,-.162,.811),(.401,.011,.811),.007,'coral',6)
    for j in (-1,1):
        g.rod((-.456,.226,.784),(-.452+j*.022,.224,.92),.006,'brass' if j<0 else 'rim',5)
    g.rod((-.456,.224,.785),(-.456,.224,.895),.046,'jade',10,.061,caps='end')
    g.rod((-.456,.224,.895),(-.456,.224,.898),.053,'ink',10,caps='end')
    g.rod((-.456,.224,.871),(-.456,.224,.882),.062,'apricot',10,caps=False)
    for j in range(3):g.box((.624,.211,.18+.206*j),(.083,.138,.023),'brass')
    # Narrow sculpted panel in the visitor side of the on-desk return.
    g.pose(-2.733,2.476,0,-pi/2)
    g.front(0,-.007,.371,.542,.548,'slats')
    g.front(0,-.011,.602,.537,.065,'ornament')
def lobby(g):
    # Ribbed oak clerestory returns and bronze wall washers over both portals.
    for x,w,z in [(-5.12,3.386,2.94),(0,1.726,2.997),(5.14,3.78,2.993)]:
        g.pose(x,-.225,0)
        g.box((0,-.133,z),(w,.273,.089),'oak',buried=(2,4))
        g.box((0,-.265,z-.022),(w+.022,.014,.032),'brass',buried=(2,))
        g.box((0,-.179,z-.051),(w*.928,.053,.012),'glow',buried=(4,))
    for x in (-5.845,-4.744):
        # Curved frosted pendants hang above the counter (not the path).
        g.pose(x,-2.196,0)
        g.rod((0,0,3.013),(0,0,3.068),.083,'brass',10,caps='start')
        g.rod((0,0,2.395),(0,0,3.025),.008,'ink',5,caps=False)
        g.rod((0,0,2.306),(0,0,2.416),.042,'brass',10,caps='end')
        g.rod((0,0,2.33),(0,0,2.202),.069,'jade',14,.164,caps=False)
        g.rod((0,0,2.2),(0,0,2.161),.168,'brass',14,.169,caps=False)
        g.rod((0,0,2.164),(0,0,2.091),.159,'glow',14,.088,caps='end')
    g.pose(-4.839,-2.301,0)
    g.box((0,-.017,1.092),(.396,.123,.024),'brass')
    g.box((0,-.021,1.163),(.378,.034,.134),'jade')
    g.front(0,-.041,1.167,.367,.128,'register')
    # Slightly staggered leaflets in a low wooden tray.
    g.pose(-3.442,-1.832,.79,-.094)
    g.box((0,0,.015),(.324,.181,.03),'walnut')
    g.box((0,.029,.1),(.306,.036,.171),'birch')
    for i in range(3):
        g.front((i-1)*.096,-.012,.114+i*.015,.089,.143,'leaflet')
    g.pose(-5.12,-.503,0)
    for i in range(3):
        g.box((.522,-.106,.872+i*.064),(.437,.229,.021),'jade' if i%2 else 'steel')
        g.box((.531,-.114,.897+i*.064),(.306,.194,.022),'frost',top='paperwork')
    for s in (-1,1):
        g.box((.522+s*.213,-.106,.947),(.017,.218,.201),'steel')
    g.pose(7.678,-1.177,0,-pi/2)
    A.plaque(g,0,0,1.736,.686,.929,'wallposter','oak')
    g.pose(-7.678,-.716,0,pi/2)
    A.plaque(g,0,0,1.73,.681,.936,'wallposter','oak')
    # A slatted oak panel below the entry clock; no reduced clearance.
    g.pose(0,-.225,0)
    g.front(0,-.036,.535,1.575,.724,'slats')
    g.front(0,-.039,.83,1.559,.103,'ornament')
    for side in [-1,1]:
        g.box((side*.789,-.049,.536),(.037,.031,.736),'birch',buried=(2,))
        g.box((side*.712,-.051,1.61),(.041,.028,1.131),'oak',buried=(2,))
    # Arms and pockets, brass marking and different covers.
    g.pose(3.52,-3.857,0)
    g.box((-.164,-.024,.522),(.228,.158,.004),'salt','leaflet',buried=(5,))
    g.box((.067,.077,.562),(.218,.161,.003),'salt','paperwork',buried=(5,))
def garden(g):
    # Shallow ceramic sill gardens. Geometry remains within the sill footprint.
    for j,x in enumerate((-6.35,6.35)):
        r=random.Random(3520+j)
        g.pose(x,-4.7,0)
        g.box((0,-.078,.891),(1.758,.131,.166),'jade',buried=(2,))
        g.box((0,-.084,.974),(1.808,.152,.036),'pot',buried=(2,))
        g.box((0,-.085,.992),(1.741,.126,.007),'soil',buried=(5,))
        g.front(0,-.146,.883,1.719,.133,'ornament')
        for i in range(26):
            u=(i-12.5)*.064+r.uniform(-.011,.011);v=-.084+r.uniform(-.042,.037)
            h=r.uniform(.076,.257);c=r.choice(['apricot','coral','saffron','salt'])
            for k in range(4):
                a=r.random()*pi*2;l=r.uniform(.046,.114);z=.994+r.uniform(.062,.225)
                tip=(u+cos(a)*l,v+sin(a)*l,z)
                g.quad([(u,v,.992),(u+sin(a)*.027,v-cos(a)*.027,z-.052),tip,(u-sin(a)*.027,v+cos(a)*.027,z-.056)],'leaf')
            if i%3:
                g.rod((u,v,.99),(u,v,.99+h),.004,'moss',4,caps=False)
                for k in range(4):
                    a=k*pi*.5+.34*i
                    g.quad([(u,v,.99+h),(u+.022*cos(a-.6),v-.016,.995+h+.022*sin(a-.6)),(u+.032*cos(a),v-.012,1.0+h+.032*sin(a)),(u+.022*cos(a+.6),v-.016,.995+h+.022*sin(a+.6))],c)
    # Louver cap, paired suspended arms and narrow service shadow in the window heads.
    for j,x in enumerate((-6.35,-3.2,3.2,6.35)):
        g.pose(x,-4.7,0)
        for side in [-1,1]:
            g.rod((side*.916,-.032,2.853),(side*.916,-.294,2.63),.017,'brass',6,caps=False)
        for i in range(4):
            g.box((0,-.095-.072*i,2.633+.041*(3-i)),(2.174,.081,.024),'oak' if i%2 else 'rim',buried=(2,))
        g.box((0,-.325,2.604),(2.216,.042,.053),'petrol',buried=(2,))
        g.front(0,-.347,2.607,2.203,.042,'ornament')
def build(g):
    shades(g);linens(g);exam(g);lobby(g);garden(g)

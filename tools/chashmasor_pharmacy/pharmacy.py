"""OROM Chashmasor pharmacy: dispensing desk, packet dispensaries and waiting bay.

All objects fit existing collision envelopes; no real medicines or interactions.
Local +Z is the entrance. Glass open slots use genuinely separated faces.
"""
from math import pi, cos, sin
from random import Random

def furnish(g, a):
    box, front, board, rod, mould, spin, q = (g.box,g.front,g.panel,g.rod,g.moulded,g.lathe,g.q)
    axis, lateral = a['axis'], a['lateral']
    label, carton, bottle = a['label'], a['carton'], a['bottle']
    rng=Random(905)
    oak='a78058'; wax='c9a57b'; deep='394c43'; sage='627b62'; brass='a68b5e'
    ivory='e8ddbf'; graphite='283e3a'; porcelain='e4e3ce'; steel='b7ab92'; blue='547375'
    def face(x,y,z,w,h,tex,c='ffffff'):
        front(x,y,z,w,h,tex,c)
    def b(x,y,z,w,h,d,c,tx='solid',f='fbrlt'):
        box(x,y,z,w,h,d,c,tx,faces=f)
    def pin(x,y,z,c=brass,r=.012,h=.014):
        rod((x,y,z-h),(x,y,z),r,c,6,cover=True)
    def strip(x,y,z,w,h=.012,d=.029,c=brass):
        b(x,y,z,w,h,d,c,f='ftr')
    def glass_front(x,y,z,w,h,c):
        face(x,y,z,w,h,'solid',c)
    def drawer(x,y,z,w,h,c):
        b(x,y,z,w,h,.052,c,'timber',f='frlt')
        strip(x,y+.023,z+.037,w*.32,.025,.031,'645b4b')
        for sx in (-1,1):pin(x+sx*w*.135,y+.023,z+.043,'b7a07a',.006,.007)
    def lamp(x,y,z,w,cap):
        b(x,y,z,w,.077,.216,cap,'steel',f='fbru')
        b(x,y-.039,z,w-.066,.007,.147,'fff0be',f='u')
        for s in (-1,1):
            rod((x+s*w*.32,y+.032,z),(x+s*w*.32,3.198,z),.014,graphite,5,cover=False)
    # Independent back cabinets. Open bundles, wrapped rolls and an insulated glass box.
    def cabinet(x,w,z=-2.420,h=2.24):
        b(x,h*.5,z-.193,w,h,.065,ivory,'plate',f='f')
        for s in (-1,1): b(x+s*(w/2-.029),h*.5,z,.058,h,.416,oak,'timber')
        b(x,.104,z,w,.178,.417,deep,'timber')
        b(x,h,z,w,.083,.427,deep,'timber',f='fbrltu')
        for yy in [.298,1.041]:b(x,yy,z,w,.044,.407,porcelain,'plate',f='fbrltu')
    def towel(x,y,z,w,d,n,ink='e3ddc7'):
        for k in range(n):
            tint=ink if k%3 else 'd7cbb4'
            mould(x+.013*sin(k),y+.033+k*.064,z,w-.013*k,d,.059,.023,tint,by_y=True)
            face(x+.014,y+.036+.064*k,z+d*.505,w*.77,.006,'solid','acaa94')
    def bandage(side,x,y,z,r,h,ink='e6debc'):
        X=x*side if side else x
        spin(X,y,z,[(.9*r,0),(r,.026),(r,h-.024),(.86*r,h)],ink,n=8,tex='linen',top='e9dfce',variation=.014)
        if not side: face(X,y+h*.43,z+r*.953,r*1.10,h*.44,'pack4','e7deca')
    def tube(x,y,z,h,k):
        spin(x,y,z,[(.036,0),(.04,.015),(.040,h*.28),(.053,h*.41),(.048,h*.86),(.044,h*.98)],
             ['d1dacb','dacba8','c2cbba'][k%3],n=6,bands={3:('e4e3cb','pack'+str(k%16))},
             top='c4cdbc')
        b(x,y+h-.003,z,.083,.012,.020,'e2d8be',f='fbrlt')
    def medicine_wall():
        for x,w,kind in [(-2.74,1.95,0),(-.72,1.97,1),(1.08,1.56,2)]:
            cabinet(x,w,h=2.286)
            if kind==0:
                # Medical wrapping station has varied volumes instead of repeated cartons.
                for yy in [.68,1.48,1.891]:
                    b(x,yy,-2.417,w,.045,.399,ivory,'plate',f='fbrltu')
                for zed in [-.49,.12]:
                    towel(x+zed,.705,-2.32,.44,.309,3 if zed<0 else 4)
                    towel(x+zed,1.51,-2.34,.43,.288,3)
                for j in range(6):
                    bandage(0,x-.737+j*.246,1.916,-2.371,.077+.012*(j%2),.227+(j%3)*.033)
                    if j<4:bandage(0,x-.628+j*.399,1.063,-2.359,.097+(j%2)*.031,.231)
                for j in [-1,1]:drawer(x+j*.466,.220,-2.198,.844,.152,wax)
            elif kind==1:
                # Multi-depth dispensing cubbies and numbered shallow pull-outs.
                for j in range(4):
                    yy=.390+j*.233
                    for k in range(5): drawer(x+(k-2)*.361,yy,-2.207,.339,.194,ivory if (j+k)%5 else 'b4b594')
                for yy in [1.603,2.032]:
                    b(x,yy,-2.421,w,.043,.405,ivory,'plate',f='fbrltu')
                for k in range(5):
                    B=x+(k-2)*.355
                    b(B+.16,1.324,-2.422,.029,.526,.318,deep,'timber')
                    carton(0,B,1.066,-2.316,.15+.015*k,.22+.01*k,.112,k+2,'e4ddc3')
                    tube(B-.10,1.626,-2.344,.19+.018*(k%4),k+9)
                    carton(0,B+.092,1.626,-2.338,.13,.184+.024*k,.092,k+8)
                for j in [0,1,2]:bottle(0,x+(j-1)*.405,2.055,-2.331,.056,.178+j*.017,j+3,'a58c68',shape=j)
            else:
                for yy in [.641,1.474,1.922]:
                    b(x,yy,-2.415,w,.038,.403,ivory,'plate',f='fbrltu')
                for j in range(3):
                    u=x+(j-1)*.413
                    for y in [.673,1.500,1.947]:
                        bottle(0,u+(y%1)*.064,y,-2.342,.054+.007*j,.185+.036*((j+round(y))%3),round(y*6)+j,
                            c=['6f8280','a28e68','b9b99d'][j],shape=(j+round(y))%4)
                        if y<1.9:carton(0,u-.125,y,-2.319,.104,.169,.117,j+8)
                for j in [-1,1]: drawer(x+j*.367,.25,-2.197,.663,.222,wax)
        # Cold storage is volumetric, dark mouth makes the glass and liners legible.
        X=2.941
        b(X,1.207,-2.594,1.504,2.270,.066,graphite,'steel',f='f')
        b(X,.265,-2.414,1.512,.428,.429,steel,'steel')
        b(X,2.304,-2.423,1.512,.199,.419,steel,'steel')
        for j in (-1,1): b(X+j*.724,1.358,-2.415,.068,1.839,.423,steel,'steel')
        for hh in [.514,.972,1.367,1.757,2.146]:
            b(X,hh,-2.423,1.384,.043,.345,'788682','steel',f='ftu')
            strip(X,hh,-2.224,1.366,.022,.024,'b4c9bf')
        for j,(y,n) in enumerate([(0.559,2),(.998,4),(1.398,3),(1.791,2)]):
            for i in range(n):
                x=X+(i-(n-1)*.5)*.292
                if j%2: carton(0,x,y,-2.361,.195,.166+.018*(i%2),.162,i+2+j,'cecfbe')
                else: bottle(0,x,y,-2.361,.071,.254+(.021*i),i+j,'cad4ca' if i%2 else '838e86',shape=i%3)
        for s in [-1,1]:
            xx=X+s*.342
            front(xx,1.337,-2.195,.655,1.662,'solid','c5d8cf',glass=True)
            for k in [-1,1]:b(xx+k*.332,1.333,-2.181,.025,1.686,.028,graphite,'steel')
            rod((xx-s*.24,1.045,-2.165),(xx-s*.24,1.398,-2.165),.014,steel,8,cover=True)
        face(X+.445,2.304,-2.208,.228,.073,'cold')
        for i in range(11):strip(X-.6+i*.052,.289,-2.187,.040,.112,.018,graphite)
        for x,w,mark in [(-2.71,1.716,2),(-.63,1.957,0),(2.92,1.408,4)]:
            board(x,2.680,-2.46,w,.230,'mark'+str(mark),deep,.037)
    medicine_wall()

    # Public service counter. Oak/brushed hardware with a lower open service edge;
    # upper transaction shutter has two open handover spaces and clearer top glass.
    b(0,.108,-1.228,4.178,.178,.664,graphite,'timber')
    b(-.889,.531,-1.232,2.391,.732,.615,oak,'timber')
    b(1.203,.548,-1.232,1.748,.777,.615,deep,'timber')
    for j in range(11):
        x=-1.989+j*.210
        b(x,.515,-.902,.132,.614,.030,'b5885b' if j%4 else 'be9666','timber',f='ftrl')
    b(1.263,.527,-.900,1.436,.642,.032,'4b6658','timber',f='ftrl')
    for hh in [.263,.327,.785]:strip(1.263,hh,-.876,1.410,.015,.012,'9b9e7f')
    bm=[(-.920,1.008,2.393,ivory),(1.205,.903,1.855,porcelain)]
    for X,Y,W,C in bm:
        mould(X,Y,-1.223,W,.655,.077,.043,C,by_y=True)
    board(1.220,.590,-.865,1.134,.249,'mark3',wax,.021)
    # Pair of unequal glass spans held by through-stanchions and bottom rails.
    for x in [-1.947,-.450,.260]:
        b(x,1.593,-1.176,.063,1.110,.075,oak,'timber')
        b(x,1.070,-1.176,.134,.052,.141,brass,'steel')
        for y in [1.221,1.730,2.106]:pin(x,y,-1.132)
    for x,w in [(-1.199,1.435),(-.097,.656)]:
        front(x,1.789,-1.164,w,.649,'solid','d2ded5',glass=True)
        strip(x,1.441,-1.159,w,.044,.058,oak)
        strip(x,2.132,-1.159,w,.041,.056,oak)
    # Solid timber notice over one section leaves sightline to protagonist's eyeline.
    board(-1.201,2.246,-1.161,1.451,.210,'service',deep,.041)
    for x,w,h in [(-1.306,.488,.318),(.043,.284,.260)]:
        mould(x,1.054,-1.010,w,h,.025,.018,steel,by_y=True)
        for s in [-1,1]:strip(x+s*w*.462,1.071,-1.010,.015,.026,h*.847,steel)
    # Reception work surfaces: paper bundles, handover basket, and angled card reader.
    X=1.514
    mould(X,.973,-1.315,.435,.296,.049,.026,graphite,by_y=True)
    rod((X,.98,-1.315),(X-.058,1.135,-1.401),.047,graphite,7,cover=False)
    mould(X-.057,1.221,-1.402,.427,.249,.071,.023,graphite)
    face(X-.057,1.221,-1.359,.361,.171,'terminal','b9c1a9')
    mould(1.165,.961,-.989,.137,.202,.040,.013,graphite,by_y=True)
    for i in range(9): b(1.165+(i%3-1)*.027,.986,-1.020+(i//3)*.029,.017,.009,.016,ivory if i!=8 else sage,f='t')
    for i in range(3):b(.462+i*.172,.948+(.011*i),-1.018,.139,.015+.008*i,.195,'f5e8bf','paper',f='tfr')
    for j in range(2):
        xo=-1.69+.359*j
        b(xo,1.058,-1.402,.268,.023,.201,wax,'wood')
        for s in [-1,1]:
            b(xo+s*.128,1.101,-1.402,.023,.084,.213,oak,'timber')
            b(xo,1.092,-1.402+s*.097,.252,.053,.026,oak,'timber')
        for k in range(2):carton(0,xo+(k-.5)*.097,1.079,-1.403,.090,.068,.093,j*3+k,'e1d7b9')

    # Side merchandising prioritises open public care on one side, hanging/recessed
    # first aid and closed storage on the other. Each run is sold as distinct bays.
    for side in (-1,1):
        for x,z,w,kind in [(3.50,-1.392,1.205,0),(3.50,-.180,1.176,1),(3.49,1.016,1.170,2)]:
            axis(side,3.729,1.218,z,w,2.151,.077,ivory,'plate')
            for s in [-1,1]:axis(side,x,1.202,z+s*w*.484,.051,2.155,.463,oak,'timber')
            axis(side,x,.145,z,w,.202,.463,deep,'timber')
            axis(side,x,2.264,z,w,.080,.479,deep,'timber')
            for y in [.403,.931,1.448,1.949]:
                if side<0 and kind==1 and .90<y<1.80:continue
                axis(side,x,y,z,w,.035,.478,ivory,'plate',faces='fbrltu')
                axis(side,3.243,y,z,w,.018,.033,brass,'steel')
            if side<0 and kind==1:
                lateral(side,1.405,z,3.672,w*.945,1.719,'peg','dad6b9')
                for i in range(5):
                    zz=z+(i-2)*.191
                    for j in range(2):
                        yy=1.175+j*.478
                        if (i+j)%4==2:continue
                        rod((-3.665,yy+.208,zz),(-3.393,yy+.207,zz),.010,deep,5,cover=False)
                        carton(side,3.43,yy,zz,.143 if i%2 else .174,.208,.053,k=j*6+i,c='dbd9c5')
                for i in range(3):carton(side,3.44,.426,z+(i-1)*.291,.222,.232,.183,k=i+12)
            else:
                for j,yy in enumerate([.429,.955,1.478,1.976]):
                    for i in range([2,3,4][(j+kind)%3]):
                        n=[2,3,4][(j+kind)%3]
                        zz=z+(i-(n-1)/2)*(.858/n)+rng.uniform(-.024,.021)
                        if (i+j+kind)%5==0:
                            bandage(side,3.448,yy,zz,.061+rng.random()*.039,.198+rng.random()*.052)
                        elif (i+2*j+kind)%4 in [0,1]:
                            bottle(side,3.427,yy,zz,.050+rng.random()*.022,.171+rng.random()*.108,i*3+j*5,
                                  ['a68465','7c8373','c0c4a9','859896'][(i+j+kind)%4],shape=(i+j+kind)%4)
                        else:
                            carton(side,3.428,yy,zz,.142+rng.random()*.062,.173+rng.random()*.086,.114,(i+j*3+kind)%16,c='d2d2ba')
        lateral(side,2.600,-.151,3.278,1.80,.235,'mark2' if side<0 else 'mark1')
        axis(side,3.309,2.600,-.151,1.85,.288,.050,deep,'timber')
    # Window left: padded seating and pinned local waiting instruction. Seats remain
    # inside the original front display collision. Opposite window holds folded stock.
    X=-2.427; Z=2.288
    for s in [-1,1]:
        b(X+s*.902,.271,Z,.082,.450,.608,graphite,'steel')
        b(X+s*.860,.666,Z+.229,.067,.655,.051,graphite,'steel')
    b(X,.377,Z,1.931,.089,.574,oak,'timber')
    b(X,.209,Z-.045,1.842,.049,.061,graphite,'steel')
    for j in range(3):
        xx=X+(j-1)*.624
        mould(xx,.449,Z,.580,.533,.105,.049,blue,by_y=True,tex='seatcloth')
        mould(xx,.786,Z+.243,.582,.302,.104,.069,blue,tex='seatcloth')
        for s in [-1,1]:
            b(xx+s*.274,.468,Z,.007,.013,.371,'9caba0',f='t')
            b(xx+s*.270,.803,Z+.188,.007,.189,.006,'9caba0',f='b')
        b(X+(j-1)*.624+.312,.604,Z-.164,.042,.160,.259,brass,'steel',f='fbrlt')
        b(X+(j-1)*.624+.312,.672,Z-.176,.126,.035,.259,oak,'timber')
    # Washable dado ends at the original chequered tile, above the bench.
    for x in [-3.657,-1.235]:
        b(x,.401,2.632,.158,.765,.022,'9fb0a1','plate',f='b')
    b(X,.091,2.630,2.345,.154,.032,'537164','plate',f='b')
    b(X,1.018,2.627,2.302,.028,.031,'99a894','plate',f='b')
    # Viewing the waiting instruction from inside: reverse physical face, independent UV.
    qp=[(X+ .438,1.618,2.164),(X- .438,1.618,2.164),(X- .438,1.876,2.164),(X+ .438,1.876,2.164)]
    q(qp,'f9f1d8','wait')
    b(X,1.747,2.179,.922,.313,.022,oak,'timber')
    X=2.429; Z=2.271
    b(X,.447,Z,2.021,.853,.622,ivory,'plate')
    b(X,.167,Z,2.035,.155,.641,deep,'timber')
    for x in [1.772,2.435,3.091]:drawer(x,.489,1.947,.585,.581,wax)
    mould(X,.912,Z,2.038,.662,.057,.042,porcelain,by_y=True)
    towel(2.969,.950,2.269,.582,.411,4)
    for i in range(3):bandage(0,1.768+i*.235,.944,2.297,.081,.153+i*.012)
    for s in [-1,1]:lamp(s*1.88,2.957,1.149,1.228,deep)
    lamp(-.57,2.919,-.898,2.080,deep)
    lamp(2.557,2.978,-1.920,1.18,deep)

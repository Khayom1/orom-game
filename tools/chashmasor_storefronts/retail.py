"""Two purpose-authored shops. Surveyed geometry stays inside the original furniture collision."""
from math import pi, sin, cos
from random import Random

def fit(g, med, colors):
    q=g.q; box=g.box; front=g.front; panel=g.panel; pole=g.rod; spun=g.lathe
    roundbox=g.moulded
    R=Random(38651+med)
    chalk='dedbd0'
    ink='516b69' if med else '72513d'
    matter='b8c3b7' if med else 'a98154'
    pale='eee9d7' if med else 'e2bf87'
    deep='3e554c' if med else '4f3b29'
    burn='ad8055'
    copper='ae9772' if med else 'bb955b'
    metal='64756b'
    fir='ad7f55'
    roof=3.2
    def B(p,size,c,tx='solid',f='fbrltu'):
        box(*p,*size,c,tx,faces=f)
    def S(y,z,x,w,h,tag,col='ffffff'):
        front(x,y,z,w,h,tag,col)
    def lateral(side:float,y:float,z:float,x:float,width:float,height:float,tag:str,col='ffffff',glass=False):
        """Side of shop facing the centre aisle; signed X is resolved here."""
        X=side*x
        z0=z-side*width/2.; z1=z+side*width/2.
        pts=[(X,y-height/2,z0),(X,y-height/2,z1),(X,y+height/2,z1),(X,y+height/2,z0)]
        q(pts,col,tag,glass=glass)
    def axis(side,x,y,z,width,height,depth,c,tex='solid',faces='fbrlt'):
        if side==0:
            box(x,y,z,width,height,depth,c,tex,faces=faces)
        else:
            box(side*x,y,z,depth,height,width,c,tex,faces=faces)
    def label(side,x,y,z,w,h,tag,col='ffffff'):
        if not side: front(x,y,z,w,h,tag,col)
        else:lateral(side,y,z,x,w,h,tag,col)
    def carton(side,x,y,z,w,h,d,k=0,c='d9d8c7',pack='pack'):
        axis(side,x,y+h/2,z,w,h,d,c,'paper',faces='fbrlt' if side else 'frlt')
        lx=x-d*.503 if side else x
        zz=z if side else z+d*.505
        label(side,lx,y+h/2,zz,w*.941,h*.941,pack+str(k%16))
    def bottle(side,x,y,z,r,h,k=0,c='918254',shape=0):
        X=x if not side else side*x
        turn=0.15 if not side else pi*.5*side
        if shape==0:prof=[(.91*r,0),(r,.018*h),(r,.24*h),(.96*r,.64*h),(.64*r,.77*h),(.48*r,.88*h),(.49*r,h)]
        elif shape==1:prof=[(.81*r,0),(r,.056*h),(r,.18*h),(.91*r,.61*h),(.84*r,.79*h),(.85*r,.89*h),(.72*r,h)]
        elif shape==2:prof=[(.91*r,0),(1.04*r,.05*h),(r,.20*h),(.88*r,.51*h),(.68*r,.73*h),(.52*r,.93*h),(.47*r,h)]
        else:prof=[(.91*r,0),(r,.06*h),(r,.44*h),(.71*r,.58*h),(.36*r,.86*h),(.44*r,.94*h),(.44*r,h)]
        cap=['d5c9a7','74786b','baaa92','638271'][k%4]
        spun(X,y,z,prof,c,n=7 if h>.29 else 6,theta=turn,tex='solid',bands={2:('ffffff','pack'+str(k%16)),5:(cap,'solid')},top=cap,variation=.013)
        if shape==3:
            axis(side,x,y+h*.985,z,.093,.024,.054,cap,faces='fbrlt')
    def drawer(side,x,y,z,w,h,c,depth=.046):
        axis(side,x,y,z,w,h,depth,c,'timber' if not med else 'plate',faces='fbrlt')
        if side:
            axis(side,x-depth/2-.015,y+.044,z,w*.27,.018,.027,metal,faces='fbrl')
        else:axis(0,x,y+.044,z+depth/2+.016,w*.27,.018,.027,metal,faces='fbrl')
    def band_sign(side,x,y,z,w,h,idx,ground='dad5bc'):
        axis(side,x,y,z,w+.066,h+.050,.076,deep,'timber',faces='fbrlt')
        label(side,x-.041 if side else x,y,z if side else z+.041,w,h,'mark'+str(idx),'ffffff')
    def led(side,x,y,z,w):
        # Sell-side task light. Face is a baked near paint chip, not an alpha quad.
        axis(side,x,y,z,w,.032,.096,'6d796d' if med else '7f704f',faces='fbrlu')
        axis(side,x,y-.018,z,w-.027,.006,.067,'fff5d5',faces='u')
    def rail(side,x,y,z,w,title='label'):
        axis(side,x,y,z,w,.028,.027,'b5bcad' if med else '967653',faces='fbrlt')
    def goods_group(side,x,y,z,count,seed,spread=.126):
        x_yz=x if side else z
        for ii in range(count):
            t=(ii-(count-1)*.5)*spread
            i=(seed+ii//2)%16
            X=x if side else x+t
            Z=z+t if side else z
            d=R.uniform(.064,.128)
            h=R.uniform(.147,.235)
            w=spread*R.uniform(.72,.963)
            carton(side,X,y,Z,w,h,d,i,pale)
    def bread(x,y,z,r,lean=0,seed=0):
        col=['e0afd0','d09b67','dab27f','d5ac78'][seed%4] if False else ['dea568','cf9457','e1ae72','cca061'][seed%4]
        spun(x,y,z,[(r*.89,0),(r,.031),(.855*r,.051),(.54*r,.045),(.25*r,.025)],
             col,n=10 if r>=.14 else 8,theta=R.uniform(-pi,pi),tex='bread',variation=.047,tilt=lean)
    def fruit(x,y,z,r,i,tilt=0):
        co=['ffe6dc','f6e3b3','e8e5a3','f2c7aa'][i%4]
        shape=[
            [(.40,-.72),(.856,-.37),(1.04,.13),(.89,.57),(.47,.75),(.18,.67)],
            [(.46,-.76),(.90,-.32),(1.02,.08),(.91,.50),(.55,.77),(.21,.84)],
            [(.42,-.77),(.90,-.21),(1.04,.21),(.84,.60),(.31,.84),(.12,.80)],
            [(.40,-.81),(.89,-.36),(.98,.126),(.88,.54),(.52,.74),(.21,.81)],
        ][i%4]
        shape=[shape[0],shape[1],shape[2],shape[3],shape[-1]]
        spun(x,y,z,[(a*r,h*r) for a,h in shape],co,n=7 if r>.079 else 6,theta=R.uniform(0,6.28),tex='produce'+str(i%4),
             variation=R.uniform(.024,.075),tilt=tilt)
    def bag(side,x,y,z,r,h,k,grain=False,tilt=0):
        xx=side*x if side else x
        basket=[(.81*r,0),(.96*r,.085*h),(r,.49*h),(.94*r,.79*h),(.997*r,.917*h),(.896*r,.973*h)]
        closed=[(.68*r,0),(.93*r,.08*h),(r,.45*h),(.84*r,.77*h),(.35*r,.93*h),(r*.42,h)]
        col='c6a47c' if not med else 'd3d1bb'
        spun(xx,y,z,basket if grain else closed,col,n=7,theta=0.,tex='sack',tilt=tilt,variation=.052,cap=not grain)
        if grain:
            spun(xx,y+.91*h,z,[(r*.878,0),(r*.857,h*.025),(r*.61,h*.047),(r*.22,h*.063)],['bc8e4c','c0ad74','b68652'][k%3],n=8,theta=-.08,tex='kernels',variation=.035)
        else:
            lx=x-r*.948 if side else x
            zz=z if side else z+r*.827
            label(side,lx,y+h*.451,zz,r*1.27,h*.394,'pack'+str(k%16),'e2ddc2')
    def crate(side,x,y,z,w,d,h=.111,col='926c4b'):
        axis(side,x,y+.027,z,w,.054,d,col,'wood',faces='fbrlt')
        off=w*.46
        for sign in (-1,1):
            delta=sign*off
            xx=x if side else x+delta
            zz=z+delta if side else z
            axis(side,xx,y+h/2,z+delta if side else z,.027,h,d,'94633e','wood',faces='fbrlt')
        for b in (0,1):
            dr=(b-.5)*(d-.028)*(1 if side<0 else 1)
            xx=x+dr if side else x
            zz=z+dr if not side else z
            axis(side,xx,y+h*.60,zz,w,h*.84,.033,col,'wicker' if not med else 'plaster',faces='fbrlt')
    def rear_posts(x1,x2,z,y_top,cols,s):
        for i in range(cols+1):
            x=x1+(x2-x1)*i/cols
            box(x,y_top/2,z,.053,y_top,.444,s,'timber',faces='fbrlt')
    def cupboard_rear(x,w,y0=.05,y1=2.365):
        y=(y0+y1)/2
        base=('dddfd0' if med else '795538')
        box(x,y,-2.596,w,y1-y0,.076,base,'plate' if med else 'timber',faces='f')
        box(x,.134,-2.390,w,.23,.424,deep,'timber',faces='fbrlt')
        box(x,2.390,-2.390,w,.110,.430,ink,'plate' if med else 'timber',faces='fbrltu')
    def pantry_unit(x,w,y,c,kind):
        z=-2.43
        cupboard_rear(x,w,.09,2.27)
        for hh in [.57,1.012,1.445,1.89,2.277]:
            box(x,hh,z,w,.043,.432,c,'wood' if not med else 'plate',faces='fbrltu')
            rail(0,x,hh,-2.204,w)
        rear_posts(x-w/2,x+w/2,z,2.39,3,ink)
        for j in range(3):
            X=x-w*.333+j*w*.333
            drawer(0,X,.224,-2.194,w*.310,.234,ink)
            for i,h0 in enumerate([.596,1.037,1.471,1.915]):
                if (i+3*j+kind)%6==4:continue
                if (i+j)%3==1:
                    for ii in range(2):
                        r=R.uniform(.060,.084); x0=X+(ii-.5)*.23
                        bottle(0,x0,h0,z+.093,r,R.uniform(.24,.345),k=(i+ii*2+kind)%16,c=R.choice(['8c8055','59705b','795744','9e9365']),shape=(ii+kind)%4)
                elif (j+i+kind)%3==0:
                    for k in range(2):
                        r=.126 if not med else .087
                        if med:
                            x0=X+(k-.5)*.256
                            if (i+k)%3==0:
                                carton(0,x0,h0,z+.11,.205,.142,.144,i*3+j+k,'dadcd0')
                                carton(0,x0+.020,h0+.142,z+.12,.132,.084,.121,i*3+j+k+1,'dcdacc')
                            else:
                                bottle(0,x0,h0,z+.106,r*.719,.246+R.uniform(-.037,.055),i*3+j+k,
                                       c=['b4bdae','9fa79e','ddd2b9','aab199'][(i+j+k)%4],shape=2 if i%2 else 3)
                        else:
                            bag(0,X+(k-.5)*.295,h0,z+.109,r,.29+R.uniform(-.042,.050),i*3+j+k)

                else:
                    goods_group(0,X,h0,z+.119,3,(kind+i*5+j)%16,spread=.137)
    def table_base():
        if med:
            # Tapered staff enclosure with bone-white solid surface and contrasting lower kick plate.
            roundbox(0,.472,-1.231,4.13,.795,.583,.110,'c8cdc0')
            roundbox(0,.107,-1.227,4.20,.167,.653,.066,'5e7b74')
            roundbox(0,.627,-.928,4.066,.470,.064,.084,'72958a')
            roundbox(-.36,.655,-.890,3.22,.342,.021,.095,'aabdb0')
            for yy in (.512,.782):box(-.362,yy,-.875,2.965,.016,.013,'d1b58c',faces='f')
            box(1.68,.589,-.892,.271,.412,.031,'42665b','plate',faces='f')
            roundbox(0,1.002,-1.225,4.22,.687,.081,.074,'e0ddce',by_y=True)
            panel(-.418,.651,-.874,.583,.211,'mark3','8a9e8e',.014)
        else:
            # Material transition, even though the walk-through envelope is unchanged.
            # Old rustic section encloses the scale; a warmer serving case is set to the other side.
            box(-.406,.496,-1.22,3.364,.911,.585,'a47950','timber',faces='fbrlt')
            box(1.548,.505,-1.221,1.038,.938,.604,'765135','wood',faces='fbrlt')
            for j in range(5):
                x=-1.996+j*.439
                box(x,.494,-.915,.354,.615,.049,R.choice(['b18357','ad8356','a6794f','ba9064']),'timber',faces='fbrlt')
                box(x,.692,-.887,.251,.022,.014,'b68b58',faces='f')
            box(.921,.494,-.910,.681,.730,.071,'6f5039','wood',faces='fbrlt')
            for yy in [.310,.489,.671]:
                box(.932,yy,-.861,.49,.108,.015,'977044','wicker',faces='f')
            box(0,.109,-1.22,4.154,.162,.646,'705039','wood',faces='fbrlt')
            box(0,.933,-1.219,4.184,.041,.644,'96734f','wood',faces='fbrlt')
            roundbox(0,.993,-1.216,4.216,.681,.064,.056,'b6a182',by_y=True)
            panel(.255,.578,-.879,.746,.247,'mark3','9a7d5b',.024)
    def terminal(x,z,Y=1.031):
        roundbox(x,Y+.031,z,.368,.278,.065,.025,'414b45',by_y=True)
        pole((x,Y+.048,z),(x-.044,Y+.196,z-.021),.042,'565e56',8,r2=.031,cover=False)
        roundbox(x-.044,Y+.260,z-.042,.428,.282,.072,.025,'303e38')
        roundbox(x-.044,Y+.260,z+.003,.393,.249,.025,.022,'404944')
        for i in range(5):
            front(x-.046,Y+.290+i*.013,z+.018,.232,.003,'solid','24332c')
        b=x+.436
        roundbox(b,Y+.051,z+.083,.131,.203,.064,.019,'4a5d55',by_y=True)
        q([(b-.042,Y+.087,z+.154),(b+.042,Y+.087,z+.154),(b+.035,Y+.096,z+.030),(b-.035,Y+.096,z+.030)],'839686','plate')
        for i in range(8):
            xx=b+(i%3-1)*.024;zz=z+.071+(i//3)*.023
            box(xx,Y+.093,zz,.015,.009,.013,'b6bead' if i!=7 else '91af77',faces='t')
        box(b+.184,Y+.057,z-.036,.141,.106,.148,'5a6058',faces='fbrlt')
        q([(b+.137,Y+.112,z+.035),(b+.244,Y+.112,z+.035),(b+.240,Y+.116,z-.055),(b+.136,Y+.116,z-.054)],'f9f0d8','paper')
    if med:
        # Rear: tinted inner cabinets with two offset plain storage towers,
        # a protective clear cabinet and an illuminated medium bottle range.
        for x,w,t in [(-2.69,1.972,1),(-.659,1.991,0),(1.328,1.937,4)]:
            pantry_unit(x,w,0.,'acc0ae',t)
        # Clear cooler built from the same shallow survey. Doesn't intrude into aisle.
        x=3.01;z=-2.413
        box(x,1.30,z,1.32,2.119,.425,'96aba1','plate',faces='fbrlt')
        box(x,1.207,-2.182,1.205,1.713,.026,'ccded4','plate',faces='f')
        for i,hh in enumerate([.579,1.061,1.548]):
            box(x,hh,-2.133,1.183,.036,.182,'aac2b6',faces='fbru')
            for j in range(5):
                if (j+i)%4==3:continue
                bottle(0,x+(j-2)*.211,hh+.024,-2.074,.053+R.uniform(-.008,.012),.18+R.uniform(-.037,.052),j+i*4,c='c2b797' if j%2 else 'ab9b72',shape=(j+i)%4)
        front(x,1.205,-1.988,1.197,1.679,'solid',glass=True)
        for s in (-1,1):
            box(x+s*.629,1.221,-1.991,.043,1.814,.055,'55766c')
        box(x+.545,1.141,-1.955,.039,.428,.061,'9caea1',faces='frlt')
        for i in range(5):front(x,.340+i*.010,-1.995,.674,.003,'solid','7c9689')
        band_sign(0,.656,2.620,-2.472,1.46,.286,0)
        band_sign(0,-2.414,2.601,-2.561,1.85,.263,2)
        # Clinics R: optical glazed partition of cylinders, lotion boxes, sealed baskets,
        # stainless hinge catches, utility door. L: first-aid peg displays plus a distinct paper stand.
        for side in (-1.,1.):
            X=3.503; Z=-.19
            if side>0:
                box(side*3.714,1.231,Z,.134,2.281,3.608,'c8cec1','plate',faces='l')
                for yy in [.278,.680,1.082,1.484,1.887,2.294]:
                    axis(side,X,yy,Z,3.607,.041,.584,'c4ccb8','plate',faces='fbrltu')
                for j in range(4):
                    z0=-1.991+j*1.196
                    axis(side,3.213,1.291,z0,.048,2.041,.058,'799789','plate',faces='fbrlt')
                    if j==3:continue
                    for h0 in [.354,.747,1.15,1.552,1.953]:
                        for k in range(3):
                            if (k+j+round(h0*3.9))%6==0:continue
                            z=z0+.234+k*.275
                            if (k+j)%3==1:
                                carton(side,3.380,h0,z,.178,.225,.19,(j+k+round(h0*9))%16,'dcd9be')
                            else:
                                bottle(side,3.427,h0,z,R.uniform(.054,.080),R.uniform(.179,.279),(j+k+int(h0*7))%16,
                                       c=R.choice(['7b7f61','a68c66','809a83','a8a894','788a82']),shape=(j+k+1)%4)
                    lateral(side,1.286,z0+.592,3.192,1.126,1.860,'solid',glass=True)
                    for y in [1.00,1.48]:
                        axis(side,3.180,y,z0+.611,.039,.053,.047,metal,faces='fbrlt')
                    pole((3.162,1.00,z0+.611),(3.162,1.48,z0+.611),.018,'b5b8a2',6,cover=False)
                band_sign(side,3.311,2.632,Z,1.87,.249,1)
            else:
                axis(side,X,1.350,Z,3.615,2.061,.570,'d5dacc','plate',faces='fbrlt')
                for col in range(4):
                    z0=-1.558+col*.92
                    lateral(side,1.590,z0,3.195,.879,1.530,'peg','e2e8d9')
                    for q0 in [.931,1.479,2.090]:
                        axis(side,3.183,q0,z0,.879,.043,.086,'789587',faces='fbrlt')
                    for rr in range(2):
                        for j in range(3):
                            if (j+col+rr)%6==0:continue
                            Y=1.275+rr*.565+R.uniform(-.085,.063)
                            z=z0+(j-1)*.205
                            pole((-3.196,Y+.204,z),(-3.128,Y+.203,z),.010,'5c7061',5,cover=False)
                            h=.214 if (j+col)%3 else .323
                            carton(side,3.154,Y-.033,z,.135+R.uniform(.01,.051),h,.043,(rr*3+j+col*5))
                    drawer(side,3.182,.484,z0,.872,.187,'b6c5b7')
                axis(side,X,.221,Z,3.615,.367,.563,'5b8171','plate',faces='fbrlt')
                band_sign(side,3.328,2.603,Z,1.77,.263,2)
        table_base()
        terminal(1.269,-1.208)
        for i in range(4):
            x=-1.57+i*.284
            if i%2:
                bottle(0,x,1.043,-1.226,.060,.221+i*.013,8+i,c='bac499',shape=3)
            else:
                carton(0,x,1.043,-1.236,.207,.248,i*.015+.086,3+i,'d0cdb8')
        for k in range(2):
            box(-.144+k*.128,1.075,-1.003,.089,.013,.188,'eee6d3','paper',faces='ft')
        # Thin and real register divider, clear on the route side. Counter collider unchanged.
        box(.424,1.188,-1.490,.056,.319,.045,'a2b6a5',faces='fbrlt')
        front(.705,1.223,-1.487,.525,.332,'solid',glass=True)
        for i in [-1.,1.]:
            box(.705+i*.268,1.223,-1.488,.024,.338,.021,'a6b9ac',faces='fbrlt')
        for xx,zz in [(-2.59,-.85),(0.,-1.36),(2.55,-.64),(-1.85,1.38),(1.89,1.41)]:
            led(0,xx,3.126,zz,1.324)
        for s in (-1,1):
            led(s,3.228,2.268,-.162,3.291)
    else:
        # Market-stage stocks have an authentic priority order: pantry left;
        # oven/bread and working roll shelves right; produce in low display.
        pantry_unit(-2.624,2.318,0.,'b78c59',0)
        pantry_unit(-.414,1.988,0.,'af8453',4)
        cupboard_rear(2.022,3.411,.09,2.27)
        # Old dark floor-standing bake-case (nonfunctional); local bread handled in trays.
        X=2.54
        box(X,1.238,-2.374,1.675,2.087,.425,'514d40','steel',faces='fbrlt')
        roundbox(X,1.351,-2.144,1.512,1.583,.092,.111,'5a5140')
        roundbox(X,1.386,-2.084,1.405,1.408,.043,.093,'3f4034')
        for jj in range(3):
            yy=.915+jj*.402
            host_label='solid' if jj!=1 else 'bakes'
            front(X,yy,-2.057,1.293,.347,host_label,'545b4e')
            if jj==2:
                # Fix plate aspect and preserve legibility at a first-person aisle distance.
                panel(X,yy+.019,-2.017,.751,.186,'mark4','947950',.019)
            elif jj==1:
                for i in range(4):
                    x=X+(i-1.5)*.231
                    z=-2.015
                    pole((x,yy-.029,z-.035),(x,yy-.029,z+.006),.037,'988c70',8)
                    pole((x,yy-.030,z+.007),(x,yy-.030,z+.010),.018,'424d42',6)

            box(X,yy-.144,-2.038,1.294,.021,.065,'634e36',faces='ft')
            box(X,yy+.148,-2.039,.654,.027,.056,'987a4b',faces='fbrlt')
        for j in range(4):front(X+(j-1.5)*.290,.492,-2.052,.183,.054,'solid','b68954')
        for j in range(2):
            Z=-2.219
            y=.552+j*.661
            box(1.02,y,Z,.884,.109,.411,'966e41','wood',faces='fbrlt')
            for i in range(3):bread(.768+i*.22,y+.135,Z+.088,.107+R.uniform(0,.019),-.182,i)
        band_sign(0,-1.405,2.617,-2.459,2.243,.267,0)
        band_sign(0,2.439,2.596,-2.437,1.726,.271,1)
        # Market side 1: low tilted produce baskets, pinned label rails,
        # paper sacks below and loaf stands at the useful reach height.
        side=1
        box(3.692,1.218,-.204,.161,2.363,3.604,'86694c','timber',faces='lft')
        for yy in (.291,.777,1.297,1.815,2.278):
            axis(side,3.504,yy,-.19,3.605,.052,.537,'ab8054','wood',faces='fbrltu')
        for j in range(4):
            Z=-1.689+j*.978
            axis(side,3.27,1.269,Z-.445,.051,2.27,.103,'5f4832','timber',faces='fbrlt')
            for i in (0,1):
                z=Z+(i-.5)*.304
                bag(side,3.472,.327,z,.114+.02*i,.315+R.uniform(-.028,.078),i+j*4,grain=(j+i)%3==1,tilt=(-.11 if i%2 else .07))
            if j==2:
                for i in range(3):
                    bottle(side,3.408,1.34,Z+(i-1)*.18,.058+.006*i,.294+R.uniform(-.033,.063),3+i,c='71815e',shape=i%3)
            else:
                crate(side,3.52,1.323,Z,.742,.350,.071,col='a88152')
                for i in range(3):
                    lean=R.uniform(.53,1.03)
                    bread(3.471,1.469+R.uniform(-.025,.029),Z+(i-1)*.223,.121+R.uniform(0,.039),lean,(i+j))
            if j!=0:
                crate(side,3.503,.826,Z,.767,.367,.092,col='997549')
                for i in range(5):
                    X=3.411+.159*(i%2)
                    k=(i//2)
                    fruit(X,.967+R.uniform(-.015,.018),Z+(k-1)*.183,.067+R.uniform(.0,.017),(i+j)%4)
            else:
                for i in range(2):
                    bag(side,3.469,.831,Z+(i-.5)*.323,.128,.316,3+i,grain=(i==1),tilt=.082)
            if j%2:
                for i in range(3):bottle(side,3.417,1.853,Z+(i-1)*.186,.059,.251+R.uniform(0,.074),i+j+1,c='917343',shape=i%3)
            else:
                goods_group(side,3.413,1.850,Z,3,j+4,.159)
            if j in (0,3):
                for i in range(2):bag(side,3.474,2.315,Z+(i-.5)*.277,.098,.237,i+j+2)
        band_sign(side,3.341,2.640,-.188,1.84,.276,1)
        # Pantry side opposite the bakery. Open bulk drawers with separately shaped produce.
        side=-1
        axis(side,3.711,1.232,-.187,3.623,2.29,.084,'9a7451','timber',faces='r')
        for dz in [-1.966,1.606]:
            axis(side,3.506,1.251,dz,.073,2.287,.541,'876448','timber',faces='fbrlt')
        for yy in [.257,.449,1.016,1.517,2.011,2.376]:
            axis(side,3.493,yy,-.17,3.614,.043,.544,'a47f59','wood',faces='fbrltu')
        for a in range(3):
            z=-1.364+a*1.175
            for yy in [.678,1.235,1.729,2.237]:
                axis(side,3.234,yy,z,.079,.488,.103,'847056','timber',faces='fbrlt')
            drawer(side,3.222,.337,z,1.103,.158,'a77e4f')
            for i in range(3):
                zz=z+(i-1)*.315
                if a==2:
                    bag(side,3.474,.474,zz,.132,.313,i+2,grain=True)
                else:
                    crate(side,3.492,.499,zz,.302,.365,.098,col='a88053')
                    for j in range(3):
                        fruit(-3.388-j*.074,.63+R.uniform(-.021,.012),zz+R.uniform(-.082,.083),.074+R.uniform(-.016,.010),(a+i)%4)
                if (a+i)%3==1:goods_group(side,3.396,1.075,zz,2,i+a,.110)
                else:bottle(side,3.426,1.069,zz,.076+(i%2)*.009,.301+R.uniform(-.065,.068),i+a,c=R.choice(['697446','9a753e','768063']),shape=(a+i)%4)
            if a==1:
                for j in range(3):carton(side,3.402,1.551,z+(j-1)*.343,.262,.133,.214,j*3,'b79f70')
            else:
                for j in range(4):bottle(side,3.412,1.568,z+(j-1.5)*.217,.061,.277+R.uniform(-.046,.056),j+a*3,c='99724a',shape=j%4)
            for j in range(3):bag(side,3.463,2.039,z+(j-1)*.271,.101,.245+R.uniform(-.034,.054),j+a*2)
        band_sign(side,3.331,2.647,-.182,1.92,.272,2)
        table_base()
        terminal(-.949,-1.224)
        # A real shallow produce scale pan and basket, distinct from the checkout.
        roundbox(-1.707,1.071,-1.211,.405,.314,.071,.032,'758478',by_y=True)
        pole((-1.708,1.082,-1.202),(-1.708,1.216,-1.202),.059,'889285',7,r2=.079,cover=False)
        roundbox(-1.706,1.219,-1.204,.443,.322,.055,.045,'aaa391',by_y=True)
        for k in range(3):fruit(-1.814+k*.102,1.291,-1.195+R.uniform(-.047,.046),.058,k,tilt=.18)
        crate(0,.990,1.026,-1.209,1.577,.408,.111,'a17b4d')
        for i in range(4):
            x=.447+i*.347
            for j in range(2 if i%2 else 1):
                bread(x,1.177+j*.034+R.uniform(-.012,.013),-1.205+R.uniform(-.036,.038),.153+R.uniform(-.009,.020),R.uniform(-.10,.15),i+j)
        # Aged shallow forged hoods; lights localized and blade-shaped.
        for x,z in [(-2.420,-1.459),(0.,-1.249),(2.392,-1.528),(-1.616,1.114),(1.653,1.280)]:
            for zz in [-.103,.103]:pole((x,3.18,z+zz),(x,2.877,z+zz),.017,'766a5a',5,cover=False)
            roundbox(x,2.861,z,1.270,.367,.102,.064,'5b5a4a',by_y=True)
            box(x,2.806,z,1.139,.021,.251,'fae7bc',faces='u')
    # Customer displays facing the front only; proportions underneath align with stock collision.
    # This section has dedicated SKU geometry above the base, rather than printed stock behind pane.
    for s in (-1.,1.):
        x=s*2.39
        box(x,.442,2.263,2.081,.833,.690,'b5c4b5' if med else '987453','plate' if med else 'wood',faces='fbrlt')
        box(x,.856,2.262,2.105,.052,.709,'808f83' if med else '866447','timber',faces='fbrlt')
        if med:
            for j in range(3):
                X=x+(j-1)*.623
                if j%2:
                    for k in range(2):carton(0,X+(k-.5)*.204,.886,2.471,.162,.257+R.uniform(-.027,.063),.135,2+j+k,'d6d7c5')
                else:
                    for k in range(3):bottle(0,X+(k-1)*.155,.882,2.466,.059,.250+R.uniform(-.052,.072),k+j+round(s),c=R.choice(['92a990','b9a281','838a7b']),shape=(j+k)%4)
            box(x,1.203,2.281,2.047,.039,.328,'afbdb0',faces='fbrlt')
            for j in range(2):
                X=x+(j-.5)*.721
                goods_group(0,X,1.231,2.349,3,j*6+round(s),.155)
        else:
            for j in range(3):
                X=x+(j-1)*.646
                k=(j+2+round(s))%4
                if j==1 and s<0:
                    for m in range(3):bread(X+(m-1)*.138,1.005+R.uniform(-.018,.021),2.454,.103,.3,m)
                else:
                    crate(0,X,.89,2.468,.553,.369,.094,'a07851')
                    for m in range(7):
                        fruit(X+(m%3-1)*.149+R.uniform(-.022,.020),1.015+(.038 if m>4 else .001),
                              2.374+(m//3%2)*.153+R.uniform(-.016,.010),
                              .070+R.uniform(-.008,.018),(k+m//4)%4)
            for j in range(3):box(x+(j-1.)*.642,1.035,2.679,.23,.068,.018,'cbbd96','paper',faces='f')

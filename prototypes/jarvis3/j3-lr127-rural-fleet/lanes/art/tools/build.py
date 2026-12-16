"""Author and generate all eight original OROM LR-127 art profiles, without assets input."""
from __future__ import annotations
import argparse, hashlib, json, math
from pathlib import Path
from mesh import Part, add, lerp, rgba, scale, vecmix, write_gltf
from profiles import CARS, PALETTE

ROOT=Path(__file__).resolve().parents[1]
WHITE=rgba("#ffffff")
PANEL=rgba("#f1f0ec")
TOP=rgba("#f8f7f2")
RUBBER=rgba("#26262a")
GRILLE=rgba("#262a2c")
CHROME=rgba("#a0a1a0")
LAMP=rgba("#dbd7b7")
AMBER=rgba("#b87931")
RED=rgba("#ab3634")
REVERSE=rgba("#c2c3ba")
SOFT=rgba("#4a4948")
DEEP=rgba("#322e2c")
WARM=rgba("#817168")
BLUE_GLASS=rgba("#4d6a70",.53)
FAR_GLASS=rgba("#465f65")
RIM=rgba("#a5a7a8")
HUB=rgba("#6b6d6e")

def sat(x): return max(0.,min(1.,x))
def smooth(a,b,t):
    n=sat((t-a)/(b-a)); return n*n*(3-2*n)
def interp(t,vals):
    at=sat(t)*(len(vals)-1)
    i=min(int(at),len(vals)-2)
    return lerp(vals[i],vals[i+1],at-i)
def round_vec(v): return [round(x,6) for x in v]
def coordinates(p):
    zf=-p.wb/2-p.front
    return zf,zf+p.length
def W(p,t): return p.width*.5*interp(t,p.width_run)
def Y(p,t):
    return p.belt-p.nose_drop*(1-smooth(0,.24,t))-p.tail_drop*smooth(.79,1,t)+.023*math.sin(math.pi*t)
def sill(p,t):
    return p.rocker+(.062 if p.kind in ("suv","short_4x4") else .036)*(1-smooth(0,.15,t)+smooth(.83,1,t))
def arches(p,t):
    zf,_=coordinates(p); z=zf+p.length*t
    d=min(abs(z+p.wb/2),abs(z-p.wb/2))
    a=p.radius+(.050 if p.kind in ("suv","short_4x4") else .042)
    if d<=a: return max(sill(p,t),p.radius+math.sqrt(max(0.,a*a-d*d)))
    return lerp(p.radius,sill(p,t),smooth(a,a+.031,d)) if d<a+.031 else sill(p,t)

def stations(p,near):
    zf,_=coordinates(p)
    rows={i/(18 if near else 10) for i in range((18 if near else 10)+1)}
    rows.update(p.cabin)
    a=p.radius+(.050 if p.kind in ("suv","short_4x4") else .042)
    for axle in (-p.wb/2,p.wb/2):
        ext=(0,.25,.5,.69,.84,.94,.985,1,1.041,1.08) if near else (0,.50,.79,.94,1,1.08)
        for f in ext:
            for sign in (-1,1): rows.add(sat((axle+sign*a*f-zf)/p.length))
    return sorted(set(round(x,7) for x in rows))

def body_side(p,t,sgn,z,band):
    bottom,top=arches(p,t),Y(p,t)
    bulge=.912+.092*math.sin(math.pi*.75*band)
    return (sgn*W(p,t)*bulge,lerp(bottom,top,band),z)

def top_p(p,t,side,u):
    zf,_=coordinates(p)
    x=W(p,t)*.978*side*u
    y=Y(p,t)+(.013 if p.kind in ("classic_sedan","short_4x4") else .031)*(1-u*u)
    return (x,y,zf+t*p.length)

def side_point(p,t,u,side):
    zf,_=coordinates(p); a,b,c,d=p.cabin
    if t<=b: h=lerp(0.,1.,sat((t-a)/(b-a)))
    elif t>=c: h=lerp(1.,0.,sat((t-c)/(d-c)))
    else: h=1.
    # h determines top edge; u=0 floor rail and u=1 top edge at this station.
    x=W(p,t)*lerp(.964, p.roof_width, h*u)
    roof=lerp(Y(p,t),p.height-.024-((t-(b+c)/2.)/(c-b))**2*.008,h)
    return (side*x,lerp(Y(p,t)+.013,roof,u),zf+t*p.length)

def paintband(a,b,x,y,z,sign,part,tint):
    # Triangle-free cap on an end plate.
    part.quad((x-a/2,y-b/2,z),(x+a/2,y-b/2,z),(x+a/2,y+b/2,z),(x-a/2,y+b/2,z),tint,(0,0,sign))

def roof(p,paint,trim,glass,near):
    a,b,c,d=p.cabin
    zf,_=coordinates(p)
    # Roof follows a low rounded crown, keeping global scale.
    rows=[b,lerp(b,c,.21),lerp(b,c,.52),lerp(b,c,.79),c] if near else [b,(b+c)*.5,c]
    rails=[-1.,-.72,0,.72,1.] if near else [-1.,0.,1.]
    def rpoint(t,u):
        x=W(p,t)*p.roof_width*u
        y=p.height-.014-.026*abs(u)**3-.016*abs((t-(b+c)/2.)/(c-b))
        return x,y,zf+p.length*t
    for t0,t1 in zip(rows,rows[1:]):
        for u0,u1 in zip(rails,rails[1:]):
            paint.quad(rpoint(t0,u0),rpoint(t0,u1),rpoint(t1,u1),rpoint(t1,u0),TOP,(0,1,0))
    # Tilted windshield and rear glass. Dark gasket around their perimeter.
    gp=glass if near else trim; color=BLUE_GLASS if near else FAR_GLASS
    for is_front in (True,False):
        low=a if is_front else d; top=b if is_front else c
        l=(top_p(p,low,-1,.962),top_p(p,low,1,.962))
        r=(rpoint(top,-.98),rpoint(top,.98))
        direction=(0,.43,-1 if is_front else 1)
        corners=[l[0],l[1],r[1],r[0]]
        mi=scale(add(add(corners[0],corners[1]),add(corners[2],corners[3])),.25)
        rim=[vecmix(q,mi,.038) for q in corners]
        for j in range(4):
            trim.quad(corners[j],corners[(j+1)%4],rim[(j+1)%4],rim[j],GRILLE,direction)
        if near:
            gp.poly(rim,color,direction)
        else:
            gp.poly(rim,FAR_GLASS,direction)
    # A/B/C pillars and glazing separated across side panel stations.
    ap=lerp(a,b,.39)
    cp=lerp(c,d,.40 if p.kind in ("short_4x4","suv","hatchback") else .51)
    split=lerp(b,c,.37 if p.kind=="short_4x4" else .41)
    rows=[a,ap,split-.014,split+.014,cp,d] if near else [a,ap,split-.018,split+.018,cp,d]
    for side in (-1,1):
        for j,(lo,hi) in enumerate(zip(rows,rows[1:])):
            # Include roof-break stations to avoid a chord cutting through the frame.
            ss=sorted([lo,hi]+[t for t in (b,c) if lo<t<hi])
            for t0,t1 in zip(ss,ss[1:]):
                b0,b1=(side_point(p,t,0.,side) for t in (t0,t1))
                h0,h1=(side_point(p,t,1.,side) for t in (t0,t1))
                if j in (0,2,4):
                    paint.quad(b0,b1,h1,h0,PANEL,(side,0,0))
                else:
                    gp.quad(b0,b1,h1,h0,color,(side,0,0))
                if near:
                    u0,u1=(vecmix(i,k,.063) for i,k in ((b0,h0),(b1,h1)))
                    trim.quad(b0,b1,u1,u0,GRILLE,(side,.10,0))
        if p.kind=="suv" and near:
            for t in (.458,.718):
                trim.box((side*p.width*.307,p.height-.015,zf+p.length*t),(.065,.05,.073),RUBBER)
            trim.box((side*p.width*.307,p.height+.006,zf+p.length*.59),(.04,.038,1.44),GRILLE)
        if near:
            t=ap+.014
            a0=side_point(p,t,.23,side); mx=a0[0]+side*.064
            trim.box((mx,a0[1]+.019,a0[2]),(.134,.075,.158),GRILLE)
            trim.box((mx,a0[1]+.016,a0[2]+.080),(.102,.055,.007),FAR_GLASS)

def faces(p,paint,trim,near):
    zf,zr=coordinates(p)
    f=p.face
    def fascia(t,sgn):
        z=(zf if t==0 else zr)+sgn*.006
        width=W(p,t)*2*.975
        bottom=sill(p,t);top=Y(p,t)
        x=width/2.
        ys=(bottom+.15*(top-bottom),top-.03)
        paint.quad((-x,ys[0],z),(x,ys[0],z),(x,ys[1],z),(-x,ys[1],z),PANEL,(0,0,sgn))
        chrome=f in ("vaz06","vaz07")
        paintband(width*.99,.087,0,bottom+.10,z+sgn*.014,sgn,trim,CHROME if chrome else GRILLE)
        return z,width,top,bottom
    z,width,top,bottom=fascia(0,-1)
    z-=.017
    ly=top-.084
    fac=dict(astra=(.109,.22,1),sclass=(.139,.31,4),niva=(.148,.303,3),prado=(.237,.34,6),
             vaz07=(.164,.37,5),vaz06=(.099,.36,4),vaz10=(.099,.22,2),nexia=(.091,.25,2))
    gh,gw,slats=fac[f]
    paintband(width*gw,gh,0,ly-.016,z,-1,trim,GRILLE)
    if near:
        if f=="prado":
            for j in range(slats):
                paintband(.014,gh*.85,(j-(slats-1)/2)*width*gw/(slats+1),ly-.016,z-.006,-1,trim,CHROME)
        else:
            for j in range(slats):
                paintband(width*gw*.92,.011,0,ly-.016+(j-(slats-1)/2)*gh/(slats+1),z-.006,-1,trim,
                          CHROME if f in ("vaz06","vaz07","sclass","astra") else SOFT)
    for side in (-1,1):
        x=side*width*.347
        n=14 if near else 8
        if f=="vaz06":
            for k in (-1.,1.):
                trim.oval((x+k*.067,ly,z-.009),.058,.058,n,LAMP)
        elif f=="niva":
            paintband(width*.23,.16,x,ly,z,-1,trim,GRILLE)
            trim.oval((x,ly,z-.011),.082,.075,n,LAMP)
            paintband(.086,.037,x,ly-.106,z-.005,-1,trim,AMBER)
        elif f=="sclass":
            trim.oval((x-side*.058,ly-.019,z),.063,.048,n,LAMP)
            trim.oval((x+side*.052,ly+.012,z),.083,.061,n,LAMP)
        elif f in ("vaz07","nexia"):
            paintband(width*(.205 if f=="vaz07" else .217),.115 if f=="vaz07" else .085,x,ly,z,-1,trim,LAMP)
            if near:
                paintband(.038,.08,x+side*width*.10,ly,z-.005,-1,trim,AMBER)
        else:
            span=width*(.175 if f=="prado" else .224)
            off=top-ly
            h=.143 if f=="prado" else .090
            pts=[(x-side*span*.61,ly-h*.24,z),(x+side*span*.54,ly-h*.55,z),
                 (x+side*span*.44,ly+h*.59,z),(x-side*span*.45,ly+h*.26,z)]
            trim.poly(pts,LAMP,(0,0,-1))
            if near:
                paintband(.062,.036,x+side*.030,ly+.017,z-.008,-1,trim,AMBER)
    if near:
        paintband(width*.27,.062,0,bottom+.045,z-.007,-1,trim,DEEP)
        paintband(.27,.078,0,bottom+.175,z-.006,-1,trim,SOFT)
    rz,wrt,rt,rb=fascia(1,1)
    rz+=.017
    for side in (-1,1):
        x=side*wrt*.355
        tall=p.kind in ("suv","short_4x4")
        h=.248 if tall else .10
        y=rt-.108 if tall else rt-.078
        span=wrt*(.087 if tall else .20)
        paintband(span,h,x,y,rz,1,trim,RED)
        if near:
            paintband(span*.8,.028,x,y-.017,rz+.006,1,trim,AMBER)
            paintband(span*.7,.016,x,y+.023,rz+.007,1,trim,REVERSE)
    if near:
        paintband(.29,.078,0,rb+.18,rz+.003,1,trim,SOFT)
    if f=="prado":
        # Plain tailgate wheel cover, no manufacturer emblem or spare internals.
        n=18 if near else 12
        yc=rt-.124
        for (za,ra),(zb,rb_) in zip([(zr+.016,.328),(zr+.052,.356),(zr+.111,.343)],
                                 [(zr+.052,.356),(zr+.111,.343),(zr+.135,.302)]):
            def circle(z,r,j):
                theta=j*math.tau/n
                return (r*math.cos(theta),yc+r*math.sin(theta),z)
            for j in range(n):
                normal=(math.cos(j*math.tau/n),math.sin(j*math.tau/n),.3)
                trim.quad(circle(za,ra,j),circle(za,ra,j+1),circle(zb,rb_,j+1),circle(zb,rb_,j),RUBBER,normal)
        paint.oval((0,yc,zr+.135),.302,.302,n,PANEL,1)

def shell(p,near):
    zf,_=coordinates(p)
    g,t,k=Part(),Part(),Part()
    rows=stations(p,near)
    ribs=[0.,.30,.66,1.] if near else [0.,.62,1.]
    a,b,c,d=p.cabin
    for ta,tb in zip(rows,rows[1:]):
        za=zf+ta*p.length;zb=zf+tb*p.length
        for side in (-1,1):
            for j,(u0,u1) in enumerate(zip(ribs,ribs[1:])):
                g.quad(body_side(p,ta,side,za,u0),body_side(p,tb,side,zb,u0),
                       body_side(p,tb,side,zb,u1),body_side(p,ta,side,za,u1),
                       PANEL if j==0 else TOP if j==len(ribs)-2 else WHITE,(side,0,0))
            if arches(p,ta)>sill(p,ta)+.005 or arches(p,tb)>sill(p,tb)+.005:
                a0=body_side(p,ta,side,za,0.);b0=body_side(p,tb,side,zb,0.)
                a1=(a0[0]-side*.050,a0[1]-.021,a0[2]);b1=(b0[0]-side*.050,b0[1]-.021,b0[2])
                t.quad(a0,b0,b1,a1,RUBBER,(side,-.6,0))
        if tb<=a+.000001 or ta>=d-.000001:
            bands=[-1,-.73,0,.73,1] if near else [-1,0,1]
            for lo,hi in zip(bands,bands[1:]):
                g.quad(top_p(p,ta,-1,-lo),top_p(p,ta,1,hi),top_p(p,tb,1,hi),top_p(p,tb,-1,-lo),
                       TOP,(0,1,0))
    # Main rocker strip and translucent glass/paint layers.
    roof(p,g,t,k,near)
    faces(p,g,t,near)
    if near:
        for side in (-1,1):
            for idx,cut in enumerate((a+.075, a+.29, d-.122) if p.doors==4 else (a+.092,d-.198)):
                z=zf+cut*p.length
                for uc,vc in zip((.36,.58,.78),(.58,.78,.988)):
                    def x0(pos,u):
                        x,y,_=body_side(p,cut+pos,side,z+pos*p.length,u)
                        return (x+side*.0035,y,z+pos*p.length)
                    t.quad(x0(-.0012,uc),x0(.0012,uc),x0(.0012,vc),x0(-.0012,vc),SOFT,(side,0,0))
                if idx:
                    x,y,z0=body_side(p,cut-.043,side,z-.043*p.length,.84)
                    t.box((x+side*.008,y,z0),(.016,.017,.101),CHROME if p.face in ("sclass","vaz06","vaz07") else GRILLE)
    return {"Paint":g,"ExteriorTrim":t,"Glass":k}

def wheel(p,near):
    m=Part()
    r=p.radius
    n=24 if near else 12
    half=p.tire*.5
    bands=[(-half,r*.78),(-half,r*.865),(-half*.89,r*.975),(-half*.61,r), (half*.61,r),
           (half*.89,r*.975),(half,r*.865),(half,r*.78)]
    def pt(x,r,j):
        a=j*math.tau/n
        return (x,r*math.cos(a),r*math.sin(a))
    for i,((x0,r0),(x1,r1)) in enumerate(zip(bands,bands[1:])):
        for j in range(n):
            cr=(0.,math.cos(j*math.tau/n),math.sin(j*math.tau/n))
            col=rgba("#303033") if i==3 and near and j%3==0 else RUBBER
            m.quad(pt(x0,r0,j),pt(x0,r0,j+1),pt(x1,r1,j+1),pt(x1,r1,j),col,cr)
    for side in (-1,1):
        x=side*half*.963
        for j in range(n):
            m.tri((x,0,0),pt(x,r*.782,j),pt(x,r*.782,j+1),SOFT,(side,0,0))
            m.quad(pt(x+side*.001,r*.75,j),pt(x+side*.001,r*.75,j+1),pt(x+side*.001,r*.66,j+1),
                   pt(x+side*.001,r*.66,j),RIM,(side,0,0))
        nspokes=6 if p.face=="prado" else 5 if p.face in ("sclass","astra","vaz10") else 4
        if near:
            for j in range(nspokes):
                a=j*math.tau/nspokes
                def s(radius,angle):
                    return (x+side*.005,r*radius*math.cos(angle),r*radius*math.sin(angle))
                m.quad(s(.21,a-.22),s(.70,a-.092),s(.70,a+.092),s(.21,a+.22),RIM,(side,0,0))
        for j in range(n):
            m.tri((x+side*.007,0,0),pt(x+side*.007,r*.28,j),pt(x+side*.007,r*.28,j+1),HUB,(side,0,0))
    return {"Wheel":m}

def torus_z(m,pos,r,w,tint,n=12):
    for i in range(n):
        def q(j,d):
            a=j*math.tau/n
            return pos[0]+d*math.cos(a),pos[1]+d*math.sin(a),pos[2]
        m.quad(q(i,r),q(i+1,r),q(i+1,r-w),q(i,r-w),tint,(0,0,1))

def cabin(p):
    m=Part();zf,_=coordinates(p)
    a,b,c,d=p.cabin; wheel=-p.width*.235
    z0=zf+p.length*(a+.026); z1=zf+p.length*(d-.032)
    floor=p.rocker+(.115 if p.kind in ("suv","short_4x4") else .084)
    first=zf+p.length*lerp(b,c,.20)
    second=zf+p.length*lerp(b,c,.72)
    cushion=floor+.147
    seat_width=p.width*.260 if p.kind=="suv" else p.width*.254
    seat_depth=.408 if p.kind=="suv" else .372
    m.box((0,floor-.02,(z0+z1)/2),(p.width*.806,.037,z1-z0),DEEP)
    m.box((0,floor+.022,(z0+z1)/2),(p.width*.15,.15,(z1-z0)*.54),SOFT)
    for sign in (-1,1):
        x=sign*p.width*.238
        m.box((x,cushion-.045,first),(seat_width,.088,seat_depth),WARM)
        m.box((x,cushion+.209,first+.147),(seat_width*.95,.447,.106),SOFT,.078)
        m.box((x,cushion+.473,first+.215),(seat_width*.62,.132,.108),WARM,.012)
        m.box((sign*p.width*.389,floor+.21,(z0+z1)/2),(.035,.325,(z1-z0)*.95),SOFT)
        m.box((sign*p.width*.376,floor+.30,(z0+z1)/2),(.032,.044,(z1-z0)*.24),WARM)
    m.box((0,cushion-.028,second),(p.width*.768,.076,.358),SOFT)
    m.box((0,cushion+.177,second+.15),(p.width*.769,.368,.105),WARM,.054)
    dash_z=z0+.127
    dash_y=floor+.39
    m.box((0,dash_y,dash_z),(p.width*.808,.128,.253),SOFT)
    m.box((wheel,dash_y+.094,dash_z+.037),(.273,.068,.125),DEEP)
    ring=(wheel,dash_y+.034,dash_z+.213)
    torus_z(m,ring,.171 if p.kind in ("suv","short_4x4") else .164,.028,DEEP)
    m.box(ring,(.053,.252,.022),DEEP)
    m.box(ring,(.242,.049,.025),DEEP)
    m.box((0,floor+.226,first-.138),(.028,.107,.027),DEEP)
    m.box((0,floor+.287,first-.138),(.06,.043,.053),DEEP)
    for j in (0,1,2):
        m.box((wheel+(j-1)*.062,floor+.051,dash_z-.015),(.042,.031,.082),GRILLE)
    seats={"driver":[-p.width*.238,cushion,first],"front_passenger":[p.width*.238,cushion,first],
           "rear_left":[-p.width*.238,cushion+.01,second],"rear_right":[p.width*.238,cushion+.01,second]}
    return {"Interior":m},{k:round_vec(v) for k,v in seats.items()},round_vec(ring)

def proxies(p):
    zf,zr=coordinates(p); a,b,c,d=p.cabin
    lower=p.rocker;top=p.belt-.035
    return [dict(key="body",center_m=round_vec((0,(top+lower)/2,(zf+zr)/2)),
                 size_m=round_vec((p.width*.87,top-lower,p.length*.895))),
            dict(key="cabin",center_m=round_vec((0,(top+p.height-.081)/2,zf+p.length*(b+c)/2)),
                 size_m=round_vec((p.width*.69,p.height-.081-top,p.length*(c-b)*1.10)))]

def generate(out):
    out.mkdir(parents=True,exist_ok=True)
    models={}
    for p in CARS:
        folder=out/p.key;folder.mkdir(exist_ok=True)
        interior,seats,steering=cabin(p)
        files={}
        for key,parts in (("body_near",shell(p,True)),("body_far",shell(p,False)),
                          ("interior_near",interior),("wheel_near",wheel(p,True)),("wheel_far",wheel(p,False))):
            name=key+".gltf"; path=folder/name
            stat=write_gltf(path,p.key+"__"+key,parts,PALETTE[p.paint])
            files[key]={"path":f"res://generated/{p.key}/{name}","sha256":hashlib.sha256(path.read_bytes()).hexdigest(),
                        "bytes":path.stat().st_size,**stat}
        wl={}
        for front,z,track in ((True,-p.wb/2,p.track_f),(False,p.wb/2,p.track_r)):
            for side,left in ((-1,True),(1,False)):
                slot=("front" if front else "rear")+"_"+("left" if left else "right")
                wl[slot]={"position_m":round_vec((track*side/2,p.radius,z)),"steer_y":front,"spin_axis":[1,0,0]}
        tris=lambda lod: files["body_"+lod]["triangles"]+4*files["wheel_"+lod]["triangles"]+(
            files["interior_near"]["triangles"] if lod=="near" else 0)
        draws=lambda lod: files["body_"+lod]["surfaces"]+4*files["wheel_"+lod]["surfaces"]+(
            files["interior_near"]["surfaces"] if lod=="near" else 0)
        models[p.key]=dict(label=p.label,art_reference_year=p.year,body_style=p.kind,visual_notes=p.notes,
            exterior_identity_code=p.face,dimensions_m=dict(length=p.length,width_excluding_mirrors=p.width,height_nominal=p.height,
                wheelbase=p.wb,track_front=p.track_f,track_rear=p.track_r,tire_outer_radius=p.radius,tire_width=p.tire,
                front_overhang=p.front,reference_overall_with_spare=(4.850 if p.face=="prado" else p.length),
                outer_wheel_radius_is_visual_not_loaded_radius=True),
            wheels=wl,seats=seats,steering_visual_pivot_m=steering,parked_preview_box_proxies=proxies(p),
            default_paint=p.paint,compatible_paints=list(PALETTE),files=files,
            native_physics_approval=False,interior_passenger_clearance_approved=False,source_mesh_license="Original OROM authored geometry; reference information only.",
            visible_budget={lod:dict(triangles=tris(lod),surfaces=draws(lod)) for lod in ("near","far")})
    data={"schema":"orom.lr127.vehicle-art/1","units":"metres","origin":"axle_midpoint_at_contact_plane",
          "axis":{"right":"+X","up":"+Y","forward":"-Z"},"models":models,"palette_hex":PALETTE,
          "far_excludes_interior":True,"external_textures":0,"no_brand_badges_or_plate_data":True,
          "no_engines_bays_or_mechanical_internals":True,"prototype_only":True}
    (out/"manifest.json").write_text(json.dumps(data,indent=2,sort_keys=True)+"\n")
    return data

if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--output",type=Path,default=ROOT/"project"/"generated")
    a=p.parse_args()
    d=generate(a.output)
    print(json.dumps({k:v["visible_budget"] for k,v in d["models"].items()},indent=2,sort_keys=True))

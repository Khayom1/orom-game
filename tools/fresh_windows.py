"""Small opaque window assemblies; shallow proud jambs, never an interior cut-out."""
DEPTH_LIMIT_M=.174
MAX_DETAIL=1400
# Linear base colour (non-emissive), not opaque cyan mirrors or invented rooms.
PALETTES=(
 ('Bottle-grey shaded glazing',(.044,.060,.067),.24),
 ('Neutral warm shaded glazing',(.060,.064,.060),.33),
 ('Muted sky shaded glazing',(.041,.061,.078),.26),
 ('Curtain-backed shaded glazing',(.059,.068,.073),.39),
)

def add_materials(mats,mat):
    start=len(mats)
    mats.extend(mat(name,rgb,rough) for name,rgb,rough in PALETTES)
    return start

def stable_index(building, side, bay, floor):
    # Same room often shares glazing tint upstairs/downstairs; four subtle variants.
    return ((building ^ (building >> 10)) + side*13 + bay*7 + floor*3) % len(PALETTES)

def add_window(add,key,pos,left,right,lo,hi,mat_frame,mat_back,mat_sill,mat_glaze,detail,transom):
    """pos(distance along wall,z,outward) uses Panj's CCW edges and (+dy,-dx) exterior normal."""
    # No parts extend into the existing sealed wall; the frame is a real pocket
    # because its outer cap is 74 mm in front of the pane, not a black printed rectangle.
    def shape(rows,faces,mats):
        add(key,[pos(a,z,d) for a,z,d in rows],faces,mats)
    def rect(a,b,z0,z1,d):
        return [(a,z0,d),(b,z0,d),(b,z1,d),(a,z1,d)]
    def plane(a,b,z0,z1,d,m):
        shape(rect(a,b,z0,z1,d),[(0,1,2,3)],[m])
    if not detail:
        # Real return geometry even for the economical style.
        a,b=left-.044,right+.044; z0,z1=lo-.045,hi+.043
        rows=rect(a,b,z0,z1,.005)+rect(a,b,z0,z1,.023)
        inner=rect(left,right,lo,hi,.023)
        shell_faces=[]
        for edge in range(4):
            j=(edge+1)%4
            shell_faces.extend([(edge,j,4+j,4+edge),(4+edge,4+j,8+j,8+edge)])
        shape(rows+inner,shell_faces,[mat_frame]*8)
        plane(left,right,lo,hi,.028,mat_glaze)
        ax=(left+right)/2
        plane(ax-.014,ax+.014,lo,hi,.036,mat_frame)
        if transom:
            z=lo+(hi-lo)*.57
            plane(left,right,z,z+.027,.036,mat_frame)
        shape([(left-.067,lo-.049,.005),(right+.067,lo-.049,.005),
               (right+.067,lo-.049,.135),(left-.067,lo-.049,.135)],[(3,2,1,0)],[mat_sill])
        return 5 if transom else 4

    faces=[]
    inner=rect(left,right,lo,hi,.091)
    cap=rect(left-.043,right+.043,lo-.044,hi+.044,.091)
    base=rect(left-.043,right+.043,lo-.044,hi+.044,.008)
    gasket=rect(left,right,lo,hi,.016)
    for i in range(4):
        j=(i+1)%4
        # Outer lip stretches wall band forwards; inner reveals face into the pocket.
        faces.extend([(i,j,4+j,4+i), (4+i,4+j,8+j,8+i), (8+i,8+j,12+j,12+i)])
    shape(base+cap+inner+gasket,faces,[mat_frame,mat_frame,mat_back]*4)
    plane(left,right,lo,hi,.016,mat_back)
    inset=.011
    plane(left+inset,right-inset,lo+inset,hi-inset,.020,mat_glaze)
    # Individual sash occupies the actual space in front of the glazing.
    def sash(a,b,z0,z1):
        rows=rect(a,b,z0,z1,.020)+rect(a,b,z0,z1,.047)
        shape(rows,[(4,5,6,7),(0,1,5,4),(1,2,6,5),(2,3,7,6),(3,0,4,7)],[mat_frame]*5)
    ax=(left+right)/2
    sash(ax-.0155,ax+.0155,lo+inset,hi-inset)
    if transom:
        zr=lo+(hi-lo)*.59
        sash(left+inset,ax-.0155,zr,zr+.026)
        sash(ax+.0155,right-inset,zr,zr+.026)

    # Sloping 174 mm stone sill. Underside has a drip break to stop water crawling back;
    # cross-section is open only against the wall, not towards the player.
    a,b=left-.087,right+.087
    cross=[
        (lo-.016,.008), (lo-.039,DEPTH_LIMIT_M), (lo-.083,DEPTH_LIMIT_M),
        (lo-.083,.160), (lo-.073,.151), (lo-.073,.135), (lo-.083,.126), (lo-.084,.008)
    ]
    vs=[(x,z,d) for x in (a,b) for z,d in cross]
    n=len(cross)
    sill_faces=[(i,i+1,n+i+1,n+i) for i in range(n-1)]
    # Non-convex drip notch cross-section: these ears preserve rather than fill the notch.
    ears=((7,0,1),(1,2,3),(1,3,4),(1,4,5),(7,1,5),(5,6,7))
    sill_faces.extend(tuple(reversed(row)) for row in ears)
    sill_faces.extend(tuple(n+j for j in row) for row in ears)
    shape(vs,sill_faces,[mat_sill]*len(sill_faces))
    return len(faces)+2+5+(10 if transom else 0)+len(sill_faces)

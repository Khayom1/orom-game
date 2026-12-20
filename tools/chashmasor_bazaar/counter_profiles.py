"""Closer silhouettes for the existing greens and hot-bread sellers. Metres, public face +a.
Uses only the market's original vertex-colour/roughness atlas and existing tray anchors.
The caller consumes the original deterministic fruit jitter before sculpting these profiles.
"""
from math import cos, sin, tau, pi, sqrt
from appearance import objects_slot

def stem(m,A,B,r,c0,c1,white):
    """Tapered polygon with a pale base; do not draw an end cap inside a leaf or tuber."""
    dx=B[0]-A[0];dy=B[1]-A[1];dz=B[2]-A[2];l=sqrt(dx*dx+dy*dy+dz*dz)
    if not l:return
    dx,dy,dz=dx/l,dy/l,dz/l
    # Stable basis for naturally-leaning stems.
    n=sqrt(dx*dx+dz*dz);ux,uy,uz=(dz/n,0,-dx/n) if n>1e-6 else (1.,0.,0.)
    vx,vy,vz=dy*uz-dz*uy,dz*ux-dx*uz,dx*uy-dy*ux
    rings=[]
    for P,radius in ((A,r),(B,r*.68)):
        rings.append([tuple(P[t]+radius*(cos(k*tau/4)*[ux,uy,uz][t]+sin(k*tau/4)*[vx,vy,vz][t]) for t in range(3)) for k in range(4)])
    for k in range(4):
        j=(k+1)%4
        mid=tuple((rings[0][k][t]+rings[0][j][t])*.5-A[t] for t in range(3))
        m.face([rings[0][k],rings[0][j],rings[1][j],rings[1][k]],c0 if k%3 else c1,white,mid,ao=(.77,.82,1.,.96))

def leaf(m,p,angle,length,width,height,c,white,lobed=False):
    """Folded ribbon with rib and toothed outline, with true backfaces for an opaque material."""
    dx,dz=cos(angle),sin(angle)
    def P(t,w,h):return (p[0]+dx*length*t-dz*width*w,p[1]+height*h,p[2]+dz*length*t+dx*width*w)
    ts=(0.,.34,.54,.65,.79,1.) if lobed else (0.,.37,.71,1.)
    ws=(.04,.69,1,.75,.92,.0) if lobed else (.04,.88,.69,.0)
    prev=None
    for t,w in zip(ts,ws):
        curb=sin(pi*t);y=.65*t+.45*curb
        cur=[P(t,-w,y),P(t,0,y+.12*curb),P(t,w,y+.025*curb)]
        if prev is not None:
            for j in (0,1):
                verts=[prev[j],prev[j+1],cur[j+1],cur[j]]
                if w==0:verts=verts[:3]
                # Give the two folds distinct tonal values with their real normals.
                m.face(verts,c if j else 'a2c268',white,(0,1,0),ao=(.74,.86,1.,.92)[:len(verts)])

        prev=cur
    # A narrow folded underside closes the outline in two facets instead of
    # duplicating every top-edge tooth. This is enough for the standing aisle.
    underside=[P(0,0,0),P(.53,-.87,.63),P(1,0,.65),P(.53,.87,.64)]
    m.face(underside,'829859',white,(0,-1,0))

def coloured_body(m,x,y,z,r,h,n,rad,col,phase=0.,aspect=1.):
    """Produce uses soft profile normals instead of one flat colour on each slice."""
    rings=[];norms=[]
    for j,(w,up,brightness) in enumerate(rad):
        ring=[];normal=[];before=rad[max(0,j-1)];after=rad[min(len(rad)-1,j+1)]
        slope=r*(before[0]-after[0])/max(.001,(after[1]-before[1])*h)
        for k in range(n):
            a=phase+k*tau/n;g=1+.044*cos(3*a+phase)+.025*cos(5*a)
            ring.append((x+r*w*g*cos(a), y+h*up, z+aspect*r*w*g*sin(a)))
            nx=cos(a);nz=sin(a)/aspect;l=sqrt(nx*nx+nz*nz+slope*slope);normal.append((nx/l,slope/l,nz/l))
        rings.append(ring);norms.append(normal)
    white=(1953,1984,2000,2020)
    for j in range(len(rad)-1):
        for k in range(n):
            q=(k+1)%n;pts=[rings[j][k],rings[j+1][k],rings[j+1][q],rings[j][q]]
            m.face(pts,col,white,(cos(phase+(k+.5)*tau/n),0,sin(phase+(k+.5)*tau/n)),
                 norm=[norms[j][k],norms[j+1][k],norms[j+1][q],norms[j][q]],ao=(rad[j][2],rad[j+1][2],rad[j+1][2],rad[j][2]))
    m.face(rings[-1],col,white,(0,1,0),uv=[(1971,2000)]*n,ao=[rad[-1][2]]*n)

def vegetable(m,kind,x,y,z,r,phase,a,white):
    # Full bunches are laid in crates; roots point toward the shopper, leaves fan
    # back into the stack. Keeping the original anchor is not the same as planting
    # the stalks vertically. Solve true floor contact after the bend.
    if kind not in ('onions','coriander','radish'):
        model_veg(m,kind,x,y,z,r,phase,a,white);return
    sprig=type(m)(False);model_veg(sprig,kind,0.,0.,0.,r,phase,a,white)
    # Binding axis initially +Y; leaves point in along -Z, not up from soil.
    angle=(1.18 if kind=='onions' else (.94 if kind=='radish' else 1.11))+.09*cos(phase)
    cp,sp=cos(angle),sin(angle);yaw=.19+.15*sin(phase*.85)
    cy,sy=cos(yaw),sin(yaw)
    def turn(p):
        u,v,w=p
        t=v*cp+w*sp;s=-v*sp+w*cp
        return (cy*u+sy*s,t,a*(-sy*u+cy*s))
    pts=[turn(v[:3]) for v in sprig.v]
    lo=min(t[1] for t in pts);back=.076 if kind!='radish' else .035
    index=len(m.v)
    for v,(u,h,w) in zip(sprig.v,pts):
        normal=turn(v[3:6]);m.v.append((x+u,y+h-lo+.002,z+w+a*back)+normal+v[6:])
    if a>0:
        m.i.extend(index+j for j in sprig.i)
    else:
        # This copy has opposite handedness if a future aisle faces the other way.
        for i in range(0,len(sprig.i),3):
            m.i.extend(index+sprig.i[k] for k in (i,i+2,i+1))

def model_veg(m,kind,x,y,z,r,phase,a,white):
    ca=cos(phase);sa=sin(phase)
    if kind=='pepper':
        colour=('e56d3c','e9a252','cd5132','eccf62')[int(phase*3)%4]
        coloured_body(m,x,y,z,r*.77,r*1.38,9,[(.64,0,.70),(.91,.25,.92),(1.,.70,1.08),(.81,.95,1.06),(.37,1.,.94)],colour,phase,.91)
        stem(m,(x,y+1.35*r,z),(x+.018*ca,y+1.64*r,z+.013*sa),.011,'87914b','a1a066',white);return
    if kind=='radish':
        coloured_body(m,x,y,z,r*.57,r*1.04,7,[(.19,0,.68),(.89,.28,.90),(1,.58,1.03),(.47,1,1.04)],'d65169' if ca>.1 else 'e76e76',phase)
        # The dark crimson and pale-tipped shoulders identify radish even when
        # the tops overlap. The additional bulb rests beside the first, not above it.
        for sign in (-1,1):
            xx=x+sign*.039;zz=z+sign*.017
            coloured_body(m,xx,y+.002,zz,r*(.37 if sign<0 else .41),r*.72,6,
                [(.19,0,.86),(.92,.35,.99),(.93,.74,1.02),(.40,1,1.)],
                'd76868' if sign<0 else 'cf5365',phase+sign*.40)
        b=(x,y+r*.99,z)
        for j in range(3):leaf(m,b,phase+j*2.42,.083+.028*abs(cos(j+phase)),.026,.088,'93b44e',white,True)
        return
    if kind=='carrot':
        # The orange shoulder points forward on the display; the tapered roots
        # remain inside the 53–61 cm-deep tray and rest on its original contents.
        dx=(.81+.10*abs(ca))*(1 if ca>=0 else -1);dz=.30*a+.125*sa;l=sqrt(dx*dx+dz*dz);dx/=l;dz/=l
        def p(t,h):return (x+(t-.42)*.167*dx, y+.015+h, z+(t-.42)*.167*dz)
        centers=[p(0,.002),p(.5,.011),p(1,.021)]
        widths=[.004,.028,.036];rings=[]
        for j,(c,rr) in enumerate(zip(centers,widths)):
            ring=[(c[0]-dz*rr*cos(k*tau/7),c[1]+rr*(1+sin(k*tau/7)),c[2]+dx*rr*cos(k*tau/7)) for k in range(7)];rings.append(ring)
        for j in (0,1):
            for k in range(7):
                q=(k+1)%7;normal=(-dz*cos((k+.5)*tau/7),sin((k+.5)*tau/7),dx*cos((k+.5)*tau/7))
                m.face([rings[j][k],rings[j+1][k],rings[j+1][q],rings[j][q]],'edab4c' if sa>.05 else 'e68d36',white,normal)
        m.face(rings[2],'e19b45',white,(dx,0,dz),uv=[(1970,2000)]*7)
        b=(centers[2][0],centers[2][1]+.039,centers[2][2])
        for j in range(2):leaf(m,b,phase+j*2.6,.052,.010,.078,'8eaf56',white,True)
        return
    # Spring onions: roots/white stalks, a tied group, then supple leaves.
    # Coriander: shorter white-green binding and a flared toothed crown.
    if kind=='coriander':
        # A small bunch of leafy greens, bound at the cut end; not a rigid
        # green sphere. Overlap the fanned leaves to retain body in deep shade.
        root=(x,y+.011,z);crown=(x+ca*.012,y+.103,z+sa*.013)
        stem(m,root,crown,.019,'bec79b','c8d099',white)
        for k in range(6):
            heading=phase+k*2.37;leaf(m,crown,heading,.079+.034*abs(cos(heading)),.032,.108+.030*abs(sin(heading)),'9cbf68' if k%2 else '80a94d',white,True)
        return
    for j in range(5 if kind=='onions' else 2):
        q=phase+j*2.399;ox=cos(q)*.030;oz=sin(q)*.026
        b=(x+ox*.3,y+.011,z+oz*.3);mid=(x+ox,y+.123,z+oz*.9)
        bridge=(b[0]+ox*.31,b[1]+.062,b[2]+oz*.34)
        stem(m,b,bridge,.011 if kind=='onions' else .008,'f1ead5','dfdfbe',white)
        stem(m,bridge,mid,.012 if kind=='onions' else .007,'b9c5a0','9dba8c',white)
        if j==1:  # pale fibre binding tucked around the cut stalks
            m.spin(x,y+.071,z,[(.026,-.004,.92),(.026,.005,1.)],6,'d6c39c')
        if kind=='onions':
            leaf(m,mid,q,.077,.014,.139+.067*abs(sin(q)),'8eb67e',white)
            if j%2==0:leaf(m,mid,q+.81,.057,.012,.143,'a2bb76',white)
        else:
            for j2 in range(2):leaf(m,mid,q+j2*1.46,.069,.025,.083,'537e3b',white,True)

def upright_non(m,x,y,z,r,phase,a,white):
    """Fresh stamped non seated in its original bread basket, leaning against a wooden cradle."""
    r=min(.237,max(.16,r));tilt=.51;rise=sqrt(1-tilt*tilt);cy=y+rise*r*.935;cz=z-a*.035
    sway=.15*cos(phase)+.07
    def P(u,v,h):
        w=h*rise-v*tilt
        return (x+u*cos(sway)+w*sin(sway),cy+v*rise+h*tilt,cz+a*(w*cos(sway)-u*sin(sway)))
    # Compact A-frame. Its feet are on the same tray as the bread, not in the passage.
    for s in (-1,1):
        m.beam((x+s*r*.53,y+.010,cz-a*r*.60),P(s*r*.38,.43*r,-.028),.020,'936440',.023,objects_slot(2))
    n=16
    rings=[(.95,-.052,'c39768'),(1.,-.008,'ddb88b'),(.82,.049,'fff0c7'),(.61,.022,'efd4a9'),(.20,.015,'ddc396')]
    u0,v0,u1,v1=objects_slot(4)
    for j in range(len(rings)-1):
        for k in range(n):
            p=[];uv=[]
            for q,ll in ((k,j),(k+1,j),(k+1,j+1),(k,j+1)):
                w,h,c=rings[ll];t=q*tau/n;w*=1+.018*cos(3*t+phase)+.016*sin(5*t-phase)
                h+=.006*cos(8*t+phase) if ll in (2,3) else 0
                p.append(P(r*w*cos(t),r*w*sin(t),h));uv.append(((u0+u1)/2+w*.46*(u1-u0)*cos(t),(v0+v1)/2-w*.46*(v1-v0)*sin(t)))
            outward=(cos(k*tau/n),sin(k*tau/n)*rise,-a*sin(k*tau/n)*tilt) if j==0 else (0,tilt,a*rise)
            m.face(p,rings[j][2],white,outward,uv=uv)
    # The central pressed rosette is part of the loaf and only a few cm across.
    for k in range(8):
        t=tau*k/8
        pts=[P(0,0,.012),P(r*.202*cos(t-pi/8),r*.202*sin(t-pi/8),.016),P(r*.202*cos(t+pi/8),r*.202*sin(t+pi/8),.016)]
        m.face(pts,'dfbe85' if k%2 else 'efcc91',white,(0,tilt,a*rise))
    for q in range(8):
        t=q*tau/8+phase*.1;u=r*.46*cos(t);v=r*.46*sin(t);w=r*.014
        m.face([P(u-w,v,.0165),P(u,v+w,.0165),P(u+w,v,.0165),P(u,v-w,.0165)],'c29358',white,(0,tilt,a*rise))
    n=16;m.face([P(r*.95*cos(q*tau/n),r*.95*sin(q*tau/n),-.051) for q in range(n)],'91633c',white,(0,-tilt,-a*rise),uv=[(1970,2000)]*n)

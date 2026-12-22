def refine_corolla_door_cards():
    """Press true molded Corolla bins and pierced manual-cabin armrests. Blender 4.3."""
    import math
    import bpy
    import bmesh
    from mathutils import Vector as V

    door_names = ["10 • "+hand+" "+row+" door card"
                  for hand in ("Left","Right") for row in ("front","rear")]
    assert all(bpy.data.objects.get(n) is not None for n in door_names), "Need exact R3 source doors"
    satin = bpy.data.materials.get("Cabin · satin door insert")
    if satin is None:
        satin = bpy.data.materials.new("Cabin · satin door insert")
        satin.use_nodes = True
        satin.diffuse_color = (.265,.281,.292,1)
        bs = satin.node_tree.nodes.get("Principled BSDF")
        bs.inputs["Base Color"].default_value = satin.diffuse_color
        bs.inputs["Metallic"].default_value = .26
        bs.inputs["Roughness"].default_value = .46
    report = {}
    def lerp(a,b,t): return a+(b-a)*t
    def split(a,b,n): return [lerp(a,b,j/n) for j in range(n+1)]
    def curve(keys,t):
        for (a,x),(b,y) in zip(keys,keys[1:]):
            if t<=b:
                q=max(0,min(1,(t-a)/(b-a)))
                return lerp(x,y,q*q*(3-2*q))
        return keys[-1][1]
    for name in door_names:
        o=bpy.data.objects[name]
        left="Left" in name
        back="rear" in name
        side=-1 if left else 1
        a,b=(-1.267,-.156) if back else (-.141,.755)
        to_world=o.matrix_world
        inv=to_world.inverted()
        def at(t,z,d=0):
            x=.696+.014*(2*t-1)**2+(.012 if back else 0)-d
            return inv@V((side*x,lerp(a,b,t),z))
        inward=inv.to_3x3()@V((-side,0,0))
        up=inv.to_3x3()@V((0,0,1))
        mesh=o.data
        bm=bmesh.new();bm.from_mesh(mesh)
        init=len(bm.faces)
        delete=[]
        for f in bm.faces:
            key=mesh.materials[f.material_index].name.removeprefix("Cabin · ")
            z=(to_world@f.calc_center_median()).z
            if key in ("lower","leather") or (key=="silver" and z<.773) or (key=="shadow" and z<.621):
                delete.append(f)
        assert 300<len(delete)<init-150,(name,init,len(delete))
        bmesh.ops.delete(bm,geom=delete,context="FACES")
        matkeys={m.name.removeprefix("Cabin · "):i for i,m in enumerate(mesh.materials)}
        for m in (satin,bpy.data.materials["Cabin · rubber"]):
            key=m.name.removeprefix("Cabin · ")
            if key not in matkeys:
                matkeys[key]=len(mesh.materials);mesh.materials.append(m)
        def face(ids,key,n):
            # Opening endpoints coincide by design. No repeated-point faces.
            vv=list(dict.fromkeys(ids))
            if len(vv)<3:return
            norm=(vv[1].co-vv[0].co).cross(vv[2].co-vv[0].co)
            if norm.length_squared<1e-18:return
            f=bm.faces.new(vv if norm.dot(n)>=0 else list(reversed(vv)))
            f.material_index=matkeys[key];f.smooth=True
        def grid(U,W,fn,key,axis=inward):
            if len(U)<2:return
            cache={}
            def vert(p):
                k=tuple(round(g,7) for g in p)
                if k not in cache:cache[k]=bm.verts.new(p)
                return cache[k]
            rows=[[vert(fn(t,s)) for t in U] for s in W]
            for j in range(1,len(rows)):
                for i in range(1,len(U)):
                    face([rows[j-1][i-1],rows[j-1][i],rows[j][i],rows[j][i-1]],key,axis)

        def foot(t):
            if back:
                return curve([(0,.695),(.07,.558),(.18,.449),(.31,.397),(.56,.378),(.82,.389),(.94,.434),(1,.484)],t)
            return curve([(0,.658),(.07,.482),(.15,.415),(.29,.379),(.73,.379),(.92,.423),(1,.51)],t)
        def top(t):return .922+.008*math.sin(math.pi*t)
        p0,p1=(.28,.88) if back else (.19,.905)
        def mouth(t):
            q=max(0,min(1,(t-p0)/(p1-p0)))
            k=math.sin(math.pi*q)**.67
            center=lerp(.446,.482,q) if back else lerp(.443,.542,q)
            center=max(foot(t)+.026,center)
            r=min((center-foot(t))*.80,(.057 if back else .065)*k)
            return center-r,center+r*1.15,k
        edge=split(p0,p1,21)
        uc=split(0,p0,5)[:-1]+edge+split(p1,1,5)[1:]
        low=.047 if back else .049
        high=.014
        def deck(t,s,top_half):
            lo,hi,f=mouth(t)
            if top_half:return at(t,lerp(hi,top(t),s),lerp(.011,.014*f,(1-s)**3))
            return at(t,lerp(foot(t),lo,s),lerp(.005,low*f,s**3))
        grid(uc,[0,.28,.62,.87,1],lambda t,s:deck(t,s,False),"lower")
        grid(uc,[0,.22,.49,.72,.92,1],lambda t,s:deck(t,s,True),"lower")
        # Upper edge is tucked into the door. A real floor, wall and rounded
        # lip run continuously without an opaque backing across the opening.
        wall=[(0,low),(.05,low+.001),(.13,low-.005),(.24,.015),(.35,-.023),(.48,-.046),(.64,-.049),(.82,-.034),(.93,-.013),(1,high)]
        def pocket(t,i):
            lo,hi,k=mouth(t);r,d=wall[i]
            return at(t,lerp(lo,hi,r),d*k)
        grid(edge,list(range(6)),pocket,"lower")
        grid(edge,list(range(5,len(wall))),pocket,"rubber")

        t0,t1=(.187,.765) if back else (.163,.799)
        gc=.376 if back else .368
        gr=.088 if back else .089
        g0,g1=gc-gr,gc+gr
        def arm(t,v,h=0):
            q=(t-t0)/(t1-t0)
            f=math.sin(math.pi*max(0,min(1,q)))**.72
            z=.604+.220*(t-.17)+.010*f-.026*v+h
            if back:z-=.006
            return at(t,z,.017+(.015+.083*f)*v)
        def throat(t):
            q=(t-gc)/gr
            shift=.46-.10*q
            r=.257*math.sqrt(max(0,1-q*q))
            return shift-r,shift+r
        gap=split(g0,g1,14)
        spans = [split(t0,g0,8),gap,split(g1,t1,9)]
        ts=spans[0][:-1]+gap+spans[2][1:]
        for side_span in (spans[0],spans[2]):
            grid(side_span,[0,.18,.41,.69,.88,1],arm,"satin door insert",up)
        grid(gap,[0,.5,1],lambda t,s:arm(t,throat(t)[0]*s),"satin door insert",up)
        grid(gap,[0,.5,1],lambda t,s:arm(t,lerp(throat(t)[1],1,s)),"satin door insert",up)
        grid(ts,[0,.32,.67,1],lambda t,v:arm(t,1-.08*v,-.014*v),"satin door insert")
        grid(ts,[0,.23,.63,1],lambda t,v:arm(t,.92-.85*v,-.014-.046*v+.012*v*v),"lower")
        for t in (t0,t1):
            grid([0,.5,1],[0,1],lambda s,q:arm(t,s,-.013*q),"satin door insert",
                 inv.to_3x3()@V((0,1 if t==t1 else -1,0)))
        raw_loop=[(t,throat(t)[0]) for t in gap]+[(t,throat(t)[1]) for t in gap[-2:0:-1]]
        n=len(raw_loop)
        well=[]
        for f,d in [(1.,0),(.98,-.004),(.87,-.016),(.68,-.033),(.33,-.041),(.13,-.042)]:
            well.append([bm.verts.new(arm(lerp(gc,t,f),lerp(.46,v,f),d)) for t,v in raw_loop])
        for j in range(1,len(well)):
            for i in range(n):
                k=(i+1)%n
                face([well[j-1][i],well[j-1][k],well[j][k],well[j][i]],"satin door insert" if j==1 else "lower",up)
        face(well[-1],"rubber",up)
        bm.normal_update()
        new=len(bm.faces)
        bm.to_mesh(mesh);bm.free();mesh.update()
        report[name]=[init,len(delete),new]
    return report

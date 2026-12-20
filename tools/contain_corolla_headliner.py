def contain_corolla_headliner():
    """Fit outer headlining behind exact R3 exterior envelope, no materials changed."""
    from math import exp
    from mathutils import Vector as V
    from mathutils.bvhtree import BVHTree
    import bpy

    pieces = ("roof press", "roof edge", "pillar", "front glass", "rear glass",
              "windscreen", "rear backlight", "cabin window", "upper sash")
    exterior = bpy.data.objects.get("Exterior")
    assert exterior is not None, "Need R3 exterior shell"
    positions, polygons = [], []
    for o in exterior.children_recursive:
        if o.type != "MESH" or not any(k in o.name.lower() for k in pieces):
            continue
        start = len(positions)
        positions.extend(o.matrix_world @ v.co for v in o.data.vertices)
        polygons.extend(tuple(start+i for i in f.vertices) for f in o.data.polygons)
    assert len(polygons) > 500, "Need actual roof and glass triangles"
    envelope = BVHTree.FromPolygons(positions, polygons)
    moved = 0
    max_dx = 0
    max_dz = 0
    for label in ("11 • Headliner, visors, mirror and interior pillar trim",
                  "12 • Parcel shelf and rear pillar edging"):
        o = bpy.data.objects.get(label)
        assert o and o.type == "MESH", label
        mesh = o.data
        panel = {i for f in mesh.polygons if mesh.materials[f.material_index].name == "Cabin · headliner" for i in f.vertices}
        keep = {i for f in mesh.polygons if mesh.materials[f.material_index].name != "Cabin · headliner" for i in f.vertices}
        assert panel, label
        local = o.matrix_world.inverted()
        for i in sorted(panel - keep):
            p = o.matrix_world @ mesh.vertices[i].co
            if abs(p.x) < .58 or p.z < .985:
                continue
            side = -1 if p.x < 0 else 1
            options = []
            for dz in (0,.008,.016,.024,.036,.049,.064):
                z = p.z-dz
                hit, _, _, _ = envelope.ray_cast(V((1.18*side,p.y,z)), V((-side,0,0)), 1.15)
                if hit is None:
                    continue
                dx = max(0,abs(p.x)-side*hit.x+.020)
                if dx > .125:
                    continue
                options.append((dx*dx+1.3*dz*dz,dx,dz))
                if not dx and not dz:
                    break
            _, dx, dz = min(options) if options else (0.,0.,0.)
            # The C-pillar ribbon spans long stations; a subtle curved
            # inboard bias between those stations also protects the face
            # interiors (not just the vertices) as they are simplified.
            dx += .032*exp(-((p.y+1.085)/.228)**4-((p.z-1.212)/.128)**4)
            if dx > .0001 or dz > .0001:
                mesh.vertices[i].co = local @ V((p.x-side*dx,p.y,p.z-dz))
                moved += 1
                max_dx = max(dx,max_dx)
                max_dz = max(dz,max_dz)
        mesh.update()
    assert moved>10, "Expected independent R3 outer edge corrections"
    return {"vertices":moved,"max_inward_m":round(max_dx,5),"max_down_m":round(max_dz,5)}

extends SceneTree
var checks := 0
var failures := 0
func check(ok: bool, name_of_check: String) -> void:
    checks += 1
    if not ok:
        failures+=1
        push_error(name_of_check)
func _initialize() -> void:
    call_deferred("probe")
func probe() -> void:
    var x := preload("res://game/yozgand/fleet/runtime/stage/stage_visual.gd").new()
    for role in ["premium_near","premium_far"]:
        var v: Node3D=x._source("toyota_corolla_s_2012",role)
        check(v!=null,"native "+role)
        if v==null:continue
        var frame := Node3D.new()
        root.add_child(frame)
        frame.add_child(v)
        var all_bounds := AABB()
        var tri:=0
        var draws:=0
        var painted:=false
        var pane:=false
        var gauges:=false
        for m: MeshInstance3D in v.find_children("*","MeshInstance3D",true,false):
            var bounds: AABB=m.global_transform*m.get_aabb()
            check(bounds.position.is_finite() and bounds.size.is_finite(),"finite bounds")
            all_bounds = all_bounds.merge(bounds) if all_bounds.has_volume() else bounds
            for i in m.mesh.get_surface_count():
                var mat:=m.mesh.surface_get_material(i) as BaseMaterial3D
                if mat:
                    painted = painted or ("Magnetic gray" in mat.resource_name)
                    pane = pane or ("Laminated pale blue" in mat.resource_name)
                    gauges = gauges or ("legends" in mat.resource_name and mat.albedo_texture != null)
                var arrays:=m.mesh.surface_get_arrays(i)
                tri+=arrays[Mesh.ARRAY_INDEX].size()/3
                draws+=1
        check(painted,"original magnetic gray material")
        check(pane,"recognizable glazing retained")
        check(gauges == (role=="premium_near"),"driving textures and distance texture policy")
        check(tri<85_000 if role=="premium_near" else tri<17_000,"triangle budget")
        check(all_bounds.size.x>1.7 and all_bounds.size.z>4.5 and all_bounds.size.y>1.4,"body dimensions")
        check((v.find_child("CorollaCabin",true,false)!=null)==(role=="premium_near"),"cabin policy")
        for i in 4:
            var p:=v.find_child(["WheelFL","WheelFR","WheelRL","WheelRR"][i],true,false) as Node3D
            var expected:=Vector3((-.75819 if i<2 else -.76073)*(1. if i%2==0 else -1.),.31595,-1.3005 if i<2 else 1.3005)
            check(p!=null and p.global_position.distance_to(expected)<.0001,"wheel rest")
            if p:
                var rolling:=p.get_child(0) as MeshInstance3D
                check(rolling!=null and (rolling.global_transform*rolling.get_aabb()).get_center().distance_to(expected)<.055,"wheel mesh positioned")
        print(role," tri=",tri," surfaces=",draws," bound=",all_bounds)
        frame.free()
    print("COROLLA_NATIVE_ART ",checks-failures,"/",checks)
    quit(0 if failures==0 else 2)

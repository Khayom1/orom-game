extends SceneTree
var checks := 0
var failures := 0
func check(ok: bool, name_of_check: String) -> void:
    checks += 1
    if not ok:
        failures+=1
        push_error(name_of_check)
func active_emitters(root_node: Node3D) -> int:
    var count := 0
    for lens: MeshInstance3D in root_node.find_children("*", "MeshInstance3D", true, false):
        for surface in lens.mesh.get_surface_count():
            var material := lens.get_surface_override_material(surface) as ShaderMaterial
            if material!=null and material.resource_name=="Corolla / focused filament" and float(material.get_shader_parameter("strength"))>0.:
                count += 1
    return count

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
        var door_finish:=false
        var smoke_visors:=false
        var privacy_glass:=false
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
                    door_finish=door_finish or "satin door insert" in mat.resource_name
                    smoke_visors=smoke_visors or "Smoked acrylic deflector" in mat.resource_name
                    privacy_glass=privacy_glass or "Graphite privacy side and rear" in mat.resource_name
                var arrays:=m.mesh.surface_get_arrays(i)
                tri+=arrays[Mesh.ARRAY_INDEX].size()/3
                draws+=1
        check(painted,"original magnetic gray material")
        check(pane,"recognizable glazing retained")
        check(smoke_visors,"four fitted smoked rain guards retained on both tiers")
        check(door_finish==(role=="premium_near"),"satin interior detail only in close view")
        check(privacy_glass==(role=="premium_near"),"distinct side and windshield materials in close view")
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
        var neighbor: Node3D=x._premium("toyota_corolla_s_2012",role)
        var switched: Node3D=x._premium("toyota_corolla_s_2012",role)
        frame.add_child(neighbor)
        frame.add_child(switched)
        var parts: Dictionary={"model":"toyota_corolla_s_2012","near":[switched] if role=="premium_near" else [],"far":[switched] if role=="premium_far" else []}
        x.set_corolla_low_beam(parts,true)
        check(active_emitters(switched)==2,"exactly two mesh materials emit")
        check(active_emitters(neighbor)==0,"second Corolla still has its own switch state")
        for side: String in ["L", "R"]:
            var emitter := switched.find_child("Corolla_LowBeam_Emitter_"+side,true,false) as MeshInstance3D
            var active: ShaderMaterial = emitter.get_surface_override_material(0) as ShaderMaterial if emitter!=null and emitter.mesh.get_surface_count()==1 else null
            check(active!=null and active.resource_name=="Corolla / focused filament" and is_equal_approx(float(active.get_shader_parameter("strength")),.84),"separate "+side+" low-beam optic emits")
            var lens := switched.find_children("*wraparound*headlamp*lens*"+side+"*", "MeshInstance3D",true,false)
            check(lens.size()==1 and lens[0].get_surface_override_material(0)==null,"clear "+side+" cover remains unlit")
        parts["beam_level"]=2
        x.set_corolla_low_beam(parts,true)
        for side:String in ["L","R"]:
            var emitter:=switched.find_child("Corolla_LowBeam_Emitter_"+side,true,false) as MeshInstance3D
            var active:=emitter.get_surface_override_material(0) as ShaderMaterial if emitter!=null else null
            check(active!=null and is_equal_approx(float(active.get_shader_parameter("strength")),1.25),"higher filament intensity "+side)
        check(active_emitters(neighbor)==0,"high mode does not alter other instance")
        x.set_corolla_low_beam(parts,false)
        check(active_emitters(switched)==0,"headlight surface returns to original PBR")
        frame.free()
    print("COROLLA_NATIVE_ART ",checks-failures,"/",checks)
    quit(0 if failures==0 else 2)

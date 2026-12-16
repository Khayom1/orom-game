extends SceneTree

func failed(why: String) -> void:
    printerr(why)
    quit(1)

func _initialize() -> void:
    var i: int = 3
    var prefix: String = "res://assets/jarvis3/j3-004-water-surface-details/"
    var slug: String = "j3-004-water-surface-details"
    if true:
        if i == 3 or i == 4:
            var count := 2 if i == 3 else 3
            for j in range(1, count + 1):
                var mat := load(prefix + "preview_" + str(j) + ".tres") as ShaderMaterial
                if mat == null or mat.shader == null:
                    failed("Cannot load preview material: " + slug)
                    return
                for name in ["detail_a", "detail_b"]:
                    var tex := mat.get_shader_parameter(name) as Texture2D
                    if tex == null or tex.get_width() != 128 or tex.get_height() != 128:
                        failed("Cannot load preview texture: " + slug)
                        return
            print("PASS ", slug, " material resources: ", count)
        else:
            var pack := load(prefix + "visual_samples.glb") as PackedScene
            if pack == null:
                failed("Cannot import mesh scene: " + slug)
                return
            var instance := pack.instantiate()
            var count := 0
            for node in instance.get_children():
                var part := node as MeshInstance3D
                if part == null or part.mesh == null or part.mesh.get_surface_count() != 1:
                    failed("Invalid mesh: " + slug)
                    return
                var mat := part.mesh.surface_get_material(0) as StandardMaterial3D
                if mat == null or mat.albedo_texture == null or mat.albedo_texture.get_width() != 128:
                    failed("Missing mesh material: " + slug)
                    return
                count += 1
            instance.free()
            if count != (2 if i == 0 else 6):
                failed("Missing LOD meshes: " + slug)
                return
            print("PASS ", slug, " mesh instances: ", count)
    quit(0)

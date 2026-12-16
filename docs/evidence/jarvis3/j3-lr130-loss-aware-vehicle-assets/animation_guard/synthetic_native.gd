extends SceneTree
## Only the synthetic shape used to prove the conservative packer's refusal is meaningful.
const CASES := ["rigid","skin_only","morph_only","rig_morph_animation"]
var failures: Array[String] = []
var checks := 0

func _initialize() -> void:
	call_deferred("exercise")

func gate(ok: bool,msg: String) -> void:
	checks+=1
	if not ok and not failures.has(msg):
		failures.append(msg)
		printerr("FIXTURE_FAIL ",msg)

func bucket(node: Node, type: String) -> Array:
	var out := node.find_children("*",type,true,false)
	if node.is_class(type):
		out.push_front(node)
	return out

func exercise() -> void:
	var out := {}
	for name in CASES:
		var doc := GLTFDocument.new()
		var state := GLTFState.new()
		var err := doc.append_from_file("res://"+name+".gltf",state)
		gate(err==OK,name+" can be parsed natively")
		if err!=OK:
			continue
		var n := doc.generate_scene(state)
		gate(n!=null,name+" native scene")
		if n==null:
			continue
		root.add_child(n)
		var meshes := bucket(n,"MeshInstance3D")
		var skels := bucket(n,"Skeleton3D")
		var play := bucket(n,"AnimationPlayer")
		gate(meshes.size()==1,name+" exactly one triangle mesh")
		if meshes.size()!=1:
			n.free()
			continue
		var ms := meshes[0] as MeshInstance3D
		var has_skin: bool = name in ["skin_only","rig_morph_animation"]
		var has_morph: bool = name in ["morph_only","rig_morph_animation"]
		var is_animated: bool = name=="rig_morph_animation"
		var row := {"blend_shapes":ms.mesh.get_blend_shape_count(),"skeletons":skels.size(),
			"skin_bound":ms.skin!=null,"animation_players":play.size()}
		gate(row.skin_bound==has_skin and skels.size()==int(has_skin),name+" exact skin scope")
		gate(row.blend_shapes==int(has_morph),name+" exact morph scope")
		gate(play.size()==int(is_animated),name+" exact animation scope")
		if has_skin and skels.size()==1:
			var skeleton := skels[0] as Skeleton3D
			row["joints"]=skeleton.get_bone_count()
			gate(row.joints==2 and ms.skin.get_bind_count()==2,name+" nontrivial two-joint skin")
			if is_animated and play.size()==1:
				var player := play[0] as AnimationPlayer
				gate(player.has_animation("TransportProof"),"there is an actual imported animation")
				if player.has_animation("TransportProof"):
					player.play("TransportProof")
					player.seek(0.0,true)
					var q0 := skeleton.get_bone_pose_rotation(1)
					var initial := ms.get_blend_shape_value(0)
					player.seek(0.5,true)
					var q1 := skeleton.get_bone_pose_rotation(1)
					var half := ms.get_blend_shape_value(0)
					var arc := q0.angle_to(q1)
					row["bone_half_delta_deg_milli"]=roundi(rad_to_deg(arc)*1000)
					row["morph_half_weight_milli"]=roundi(half*1000)
					row["animation_track_count"]=player.get_animation("TransportProof").get_track_count()
					gate(row.animation_track_count>=2 and absf(rad_to_deg(arc)-15.0)<0.10,
						"actual two-joint pose changed 15 degrees")
					gate(absf(initial)<0.001 and absf(half-0.5)<0.001,
						"actual imported morph weight moved from zero to half")
		out[name]=row
		n.free()
	print("LR130_SYNTHETIC ",JSON.stringify({"errors":failures,"checks":checks,"cases":out}))
	quit(0 if failures.is_empty() else 2)

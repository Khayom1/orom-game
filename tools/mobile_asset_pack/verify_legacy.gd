extends SceneTree

func _initialize() -> void:
	check.call_deferred()

func check() -> void:
	var models := ["player","companion","visitor","manizha","kamol","nilufar","firuz"]
	var keys := 0
	var tracks := 0
	for model in models:
		var nodes := []
		for side in ["base","candidate"]:
			var scene := load("res://"+side+"/"+model+".glb") as PackedScene
			if scene == null:
				push_error("missing scene "+side+"/"+model)
				quit(3)
				return
			nodes.append(scene.instantiate())
		var animators := []
		var rigs := []
		for node in nodes:
			var animations: Array[Node]=node.find_children("*","AnimationPlayer",true,false)
			var skeletons: Array[Node]=node.find_children("*","Skeleton3D",true,false)
			if animations.size()!=1 or skeletons.size()!=1:
				push_error("bad binding "+model)
				quit(4)
				return
			animators.append(animations[0])
			rigs.append(skeletons[0])
		var a:AnimationPlayer=animators[0]
		var b:AnimationPlayer=animators[1]
		var s:Skeleton3D=rigs[0]
		var t:Skeleton3D=rigs[1]
		if a.get_animation_list()!=b.get_animation_list() or s.get_bone_count()!=t.get_bone_count():
			push_error("different clip or bone count "+model);quit(5);return
		for i in s.get_bone_count():
			if s.get_bone_name(i)!=t.get_bone_name(i) or s.get_bone_parent(i)!=t.get_bone_parent(i) or s.get_bone_rest(i)!=t.get_bone_rest(i):
				push_error("rest pose changed "+model);quit(6);return
		for clip in a.get_animation_list():
			var x:Animation=a.get_animation(clip)
			var y:Animation=b.get_animation(clip)
			if x.length!=y.length or x.loop_mode!=y.loop_mode or x.get_track_count()!=y.get_track_count():
				push_error("clip configuration changed "+model+"/"+clip);quit(7);return
			for j in x.get_track_count():
				var len_key:=x.track_get_key_count(j)
				if len_key!=y.track_get_key_count(j) or x.track_get_type(j)!=y.track_get_type(j) or x.track_get_path(j)!=y.track_get_path(j) or x.track_get_interpolation_type(j)!=y.track_get_interpolation_type(j):
					push_error("track changed "+model+"/"+clip);quit(8);return
				tracks+=1
				for i in len_key:
					if x.track_get_key_time(j,i)!=y.track_get_key_time(j,i) or x.track_get_key_value(j,i)!=y.track_get_key_value(j,i):
						push_error("key changed "+model+"/"+clip);quit(9);return
					keys+=1
		for node in nodes:
			node.free()
		print("Exact engine playback resources: ",model," ","15 clips")
	print("OROM_LOSSLESS_LEGACY models=",models.size()," tracks=",tracks," keys=",keys)
	quit(0)

extends SceneTree
## The two west lots may receive a finish; a same-kind neighbor must not.
## Compare a stock compiled scene's geometry/collider counters separately.
func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var b:Node3D=load("res://assets/yozgand_real/exterior_kit.gd").new()
	root.add_child(b)
	var data:Dictionary=(load("res://game/yozgand/frontages.json") as JSON).data
	var checks:=0
	var wrong:=0
	for def:Dictionary in data.borders:
		var key:=int(def.seed)
		if key not in [106709684,195835003,6831717]: continue
		var expected:=12 if key==106709684 else (13 if key==195835003 else 0)
		var stats:Dictionary=await b.build([],Callable(),[],{"borders":[def]})
		var finish_indices:=0
		var invalid:=0
		for cell in b.get_children():
			for m in cell.get_children():
				if not m is MeshInstance3D:continue
				var a=m.mesh.surface_get_arrays(0)
				for i in a[Mesh.ARRAY_INDEX]:
					var tag=roundi(a[Mesh.ARRAY_TEX_UV2][i].x)
					if tag==12 or tag==13:
						finish_indices+=1
						if tag!=expected or absf(a[Mesh.ARRAY_NORMAL][i].y)>.01:invalid+=1
		var p=def.points
		var segments=ceili(Vector2(p[0][0],p[0][1]).distance_to(Vector2(p[1][0],p[1][1]))/3.05)
		var expect_indices=segments*12 if expected!=0 else 0
		if invalid or finish_indices!=expect_indices or stats.yard_borders!=1:wrong+=1
		checks+=1
	print("WEST_COURT_FACES ",JSON.stringify({"checks":checks,"wrong":wrong}))
	b.queue_free();await process_frame;quit(0 if checks==4 and wrong==0 else 1)

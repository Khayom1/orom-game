extends SceneTree
## Inventory all 145 authored courtyard strips; only fired brick and block get this finish.
## Compare a stock compiled scene's geometry/collider counters separately.
func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var b:Node3D=load("res://assets/yozgand_real/exterior_kit.gd").new()
	root.add_child(b)
	var data:Dictionary=(load("res://game/yozgand/frontages.json") as JSON).data
	var checks:=0
	var wrong:=0
	var brick:=0
	var block:=0
	var misc:=0
	for def:Dictionary in data.borders:
		var expected:=12 if def.kind=="brick" else (13 if def.kind=="masonry" else 0)
		if expected==12:brick+=1
		elif expected==13:block+=1
		else:misc+=1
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
	print("VILLAGE_COURT_FACES ",JSON.stringify({"checks":checks,"brick":brick,"block":block,"other":misc,"wrong":wrong}))
	b.queue_free();await process_frame;quit(0 if checks==145 and brick==34 and block==23 and misc==88 and wrong==0 else 1)

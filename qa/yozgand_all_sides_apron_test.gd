extends SceneTree
func _initialize() -> void:
	run.call_deferred()
func run() -> void:
	var area:Node3D=load("res://game/yozgand/yozgand_real.tscn").instantiate()
	root.add_child(area)
	await process_frame
	if not area.build_ok:quit(2);return
	var samples=0
	var tris=0
	var min_mm=INF
	var max_mm=-INF
	var sinks=0
	for c in area.get_node("ExteriorOnlyBuildings").get_children():
		var piece:MeshInstance3D=c.get_node("Envelopes")
		var ar:Array=piece.mesh.surface_get_arrays(0)
		var uv2:PackedVector2Array=ar[Mesh.ARRAY_TEX_UV2]
		var positions:PackedVector3Array=ar[Mesh.ARRAY_VERTEX]
		var index:PackedInt32Array=ar[Mesh.ARRAY_INDEX]
		for k in range(0,index.size(),3):
			if absf(uv2[index[k]].x-8.1)>.01: continue
			var a=piece.to_global(positions[index[k]])
			var b=piece.to_global(positions[index[k+1]])
			var d=piece.to_global(positions[index[k+2]])
			tris+=1
			for p in [a,b,d,(a+b)*.5,(b+d)*.5,(a+d)*.5,(a+b+d)/3.]:
				var mm:float=(p.y-area.height_local(p.x,p.z))*1000.
				min_mm=minf(min_mm,mm);max_mm=maxf(max_mm,mm)
				if mm<-2.:sinks+=1
				samples+=1
	print("APRON_QC ",samples," samples, ",tris," tris, min/max=",min_mm,"/",max_mm,"mm, sunk_beyond_2mm=",sinks)
	quit(0 if samples>0 and min_mm>-12. and max_mm<35. else 3)

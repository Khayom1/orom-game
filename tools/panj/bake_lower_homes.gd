extends SceneTree
## Offline rebuild with Godot 4.6; nothing generated per frame in gameplay.
const Layout=preload("res://game/yozgand/panj_lower_homes.gd")
const Kit=preload("res://assets/yozgand_real/exterior_kit.gd")
const TARGET:="res://game/yozgand/panj_lower_homes.scn"
func _initialize()->void:call_deferred("bake")

func pair(p:Vector2)->Array:return [p.x,p.y]
func add_border(out:Array,a:Vector2,b:Vector2,seed:int,kind:String)->void:
	out.append({"points":[pair(a),pair(b)],"seed":seed,"kind":kind})
func own(n:Node,origin:Node)->void:
	for c in n.get_children():
		c.owner=origin
		own(c,origin)

func walkway(out:SurfaceTool,a:Vector2,b:Vector2,wide:float,level:float)->void:
	var edge:=(b-a).normalized().orthogonal()*wide
	for p:Vector2 in [a+edge,b+edge,a-edge,b+edge,b-edge,a-edge]:
		out.set_normal(Vector3.UP)
		out.set_uv(p*.52)
		out.add_vertex(Vector3(p.x,level,p.y))
func bake()->void:
	var scene:=Node3D.new();scene.name="LowerResidentialLane";root.add_child(scene)
	var kit:=Kit.new();scene.add_child(kit)
	var rows:=[];var borders:=[];var aprons:=[]
	for i in Layout.LOTS.size():
		var l:Vector4=Layout.LOTS[i];var seed:int=Layout.SEEDS[i]
		var d:=Layout.door(i)
		rows.append({"id":"panj_lane_%02d"%(i+1),"seed":seed,"floors":Layout.FLOORS[i],"footprint":Layout.footprint(i)})
		var z:=Layout.STREET_Z-3.8
		var material:String=["brick","masonry","lime"][i%3]
		add_border(borders,Vector2(l.x-7.25,z),Vector2(d.x-1.2,z),seed,material)
		add_border(borders,Vector2(d.x+1.2,z),Vector2(l.x+7.25,z),seed,material)
		# Deliberately open-ended yard walls, not a sealed second collider.
		aprons.append({"points":[pair(Vector2(d.x,Layout.STREET_Z-1.3)),pair(d+Vector2(0,.35))],"seed":seed})
	var stats:Dictionary=await kit.build(rows,Callable(),[],{"borders":borders,"gate_aprons":aprons})
	if stats.dwellings!=6 or stats.yard_borders!=12 or stats.yard_aprons!=6:
		printerr("BAD BAKE ",stats);quit(1);return
	for c in kit.get_children():
		kit.remove_child(c);scene.add_child(c)
		for b:Node in c.find_children("*","StaticBody3D",true,false):
			b.collision_layer=1;b.collision_mask=0
	kit.free()
	var lane:=SurfaceTool.new();lane.begin(Mesh.PRIMITIVE_TRIANGLES)
	walkway(lane,Vector2(Layout.ENDS.x,Layout.STREET_Z),Vector2(Layout.ENDS.y,Layout.STREET_Z),1.35,.018)
	walkway(lane,Layout.START,Vector2(0,Layout.STREET_Z+1.35),1.12,.018)
	lane.index()
	var mat:=StandardMaterial3D.new()
	mat.albedo_texture=preload("res://assets/yozgand_real/materials/packed_ground.webp")
	mat.albedo_color=Color("ac9778")
	mat.roughness=.95;mat.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	lane.set_material(mat)
	var path:=MeshInstance3D.new();path.name="NeighbourhoodFootpath";path.mesh=lane.commit()
	path.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	scene.add_child(path)
	own(scene,scene)
	var packed:=PackedScene.new()
	if packed.pack(scene)!=OK:quit(1);return
	print("PANJ_HOMES_BAKE ",JSON.stringify(stats))
	quit(0 if ResourceSaver.save(packed,TARGET,ResourceSaver.FLAG_COMPRESS)==OK else 1)

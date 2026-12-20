extends AnimatableBody3D
## Two explicitly authored Solo apertures. No per-frame polling or shard bodies.
enum State { INTACT, CRACKED, BROKEN }
var state:=State.INTACT
var pane_shape:CollisionShape3D
var pane_visual:MeshInstance3D
var cracks:MeshInstance3D
var _previous_actor_tick:=-1
var source:StringName

func configure(visual:MeshInstance3D,shape:CollisionShape3D)->void:
	pane_visual=visual;pane_shape=shape
	add_to_group(&"orom_solo_window")
	set_meta("impact_material",&"glass")

func is_pane_shape(index:int)->bool:
	if state==State.BROKEN or not can_process() or index<0:return false
	# Godot shape IDs can change when a shape is removed; resolve ownership.
	return shape_owner_get_owner(shape_find_owner(index))==pane_shape

func contact(kind:StringName,index:int,world_point:Vector3=Vector3.INF)->bool:
	if not is_pane_shape(index):return false
	if kind not in [&"punch",&"arcade",&"car"]:return false
	if kind==&"punch":
		var tick:=Engine.get_physics_frames()
		if tick==_previous_actor_tick:return false
		_previous_actor_tick=tick
	if state==State.INTACT and kind==&"punch":
		state=State.CRACKED
		_show_cracks(world_point)
	else:
		state=State.BROKEN
		pane_visual.hide()
		if is_instance_valid(cracks):cracks.hide()
		pane_shape.set_deferred("disabled",true)
	source=kind
	return true

func _show_cracks(world_point:Vector3)->void:
	var glass:Vector3=(pane_shape.shape as BoxShape3D).size
	# Small connected, two-sided hairline ribbons on the glass surface, not a
	# whole-pane color swap or random world-space particle spray.
	var out:=SurfaceTool.new();out.begin(Mesh.PRIMITIVE_TRIANGLES)
	var nodes:=[Vector2(.03,-.06),Vector2(-.12,.04),Vector2(-.34,.13),Vector2(-.17,.25),Vector2(.18,.10),Vector2(.36,.15),Vector2(.21,.27),Vector2(.14,-.22),Vector2(.30,-.37),Vector2(-.11,-.22)]
	var center:=Vector2.ZERO
	var limits:=Vector2(glass.x,glass.y)*.5-Vector2.ONE*.003
	if world_point.is_finite():
		var local_point:=pane_shape.to_local(world_point)
		center=Vector2(local_point.x,local_point.y).clamp(-limits,limits)
	for pair in [[0,1],[1,2],[1,3],[0,4],[4,5],[4,6],[0,7],[7,8],[0,9]]:
		var a:Vector2=(center+(nodes[pair[0]]-nodes[0])*Vector2(glass.x,glass.y)).clamp(-limits,limits)
		var b:Vector2=(center+(nodes[pair[1]]-nodes[0])*Vector2(glass.x,glass.y)).clamp(-limits,limits)
		var n:Vector2=(b-a).orthogonal().normalized()*.0028
		for side:float in [-1.,1.]:
			for v:Vector2 in [a-n,a+n,b+n,a-n,b+n,b-n]:
				out.add_vertex(Vector3(v.x,v.y,side*(glass.z*.5+.0006)))
	var mat:=StandardMaterial3D.new()
	mat.cull_mode=BaseMaterial3D.CULL_DISABLED;mat.albedo_color=Color("#b3c6c9");mat.roughness=.74
	out.set_material(mat)
	cracks=MeshInstance3D.new();cracks.name="FractureLines";cracks.mesh=out.commit()
	cracks.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(cracks);cracks.transform=pane_shape.transform

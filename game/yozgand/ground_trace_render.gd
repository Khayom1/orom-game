extends Node3D
## The production presentation side of solo ground traces. Simulation, support
## queries, and lifetime/cadence remain in the child (solo_ground_traces.gd).
const Bounds=preload("res://game/yozgand/ground_trace_bounds.gd")
const SOLE=preload("res://game/yozgand/sole_print.gdshader")
const DUST=preload("res://game/yozgand/tire_dust.gdshader")
var sole_batch:MultiMeshInstance3D
var dust_batch:MultiMeshInstance3D
var prints:Array[Dictionary]=[]
var puffs:Array[Dictionary]=[]
var _dust_bounds_dirty:=false
var _anchor:=Vector3.INF
var _print_transform_writes:=0 # diagnostic only, tied to the actual MultiMesh setter

func _batch(label:String,capacity:int,effect:Shader,flat:bool)->MultiMeshInstance3D:
	var inst:=MultiMeshInstance3D.new()
	inst.name=label
	inst.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var material:=ShaderMaterial.new();material.shader=effect
	var mesh:=QuadMesh.new()
	if flat:mesh.orientation=PlaneMesh.FACE_Y
	mesh.size=Vector2.ONE;mesh.material=material
	var mm:=MultiMesh.new();mm.transform_format=MultiMesh.TRANSFORM_3D;mm.use_custom_data=true
	mm.mesh=mesh;mm.instance_count=capacity;mm.visible_instance_count=0
	# Changing render bounds must never change transparent ordering: the old
	# symmetric 132 m box sorted at the batch origin. Keep that origin.
	inst.sorting_use_aabb_center=false
	mm.custom_aabb=AABB(Vector3.ONE*-.016, Vector3.ONE*.032)
	inst.multimesh=mm
	add_child(inst)
	return inst


func _draw_prints(first_changed:int, fading:bool)->void:
	var mm:=sole_batch.multimesh
	# Appending touches just the new slot. Expiry shifts only its suffix.
	# Materials on an existing fade are still updated at the original cadence.
	for i in range(0 if fading else first_changed, prints.size()):
		var m:=prints[i]
		if i<first_changed and float(m.age)<float(m.life)*.66:continue
		var fade:=1.-smoothstep(float(m.life)*.66,float(m.life),float(m.age))
		if i>=first_changed:
			mm.set_instance_transform(i,m.tr)
			_print_transform_writes+=1
		mm.set_instance_custom_data(i,Color(float(m.opacity)*fade,m.damp,1. if m.side>0. else 0.,1.))
	if not prints.is_empty() and (first_changed<prints.size() or mm.visible_instance_count!=prints.size()):
		var unit:=mm.mesh.get_aabb()
		if first_changed>0 and first_changed==mm.visible_instance_count and first_changed==prints.size()-1:
			mm.custom_aabb=mm.custom_aabb.merge(Bounds.sole(prints[first_changed].tr,unit))
		else:
			var box:=Bounds.sole(prints[0].tr,unit)
			for i in range(1,prints.size()):box=box.merge(Bounds.sole(prints[i].tr,unit))
			mm.custom_aabb=box
	if mm.visible_instance_count!=prints.size():mm.visible_instance_count=prints.size()


func _draw_puffs()->void:
	if puffs.is_empty() and dust_batch.multimesh.visible_instance_count==0:return
	var mm:=dust_batch.multimesh
	if _dust_bounds_dirty and not puffs.is_empty():
		var bounds:AABB=puffs[0].bounds
		for i in range(1,puffs.size()):bounds=bounds.merge(puffs[i].bounds)
		mm.custom_aabb=bounds
	_dust_bounds_dirty=false
	for i in puffs.size():
		var v:=puffs[i]
		var t:float=clampf(float(v.age)/float(v.life),0.,1.)
		var r:float=lerpf(.19,.75,t)*float(v.size)
		var p:Vector3=v.point-_anchor+v.drift*t+Vector3.UP*(r*.45+.22*t)
		mm.set_instance_transform(i,Transform3D(Basis.from_scale(Vector3(r*1.5,r,1.)),p))
		mm.set_instance_custom_data(i,Color(float(v.opacity)*(1.-smoothstep(.08,1.,t)),v.seed,0.,1.))
	if mm.visible_instance_count!=puffs.size():mm.visible_instance_count=puffs.size()

extends Node3D
## Original local metre visual rig. No behavior, collision, navigation or animal enrollment.

const Builder = preload("res://mesh_builder.gd")
const ORDER := ["front_left","front_right","rear_left","rear_right"]
const STANCE: float = .64
const SCOPE := "j3-123-companion-animals"

@export_enum("dog","cat") var species: String = "dog"
@export var fixture_id: String = "fixture:dog"
@export_range(0,1) var starting_lod: int = 0

var _id: String = ""
var _species: String = ""
var _rig: Skeleton3D
var _view: MeshInstance3D
var _meshes: Array[ArrayMesh] = []
var _skin: Skin
var _legs: Array[Dictionary] = []
var _keys: Array[Dictionary] = []
var _bone_rest: Array[Vector3] = []
var _active: int = 0
var _valid: bool = false
var _last_error: String = ""
var _period: float
var _stride: float
var _lift: float
var _sole: float
var _w: float
var _head_origin: Vector3
var _tail_root: Vector3
var _tail_mid: Vector3


func _valid_id(text: String) -> bool:
	const ALNUM := "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789"
	const SAFE := ALNUM+"_.:-"
	if not text.begins_with("fixture:") or text.length()<9 or text.length()>64 or not text[8] in ALNUM:
		return false
	for i: int in range(9,text.length()):
		if not text[i] in SAFE:
			return false
	return true


func _ready() -> void:
	if species!="dog" and species!="cat":
		_last_error="unknown_visual_species"
		return
	if not _valid_id(fixture_id):
		_last_error="invalid_visual_fixture_identity"
		return
	if starting_lod!=0 and starting_lod!=1:
		_last_error="invalid_starting_lod"
		return
	_id=fixture_id
	_species=species
	set_meta("jarvis3_scope",SCOPE)
	set_meta("synthetic_visual_only",true)
	var dog := _species=="dog"
	_period=.84 if dog else 1.04
	_stride=.215 if dog else .144
	_lift=.058 if dog else .047
	_sole=.042 if dog else .023
	_w=.104 if dog else .056
	_head_origin=Vector3(0,.642,-.315) if dog else Vector3(0,.324,-.209)
	_tail_root=Vector3(0,.552,.259) if dog else Vector3(0,.288,.180)
	_tail_mid=Vector3(0,.059,.150) if dog else Vector3(0,.050,.158)
	_build_rig(dog)
	var surface := StandardMaterial3D.new()
	surface.vertex_color_use_as_albedo=true
	surface.vertex_color_is_srgb=true
	surface.metallic=0.0
	surface.roughness=.9
	_meshes.append(_shape(false,dog,surface))
	_meshes.append(_shape(true,dog,surface))
	_skin=_rig.create_skin_from_rest_transforms()
	_view=MeshInstance3D.new()
	_view.name="OneSurface"
	_view.skin=_skin
	_view.skeleton=NodePath("../Anatomy")
	# Select an actual mesh before exposing a ready inventory.
	_active=starting_lod
	_view.mesh=_meshes[_active]
	_view.custom_aabb=AABB(Vector3(-.35,-.06,-.75),Vector3(.70,1.05,1.6))
	add_child(_view)
	_valid=true
	set_visual_sample(0.0,0.0)


func _joint(key: String,parent_id: int,offset: Vector3) -> int:
	var i := _rig.get_bone_count()
	_rig.add_bone(key)
	if parent_id>=0:
		_rig.set_bone_parent(i,parent_id)
	var local := Transform3D(Basis.IDENTITY,offset)
	_rig.set_bone_rest(i,local)
	_rig.set_bone_pose(i,local)
	_bone_rest.append(offset+(Vector3.ZERO if parent_id<0 else _bone_rest[parent_id]))
	return i


func _build_rig(dog: bool) -> void:
	_rig=Skeleton3D.new()
	_rig.name="Anatomy"
	add_child(_rig)
	_joint("body",-1,Vector3.ZERO)
	_joint("head",0,_head_origin)
	_joint("tail_base",0,_tail_root)
	_joint("tail_tip",2,_tail_mid)
	const DOG_PHASES := [.0,.50,.71,.21]
	const CAT_PHASES := [.13,.63,.93,.43]
	for i: int in range(4):
		var front := i<2
		var left := i%2==0
		var x := _w*(-1.0 if left else 1.0)
		var y := (.508 if front else .520) if dog else (.253 if front else .258)
		var z := (-.204 if front else .211) if dog else (-.123 if front else .130)
		var a := (.254 if front else .257) if dog else (.133 if front else .136)
		var b := (.251 if front else .254) if dog else (.129 if front else .131)
		var label: String = ORDER[i]
		var u := _joint(label+"_upper",0,Vector3(x,y,z))
		var l := _joint(label+"_lower",u,Vector3(0,-a,0))
		var foot := _joint(label+"_paw",l,Vector3(0,-b,0))
		var phase: float = DOG_PHASES[i] if dog else CAT_PHASES[i]
		_legs.append({"label":label,"hip":Vector3(x,y,z),"a":a,"b":b,"upper":u,"lower":l,"paw":foot,
			"front":front,"phase":phase})


func _shape(far: bool,dog: bool,mat: Material) -> ArrayMesh:
	var g := Builder.new()
	var n: int = 7 if far else 10
	var m: int = 4 if far else 6
	var f: int = 5 if far else 8
	var main := Color("#9a6641") if dog else Color("#7d827f")
	var dark := Color("#3b2c29") if dog else Color("#3b4545")
	var light := Color("#d8ab70") if dog else Color("#b8b0a4")
	var black := Color("#302527")
	var tone_inside := Color("#966861") if dog else Color("#ad7779")
	if dog:
		g.ellipsoid(Vector3(0,.493,.019),Vector3(.145,.124,.292),main,0,n,m,-.04)
		g.ellipsoid(Vector3(0,.492,-.145),Vector3(.146,.147,.151),light,0,n,m)
		g.ellipsoid(Vector3(0,.503,.193),Vector3(.132,.122,.147),main,0,n,m)
		g.ellipsoid(Vector3(0,.593,.073),Vector3(.120,.042,.214),dark,0,n,m)
		g.ellipsoid(Vector3(0,.574,-.251),Vector3(.106,.128,.109),main,0,n,m)
		g.ellipsoid(_head_origin+Vector3(0,.018,-.017),Vector3(.102,.101,.125),main,1,n,m)
		g.ellipsoid(_head_origin+Vector3(0,-.035,-.115),Vector3(.066,.051,.086),light,1,n,m)
		g.ellipsoid(_head_origin+Vector3(0,-.026,-.182),Vector3(.045,.032,.037),black,1,f,4)
		for s: float in [-1.,1.]:
			var a:=_head_origin+Vector3(s*.052,.081,.016)
			var b:=_head_origin+Vector3(s*.107,.084,.027)
			var tip:=_head_origin+Vector3(s*.108,-.054,.058)
			g.ear(a,b,tip,.021,dark,tone_inside,1)
			if not far:
				g.ellipsoid(_head_origin+Vector3(s*.074,.021,-.084),Vector3(.017,.014,.012),black,1,6,4)
	else:
		g.ellipsoid(Vector3(0,.258,.005),Vector3(.086,.082,.187),main,0,n,m,-.18)
		g.ellipsoid(Vector3(0,.248,-.089),Vector3(.071,.093,.100),light,0,n,m)
		g.ellipsoid(Vector3(0,.264,.127),Vector3(.075,.081,.089),main,0,n,m)
		g.ellipsoid(Vector3(0,.313,.047),Vector3(.075,.033,.129),dark,0,n,m)
		g.ellipsoid(Vector3(0,.287,-.151),Vector3(.064,.079,.103),main,0,n,m)
		g.ellipsoid(_head_origin+Vector3(0,.020,-.025),Vector3(.071,.069,.072),main,1,n,m)
		for s: float in [-1.,1.]:
			g.ellipsoid(_head_origin+Vector3(s*.030,-.004,-.068),Vector3(.031,.032,.032),light,1,f,4)
			var a:=_head_origin+Vector3(s*.018,.062,-.014)
			var b:=_head_origin+Vector3(s*.068,.044,-.005)
			var tip:=_head_origin+Vector3(s*.060,.126,.007)
			g.ear(a,b,tip,.020,dark,tone_inside,1)
			if not far:
				g.ellipsoid(_head_origin+Vector3(s*.037,.031,-.080),Vector3(.021,.015,.013),Color("#b9a75c"),1,6,4)
				g.ellipsoid(_head_origin+Vector3(s*.037,.032,-.092),Vector3(.007,.013,.004),black,1,5,3)
		g.ellipsoid(_head_origin+Vector3(0,.007,-.099),Vector3(.023,.015,.013),tone_inside,1,f,4)
	var tail_tip := Vector3(0,.079,.142) if dog else Vector3(0,.083,.105)
	g.tube(_tail_root-Vector3(0,.019,.022),_tail_root+_tail_mid+Vector3(0,.013,.02),
		.049 if dog else .025,.032 if dog else .019,main,2,f)
	g.tube(_tail_root+_tail_mid-Vector3(0,.024,.029),_tail_root+_tail_mid+tail_tip,
		.034 if dog else .019,.012 if dog else .009,dark,3,f)
	for leg: Dictionary in _legs:
		var hip: Vector3 = _bone_rest[leg.upper]
		var knee: Vector3 = _bone_rest[leg.lower]
		var ankle: Vector3 = _bone_rest[leg.paw]
		var front: bool = leg.front
		g.tube(hip+Vector3.UP*.026,knee-Vector3.UP*.017,
			(.061 if front else .067) if dog else (.035 if front else .041),.035 if dog else .020,
			main,leg.upper,f)
		g.tube(knee+Vector3.UP*.020,ankle-Vector3.UP*.012,.035 if dog else .019,.028 if dog else .016,
			light,leg.lower,f)
		g.ellipsoid(ankle+Vector3(0,0,-.021 if dog else -.012),Vector3(.041 if dog else .026,_sole,.061 if dog else .035),
			light,leg.paw,f,4 if far else 5)
	return g.build(mat)


func set_visual_lod(which: int) -> bool:
	if not _valid or which<0 or which>1:
		return false
	_active=which
	_view.mesh=_meshes[which]
	return true


func set_visual_sample(seconds: float,gait: float) -> bool:
	## Explicit local clock. No autonomous motion or AI. Gait zero = stand/idle.
	if (not _valid or not is_finite(seconds) or not is_finite(gait) or
		seconds<0.0 or seconds>43200.0 or gait<0.0 or gait>1.0):
		return false
	var phase := fposmod(seconds/_period,1.0)
	var dog := _species=="dog"
	var bob := (.004 if dog else .002) * sin(TAU*phase*2.0)*gait
	bob+=(.0025 if dog else .0014)*sin(seconds*2.2)*(1.0-gait)
	_rig.set_bone_pose_position(0,Vector3(0,bob,0))
	_rig.set_bone_pose_rotation(1,Quaternion(Vector3.RIGHT,.025*sin(seconds*2.1)-.045*gait))
	_rig.set_bone_pose_rotation(2,Quaternion(Vector3.UP,sin(seconds*(5.1 if dog else 2.5))*(.18+.14*gait)))
	_rig.set_bone_pose_rotation(3,Quaternion(Vector3.UP,sin(seconds*(5.1 if dog else 2.5)-.48)*(.14+.07*gait)))
	_keys.clear()
	for leg: Dictionary in _legs:
		var t := fposmod(phase+float(leg.phase),1.0)
		var stance := t<STANCE or gait==0.0
		var u := t/STANCE if stance else (t-STANCE)/(1.0-STANCE)
		# Hermite swing matches the positive stance velocity at lift and
		# touch-down rather than abruptly changing horizontal paw velocity.
		var m := (1.0-STANCE)/STANCE
		var swing_progress := .5+2.0*u*u*u-3.0*u*u+m*(2.0*u*u*u-3.0*u*u+u)
		var progress := lerpf(-.5,.5,u) if stance else swing_progress
		# Smooth raised recovery, zero at both exact stance transitions.
		var height := 0.0 if stance else _lift*gait*pow(sin(PI*u),2.0)
		var z := _stride*progress*gait
		var hip: Vector3 = leg.hip
		var down := hip.y+bob-_sole-height
		var distance := sqrt(down*down+z*z)
		var a: float = leg.a
		var b: float = leg.b
		var reach := clampf(distance,absf(a-b)+.00001,a+b-.00001)
		var side := -1.0 if leg.front else 1.0
		var bias := acos(clampf((a*a+reach*reach-b*b)/(2.0*a*reach),-1.0,1.0))
		var upper := atan2(-z,down)+side*bias
		var lower := -side*acos(clampf((reach*reach-a*a-b*b)/(2.0*a*b),-1.0,1.0))
		_rig.set_bone_pose_rotation(leg.upper,Quaternion(Vector3.RIGHT,upper))
		_rig.set_bone_pose_rotation(leg.lower,Quaternion(Vector3.RIGHT,lower))
		_rig.set_bone_pose_rotation(leg.paw,Quaternion(Vector3.RIGHT,-upper-lower))
		_keys.append({"paw":leg.paw,"id":leg.label,"stance":stance,"target":Vector3(hip.x,_sole+height,hip.z+z),
			"requested_swing_height_m":height,"reach_clamped":absf(reach-distance)>.000001})
	_rig.force_update_all_bone_transforms()
	return true


func contacts() -> Array[Dictionary]:
	var out: Array[Dictionary]=[]
	for f: Dictionary in _keys:
		var position := _rig.get_bone_global_pose(f.paw).origin
		var result := f.duplicate()
		result["posed"]=position
		result["sole_clearance_m"]=position.y-_sole
		out.append(result)
	return out


func inventory() -> Dictionary:
	return {"ready":_valid,"id":_id,"species":_species,"error":_last_error,"lod":_active,
		"period_s":_period,"stance_fraction":STANCE,"nominal_stride_m":_stride,
		"nominal_walk_mps":_stride/(_period*STANCE) if _valid else 0.0,"nominal_swing_lift_m":_lift,
		"bone_count":_rig.get_bone_count() if _valid else 0,"mesh_surfaces":_view.mesh.get_surface_count() if _valid else 0,
		"scope":SCOPE,"unit_m":1.0,"visual_only":true,"autonomous_behavior":false,
		"terrain_contact_authority":false}


func mesh_for_lod(which: int) -> ArrayMesh:
	return _meshes[which] if _valid and which>=0 and which<=1 else null


func export_skinned_preview() -> Dictionary:
	## Exact CPU reconstruction of the unit-weight Godot mesh/skin pose, no camera.
	if not _valid:
		return {}
	var arr := _meshes[_active].surface_get_arrays(0)
	var source_vert: PackedVector3Array=arr[Mesh.ARRAY_VERTEX]
	var source_normal: PackedVector3Array=arr[Mesh.ARRAY_NORMAL]
	var source_col: PackedColorArray=arr[Mesh.ARRAY_COLOR]
	var source_bones: PackedInt32Array=arr[Mesh.ARRAY_BONES]
	var verts: Array=[]
	var colors: Array=[]
	var norms: Array=[]
	for i: int in range(source_vert.size()):
		var binding:=source_bones[i*4]
		var bone:=_skin.get_bind_bone(binding)
		if bone<0:
			bone=_rig.find_bone(_skin.get_bind_name(binding))
		if bone<0:
			return {}
		var posed_transform:=_rig.get_bone_global_pose(bone)*_skin.get_bind_pose(binding)
		var world:=posed_transform*source_vert[i]
		var n:=posed_transform.basis*source_normal[i]
		var c:=source_col[i]
		verts.append([world.x,world.y,world.z])
		norms.append([n.x,n.y,n.z])
		colors.append([c.r,c.g,c.b,c.a])
	return {"species":_species,"lod":_active,"verts":verts,"normals":norms,"colors":colors,
		"indices":Array(arr[Mesh.ARRAY_INDEX]),"units":"metres","no_collision":true}

extends Node3D
## Original OROM civic art reused in an isolated, read-only district visit.
## Not a surveyed copy of actual Panj building placements or a save destination.
const Rural = preload("res://game/rural_layout.gd")
const ContactCatalog = preload("world_contact_catalog.gd")
const CivicNearPolicy = preload("civic_near_policy.gd")
const Town = preload("res://game/chashmasor_town.gd")
const School = preload("res://assets/school/school_site.gd")
const Reception = preload("res://assets/reception/reception_site.gd")
const Hospital = preload("res://assets/hospital/hospital_site.gd")
const Bazaar = preload("res://assets/bazaar/bazaar_site.gd")
const Storefront = preload("res://assets/storefronts/storefront_site.gd")
const SchoolApproach = preload("res://game/school_approach.gd")
const HospitalApproach = preload("res://game/hospital_approach.gd")
const ARRIVAL_SURFACE = preload("panj_arrival_surface.gdshader")
const STREET_AGGREGATE = preload("res://assets/yozgand_real/road_aggregate.webp")
const LEGACY_ARRIVAL := Vector3(280.0, 92.0, 1572.0)
const STREET_HALF_WIDTH := 4.15
const SCHOOL_GATE_SIZE := 0.95
# Exact geometry envelope and authored lane profile for both material contact
# classification and the existing asphalt art. The wide envelope itself also
# carries median, curb and fading shoulders; it is NOT all drivable asphalt.
const APPROACH_RINGS := [Vector2(-.014,STREET_HALF_WIDTH),Vector2(.15,5.20),
	Vector2(2.65,16.75),Vector2(11.,20.),Vector2(25.,20.)]
const APPROACH_STATIONS := Vector4(2.8,8.,13.,19.)
const APPROACH_EAST := Vector4(2.35,10.,12.25,13.10)
const APPROACH_WEST := Vector4(2.10,8.50,12.2,13.45)
const APPROACH_ASPHALT := Vector4(.15,3.75,4.50,2.16) # blend start/end, half-widths

var lower_homes_enabled := false # Enabled only on the current standalone district, never the legacy visit.
var built := false
var _requested := false
var prepared := false
var approach_origin := Vector3.ZERO
var art := {}
var buildings: Array[Node3D] = [] # Optional legacy house proxies are absent in the isolated civic court.
var gates := {}
var arrival_surface_min := -0.005
# The shaped pad, its triangle collider, walker queries, and connecting asphalt
# sample the same rows. Generated once on first civic build, never per render.
var terrain_floor: Callable
const PAD_COLUMNS := 64
const PAD_ROWS: Array[float] = [-.08,0.,.5,1.,1.5,2.,2.5,3.,4.,5.,6.,8.,10.,12.,14.,18.,23.,30.,38.,46.,54.,62.,70.,78.,86.,94.,102.,108.,111.,113.,114.,115.,116.,117.,118.]
var _pad_heights := PackedFloat32Array()

func _pad_weight(x: float, s: float) -> float:
	# Keep the market, standing buildings and entries precisely where they are.
	# Only the unoccupied border of the civic formation slopes into the DSM.
	var side := smoothstep(0., 10., 69. - absf(x))
	var back := smoothstep(0., 5., 118. - s)
	# Preserve the mature grove (trunks start at s=5.38 m) and original
	# pedestrian furniture. Their planting beds are already on level ground.
	var central_rise := smoothstep(.4,4.75,s)
	var broad_rise := smoothstep(0.,12.,s-3.)
	var front := lerpf(central_rise,broad_rise,smoothstep(30.,39.,absf(x)))
	var mouth := 1. - smoothstep(4.55 + maxf(s,0.) * 1.42, 9. + maxf(s,0.) * 1.52, absf(x))
	return side * back * maxf(front, mouth)

func _pad_vertex(x: float, s: float) -> float:
	var weight := _pad_weight(x, s)
	if weight >= .99999 or not terrain_floor.is_valid(): return arrival_surface_min
	var world := to_global(Vector3(x, 0., -s))
	var exterior := float(terrain_floor.call(Vector2(world.x, world.z))) - approach_origin.y
	return lerpf(exterior, arrival_surface_min, weight)

func _prepare_grade() -> void:
	if not _pad_heights.is_empty(): return
	_pad_heights.resize(PAD_ROWS.size() * (PAD_COLUMNS + 1))
	for i in PAD_ROWS.size():
		var s := float(PAD_ROWS[i])
		var width := _half_width(maxf(0.,s))
		for j in PAD_COLUMNS + 1:
			var x := lerpf(-width,width,float(j)/PAD_COLUMNS)
			_pad_heights[i * (PAD_COLUMNS + 1) + j] = _pad_vertex(x,s)

func pad_support_at(p: Vector2) -> float:
	# Evaluate the very same triangle drawn and collided. The width of the
	# entry changes between rows; a rectangular bilinear lookup is incorrect.
	var s := -p.y
	if s < PAD_ROWS[0] or s > PAD_ROWS[-1]: return NAN
	_prepare_grade()
	var i := clampi(PAD_ROWS.bsearch(s)-1,0,PAD_ROWS.size()-2)
	var a := float(PAD_ROWS[i]); var b := float(PAD_ROWS[i+1])
	var f := clampf((s-a)/(b-a),0.,1.)
	var wa := _half_width(maxf(a,0.)); var wb := _half_width(maxf(b,0.))
	var width := lerpf(wa,wb,f)
	if absf(p.x)>width+.002: return NAN
	var column := clampi(floori((p.x+width)*PAD_COLUMNS/(2.*width)),0,PAD_COLUMNS-1)
	var u := float(column)/PAD_COLUMNS
	var xa := lerpf(-wa,wa,u); var xb := lerpf(-wb,wb,u)
	var da := 2.*wa/PAD_COLUMNS; var db := 2.*wb/PAD_COLUMNS
	var dx := clampf(p.x-lerpf(xa,xb,f),0.,lerpf(da,db,f))
	var k := i*(PAD_COLUMNS+1)+column
	var z0 := _pad_heights[k]; var z1 := _pad_heights[k+1]
	var z2 := _pad_heights[k+PAD_COLUMNS+1]; var z3 := _pad_heights[k+PAD_COLUMNS+2]
	var h := 0.
	if dx <= f*db:
		h = z0*(1.-f) + z2*(f-dx/db) + z3*dx/db
	else:
		var t := clampf((dx-f*db)/da,0.,1.-f)
		h = z0*(1.-f-t) + z1*t + z3*f
	return approach_origin.y+h

var yard_report: Dictionary = {}
# Primary district detected by its handset owner; standalone tests may opt in.
# The old private visit/archived host deliberately remains radius-based.
var camera_aware_civic := false
# Physics/footstep mapping is opt-in from the primary Solo visit only.
var solo_arrival_contact_enabled := false
# Precise fixed civic props are not a weather, curb or network feature.
var matching_public_prop_contacts_enabled := false

func _ready()->void:
	set_process(false)

func prepare(endpoint: Vector3, previous: Vector3) -> bool:
	if prepared or not endpoint.is_finite() or not previous.is_finite():
		return false
	var heading := Vector3(endpoint.x - previous.x, 0.0, endpoint.z - previous.z)
	if heading.length_squared() < 0.01:
		return false
	heading = heading.normalized()
	approach_origin = endpoint
	position = endpoint
	rotation.y = atan2(-heading.x, -heading.z)
	prepared = true
	return true

func contains_position(at: Vector3) -> bool:
	if not prepared or not at.is_finite() or not is_inside_tree():
		return false
	var p := to_local(at)
	return p.z <= 1.4 and p.z >= -117.0 and absf(p.x) <= _half_width(maxf(0.0, -p.z)) - 0.2

func contains_ground(x: float, z: float) -> bool:
	if not prepared or not is_inside_tree(): return false
	var p:=to_local(Vector3(x,approach_origin.y,z))
	if -p.z<PAD_ROWS[0] or -p.z>PAD_ROWS[-1]: return false
	var s:=-p.z
	var i:=clampi(PAD_ROWS.bsearch(s)-1,0,PAD_ROWS.size()-2)
	var t:=(s-PAD_ROWS[i])/(PAD_ROWS[i+1]-PAD_ROWS[i])
	return absf(p.x)<=lerpf(_half_width(maxf(0.,PAD_ROWS[i])),_half_width(maxf(0.,PAD_ROWS[i+1])),t)+.002

func height_at(x: float, z: float) -> float:
	if not prepared or not is_inside_tree(): return NAN
	var p:=to_local(Vector3(x,approach_origin.y,z))
	return pad_support_at(Vector2(p.x,p.z))

func update_focus(at: Vector3) -> void:
	if not prepared or not is_inside_tree() or not at.is_finite():
		return
	var r := Vector2(at.x - approach_origin.x, at.z - approach_origin.z).length()
	if not built and not _requested and r < 290.0:
		_requested = true
		_build_in_stages.call_deferred()
	if built and r < 235.0:
		for building in art.values():
			building.set_camera_sources(_current_cameras())
			building.update_for_observer(at)

func _current_cameras() -> Array[Camera3D]:
	var list: Array[Camera3D] = []
	var c: Camera3D = get_viewport().get_camera_3d()
	if is_instance_valid(c):
		list.append(c)
	var handset := get_viewport().get_node_or_null("DistrictHandset")
	if is_instance_valid(handset):
		var phone := handset.get("phone") as Node
		if is_instance_valid(phone):
			var lens := phone.get("lens") as Camera3D
			var feed := phone.get("camera_viewport") as SubViewport
			if is_instance_valid(lens) and is_instance_valid(feed) and feed.render_target_update_mode != SubViewport.UPDATE_DISABLED and lens != c:
				list.append(lens)
	return list

func _live_viewer_position() -> Vector3:
	var handset := get_viewport().get_node_or_null("DistrictHandset")
	if is_instance_valid(handset):
		var actor := handset.get("actor") as Node3D
		if is_instance_valid(actor):
			return actor.global_position
	return Vector3.INF

func build_now() -> bool:
	if not prepared or built or not is_inside_tree() or _requested:
		return false
	_requested = true
	_build_floor()
	_build_realm()
	_build_schools()
	_build_hospital()
	_build_shops()
	_build_lower_homes()
	built = true
	return true

var _build_phase:=-1
var _realm_stage:Node3D

func _build_in_stages() -> void:
	if not is_inside_tree():return
	_build_floor()
	_build_phase=0
	set_process(true)

func _process(_delta:float)->void:
	match _build_phase:
		0:
			_realm_stage=_new_realm()
			_realm_stage.begin_visit_build(_current_cameras)
		1:
			if not _realm_stage.advance_visit_build():return
		2: _build_schools()
		3: _build_hospital()
		4: _build_shops()
		5:
			_build_lower_homes()
			built=true
		_: return
	_build_phase+=1
	if built:set_process(false)

func _build_realm() -> void:
	_new_realm().build(_current_cameras)

var _pavement_wetness := 0.0
var _arrival_paving_finish: ShaderMaterial

func set_pavement_wetness(value: float) -> void:
	_pavement_wetness = value
	if is_instance_valid(_arrival_paving_finish):
		_arrival_paving_finish.set_shader_parameter(&"district_pavement_wetness", value)

func _new_realm() -> Node3D:
	var town: Node3D = Town.new()
	town.name = "PanjPublicRealm"
	town.locality_text = "Панҷ"
	town.use_panj_stone_detail = true
	town.solo_panj_curb_support = solo_arrival_contact_enabled
	town.matching_panj_prop_contacts = matching_public_prop_contacts_enabled
	town.position = Vector3(280.0, 92.0, 1530.0) - LEGACY_ARRIVAL
	add_child(town)
	return town

func _build_schools() -> void:
	var school := _place(School.new(), Rural.CHASHMASOR_SCHOOL)
	school.add_child(_school_entry_walk())
	if bool(get_viewport().get_meta(&"orom_ultra",false)):
		_add_school_vines(school)
	var police := _place(Reception.new(), Rural.CHASHMASOR_PUBLIC_RECEPTION)
	var walk := SchoolApproach.build(7.84, 17.0, SCHOOL_GATE_SIZE, "ReceptionFootpath")
	var stone := ShaderMaterial.new()
	stone.shader = preload("panj_reception_footpath.gdshader")
	stone.set_shader_parameter("local_mineral", preload("res://assets/yozgand_real/materials/packed_ground.webp"))
	walk.mesh.surface_set_material(0, stone)
	police.add_child(walk)

func _add_school_vines(school: Node3D) -> void:
	# Explicitly listed in the Android export. Cold High/Medium/Low must not upload the mesh.
	const VINES := "res://game/yozgand/panj_school_vines.res"
	if not ResourceLoader.exists(VINES):return
	var mesh := ResourceLoader.load(VINES) as ArrayMesh
	if mesh == null:return
	var trellis:=MeshInstance3D.new()
	trellis.name="PanjSchoolVineTrellis"
	trellis.mesh=mesh
	# Single opaque, static surface. No alpha covers, animation, extra collider or continuous CPU cost.
	trellis.visibility_range_end=40.
	trellis.visibility_range_end_margin=3.
	school.add_child(trellis)

# A school footpath is already covered by the civic floor collider. This replaces
# its translucent gravel shell; no collision, per-frame work, decals or extra pass.
func _school_entry_walk() -> MeshInstance3D:
	var mesh := SurfaceTool.new()
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Metre coordinates in school space. Start just beyond the bottom step; widen
	# only at the door apron and road junction. The outer bevel returns to the soil.
	var spans := [Vector2(6.31,1.43),Vector2(7.06,1.20),Vector2(15.82,1.20),Vector2(17.0,1.38)]
	for j in spans.size()-1:
		var a:Vector2=spans[j]
		var b:Vector2=spans[j+1]
		for i in 3:
			var edge := [-1.0,-.978,.978,1.0]
			for k in [Vector2i(i,0),Vector2i(i+1,0),Vector2i(i+1,1),Vector2i(i,0),Vector2i(i+1,1),Vector2i(i,1)]:
				var t := a if k.y==0 else b
				var x :float=t.y*float(edge[k.x])
				var y := .008 if k.x in [0,3] else .032
				mesh.set_uv(Vector2(x,t.x))
				mesh.set_uv2(Vector2(t.y,0.0))
				mesh.add_vertex(Vector3(x,y,t.x))
	mesh.generate_normals()
	mesh.index()
	var surface := MeshInstance3D.new()
	surface.name="SchoolFootpath"
	surface.mesh=mesh.commit()
	surface.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var finish:=ShaderMaterial.new()
	finish.shader=preload("panj_school_pavers.gdshader")
	finish.set_shader_parameter("stone_tile",preload("res://assets/yozgand_real/materials/packed_ground.webp"))
	surface.material_override=finish
	return surface

func _build_lower_homes() -> void:
	if not lower_homes_enabled:return
	# Only stream mesh/colliders on arrival. No per-frame housing code, new textures,
	# door prompts or interiors. Explicitly listed for Android resource export.
	var packed := load("res://game/yozgand/panj_lower_homes.scn") as PackedScene
	if packed != null:
		var lane:=packed.instantiate()
		add_child(lane)
		var walk:=lane.get_node_or_null("NeighbourhoodFootpath") as MeshInstance3D
		if walk:
			# The source texture is channel-packed mineral, not a colour image.
			# Give the old footpath a mineral finish without moving its edges.
			var finish:=ShaderMaterial.new()
			finish.shader=preload("res://game/yozgand/panj_housing_walk.gdshader")
			finish.set_shader_parameter("mineral",preload("res://assets/yozgand_real/materials/packed_ground.webp"))
			walk.material_override=finish

func _build_hospital() -> void:
	var hospital := _place(Hospital.new(), Rural.CHASHMASOR_HOSPITAL)
	var d: Dictionary = Rural.CHASHMASOR_HOSPITAL
	var hospital_path: Array[Vector3] = [_ref(d.road_link), _ref(d.approach_turn), _ref(d.entrance)]
	var grade := func(_x: float, _z: float) -> float: return approach_origin.y
	hospital.add_child(HospitalApproach.build(hospital_path, hospital, grade))

func _build_shops() -> void:
	var market := _place(Bazaar.new(), Rural.CHASHMASOR_BAZAAR)
	# Shared source art is named for Chashmasor. Only the real Panj mount
	# has these nameplates; preserve the original town, geometry and sign boxes.
	var fascias:=MeshInstance3D.new()
	fascias.name="PanjMarketEnamel"
	fascias.mesh=preload("res://game/yozgand/panj_market_fascias.res")
	fascias.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fascias.visibility_range_end=115.
	market.add_child(fascias)
	_place(Storefront.new("pharmacy"), Rural.CHASHMASOR_PHARMACY)
	_place(Storefront.new("grocery"), Rural.CHASHMASOR_SHOP)
	var yards: Node3D = preload("res://assets/yozgand_real/courtyard_set.gd").new()
	yards.name = "PanjMarketShoulders"
	add_child(yards)
	yard_report = yards.build_panj(LEGACY_ARRIVAL, Rural.CHASHMASOR_STREETS, Rural.CHASHMASOR_WALKS, [Rural.CHASHMASOR_SCHOOL, Rural.CHASHMASOR_PUBLIC_RECEPTION, Rural.CHASHMASOR_HOSPITAL, Rural.CHASHMASOR_BAZAAR, Rural.CHASHMASOR_PHARMACY, Rural.CHASHMASOR_SHOP])

func _ref(p: Vector3) -> Vector3:
	return to_global(p - LEGACY_ARRIVAL)

var _solo_contact_catalog := false
func enable_solo_contact_catalog()->void:
	_solo_contact_catalog=true
	# Compatibility with immediate desktop/test builds. Stock arrival is staged.
	for kind:String in art:ContactCatalog.tag_panj(art[kind],kind)

func _place(building: Node3D, d: Dictionary) -> Node3D:
	building.name = str(d.kind).capitalize().replace(" ", "")
	building.position = d.position - LEGACY_ARRIVAL
	building.rotation.y = float(d.yaw)
	if camera_aware_civic or is_instance_valid(get_viewport().get_node_or_null("DistrictHandset")):
		building.near_policy = CivicNearPolicy.new(_current_cameras, _live_viewer_position)
	building.set_camera_sources(_current_cameras())
	building.child_entered_tree.connect(_filter_near_model)
	add_child(building)
	building.update_for_observer(approach_origin)
	if _solo_contact_catalog:ContactCatalog.tag_panj(building,str(d.kind))
	art[str(d.kind)] = building
	gates[str(d.kind)] = _ref(d.entrance)
	return building

func _filter_near_model(model: Node) -> void:
	# The six approved sites stream a distinctly named near scene. Keep cheap
	# far shells, signage colors, glass, genuine emitters and physics intact.
	if not String(model.name).ends_with("Near"):
		return
	# The landscape picture is a study of Tajikistan, not a survey of Panj or
	# a label for the archived settlement. Mount its caption on this near model
	# so a distant unloaded room cannot leave a hanging inscription.
	if model is Node3D and is_instance_valid(model.get_parent()) and model.get_parent().get_script()==School:
		var caption:=MeshInstance3D.new()
		caption.name="PanjSchoolMuralCaption"
		caption.mesh=preload("res://game/yozgand/panj_school_mural_caption.res")
		caption.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		caption.visibility_range_end=20.
		model.add_child(caption)
	var meshes: Array[Node] = model.find_children("*", "MeshInstance3D", true, false)
	if model is MeshInstance3D:
		meshes.push_front(model)
	# Only this live scene retains copies. A district-wide material dictionary
	# would pin the near scene's shared textures after the mesh is evicted.
	var civic_filtered: Dictionary = {}
	for n: Node in meshes:
		var mesh := n as MeshInstance3D
		if mesh.mesh == null: continue
		for k in mesh.mesh.get_surface_count():
			var authored := mesh.get_active_material(k) as StandardMaterial3D
			if authored == null: continue
			var label:=authored.resource_name
			# Only explicit native exterior groups qualify, never mixed atlas
			# surfaces, classroom furniture or an arbitrary similarly named material.
			var outside:=label.begins_with("OROM.") and ".EXT." in label
			var glass:=((outside and label.ends_with(".Glazing")) or label=="Smoky blue window") and authored.transparency!=BaseMaterial3D.TRANSPARENCY_DISABLED
			var atlas:=authored.albedo_texture!=null and authored.texture_filter==BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			if not (atlas or glass or outside): continue
			if not civic_filtered.has(authored):
				var finish := authored.duplicate() as StandardMaterial3D
				if atlas:finish.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
				# Preserve authored normals/roughness/metal maps, emission, opacity
				# and all lights. Strengthen only actual exterior millwork/mineral relief.
				if outside and finish.normal_enabled and finish.normal_texture!=null:
					if label.ends_with(".Weathered_render") or label.ends_with(".Mineral"):
						finish.normal_scale=clampf(finish.normal_scale*1.14,0.0,1.30)
					elif label.ends_with(".Joinery") or label.ends_with(".Folded_metal"):
						finish.normal_scale=clampf(finish.normal_scale*1.09,0.0,1.25)
				if glass:
					# Dielectric glazing reflects real lighting without adding a
					# reflection probe, alpha layer, or another draw call.
					finish.metallic=0.
					finish.metallic_specular=.5
					finish.roughness=clampf(authored.roughness*.78,.095,.205)
				civic_filtered[authored] = finish
			mesh.set_surface_override_material(k, civic_filtered[authored])

func _half_width(s: float) -> float:
	# Full civic pad beyond first metres; small landing seam does not block either lane.
	return lerpf(STREET_HALF_WIDTH, 69.0, smoothstep(0.0, 3.0, s))

func _approach_lane(s:float,widths:Vector4)->float:
	var k:=APPROACH_STATIONS
	if s<k.x:return lerpf(0.,widths.x,s/k.x)
	if s<k.y:return lerpf(widths.x,widths.y,(s-k.x)/(k.y-k.x))
	if s<k.z:return lerpf(widths.y,widths.z,(s-k.y)/(k.z-k.y))
	return lerpf(widths.z,widths.w,clampf((s-k.z)/(k.w-k.z),0.,1.))

func arrival_asphalt_at(at:Vector3)->bool:
	if not prepared or not at.is_finite():return false
	var p:=to_local(at)
	var s:=-p.z
	if absf(p.y)>.35 or s<APPROACH_RINGS[0].x or s>APPROACH_RINGS[-1].x:return false
	var x:=absf(p.x)
	var inside:=false
	for i in range(1,APPROACH_RINGS.size()):
		var a:Vector2=APPROACH_RINGS[i-1];var b:Vector2=APPROACH_RINGS[i]
		if s>b.x:continue
		inside=x<=lerpf(a.y,b.y,(s-a.x)/(b.x-a.x))
		break
	if not inside:return false
	# The opaque weave feathers back into older lanes at both ends. Those
	# meet the legacy road map, which remains responsible beyond this core.
	var ahead:=maxf(s,0.)
	if ahead<3.9 or ahead>19.:return false
	var sides:=APPROACH_WEST if p.x<0. else APPROACH_EAST
	var normalizer:=Vector2(1.,(_approach_lane(ahead+.04,sides)-_approach_lane(ahead-.04,sides))*12.5).length()
	var section:=APPROACH_ASPHALT
	var limit:=lerpf(section.z,section.w,smoothstep(section.x,section.y,ahead))
	# Classification is a stable physical road, not texture-noise-dependent.
	# Leave the shader's narrow visual shoulder transition to the original map.
	return absf(x-_approach_lane(ahead,sides))/normalizer<=limit-.18

func _build_floor() -> void:
	var base := _arrival_material(true)
	var road := _arrival_material(false)
	_arrival_paving_finish = road
	road.set_shader_parameter(&"district_pavement_wetness", _pavement_wetness)
	var pad := SurfaceTool.new()
	_prepare_grade()
	pad.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Four continuous surface samples per quad; no duplicate ramp colliders.
	for i in PAD_ROWS.size():
		var s:=float(PAD_ROWS[i]); var w:=_half_width(maxf(0.,s))
		for j in PAD_COLUMNS+1:
			var x:=lerpf(-w,w,float(j)/PAD_COLUMNS)
			var k:=i*(PAD_COLUMNS+1)+j
			var v:=Vector3(x,_pad_heights[k],-s)
			pad.set_uv(Vector2(x,-s)*.125); pad.add_vertex(v)
	for i in PAD_ROWS.size()-1:
		var j:=0
		while j<PAD_COLUMNS:
			var k:=i*(PAD_COLUMNS+1)+j
			var m:=k+PAD_COLUMNS+1
			var span:=1
			# The core is an exact plane: merge consecutive planar cells,
			# not the sampled curved shoulders. Same UV mapping and collider.
			if absf(_pad_heights[k]-arrival_surface_min)<.000001 and absf(_pad_heights[m]-arrival_surface_min)<.000001 and absf(_pad_heights[k+1]-arrival_surface_min)<.000001 and absf(_pad_heights[m+1]-arrival_surface_min)<.000001:
				while j+span<PAD_COLUMNS and absf(_pad_heights[k+span+1]-arrival_surface_min)<.000001 and absf(_pad_heights[m+span+1]-arrival_surface_min)<.000001: span+=1
			for ix:int in [k,m,m+span,k,m+span,k+span]: pad.add_index(ix)
			j+=span
	pad.generate_normals()
	var ground := MeshInstance3D.new()
	ground.name = "CivicPad"
	ground.mesh = pad.commit()
	ground.material_override = base
	add_child(ground)
	var body := StaticBody3D.new()
	body.name = "PadSupport"
	body.collision_layer = 1
	body.collision_mask = 0
	add_child(body)
	var col := CollisionShape3D.new()
	col.shape = ground.mesh.create_trimesh_shape()
	body.add_child(col)
	var approach := SurfaceTool.new()
	approach.begin(Mesh.PRIMITIVE_TRIANGLES)
	# The road has no new collision; only the existing panel supports travel.
	# Match the old paved civic plane where it reaches this fan and dither
	# the far lip into the original bypasses. Width follows existing pad.
	var limits:Vector2=APPROACH_RINGS[0]
	for i in range(1,APPROACH_RINGS.size()):
		var edge:Vector2=APPROACH_RINGS[i]
		_strip(approach,limits.x,edge.x,limits.y,edge.y,0.024)
		limits=edge
	approach.generate_normals()
	var line := MeshInstance3D.new()
	line.name = "ArrivalPaving"
	line.mesh = approach.commit()
	line.material_override = road
	line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(line);preload("res://game/people/shoe_support.gd").install(line)

func _arrival_material(ground_only: bool) -> ShaderMaterial:
	var m:=ShaderMaterial.new()
	m.shader=ARRIVAL_SURFACE
	m.set_shader_parameter("aggregate_tile",STREET_AGGREGATE)
	m.set_shader_parameter("actual_aggregate",preload("res://assets/yozgand_real/materials/packed_ground.webp"))
	m.set_shader_parameter("road_asphalt_detail",preload("res://assets/yozgand_real/materials/road_asphalt_2k.webp"))
	m.set_shader_parameter("road_gravel_detail",preload("res://assets/yozgand_real/materials/road_gravel_2k.webp"))
	m.set_shader_parameter("road_photo_ready",true)
	m.set_shader_parameter("ground_only",ground_only)
	m.set_shader_parameter("approach_stations",APPROACH_STATIONS)
	m.set_shader_parameter("approach_east",APPROACH_EAST)
	m.set_shader_parameter("approach_west",APPROACH_WEST)
	m.set_shader_parameter("approach_asphalt",APPROACH_ASPHALT)
	return m

func _strip(out: SurfaceTool, a: float, b: float, wa: float, wb: float, y: float) -> void:
	var p := Vector3(-wa,y,-a)
	var q := Vector3(wa,y,-a)
	var u := Vector3(-wb,y,-b)
	var v := Vector3(wb,y,-b)
	for e: Vector3 in [p,u,v,p,v,q]:
		out.set_uv(Vector2(e.x,e.z)*.125)
		out.add_vertex(e)


func shape_underlay(x: float, z: float, current: float) -> float:
	var p := to_local(Vector3(x, approach_origin.y, z))
	# 15 m source terrain triangles must stay below the whole game-realm pad.
	# Leave the last road sections unchanged. Blend beyond the developed area.
	var lateral := smoothstep(73.0, 105.0, absf(p.x))
	var long_edge := maxf(smoothstep(122.0, 153.0, -p.z), smoothstep(4.0, 17.0, p.z))
	var t := 1.0 - maxf(lateral, long_edge)
	return lerpf(current, minf(current, approach_origin.y - 0.30), t)

extends RefCounted
## District park: display-only model cache. Chassis, contact, hit boxes and the
## physical wheel transforms all remain owned by the LR127 vehicle.
const ART := "res://assets/yozgand_fleet/"
const HUB_NAMES := ["front_left", "front_right", "rear_left", "rear_right"]
const ASTRA_WHEELS := ["WheelFL", "WheelFR", "WheelRL", "WheelRR"]
const ASTRA := "opel_astra_g"
const COROLLA := "toyota_corolla_s_2012"
const BMW := preload("../../../bmw_m5_cs.gd")
const PORSCHE := preload("../../../porsche_911_gt3_rs.gd")
const RURAL := preload("../../../district_rural_player.gd")
const NEXIA := preload("../../../district_nexia_player.gd")
const TrafficLamps:=preload("../../../district_traffic_lamps.gd")
var _traffic_lamp_cache:Dictionary={}
const LiveInstruments:=preload("../../../district_live_instruments.gd")
var _instrument_cache:Dictionary={}
const SourceSteering:=preload("../../../district_source_steering.gd")
var _steering_cache:Dictionary={}
const INSTRUMENTS := ["Steering", "NeedleSpeed", "NeedleRPM", "NeedleFuel", "GearLever"]
var models: Dictionary = {}
var bmw_scene:PackedScene
var porsche_far_scene:PackedScene
var porsche_near_scene:PackedScene
var palette: Dictionary = {}
var _cache: Dictionary = {}
var _paint_cache: Dictionary = {}
const COROLLA_LOW_BEAM_NODES := ["Corolla_LowBeam_Emitter_L", "Corolla_LowBeam_Emitter_R"]
var _corolla_emitter_on: Dictionary = {}
# The original lamp surface is a 10-cm faceted bowl, not a self-lit white disc.
# Position is car asset local (the rim has no UVs). Only these two authored
# meshes use this material. Dark parts retain metal response and environment.
var _corolla_bowl_shader:Shader
const COROLLA_BOWL_CODE:="""
shader_type spatial;
render_mode cull_disabled;
uniform vec4 al_source:source_color;
uniform float metal;
uniform float rough;
uniform float strength;
varying vec2 ellipse;
void vertex(){
 vec2 bend=vec2(abs(VERTEX.x)-.71279,VERTEX.z+2.03417);
 ellipse=vec2(dot(bend,vec2(.86,.51))/.058,(VERTEX.y-.6801)/.0555);
}
void fragment(){
 float r2=dot(ellipse,ellipse);
 float filament=exp(-r2*48.);
 float scatter=exp(-r2*5.5);
 float flank=abs(dot(normalize(NORMAL),normalize(VIEW)));
 float reveal=.12*pow(flank,8.)*(1.-smoothstep(.35,1.,r2));
 ALBEDO=al_source.rgb;METALLIC=metal;ROUGHNESS=rough;
 EMISSION=vec3(1.,.86,.62)*strength*(3.8*filament+1.34*scatter+reveal);
}
"""

var _optic_shader:Shader
var _optics:Dictionary={}
# Source Code30 packs merge active and passive chambers into existing surfaces.
# Mask in authored mesh coordinates. In particular Toyota uses ONE material
# for front reflectors, fog bowls and bits of the rear: never light all of it.
const OPTIC_SURFACE := """
shader_type spatial;
render_mode cull_disabled;
uniform vec4 base : source_color;
uniform float metal;
uniform float rough;
uniform float spec;
uniform float coat;
uniform float coat_r;
uniform float level;
uniform bool toyota;
uniform bool housing;
varying vec3 local_p;
void vertex(){local_p=VERTEX;}
void fragment(){
 ALBEDO=base.rgb;METALLIC=metal;ROUGHNESS=rough;SPECULAR=spec;CLEARCOAT=coat;CLEARCOAT_ROUGHNESS=coat_r;
 float front=toyota ? step(local_p.z,-1.65) : step(1.65,abs(local_p.z));
 float axle=abs(local_p.x);
 float side=1.-smoothstep(.08,.15,abs(axle-(toyota?.74:.63)));
 float inner=1.-smoothstep(.05,.11,abs(axle-(toyota?.60:.49)));
 float area=front*smoothstep(.51,.57,local_p.y);
 float emitted=area*(2.9*side+4.0*inner*step(1.5,level));
 // Corolla far simplification closes the bowls with a black, opaque housing.
 // Locate only the two optical apertures on that existing surface. Bumper,
 // grille, interior, fog lamps and the transparent glazing remain unlit.
 if(housing){
  float low_r=length((vec2(axle,local_p.y)-vec2(.716,.690))/vec2(.067,.038));
  float high_r=length((vec2(axle,local_p.y)-vec2(.633,.683))/vec2(.048,.032));
  emitted=step(local_p.z,-1.92)*(2.9*(1.-smoothstep(.72,1.,low_r))+4.0*(1.-smoothstep(.70,1.,high_r))*step(1.5,level));
 }
 EMISSION=vec3(1.,.91,.69)*emitted;
}
"""
# The parked-lane texture is only opened for High/Ultra Astra enamel; both LODs share it.
var allow_lane_coat := false
var lane_coat_day := true
var _coat_atlas: Texture2D
var _coat_shader: Shader
var _coat_cache: Dictionary = {}
var allow_cabin_finish := false
var _cabin_finish_cache: Dictionary = {}
var _impact_day: Array[WeakRef] = []
const IMPACT_FINISH := preload("./impact_finish.gdshader")
const DAMAGE_UNIFORMS := ["impact_front", "impact_rear", "impact_left", "impact_right"]

func set_lane_day(enabled: bool) -> void:
	lane_coat_day = enabled
	for material: ShaderMaterial in _coat_cache.values():
		material.set_shader_parameter("local_day", enabled)
	for i in range(_impact_day.size()-1,-1,-1):
		var affected := _impact_day[i].get_ref() as ShaderMaterial
		if is_instance_valid(affected):
			affected.set_shader_parameter("local_day", enabled)
		else:
			_impact_day.remove_at(i)


func _init() -> void:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(ART + "art_index.json"))
	if parsed is Dictionary and parsed.get("schema") == "orom.district.art/1":
		models = parsed.models
		palette = parsed.palette_hex
	if ResourceLoader.exists(BMW.ASSET_PATH,"PackedScene"):
		models[BMW.MODEL]={"radius":.351507,"seat":Array([BMW.SEATS[0].x,BMW.SEATS[0].y,BMW.SEATS[0].z])}
	if ResourceLoader.exists(PORSCHE.FAR_PATH,"PackedScene") and ResourceLoader.exists(PORSCHE.NEAR_PATH,"PackedScene"):
		models[PORSCHE.MODEL]={"radius":PORSCHE.LOADED_RADII.y,"seat":Array([PORSCHE.SEATS[0].x,PORSCHE.SEATS[0].y,PORSCHE.SEATS[0].z])}
	if NEXIA.available():
		models[NEXIA.MODEL]={"radius":NEXIA.RADIUS,"seat":Array([NEXIA.SEATS[0].x,NEXIA.SEATS[0].y,NEXIA.SEATS[0].z])}
	for model:String in RURAL.PROFILES:
		if RURAL.available(model):
			var p:Dictionary=RURAL.PROFILES[model]
			models[model]={"radius":p.radius,"seat":[p.seat.x,p.seat.y,p.seat.z]}

func _source(model: String, role: String) -> Node3D:
	var rec: Dictionary = models.get(model, {}).get("files", {}).get(role, {})
	if rec.is_empty():
		return null
	var filename: String = rec.file
	var size := int(rec.size)
	var length := int(rec.packed)
	var start := int(rec.offset)
	if filename != filename.get_file() or not filename.ends_with(".orom") or size < 20 or size > 4_000_000 or length < 1 or length > 2_000_000 or start < 0:
		return null
	var f := FileAccess.open(ART + filename, FileAccess.READ)
	if f == null or start + length > f.get_length():
		return null
	f.seek(start)
	var packed := f.get_buffer(length)
	var mode := FileAccess.COMPRESSION_ZSTD if rec.codec == "zstd" else FileAccess.COMPRESSION_GZIP
	var raw := packed.decompress(size, mode)
	var hash := HashingContext.new()
	if raw.size() != size or hash.start(HashingContext.HASH_SHA256) != OK or hash.update(raw) != OK or hash.finish().hex_encode() != rec.sha256:
		return null
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if doc.append_from_buffer(raw, "", state) != OK:
		return null
	return doc.generate_scene(state) as Node3D

func _meshes(node: Node3D) -> Array:
	var items: Array = node.find_children("*", "MeshInstance3D", true, false)
	if node is MeshInstance3D:
		items.push_front(node)
	return items

func _mesh(model: String, role: String) -> Mesh:
	var key := model + "/" + role
	if not _cache.has(key):
		var root := _source(model, role)
		if root == null:
			return null
		var items := _meshes(root)
		if items.size() == 1:
			_cache[key] = (items[0] as MeshInstance3D).mesh
		root.free()
	return _cache.get(key) as Mesh

func _premium(model: String, role: String) -> Node3D:
	var key := model + "/" + role
	if not _cache.has(key):
		var root := _source(model, role)
		if root == null:
			return null
		if model==COROLLA and role=="premium_near":
			if not LiveInstruments.prepare_corolla(root):
				push_warning("Corolla source needle separation failed; leave original art")
			if not SourceSteering.prepare(root,model,_steering_cache,String(models[model].files[role].sha256)):
				push_warning("Corolla original steering split unavailable; retain source cabin")
		if preload("./urban_finish_batch.gd").VERIFIED.has(models.get(model,{}).get("files",{}).get(role,{}).get("sha256","")):
			preload("./urban_finish_batch.gd").apply(root)
		if model==ASTRA and role=="premium_near":
			_fit_astra_master_tread(root)
		if model==COROLLA and role=="premium_near":
			_fit_corolla_seat_weave(root)
		var scene := PackedScene.new()
		var error := scene.pack(root)
		root.free()
		if error != OK:
			return null
		_cache[key] = scene
	return (_cache[key] as PackedScene).instantiate() as Node3D

# The four driving tyres share one material and renderer mesh. A single baked
# sector repeats 56x. Native imported mip chains avoid GLTFDocument's base-only
# embedded PNGs, runtime readbacks and shimmer; the far LOD never requests them.
func _fit_astra_master_tread(car:Node3D)->void:
	var tire:=car.find_child("Rubber195FL",true,false) as MeshInstance3D
	if tire==null or tire.mesh==null or tire.mesh.get_surface_count()!=1:return
	var mat:=tire.mesh.surface_get_material(0) as StandardMaterial3D
	if mat==null or mat.resource_name!="Astra 195-60R15 master tread":return
	var color:=load("res://assets/astra_wheel/rubber-occlusion.png") as Texture2D
	var normal:=load("res://assets/astra_wheel/tread-normal.png") as Texture2D
	if color==null or normal==null:return
	mat.albedo_texture=color
	mat.normal_texture=normal
	mat.normal_scale=.78
	mat.normal_enabled=true
	mat.texture_repeat=true
	mat.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC

# The supplier's woven panel is already a textured draw with authored seat UVs.
# Replace only its albedo; close, per cached tier, shared between car instances.
# No per-frame work or added materials/surfaces. The distant shell never loads it.
func _fit_corolla_seat_weave(car:Node3D)->void:
	var cabin:=car.find_child("CorollaCabin",true,false) as MeshInstance3D
	if cabin==null or not cabin.mesh is ArrayMesh:return
	for slot in cabin.mesh.get_surface_count():
		var mat:=cabin.mesh.surface_get_material(slot) as StandardMaterial3D
		if mat==null or mat.resource_name!="Cabin · woven" or mat.albedo_texture==null:continue
		var weave:=load("res://assets/corolla_cabin/charcoal_woven.png") as Texture2D
		if weave==null:return
		# The imported materials belong to this freshly parsed GLB, before cache packing.
		mat.albedo_texture=weave
		mat.texture_filter=BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		return

func _mesh_child(parent: Node3D, mesh: Mesh, label: String) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.name = label
	n.mesh = mesh
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(n)
	return n

func _paint(body: MeshInstance3D, label: String, rgb: String, lane := false) -> void:
	for i in body.mesh.get_surface_count():
		var m := body.mesh.surface_get_material(i) as BaseMaterial3D
		if m == null or m.resource_name != label:
			continue
		if lane and allow_lane_coat:
			if _coat_atlas == null:
				_coat_atlas = load("res://game/yozgand/fleet/runtime/stage/parking_radiance.res") as Texture2D
				_coat_shader = load("res://game/yozgand/fleet/runtime/stage/parking_coat.gdshader") as Shader
			if _coat_atlas != null and _coat_shader != null:
				var coat_key := rgb + "/" + str(m.metallic) + "/" + str(m.roughness) + "/" + str(m.metallic_specular)
				if not _coat_cache.has(coat_key):
					var coat := ShaderMaterial.new()
					coat.resource_name = "LaneEnamel"
					coat.shader = _coat_shader
					coat.set_shader_parameter("parking_environment", _coat_atlas)
					coat.set_shader_parameter("enamel", Color(rgb))
					coat.set_shader_parameter("roughness", m.roughness)
					coat.set_shader_parameter("metallic", m.metallic)
					coat.set_shader_parameter("specular", m.metallic_specular)
					coat.set_shader_parameter("local_day", lane_coat_day)
					_coat_cache[coat_key] = coat
				body.set_surface_override_material(i, _coat_cache[coat_key])
				continue
		var key := str(m.get_instance_id()) + "/" + rgb
		if not _paint_cache.has(key):
			var override := m.duplicate() as BaseMaterial3D
			override.albedo_color = Color(rgb)
			_paint_cache[key] = override
		body.set_surface_override_material(i, _paint_cache[key])

func _finish_cabin_mesh(part: MeshInstance3D, model: String) -> void:
	if not allow_cabin_finish or part.mesh == null:
		return
	var molded := ""
	var grip := ""
	if model == ASTRA and part.name in [&"CabinTrim", &"WheelAndHorn"]:
		molded = "Cockpit Grained vinyl"
		grip = "Cockpit Leather"
	elif model == COROLLA and part.name == &"CorollaCabin":
		molded = "Cabin · upper"
		grip = "Cabin · leather"
	else:
		return

	for slot in part.mesh.get_surface_count():
		var source := part.mesh.surface_get_material(slot) as StandardMaterial3D
		if source == null:
			continue
		var key: String = source.resource_name
		if key != molded and key != grip:
			continue
		if source.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED or source.cull_mode != BaseMaterial3D.CULL_DISABLED \
				or source.emission_enabled or source.normal_enabled or source.ao_enabled or source.metallic != 0.0 \
				or source.albedo_texture != null:
			continue
		if not _cabin_finish_cache.has(key):
			# Existing PBR only: tame broad specular reflections without adding
			# a painted grain pattern or changing the authored hue.
			var matte := source.duplicate() as StandardMaterial3D
			matte.resource_name = "Cabin Matte / " + key
			var leather := key == grip
			matte.roughness = .67 if leather else .82
			matte.metallic_specular = .35 if leather else .29
			_cabin_finish_cache[key] = matte
		part.set_surface_override_material(slot, _cabin_finish_cache[key])


func _relative_to(node: Node3D, stop: Node3D) -> Transform3D:
	var pose := Transform3D.IDENTITY
	while node != stop:
		pose = node.transform * pose
		node = node.get_parent_node_3d()
	return pose

# The exported cluster is a 240 degree sweep with 11 divisions of 20 km/h.
# Local +Z is clockwise after the authored column and root transforms.
func update_astra(parts: Dictionary, velocity: Vector3, steering: float, rpm: float, fuel: float, gear: int) -> void:
	if not parts.has("instruments"):
		return
	var controls: Dictionary = parts.instruments
	var kmh := Vector2(velocity.x, velocity.z).length() * 3.6
	controls.NeedleSpeed.rotation.z = deg_to_rad(240.0) * clampf(kmh / 220.0, 0.0, 1.0)
	controls.NeedleRPM.rotation.z = deg_to_rad(240.0) * clampf(rpm / 7000.0, 0.0, 1.0)
	controls.NeedleFuel.rotation.z = deg_to_rad(100.0) * clampf(fuel, 0.0, 1.0)
	controls.Steering.rotation.z = steering * 15.0
	var gate := Vector2.ZERO
	if gear > 0 and gear <= 5:
		gate = Vector2(floori((gear - 1) / 2.0) - 1, 1 if gear % 2 else -1)
	elif gear < 0:
		gate = Vector2(-1.45, 1)
	controls.GearLever.basis = Basis(Vector3.BACK, deg_to_rad(9.0 * gate.x)) * Basis(Vector3.RIGHT, deg_to_rad(11.0 * gate.y))

# Cache only the two steer-independent rear/front surfaces per tier. No
# per-frame traversal, mesh duplication, rear point lights, or extra draw pass.
func _bind_drive_lamps(parts:Dictionary,bound:Node3D,is_far:bool)->void:
	var rows:Array=[]
	var toyota:bool=parts.model==COROLLA
	for mesh:MeshInstance3D in _meshes(bound):
		if mesh.mesh==null:continue
		for slot:int in mesh.mesh.get_surface_count():
			var m:=mesh.mesh.surface_get_material(slot) as StandardMaterial3D
			if m==null:continue
			var front:bool=m.resource_name==("EXT | Optical reflector" if toyota else "Dipped")
			front=front or (toyota and is_far and m.resource_name=="EXT | Textured black bumper polymer")
			var rear:bool=m.resource_name==("EXT | Ruby lens" if toyota else "Stop")
			if front or rear:rows.append([mesh,slot,m,front])
	parts["far_lamps" if is_far else "near_lamps"]=rows
	_apply_drive_lamps(parts,rows)

func _apply_drive_lamps(parts:Dictionary,rows:Array)->void:
	var mode:int=parts.get("beam_level",0)
	var brake:bool=parts.get("service_braking",false)
	for row:Array in rows:
		var mesh:=row[0] as MeshInstance3D
		if not is_instance_valid(mesh):continue
		var m:=row[2] as StandardMaterial3D
		var front:bool=row[3]
		if (front and mode==0) or (not front and not brake and mode==0):
			mesh.set_surface_override_material(row[1],null);continue
		var variant:=mode if front else (2 if brake else 1)
		var key:=str(m.get_instance_id())+":"+str(variant)
		if not _optics.has(key):
			if front:
				if _optic_shader==null:_optic_shader=Shader.new();_optic_shader.code=OPTIC_SURFACE
				var lamp:=ShaderMaterial.new();lamp.shader=_optic_shader
				lamp.set_shader_parameter("base",m.albedo_color)
				lamp.set_shader_parameter("metal",m.metallic)
				lamp.set_shader_parameter("rough",m.roughness)
				lamp.set_shader_parameter("spec",m.metallic_specular)
				lamp.set_shader_parameter("coat",m.clearcoat if m.clearcoat_enabled else 0.)
				lamp.set_shader_parameter("coat_r",m.clearcoat_roughness)
				lamp.set_shader_parameter("level",float(mode))
				lamp.set_shader_parameter("toyota",parts.model==COROLLA)
				lamp.set_shader_parameter("housing",m.resource_name=="EXT | Textured black bumper polymer")
				_optics[key]=lamp
			else:
				var red:=m.duplicate() as StandardMaterial3D
				red.emission_enabled=true;red.emission=Color("#ff1911")
				red.emission_energy_multiplier=3.1 if brake else .25
				_optics[key]=red
		mesh.set_surface_override_material(row[1],_optics[key])

func _update_bmw_lamps(parts:Dictionary,mode:int,brake:bool)->void:
	if not parts.has("bmw_body"):return
	var cache:Dictionary=parts.get("bmw_lamp_materials",{})
	if cache.is_empty():
		for mesh:MeshInstance3D in _meshes(parts.bmw_body):
			for i in mesh.mesh.get_surface_count():
				var m:=mesh.mesh.surface_get_material(i) as BaseMaterial3D
				if m==null:continue
				var label:=m.resource_name
				var role:=1 if label.contains("L-shaped guides") else 2 if label.contains("projector convex optics") else 3 if label.contains("running red LED guides") else 0
				if role==0:continue
				var local:=m.duplicate() as BaseMaterial3D
				mesh.set_surface_override_material(i,local)
				cache[local]=role
		parts["bmw_lamp_materials"]=cache
	for material:BaseMaterial3D in cache:
		var role:int=cache[material]
		var front:=role!=3
		var light_on:=mode>0 if front else brake or mode>0
		material.emission_enabled=light_on
		# Signature amber guides, actual cool white projector optics, and a
		# separate red running/braking channel; do not tint the outer lens.
		match role:
			1:
				material.emission=Color("#ffdd7e")
				material.emission_energy_multiplier=1.45
			2:
				material.emission=Color("#fff6e5")
				material.emission_energy_multiplier=3.4 if mode==2 else 1.8
			3:
				material.emission=Color("#ff1911")
				material.emission_energy_multiplier=3.1 if brake else .40

func set_drive_lamps(parts:Dictionary,mode:int,brake:bool)->void:
	parts["beam_level"]=clampi(mode,0,2);parts["service_braking"]=brake
	if parts.model==BMW.MODEL:_update_bmw_lamps(parts,mode,brake)
	if parts.model==PORSCHE.MODEL:_update_porsche_lamps(parts,mode,brake)
	for key in ["far_lamps","near_lamps"]:
		if parts.has(key):_apply_drive_lamps(parts,parts[key])
	if parts.model==COROLLA:set_corolla_low_beam(parts,mode!=0)
	TrafficLamps.apply_state(parts,mode,brake)

# The clear outer cover remains transparent; only the two actual low-beam
# optics glow. The mesh bank is shared but switch state remains per instance.
func set_corolla_low_beam(parts: Dictionary, enabled: bool) -> void:
	if parts.get("model") != COROLLA:
		return
	parts["low_beam"] = enabled
	for tier in ["near", "far"]:
		var models_at_tier: Array = parts[tier]
		if models_at_tier.is_empty() or not is_instance_valid(models_at_tier[0]):
			continue
		var shell: Node3D = models_at_tier[0]
		for node_name: String in COROLLA_LOW_BEAM_NODES:
			var optic := shell.find_child(node_name, true, false) as MeshInstance3D
			if optic == null or optic.mesh == null or optic.mesh.get_surface_count() != 1:
				continue
			var authored := optic.mesh.surface_get_material(0) as BaseMaterial3D
			if authored == null:
				continue
			if not enabled:
				optic.set_surface_override_material(0, null)
				continue
			var mode:int=2 if parts.get("beam_level",1)==2 else 1
			var key:=str(authored.get_instance_id())+":"+str(mode)
			if not _corolla_emitter_on.has(key):
				if _corolla_bowl_shader==null:
					_corolla_bowl_shader=Shader.new()
					_corolla_bowl_shader.code=COROLLA_BOWL_CODE
				var filament:=ShaderMaterial.new()
				filament.shader=_corolla_bowl_shader
				filament.resource_name="Corolla / focused filament"
				filament.set_shader_parameter("al_source",authored.albedo_color)
				filament.set_shader_parameter("metal",authored.metallic)
				filament.set_shader_parameter("rough",authored.roughness)
				filament.set_shader_parameter("strength",1.25 if mode==2 else .84)
				_corolla_emitter_on[key]=filament
			optic.set_surface_override_material(0, _corolla_emitter_on[key])


func set_finish_impacts(parts: Dictionary, marks: PackedVector4Array) -> void:
	parts["impacts"] = marks
	for tier in ["far", "near"]:
		var nodes: Array = parts[tier]
		if not nodes.is_empty():
			_apply_finish_impacts(parts, nodes[0])

func _apply_finish_impacts(parts: Dictionary, shell: Node3D) -> void:
	var marks: PackedVector4Array = parts.get("impacts",PackedVector4Array())
	if marks.size() != DAMAGE_UNIFORMS.size():
		return
	var paint_name := "Enamel" if parts.model == ASTRA else "EXT | Magnetic gray metallic clearcoat"
	var car: Node3D = (parts.root as Node3D).get_parent_node_3d()
	for mesh: MeshInstance3D in _meshes(shell):
		if mesh.mesh == null:
			continue
		for i in mesh.mesh.get_surface_count():
			var authored := mesh.mesh.surface_get_material(i) as StandardMaterial3D
			if authored == null or authored.resource_name != paint_name:
				continue
			# Never replace a textured, transparent or user-authored alternate.
			if authored.albedo_texture != null or authored.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
				continue
			var previous := mesh.get_surface_override_material(i)
			var finish := previous as ShaderMaterial
			if finish == null or finish.shader != IMPACT_FINISH:
				finish = ShaderMaterial.new()
				finish.resource_name = "Collision paint finish"
				finish.shader = IMPACT_FINISH
				finish.set_shader_parameter("paint_to_car", _relative_to(mesh,car))
				var base := previous as StandardMaterial3D
				if base == null:
					base = authored
				finish.set_shader_parameter("enamel",base.albedo_color)
				finish.set_shader_parameter("metallic",base.metallic)
				finish.set_shader_parameter("roughness",base.roughness)
				finish.set_shader_parameter("specular",base.metallic_specular)
				finish.set_shader_parameter("coat",base.clearcoat if base.clearcoat_enabled else 0.)
				finish.set_shader_parameter("coat_roughness",base.clearcoat_roughness)
				if previous is ShaderMaterial and previous.resource_name=="LaneEnamel":
					finish.set_shader_parameter("use_lane",true)
					finish.set_shader_parameter("parking_environment",_coat_atlas)
					finish.set_shader_parameter("enamel",Color(parts.rgb))
					finish.set_shader_parameter("local_day",lane_coat_day)
					# LaneEnamel itself intentionally omits a second clearcoat lobe.
					finish.set_shader_parameter("coat",0.)
					for k in range(_impact_day.size()-1,-1,-1):
						if _impact_day[k].get_ref()==null:
							_impact_day.remove_at(k)
					_impact_day.append(weakref(finish))
				mesh.set_surface_override_material(i,finish)
			for j in DAMAGE_UNIFORMS.size():
				finish.set_shader_parameter(DAMAGE_UNIFORMS[j],marks[j])

func _populate_bmw(parts:Dictionary, target:Array)->bool:
	var source:=bmw_scene if bmw_scene!=null else load(BMW.ASSET_PATH) as PackedScene
	if source==null:return false
	var shape:=source.instantiate() as Node3D
	if shape==null:return false
	var pivots:Array[Node3D]=[]
	for label:String in BMW.WHEEL_NAMES:
		var pivot:=shape.find_child(label,true,false) as Node3D
		if pivot==null:shape.free();return false
		pivots.append(pivot)
	shape.position.z+=BMW.MODEL_Z
	var parent:Node3D=parts.root
	parent.add_child(shape);target.append(shape)
	for i in 4:
		var pivot:=pivots[i]
		var rest:=_relative_to(pivot,parent.get_parent_node_3d())
		pivot.owner=null # Runtime reparent leaves the imported packed scene.
		pivot.get_parent().remove_child(pivot)
		var roll:Node3D=parts.rolls[i]
		roll.add_child(pivot)
		pivot.transform=Transform3D(Basis.IDENTITY,parts.hub_rest[i]).affine_inverse()*rest
		# The imported centres differ by a few mm from the official track;
		# keep the original high detail wheel, align centres with solver hubs.
		pivot.position=Vector3.ZERO
		target.append(pivot)
	# Only the original high-detail mesh is present; the engine chooses
	# visibility and built-in imported LOD. No duplicate model.
	var cluster:=preload("res://game/yozgand/bmw_cluster.gd").new()
	shape.add_child(cluster)
	parts["bmw_cluster"]=cluster
	parts["bmw_body"]=shape
	# Source glTF carries the original, separately indexed steering geometry.
	# Importer rebuilds its own LODs and shadow mesh, without duplicating
	# the original vertex buffers or moving the stationary dashboard.
	var steering:=shape.find_child("BMW_OriginalSteeringPivot",true,false) as Node3D
	if steering!=null:
		steering.set_meta("axis",Vector3(.00013,.392586,.919715).normalized())
		parts["source_steering"]=steering
	var cabin:=preload("res://game/yozgand/bmw_cabin.gd").new()
	cabin.setup(shape,parent.get_parent() as RigidBody3D)
	parts["cabin_courtesy"]=cabin
	_update_bmw_lamps(parts,int(parts.get("beam_level",0)),bool(parts.get("service_braking",false)))
	return true

# Only actual source-derived lens surfaces are emissive. Per-instance overrides
# preserve near/far, parked lamps and other cars' materials independently.
func _update_porsche_lamps(parts:Dictionary,mode:int,brake:bool)->void:
	for entry:Dictionary in parts.get("porsche_lamps",[]):
		var material:StandardMaterial3D=entry.material
		var rear:bool=entry.rear
		material.emission_enabled=(mode!=0 or brake) if rear else mode!=0
		material.emission=Color("#ff281a" if rear else "#ecf8ff")
		material.emission_energy_multiplier=(3.1 if brake else .45) if rear else (3.5 if mode==2 else 1.7)

func _populate_porsche(parts:Dictionary,target:Array,is_far:bool)->bool:
	var source:PackedScene=porsche_far_scene if is_far else porsche_near_scene
	var path:String=PORSCHE.FAR_PATH if is_far else PORSCHE.NEAR_PATH
	if source==null:
		if ResourceLoader.load_threaded_get_status(path)==ResourceLoader.THREAD_LOAD_LOADED:
			source=ResourceLoader.load_threaded_get(path) as PackedScene
		elif ResourceLoader.load_threaded_get_status(path)==ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			return false
		else:source=load(path) as PackedScene
		if is_far:porsche_far_scene=source
		else:porsche_near_scene=source
	if source==null:return false
	var shape:=source.instantiate() as Node3D
	if shape==null:return false
	var wheel_pivots:Array[Node3D]=[]
	var brake_pivots:Array[Node3D]=[]
	for i in 4:
		var w:=shape.find_child(PORSCHE.WHEEL_NAMES[i],true,false) as Node3D
		var b:=shape.find_child(PORSCHE.CALIPER_NAMES[i],true,false) as Node3D
		if w==null or b==null:shape.free();return false
		wheel_pivots.append(w);brake_pivots.append(b)
	var steering:=shape.find_child("Porsche_Steering",true,false) as Node3D
	if steering==null:shape.free();return false
	var body:=shape.find_child("Porsche_Body",true,false) as MeshInstance3D
	if body==null:shape.free();return false
	var visual:Node3D=parts.root
	visual.add_child(shape);target.append(shape)
	# Wheel pivots are measured from each genuine donor rim; staggered solver
	# centres are synchronized with their matching radius. Fixed calipers follow
	# suspension/steer hubs but never the rotating tyre node.
	for i in 4:
		var wheel:Node3D=wheel_pivots[i];var brake:Node3D=brake_pivots[i]
		wheel.owner=null;wheel.get_parent().remove_child(wheel)
		(parts.rolls[i] as Node3D).add_child(wheel);wheel.transform=Transform3D.IDENTITY
		brake.owner=null;brake.get_parent().remove_child(brake)
		(parts.hubs[i] as Node3D).add_child(brake);brake.transform=Transform3D.IDENTITY
		target.append(wheel);target.append(brake)
	parts["porsche_wheels"]=wheel_pivots
	parts["porsche_calipers"]=brake_pivots
	parts["porsche_body"]=shape
	parts["porsche_steering"]=steering
	update_porsche_steering(parts,float(parts.get("porsche_steering_angle",0.0)))
	var lamps:Array[Dictionary]=[]
	for m:MeshInstance3D in _meshes(shape):
		m.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if m.mesh==null:continue
		for i in m.mesh.get_surface_count():
			var original:=m.mesh.surface_get_material(i) as StandardMaterial3D
			if original==null or original.resource_name not in ["Porsche_front_optic","Porsche_rear_optic"]:continue
			var copy:=original.duplicate() as StandardMaterial3D
			m.set_surface_override_material(i,copy)
			lamps.append({"material":copy,"rear":original.resource_name=="Porsche_rear_optic"})
	for pivot:Node3D in wheel_pivots+brake_pivots:
		for m:MeshInstance3D in _meshes(pivot):m.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parts["porsche_lamps"]=lamps
	_update_porsche_lamps(parts,int(parts.get("beam_level",0)),bool(parts.get("service_braking",false)))
	return true

# Godot auto-renames children when the valid old tier still occupies the same
# hub during atomic replacement. Normalize only after the old tier retires;
# never leave a stale wheel or lose its source identity on a tier transition.
func _normalize_porsche_pivots(parts:Dictionary)->void:
	for i in 4:
		var wheel:Node3D=parts.porsche_wheels[i]
		var caliper:Node3D=parts.porsche_calipers[i]
		wheel.name=PORSCHE.WHEEL_NAMES[i]
		caliper.name=PORSCHE.CALIPER_NAMES[i]
	(parts.porsche_body as Node3D).name="Porsche_GT3_RS_992_1"

func update_porsche_steering(parts:Dictionary,angle:float)->void:
	parts["porsche_steering_angle"]=angle
	var pivot:Node3D=parts.get("porsche_steering")
	if is_instance_valid(pivot):pivot.basis=Basis(PORSCHE.STEERING_AXIS.normalized(),-angle*PORSCHE.STEERING_RATIO)

func _populate(parts: Dictionary, is_far: bool) -> bool:
	var target: Array = parts.far if is_far else parts.near
	var parent: Node3D = parts.root
	var model: String = parts.model
	if model==BMW.MODEL:return _populate_bmw(parts,target)
	if model==PORSCHE.MODEL:
		var mounted_porsche:=_populate_porsche(parts,target,is_far)
		if mounted_porsche and not is_far:LiveInstruments.bind(parts,target[0],_instrument_cache)
		return mounted_porsche
	if model==NEXIA.MODEL or RURAL.PROFILES.has(model):
		var mounted:bool=NEXIA.populate(parts,target,is_far) if model==NEXIA.MODEL else RURAL.populate(parts,target,is_far)
		if mounted:
			if not is_far and model=="vaz_2107":
				if not SourceSteering.attach_vaz(target[0],parts):push_warning("Authored VAZ steering unavailable")
			if not is_far and SourceSteering.SPECS.has(model):
				var path:String=NEXIA.NEAR_PATH if model==NEXIA.MODEL else RURAL.asset(model,false)
				var source_sha:String=String(_steering_cache.get(model,{}).get("sha",""))
				if source_sha.is_empty():source_sha=FileAccess.get_sha256(path)
				if SourceSteering.prepare(target[0],model,_steering_cache,source_sha):
					_steering_cache[model]["sha"]=source_sha
					SourceSteering.bind(parts,target[0])
				else:push_warning("Original steering split unavailable for "+model)
			TrafficLamps.bind(parts,target[0],is_far,_traffic_lamp_cache)
			if not is_far:LiveInstruments.bind(parts,target[0],_instrument_cache)
		return mounted
	if model in [ASTRA, COROLLA]:
		var shape := _premium(model, "premium_far" if is_far else "premium_near")
		if shape == null:
			return false
		# Same measured -37mm registration as the source Astra drive yard.
		if model == ASTRA:
			shape.position.z -= .037
		parent.add_child(shape)
		target.append(shape)
		for m: MeshInstance3D in _meshes(shape):
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if not is_far:
				_finish_cabin_mesh(m, model)
			if model == ASTRA:
				_paint(m, "Enamel", parts.rgb, true)
		if not is_far:
			var instruments := {}
			for id: String in (INSTRUMENTS if model == ASTRA else []):
				var control := shape.find_child(id, true, false) as Node3D
				if control == null:
					return false
				instruments[id] = control
			var pivots: Array[Node3D] = []
			for name_part: String in ASTRA_WHEELS:
				var pivot := shape.find_child(name_part, true, false) as Node3D
				if pivot == null:
					return false
				pivots.append(pivot)
			if model == ASTRA:
				parts.instruments = instruments
			# Move, don't copy, the four *authored* wheel assemblies onto the four
			# existing LR127 roll nodes. Use rest transforms, not live suspension,
			# so active LOD transitions never bake in a wheel angle or wheel travel.
			for i in 4:
				var pivot := pivots[i]
				var local_rest := _relative_to(pivot, parent.get_parent_node_3d())
				var roll: Node3D = parts.rolls[i]
				pivot.get_parent().remove_child(pivot)
				roll.add_child(pivot)
				pivot.transform = Transform3D(Basis.IDENTITY, parts.hub_rest[i]).affine_inverse() * local_rest
				target.append(pivot)
	else:
		var role := "far" if is_far else "near"
		var body := _mesh(model, "body_" + role)
		var wheel := _mesh(model, "wheel_" + role)
		var cabin: Mesh = null if is_far else _mesh(model, "interior_near")
		if body == null or wheel == null or (not is_far and cabin == null):
			return false
		var shell := _mesh_child(parent, body, role + "_body")
		_paint(shell, "Paint", parts.rgb)
		target.append(shell)
		if cabin:
			target.append(_mesh_child(parent, cabin, "Interior"))
		var scale_yz: float = parts.scale_yz
		for roll: Node3D in parts.rolls:
			var tire := _mesh_child(roll, wheel, role + "_wheel")
			tire.scale = Vector3(1.0, scale_yz, scale_yz)
			target.append(tire)
	if not is_far and model==COROLLA:
		LiveInstruments.bind(parts,target[0],_instrument_cache)
		SourceSteering.bind(parts,target[0])
	if parts.has("impacts") and model in [ASTRA, COROLLA]:
		_apply_finish_impacts(parts,target[0])
	if model in [ASTRA,COROLLA]:_bind_drive_lamps(parts,target[0],is_far)
	if model == COROLLA and parts.get("low_beam", false):
		set_corolla_low_beam(parts, true)
	return true

func _release(nodes: Array) -> void:
	for n: Node3D in nodes:
		n.free()
	nodes.clear()

func attach(car: RigidBody3D, row: Dictionary) -> Dictionary:
	var model: String = row.get("model_key", "")
	var rgb: String = row.get("paint_rgb_hex", "")
	if not models.has(model) or not Color.html_is_valid(rgb):
		return {}
	var radius: float = car.get_vehicle_spec().radius
	var mesh_radius: float = models[model].radius
	var mounts: PackedVector3Array = car.get_wheel_mounts_local_m()
	if mesh_radius <= 0.0 or absf(radius - mesh_radius) > .022 or mounts.size() != 4:
		return {}
	var visual := Node3D.new()
	visual.name = "FleetVisual"
	visual.position = car.get_visual_datum_local_m()
	car.add_child(visual)
	var chair: Array = models[model].seat
	var seat := Marker3D.new()
	seat.name = "DriverSeat"
	seat.position = Vector3(chair[0], chair[1], chair[2])
	visual.add_child(seat)
	var parts := {"root":visual, "seat":seat, "model":model, "rgb":rgb, "near":[], "far":[],
			"hubs":[], "rolls":[], "hub_rest":[], "scale_yz":radius/mesh_radius}
	for i in 4:
		var hub := Node3D.new()
		hub.name = HUB_NAMES[i]
		hub.position = Vector3(mounts[i].x, car.get_wheel_radius_m(i) - car.get_spawn_origin_height_m(), mounts[i].z)
		car.add_child(hub)
		var roll := Node3D.new()
		roll.name = "Roll"
		hub.add_child(roll)
		parts.hub_rest.append(hub.position)
		parts.hubs.append(hub)
		parts.rolls.append(roll)
	if not _populate(parts, true):
		_release(parts.far)
		_release(parts.hubs)
		visual.free()
		return {}
	return parts

func set_far(parts: Dictionary, far: bool) -> bool:
	var requested: Array = parts.far if far else parts.near
	if not requested.is_empty():
		return true
	if parts.model==BMW.MODEL:
		# Same native model and animated wheels; do not destroy/re-import when
		# changing interest tier. Array ownership moves without duplication.
		var previous:Array=parts.near if far else parts.far
		requested.append_array(previous);previous.clear()
		return not requested.is_empty()
	if not _populate(parts, far):
		_release(requested)
		if parts.model!=PORSCHE.MODEL:push_error("District vehicle LOD unavailable: " + str(parts.model))
		return false
	if far:
		parts.erase("instruments")
		parts.erase("live_panels")
		parts.erase("corolla_needles")
		parts.erase("source_steering")
	parts.erase("near_lamps" if far else "far_lamps")
	parts.erase("traffic_near_lamps" if far else "traffic_far_lamps")
	_release(parts.near if far else parts.far)
	if parts.model==PORSCHE.MODEL:_normalize_porsche_pivots(parts)
	return true

func discard_premium_detail_cache(model: String) -> void:
	# The other family's wheels, cabin and distant models remain intact.
	_cache.erase(model + "/premium_near")
	_optics.clear()
	if model==ASTRA:_paint_cache.clear()
	elif model==COROLLA:_corolla_emitter_on.clear()

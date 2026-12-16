extends RefCounted
## LR-049. Visual-only dressing for a *resolved* v1 household member. No
## spawning, schedule decisions, save edits, physics or per-frame scripts.
## No cast decisions from names, kinship roles, gender or ethnicity.
const COLOURS := [
	[Color("28577b"), Color("dcad60")], [Color("335d56"), Color("d49b74")],
	[Color("853a49"), Color("d5b480")], [Color("65567a"), Color("78baa6")],
	[Color("455662"), Color("9fbfc0")], [Color("865739"), Color("dbbea2")]
]
# Neutral skinned heights and top-of-head offsets, in metres, measured on
# the six pinned GLBs. Correct for baked scale as well as head proportion.
const STATURE := [0.0, 1.742, 1.807, 1.756, 1.820, 1.735, 1.805]
const CROWN := [0.0, .216, .224, .229, .236, .212, .222]
const NODE_NAME := "HouseholdClothing"
static var _patterns: Dictionary = {}
static var _fabric: StandardMaterial3D


static func describe(member: Dictionary) -> Dictionary:
	var id := str(member.get("id", ""))
	var age_value: Variant = member.get("age_years")
	# Only v1 non-legacy IDs end in _n01 … _n06. A legacy ID is never
	# restyled, even after a profile join adds age metadata to the old table.
	var parts := id.rsplit("_n", true, 1)
	if parts.size() != 2 or parts[0].is_empty() or not parts[1] in ["01","02","03","04","05","06"]:
		return {}
	if member.has("legacy_profile"):
		return {}
	if not (age_value is int or age_value is float) or not is_finite(float(age_value)):
		return {}
	if age_value < 6 or age_value > 115 or age_value != floorf(float(age_value)):
		return {}
	var age := int(age_value)
	var stage := "child" if age < 12 else ("adolescent" if age < 18 else ("adult" if age < 65 else "elder"))
	var role := str(member.get("day_role", ""))
	if stage != member.get("life_stage", "") or role.is_empty() or (age < 18 and role != "study"):
		return {}
	var variant := ("cast-v1:" + id).hash()
	var jitter := float(variant % 13 - 6) * .004
	var style := "cowl"
	var height := 1.72 + jitter * 3
	var head := 1.0
	if age < 18:
		style = "satchel"
		# Visual art direction, not population growth measurements.
		height = lerpf(1.18, 1.66, float(age - 6) / 11.0) + jitter
		head = 1.18 if age < 12 else 1.08
	elif role in ["orchard_work", "gardening", "water_service"]:
		style = "field"
	elif role in ["mechanic", "woodwork", "transport", "minibus_service"]:
		style = "visor"
	elif role == "cold_storage" or (stage == "elder" and variant % 2 == 0):
		style = "knit"
	if stage == "elder":
		height = 1.68 + jitter * 3
	return {"style":style, "stage":stage, "height":height, "head":head,
			"palette":("weave-v1:" + id).hash() % COLOURS.size(),
			"model":1 + floori(variant / 13.0) % 6}

# Return the adapter on success; invalid/missing records never change a resident.
static func equip(avatar: Node3D, actor_id: String, profiles: Array) -> BoneAttachment3D:
	if avatar == null or not avatar.get("ready_for_animation"):
		return null
	var pattern := {}
	for row: Variant in profiles:
		if row is Dictionary and row.get("id") == actor_id:
			pattern = describe(row)
			break
	if pattern.is_empty():
		return null
	var rig: Skeleton3D = avatar.skeleton
	var model := int(avatar.model_index)
	if rig == null or model < 1 or model > 6:
		return null
	if rig.has_node(NODE_NAME):
		var existing := rig.get_node(NODE_NAME) as BoneAttachment3D
		return existing if existing != null and existing.get_meta("wearer", "") == actor_id else null
	var style: String = pattern.style
	var anchor := "Head"
	if style == "satchel":
		anchor = "Spine2"
	elif style == "cowl":
		anchor = "Neck"
	var bone := rig.find_bone("Bip01 " + anchor)
	if bone < 0:
		return null
	var surfaces: Array = avatar._meshes
	if surfaces.is_empty() or surfaces[0].skin == null:
		return null
	var skin: Skin = surfaces[0].skin
	var bound := _bind_index(rig, skin, bone)
	if bound < 0 or not skin.get_bind_pose(bound).is_finite() or is_zero_approx(skin.get_bind_pose(bound).basis.determinant()):
		return null
	var dressed: Array[Skin] = []
	if pattern.head != 1.0:
		# Body and face can have different inverse bind matrices on the
		# same rig. Prepare every part before mutating any of them.
		for part: MeshInstance3D in surfaces:
			if part.skin == null:
				return null
			var adjusted := _youth_skin(rig, part.skin, pattern.head)
			if adjusted == null:
				return null
			dressed.append(adjusted)
	var item := MeshInstance3D.new()
	item.name = "Wearable"
	item.mesh = _wearable(style, pattern.palette, model in [1,3,5])
	item.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	item.visibility_range_end = 35.0
	# Bone space rotates the imported +Y up axis. Undo bind rotation only,
	# keeping the animated origin, so the brim follows gaze and not world +Z.
	var axes := skin.get_bind_pose(bound).basis.orthonormalized()
	var offset := Vector3.ZERO
	var factors := Vector3.ONE
	if style == "satchel":
		offset.z = -.118
		factors.y = [1.0,1.0,1.0,.995,.925,1.0,.925][model]
		factors.z = [1.0,1.0,1.055,.97,.96,1.0,.93][model]
	elif style == "cowl":
		factors.x = 1.06 if model % 2 == 0 else .94
	else:
		factors = Vector3(.93, .94, 1.10 if model == 1 or model == 3 else .95)
	item.transform = Transform3D(axes * Basis.from_scale(factors), axes * offset)
	var attachment := BoneAttachment3D.new()
	attachment.name = NODE_NAME
	attachment.set_meta("wearer", actor_id)
	attachment.set_meta("style", style)
	attachment.add_child(item)
	rig.add_child(attachment)
	attachment.bone_idx = bone
	for i in dressed.size():
		surfaces[i].skin = dressed[i]
	var natural_height := float(STATURE[model]) + float(CROWN[model]) * (float(pattern.head) - 1.0)
	var factor := float(pattern.height) / natural_height
	avatar.target_height = 1.74 * factor
	avatar.body.scale = Vector3.ONE * factor
	return attachment


static func _bone_index(rig: Skeleton3D, skin: Skin, slot: int) -> int:
	var named := skin.get_bind_name(slot)
	return rig.find_bone(named) if not named.is_empty() else skin.get_bind_bone(slot)


static func _bind_index(rig: Skeleton3D, skin: Skin, bone: int) -> int:
	for slot in skin.get_bind_count():
		if _bone_index(rig, skin, slot) == bone:
			return slot
	return -1


# Alter only this actor's skinning map, never a shared imported resource or
# authored keyframe. Face descendants follow the same pivot as the head.
static func _youth_skin(rig: Skeleton3D, skin: Skin, factor: float) -> Skin:
	var head := rig.find_bone("Bip01 Head")
	if head < 0:
		return null
	var head_slot := _bind_index(rig, skin, head)
	if head_slot < 0 or not skin.get_bind_pose(head_slot).is_finite() \
			or is_zero_approx(skin.get_bind_pose(head_slot).basis.determinant()):
		return null
	var pivot := skin.get_bind_pose(head_slot).affine_inverse().origin
	var scale_about_head := Transform3D(Basis.from_scale(Vector3.ONE * factor), pivot * (1.0 - factor))
	var result := skin.duplicate() as Skin
	for slot in skin.get_bind_count():
		var bone := _bone_index(rig, skin, slot)
		if bone < 0 or bone >= rig.get_bone_count() or not skin.get_bind_pose(slot).is_finite():
			return null
		while bone >= 0 and bone != head:
			bone = rig.get_bone_parent(bone)
		if bone == head:
			result.set_bind_pose(slot, skin.get_bind_pose(slot) * scale_about_head)
	return result

# All garment vertices use the author's neutral bind-space axes (+Y up, +Z forward).
# Colour, cuff piping, and the staggered two-tone trim share a single opaque draw surface.
static func _wearable(style: String, palette: int, compact := false) -> ArrayMesh:
	var key := "%s:%d" % [style, palette]
	if style == "satchel" and compact:
		key += ":short"
	if _patterns.has(key):
		return _patterns[key]
	var cloth: Color = COLOURS[palette][0]
	var accent: Color = COLOURS[palette][1]
	var seam := cloth.darkened(0.30)
	var stitch := accent.lightened(0.29)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	match style:
		"satchel":
			# Padded school bag: eased-corner silhouette, separate front pouch,
			# reflective strip, zipped top, and two shoulder straps.
			_loft(st, [
				[-.285,.130,.050,-.055,seam], [-.261,.154,.071,-.055,cloth],
				[.043,.158,.070,-.055,cloth], [.078,.148,.065,-.055,seam],
				[.089,.142,.060,-.055,accent], [.111,.116,.043,-.055,cloth]
			], 16, 0.48, true)
			_loft(st, [
				[-.249,.104,.026,-.135,seam], [-.233,.122,.034,-.135,cloth],
				[-.153,.125,.038,-.135,accent], [-.139,.125,.038,-.135,stitch],
				[-.121,.123,.038,-.135,seam], [-.104,.120,.038,-.135,accent],
				[-.093,.109,.030,-.135,cloth]
			], 12, 0.43, true)
			for side in [-1.0, 1.0]:
				_strap(st, side, cloth, accent, compact)
		"cowl":
			# Knit collar, with wider shoulder drape and a slightly dropped front.
			_loft(st, [
				[-.098,.194,.163,.003,seam], [-.084,.185,.155,.000,accent],
				[-.063,.167,.140,.002,cloth], [-.044,.142,.128,.003,seam],
				[-.022,.142,.122,.002,cloth], [.004,.128,.114,.000,accent],
				[.022,.123,.109,.002,cloth], [.026,.070,.068,.008,seam]
			], 20, 1.0, false, true)
		_:
			var field := style == "field"
			var knit := style == "knit"
			var rim := .146 if field else .149
			var cut := .308 if knit else .281
			_loft(st, [
				[rim,.072,.091,.000,seam], [rim,.123,.155,-.010,seam], [.158,.125,.157,-.010,accent],
				[.178,.125,.158,-.010,stitch], [.185,.120,.153,-.010,cloth],
				[.217,.115,.144,-.009,cloth], [.246,.104,.127,-.007,cloth],
				[cut-.014,.069,.084,-.004,cloth], [cut,.030,.040,.000,seam]
			], 20, 1.0, true, false, true)
			if not knit:
				# A full, drooping sun brim or a short, front-only curved peak.
				var arc := PI if field else PI * .36
				for i in 20:
					var a := -arc + 2.0 * arc * float(i) / 20.0
					var b := -arc + 2.0 * arc * float(i + 1) / 20.0
					var p := _brim(a, false, field)
					var q := _brim(b, false, field)
					var r := _brim(b, true, field)
					var s := _brim(a, true, field)
					_quad(st, p, q, r, s, seam if i % 5 == 0 else cloth)
	st.generate_normals()
	st.index()
	var made := st.commit()
	if _fabric == null:
		_fabric = StandardMaterial3D.new()
		_fabric.roughness = .93
		_fabric.vertex_color_use_as_albedo = true
		_fabric.vertex_color_is_srgb = true
		_fabric.cull_mode = BaseMaterial3D.CULL_DISABLED
	made.surface_set_material(0, _fabric)
	_patterns[key] = made
	return made


static func _brim(angle: float, outer: bool, field: bool) -> Vector3:
	var reach := 0.0
	if outer:
		reach = .080 if field else .024 + .055 * cos(angle)
	return Vector3((.115 + reach) * sin(angle), .152 - reach * (.48 if field else .18),
			(.147 + reach) * cos(angle) - .010)


# The two shoulder cuts are fitted to transverse slices of the actual
# torso meshes. A single path left a visible gap over the narrower rig.
static func _strap_path(compact: bool) -> Array[Vector3]:
	if compact:
		return [
			Vector3(.100,.028,-.031), Vector3(.104,.154,.012),
			Vector3(.105,.176,.059), Vector3(.105,.145,.123),
			Vector3(.105,.091,.161), Vector3(.105,.044,.205),
			Vector3(.105,-.012,.230), Vector3(.105,-.112,.190),
			Vector3(.148,-.182,.150), Vector3(.147,-.223,.000)
		]
	return [
		Vector3(.100,.028,-.031), Vector3(.105,.158,.027),
		Vector3(.105,.214,.083), Vector3(.105,.218,.143),
		Vector3(.105,.174,.205), Vector3(.105,.102,.249),
		Vector3(.106,.014,.269), Vector3(.110,-.092,.273),
		Vector3(.157,-.165,.228), Vector3(.186,-.197,.129), Vector3(.146,-.223,.000)
	]


static func _strap(st: SurfaceTool, side: float, cloth: Color, accent: Color, compact: bool) -> void:
	var path := _strap_path(compact)
	var band := Vector3(.018, 0, 0)
	for i in path.size() - 1:
		var p: Vector3 = path[i] * Vector3(side,1,1)
		var q: Vector3 = path[i + 1] * Vector3(side,1,1)
		_quad(st, p-band, p+band, q+band, q-band, accent if i == 4 else cloth)


static func _point(ring: Array, angle: float, power: float, drape: bool) -> Vector3:
	var x := sin(angle)
	var z := cos(angle)
	var sag := .041 * maxf(0.0, z) if drape else 0.0
	return Vector3(signf(x) * pow(absf(x), power) * float(ring[1]), float(ring[0]) - sag,
			signf(z) * pow(absf(z), power) * float(ring[2]) + float(ring[3]))


static func _loft(st: SurfaceTool, rings: Array, sides: int, power: float, caps: bool,
		drape := false, top_only := false) -> void:
	for s in sides:
		var a := TAU * float(s) / sides
		var b := TAU * float((s + 1) % sides) / sides
		for j in rings.size() - 1:
			var p := _point(rings[j], a, power, drape)
			var q := _point(rings[j], b, power, drape)
			var r := _point(rings[j + 1], b, power, drape)
			var t := _point(rings[j + 1], a, power, drape)
			var colour: Color = rings[j][4]
			if j == 1 and s % 2 == 0:
				_triangle(st, p, t, q, colour)
				_triangle(st, q, t, r, rings[j + 1][4])
			else:
				_quad(st, p, t, r, q, colour)
		if caps:
			for j in [0, rings.size() - 1]:
				if top_only and j == 0:
					continue
				var ring: Array = rings[j]
				var centre := Vector3(0, ring[0], ring[3])
				var p := _point(ring, a, power, drape)
				var q := _point(ring, b, power, drape)
				_triangle(st, centre, p if j == 0 else q, q if j == 0 else p, ring[4])


static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, tint: Color) -> void:
	_triangle(st, a, b, c, tint)
	_triangle(st, a, c, d, tint)


static func _triangle(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, tint: Color) -> void:
	st.set_color(tint)
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)

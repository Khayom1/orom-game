extends RefCounted
## Original waterfowl, in metres. Local +Z is the direction of travel.
## Ring coordinates: longitudinal station, height, half-width, half-height.
## Two opaque indexed surfaces per bird; no feather cards or alpha sorting.
const Model = preload("res://game/model.gd")

static func build(parent: Node3D, pied: bool) -> MeshInstance3D:
	var body := Model.new()
	var ivory := Color("f5eee0")
	var mantle := Color("725444") if pied else ivory
	_loft(body, [
		Vector4(-.294,.137,.002,.002), Vector4(-.235,.096,.052,.036),
		Vector4(-.152,.059,.089,.069), Vector4(-.048,.042,.109,.091),
		Vector4(.068,.037,.104,.093), Vector4(.132,.046,.083,.085),
		Vector4(.178,.064,.048,.065), Vector4(.195,.073,.002,.003)
	], mantle, 0, 12)
	# Folded remiges, contrasting speculum and a narrow ivory trailing bar.
	for s in [-1,1]:
		_loft(body, [
			Vector4(-.230,.109,.005,.003), Vector4(-.158,.086,.029,.027),
			Vector4(-.071,.075,.038,.044), Vector4(.012,.062,.034,.045),
			Vector4(.082,.070,.015,.006)
		], Color("9b7757") if pied else Color("e4decd"), .080*s, 8)
		_loft(body, [
			Vector4(-.176,.081,.002,.001), Vector4(-.115,.066,.009,.011),
			Vector4(-.051,.054,.006,.008), Vector4(-.014,.054,.001,.002)
		], Color("354952") if pied else Color("c5bba3"), .105*s, 4)
		_loft(body, [
			Vector4(-.177,.095,.001,.001), Vector4(-.116,.082,.008,.004),
			Vector4(-.047,.066,.005,.003), Vector4(-.025,.063,.001,.001)
		], ivory, .105*s, 4)
	body.finish(parent, "Mantle", 48.0, false)
	var head := Model.new()
	_loft(head, [
		Vector4(-.071,.015,.003,.002), Vector4(-.044,.036,.046,.079),
		Vector4(-.005,.058,.055,.104), Vector4(.040,.064,.047,.081),
		Vector4(.062,.034,.002,.003)
	], ivory, 0, 10)
	_loft(head, [
		Vector4(-.054,.128,.002,.003), Vector4(-.038,.138,.045,.050),
		Vector4(.010,.142,.064,.069), Vector4(.064,.144,.061,.062),
		Vector4(.102,.131,.042,.039), Vector4(.112,.125,.002,.002)
	], Color("423432") if pied else ivory, 0, 10)
	_loft(head, [
		Vector4(.078,.126,.034,.019), Vector4(.116,.118,.029,.014),
		Vector4(.176,.105,.032,.009), Vector4(.192,.105,.026,.008),
		Vector4(.201,.104,.001,.003)
	], Color("df9d40") if pied else Color("ff8620"), 0, 8)
	for s in [-1,1]:
		_loft(head, [
			Vector4(.040,.156,.001,.001), Vector4(.052,.156,.009,.011),
			Vector4(.064,.156,.001,.001)
		], Color("221c1b"), .061*s, 6)
		_loft(head, [
			Vector4(.052,.160,.001,.001), Vector4(.055,.160,.003,.003),
			Vector4(.058,.160,.001,.001)
		], ivory, .069*s, 4)
		_loft(head, [
			Vector4(.121,.129,.001,.001), Vector4(.129,.129,.004,.002),
			Vector4(.137,.127,.001,.001)
		], Color("70472d"), .013*s, 4)
	var neck := head.finish(parent, "NeckAndBill", 48.0, false)
	neck.position = Vector3(0,.088,.113)
	return neck

static func _loft(model: RefCounted, profile: Array, tint: Color, x: float, sides: int) -> void:
	var st: SurfaceTool = model._tool("plumage")
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var color := tint.srgb_to_linear()
	for i in profile.size():
		var row: Vector4 = profile[i]
		var d: Vector4 = profile[mini(i+1,profile.size()-1)] - profile[maxi(0,i-1)]
		for j in sides:
			var t := TAU*j/sides
			var c := cos(t)
			var s := sin(t)
			verts.append(Vector3(x+row.z*c, row.y+row.w*s, row.x))
			var tangent := Vector3(-row.z*s, row.w*c, 0)
			normals.append(tangent.cross(Vector3(d.z*c, d.y+d.w*s, d.x)).normalized())
	for i in profile.size()-1:
		for j in sides:
			var a := i*sides+j
			var b := i*sides+(j+1)%sides
			for k in [a,a+sides,b+sides, a,b+sides,b]:
				model._vert(st,verts[k],Vector2.ZERO,normals[k],color)
	# Cap both tips, including the bill root when seen during a head turn.
	for i in [0,profile.size()-1]:
		var normal := Vector3.FORWARD if i == 0 else Vector3.BACK
		for j in range(1,sides-1):
			var a: int = i*sides
			for k in ([a,a+j,a+j+1] if i == 0 else [a,a+j+1,a+j]):
				model._vert(st,verts[k],Vector2.ZERO,normal,color)

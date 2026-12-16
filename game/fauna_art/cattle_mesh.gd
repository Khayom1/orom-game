extends RefCounted
## Original shaded cattle lofts. One opaque skinned surface per morph/LOD.
## Art is born in metre-space with rest/bind joints supplied by the profile.
var profile: Dictionary
var joints: Array[Vector3]
var detail: bool
var builder: SurfaceTool
var dims: Vector3

func generate(p: Dictionary, near_detail: bool) -> ArrayMesh:
	profile = p
	joints = preload("res://game/fauna_art/cattle_profiles.gd").landmarks(p)
	detail = near_detail
	dims = p.frame
	var coat := StandardMaterial3D.new()
	coat.resource_name = "Cattle coat · matte vertex pigments"
	coat.vertex_color_use_as_albedo = true
	coat.roughness = .85
	coat.metallic_specular = .18
	builder = SurfaceTool.new()
	builder.begin(Mesh.PRIMITIVE_TRIANGLES)
	builder.set_material(coat)
	_barrel()
	_neck_and_face()
	_ears_and_horns()
	_legs()
	_tail()
	if detail and p.age==&"adult": _udder()
	builder.index()
	return builder.commit()

func _color(at: Vector3, zone: StringName) -> Color:
	var pigment: Color = profile.coat
	var pale: Color = profile.light
	var dark: Color = profile.dark
	var x := at.x/dims.x
	var y := at.y/dims.y
	var z := at.z/dims.z
	var side := signf(x)
	match zone:
		&"eye": return Color("221715")
		&"iris": return Color("98653c")
		&"glint": return Color("ded2be")
		&"inner_ear": return pigment.lerp(Color("805449"),.58)
		&"hoof": return dark.darkened(.26)
		&"teat": return Color("9a6b5e").lerp(pigment,.20)
		&"udder": return Color("9b7561").lerp(pigment,.47)
		&"horn": return Color("d4c0a1").lerp(dark.darkened(.10),smoothstep(1.12,1.29,y)*.65)
		&"muzzle": return pale.lerp(dark,.68 if int(profile.pattern) in [1,4,6] else .40)
		&"nostril": return dark.darkened(.38)
		&"tail_tuft": return dark
	var pattern_value := sin(z*13.4+side*.76)+.54*cos(y*19.3+z*5.6)+.29*sin(x*16.0+y*12.0)
	match int(profile.pattern):
		0: pigment = pigment.lerp(pale, .63*smoothstep(.88,1.03,y)+.23*(1-smoothstep(.46,.74,y)))
		1:
			var field := pattern_value-.12+.27*sin(z*21.8*x)
			pigment = pale.lerp(dark,smoothstep(.03,.27,field))
			if zone==&"head":
				var eye_mask := absf(x-.039*sin(z*7.0))>.097
				pigment = dark if eye_mask or z<-.782 else pale
		2:
			if (zone==&"head" and absf(x)<.066+.019*sin(z*23.0)) or (y<.18 and z>.19):
				pigment = pale
			elif zone==&"dewlap": pigment = pigment.darkened(.10)
		3:
			var back_stripe := (1-smoothstep(.016,.096,absf(x)))*smoothstep(.88,.98,y)
			pigment = pigment.lerp(pale,back_stripe*.83).lerp(dark,(1-smoothstep(.11,.31,y))*.58)
		4: pigment = pale.lerp(pigment,.62+.24*sin(y*5.3))
		5:
			if (zone==&"head" and (y>.942 or absf(x)>.12)) or (zone==&"body" and z>.17 and x>.075 and y>.65):
				pigment = dark
		6:
			if y<.147 and (z>.21 or x<-.04):
				pigment = pale
			elif zone==&"body" and z<-.265 and y<.73:
				pigment = dark
		7:
			var flank := pow((z-.16)/.27,2.0)+pow((y-.64)/.18,2.0)
			if flank<1.02 and x>.11: pigment = pale
			elif zone==&"head" and z<-.71 and x>.018: pigment = pale.lerp(pigment,.20)
	# Small anatomical relief variations, not random per-triangle flat noise.
	return pigment.darkened(.135*(1-smoothstep(.23,.89,y)))

func _vertex(v: Dictionary, zone: StringName) -> void:
	var primary: int=v.b
	var secondary: int=v.s
	var fraction: float=v.w
	builder.set_normal(v.n)
	builder.set_color(_color(v.p,zone).srgb_to_linear())
	builder.set_bones(PackedInt32Array([primary,secondary,0,0]))
	builder.set_weights(PackedFloat32Array([1-fraction,fraction,0,0]))
	builder.add_vertex(v.p)

func _tri(a: Dictionary, b: Dictionary, c: Dictionary, zone: StringName) -> void:
	var pa: Vector3 = a.p
	var pb: Vector3 = b.p
	var pc: Vector3 = c.p
	var gauss := (pc-pa).cross(pb-pa)
	if gauss.length_squared()<.000000000004: return
	var supported: Vector3 = a.n+b.n+c.n
	_vertex(a,zone)
	if gauss.dot(supported)>0:
		_vertex(b,zone);_vertex(c,zone)
	else:
		_vertex(c,zone);_vertex(b,zone)

func _spec(pos: Vector3, normal: Vector3, primary: int, secondary: int, fraction: float) -> Dictionary:
	return {"p":pos,"n":normal,"b":primary,"s":secondary,"w":fraction}

func _rail(points: Array, spans: Array, binds: Array, sides: int, zone: StringName) -> void:
	var slices: Array = []
	for i in points.size():
		var root: Vector3 = points[i]
		var forward: Vector3 = (points[mini(points.size()-1,i+1)]-points[maxi(0,i-1)]).normalized()
		var axis := Vector3.RIGHT if absf(forward.dot(Vector3.RIGHT))<.91 else Vector3.UP
		var u := axis.slide(forward).normalized()
		var v := forward.cross(u).normalized()
		var radius: Vector2 = spans[i]
		var patch: Array = []
		for s in sides:
			var angle := TAU*float(s)/sides
			var radial := Vector2(cos(angle),sin(angle))
			var lipid := root+u*radial.x*radius.x+v*radial.y*radius.y
			var n := (u*radial.x/maxf(.002,radius.x)+v*radial.y/maxf(.002,radius.y)).normalized()
			var primary: int = binds[i]
			var adjacent: int = binds[maxi(0,i-1)]
			patch.append(_spec(lipid,n,primary,adjacent,.32 if i>0 and i<points.size()-1 else 0))
		slices.append(patch)
	for i in range(points.size()-1):
		for s in sides:
			var nxt := (s+1)%sides
			_tri(slices[i][s],slices[i+1][s],slices[i+1][nxt],zone)
			_tri(slices[i][s],slices[i+1][nxt],slices[i][nxt],zone)
	for end in [0,points.size()-1]:
		var direction: Vector3 = (points[end]-points[1 if end==0 else end-1]).normalized()
		var cap := _spec(points[end],direction,binds[end],binds[end],0)
		for s in sides:
			var a: Dictionary = slices[end][s].duplicate()
			var b: Dictionary = slices[end][(s+1)%sides].duplicate()
			a.n=direction;b.n=direction
			_tri(cap,a,b,zone)

func _oval(mid: Vector3, radius: Vector3, b: int, rings: int, sides: int, zone: StringName) -> void:
	var points: Array=[]
	var widths: Array=[]
	var joints_for_shape: Array=[]
	for i in range(1,rings):
		var a := PI*float(i)/rings
		points.append(mid+Vector3(0,cos(a)*radius.y,0))
		widths.append(Vector2(radius.x,maxf(.002,radius.z))*sin(a))
		joints_for_shape.append(b)
	_rail(points,widths,joints_for_shape,sides,zone)

func _barrel() -> void:
	var h := dims.y
	var l := dims.z
	var w := dims.x
	var hips: float=profile.hip
	var waist: float=profile.loin
	var chest: float=profile.chest
	var bump: float=profile.hump
	var shape := [
		Vector4(-.515,.747,.200,chest*.34),Vector4(-.466,.744,.343,chest*.432),
		Vector4(-.338,.724+bump*.4,.423,chest*.493),Vector4(-.214,.724+bump*.25,.466,chest*.51),
		Vector4(-.100,.729,.462,chest*.466),Vector4(.033,.734,.458*waist,chest*.434),
		Vector4(.166,.735,.439*waist,chest*.412),Vector4(.290,.750,.462*hips,chest*.37),
		Vector4(.377,.765,.473*hips,chest*.377),Vector4(.463,.774,.435*hips,chest*.348),
		Vector4(.525,.787,.328*hips,chest*.270),Vector4(.557,.807,.188,chest*.170)]
	var positions: Array=[]
	var widths: Array=[]
	var links: Array=[]
	for i in shape.size():
		if not detail and i in [1,3,4,6,8,10]:continue
		var ring: Vector4 = shape[i]
		positions.append(Vector3(0,h*ring.y,l*ring.x))
		widths.append(Vector2(w*ring.z,h*ring.w))
		links.append(2 if i<=3 else 1)
	_rail(positions,widths,links,20 if detail else (8 if profile.age==&"calf" else 10),&"body")

func _neck_and_face() -> void:
	var h := dims.y
	var w := dims.x
	var l := dims.z
	var head := joints[4]
	var width: float=profile.poll
	var length: float=profile.head
	var skin: float=profile.dewlap
	var collar := Vector3(0,h*.709,-l*.428)
	var throat := Vector3(0,h*.919,head.z+.103)
	_rail([collar,collar+Vector3(0,h*.119,-l*.044),throat,throat+Vector3(0,h*.119,-.050),head],
		[Vector2(w*.30,h*.203),Vector2(w*.255,h*.160),Vector2(width*.94,h*.115),Vector2(width*.82,h*.087),Vector2(width*.74,h*.075)],
		[2,2,3,3,4],14 if detail else (6 if profile.age==&"calf" else 8),&"body")
	if detail or (profile.age==&"adult" and skin>.035):
		var end := Vector3(0,h*.733,head.z+.109)
		_rail([collar+Vector3(0,-h*.09,.048),collar+Vector3(0,-h*.115-skin*.2,-l*.040),
			end+Vector3(0,-skin*.58,.046),end,end+Vector3.UP*.051],
			[Vector2(w*.127,skin*.48+.011),Vector2(w*.119,skin*.57+.011),Vector2(width*.37,skin*.44+.012),
			Vector2(width*.53,skin*.37+.009),Vector2(width*.57,skin*.21+.014)],
			[2,2,3,3,3],8 if detail else 5,&"dewlap")
	_rail([head+Vector3(0,.041,.091),head+Vector3(0,.044,.020),head+Vector3(0,.037,-.058),
		head+Vector3(0,-length*.081,-length*.43),head+Vector3(0,-length*.218,-length*.67),
		head+Vector3(0,-length*.269,-length*.764)],
		[Vector2(width*.65,length*.29),Vector2(width*.90,length*.355),Vector2(width,length*.31),
		Vector2(width*.78,length*.263),Vector2(width*.72,length*.225),Vector2(width*.67,length*.19)],
		[4,4,4,4,4,4],14 if detail else (6 if profile.age==&"calf" else 8),&"head")
	var jaw := joints[5]
	_rail([jaw+Vector3(0,length*.078,.047),jaw+Vector3(0,length*.052,-.018),head+Vector3(0,-length*.342,-length*.63),
		head+Vector3(0,-length*.365,-length*.80)],
		[Vector2(width*.69,length*.139),Vector2(width*.802,length*.171),Vector2(width*.67,length*.126),Vector2(width*.54,length*.077)],
		[5,5,5,5],12 if detail else (5 if profile.age==&"calf" else 6),&"head")
	var lips := head+Vector3(0,-length*.245,-length*.735)
	_rail([lips+Vector3(0,.020,.028),lips,lips+Vector3(0,-.010,-length*.12)],
		[Vector2(width*.69,length*.188),Vector2(width*.754,length*.181),Vector2(width*.67,length*.134)],
		[4,4,4],12 if detail else (5 if profile.age==&"calf" else 7),&"muzzle")
	if detail:
		for side: float in [-1,1]:
			var eye := head+Vector3(side*width*.927,length*.151,-.040)
			_oval(eye,Vector3(.019,.020,.024),4,4,8,&"iris")
			_oval(eye+Vector3(side*.013,.001,-.004),Vector3(.012,.015,.017),4,4,7,&"eye")
			_oval(eye+Vector3(side*.023,.007,-.007),Vector3(.004,.006,.005),4,3,5,&"glint")
			_oval(lips+Vector3(side*width*.457,.013,-length*.102),Vector3(.021,.011,.009),4,4,7,&"nostril")

func _ears_and_horns() -> void:
	var head := joints[4]
	var horns: int = profile.horn
	var length: float = profile.head
	var width: float = profile.poll
	var reach: float = profile.ear
	for side: float in [-1,1]:
		var id := 9 if side<0 else 10
		var ear_start: Vector3 = joints[id]
		var lift := .036 if int(profile.pattern) in [1,3,6] else -.022
		_rail([ear_start,ear_start+Vector3(side*reach*.34,lift*.6,.024),
			ear_start+Vector3(side*reach*.72,lift,.018),ear_start+Vector3(side*reach,lift*.82,.043)],
			[Vector2(.026,.024),Vector2(.044,.025),Vector2(.038,.018),Vector2(.006,.004)], [id,id,id,id],
			8 if detail else (4 if profile.age==&"calf" else 5),&"head")
		if detail:
			_rail([ear_start+Vector3(side*reach*.32,lift*.6,-.004),
				ear_start+Vector3(side*reach*.66,lift*.9,-.004),ear_start+Vector3(side*reach*.88,lift*.87,.017)],
				[Vector2(.022,.015),Vector2(.023,.012),Vector2(.004,.003)],[id,id,id],6,&"inner_ear")
		if horns==4:
			# Young horn buds are short, rounded caps rising from the edge
			# of the poll, not miniatures of the adult sweep geometry.
			if detail:
				var bud := head+Vector3(side*width*.76,length*.348+.012,.032)
				var tip := bud+Vector3(side*.020,.034,-.005)
				_rail([bud,bud.lerp(tip,.55)+Vector3.UP*.003,tip],
					[Vector2(.015,.014),Vector2(.012,.011),Vector2(.005,.005)],[4,4,4],8,&"horn")
			continue
		if horns==0: continue
		var reach_horn: float = profile.horn_span
		var horn_start := head+Vector3(side*width*.72,length*.377,.043)
		var horn_tip := head+Vector3(side*reach_horn,length*(.56 if horns==1 else (.51 if horns==2 else .86)),.030)
		var radius := .035
		var bridge := horn_start.lerp(horn_tip,.36)+Vector3(0,-.017 if horns<3 else .017,.029)
		var arc := horn_start.lerp(horn_tip,.72)+Vector3(0,-.029 if horns==2 else .012,.043 if horns!=3 else -.016)
		_rail([horn_start,bridge,arc,horn_tip],
			[Vector2(radius,radius*.85),Vector2(radius*.73,radius*.68),
			Vector2(radius*.43,radius*.42),Vector2(.005,.004)],[4,4,4,4],10 if detail else 6,&"horn")

func _legs() -> void:
	var thickness: float=profile.leg
	var h := dims.y
	for index in 4:
		var base: int = 11+index*4
		var rear := index>=2
		var proximal: Vector3 = joints[base]
		var joint: Vector3 = joints[base+1]
		var elbow: Vector3 = joints[base+2]
		var hoof: Vector3 = joints[base+3]
		var bodied := proximal+Vector3.UP*.094*h
		var fore_points := [bodied,proximal,proximal.lerp(joint,.48),joint,
			joint.lerp(elbow,.55),elbow,hoof]
		var widths := [Vector2(thickness*(.83 if rear else .64),thickness*1.38),
			Vector2(thickness*(.82 if rear else .60),thickness*1.20),
			Vector2(thickness*.52,thickness*.64),
			Vector2(thickness*.493,thickness*.58),
			Vector2(thickness*.312,thickness*.34),
			Vector2(thickness*.28,thickness*.335),
			Vector2(thickness*.31,thickness*.387)]
		var ids := [1 if rear else 2,base,base,base+1,base+1,base+2,base+3]
		if not detail:
			fore_points.remove_at(4); widths.remove_at(4); ids.remove_at(4)
			fore_points.remove_at(2); widths.remove_at(2); ids.remove_at(2)
		_rail(fore_points,widths,ids,10 if detail else (5 if profile.age==&"calf" else 6),&"leg")
		var bottom := Vector3(hoof.x,.003,hoof.z-.014)
		var claw_width := thickness*.214
		for side: float in ([-1.0,1.0] if detail else [0.0]):
			var origin := bottom+Vector3(side*claw_width*1.06,0,0)
			_rail([origin,origin+Vector3(0,hoof.y*.82,.005),origin+Vector3(0,hoof.y*1.12,.024)],
				[Vector2(claw_width*(1.0 if detail else 2.1),thickness*.52),
				 Vector2(claw_width*(.98 if detail else 2.0),thickness*.475),
				 Vector2(claw_width*(.79 if detail else 1.65),thickness*.34)],
				[base+3,base+3,base+3],8 if detail else (5 if profile.age==&"calf" else 6),&"hoof")

func _tail() -> void:
	var w := dims.x
	var a := joints[6]
	var b := joints[7]
	var c := joints[8]
	var tip := c+Vector3(.019,-float(profile.tail)*.23,.045)
	_rail([a,a.lerp(b,.35)+Vector3(0,.005,.030),b,b.lerp(c,.55),c,tip],
		[Vector2(w*.072,w*.062),Vector2(w*.056,w*.049),Vector2(w*.042,w*.036),
		Vector2(w*.031,w*.027),Vector2(w*.022,w*.022),Vector2(w*.011,w*.013)],
		[6,6,7,7,8,8],8 if detail else 5,&"body")
	_oval(tip+Vector3(0,.041,.004),Vector3(w*.048,.072,w*.053),8,
		5 if detail else 4,9 if detail else 6,&"tail_tuft")

func _udder() -> void:
	var h := dims.y
	var w := dims.x
	var base := Vector3(0,h*.482,dims.z*.311)
	_oval(base+Vector3(0,.021,-.044),Vector3(w*.228,h*.095,dims.z*.152),1,5,12,&"udder")
	for s: float in [-1,1]:
		for z in [-.124,.025]:
			var top := base+Vector3(s*w*.117,-h*.053,z)
			_rail([top,top+Vector3(s*.004,-.058,-.008)],[Vector2(.019,.015),Vector2(.012,.011)],[1,1],7,&"teat")

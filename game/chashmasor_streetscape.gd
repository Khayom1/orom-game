extends RefCounted
## Chashmasor's street finish, derived from the driveable centre lines.
## Only a reviewed raised Panj Solo curb reach may contribute native support.
## Flush crossing cuts, planting and all legacy/other reaches remain visual.
const Rural = preload("res://game/rural_layout.gd")
const ORIGIN := Vector2(280,1530)
const LIMESTONE := Color("a8a393")
const CHALK := Color("c4bdab")
const EARTH := Color("58503a")
const MORTAR := Color("756f60")
const TACTILE := Color("a88249")
const GRATE := Color("353b36")
const COPPER := Color("986943")
const SAGE := Color("566a4a")
const LEAF := Color("3e5940")
const TERRACOTTA := Color("92634f")
const CUTS := [[1502.4,1519.25,1530.0,1550.4],[1509.6,1519.25,1530.0,1557.6]]
# The inner side of the east bypass, outside door approaches. These extents
# are in the original town's plan, not new physics waypoints or world geometry.
const SOLO_CURB_REACH := Vector2(1520.,1537.)
const MIN_SOLID_RISE := .048
const MAX_CURB_FACES := 96
var _art:RefCounted
var _placed_street_count:=0
var _path_m:=0.0
var _cut_slabs:=0
var _native_panj_curb:=false
var _curb_faces:=PackedVector3Array()

func take_curb_faces()->PackedVector3Array:
	var faces:=_curb_faces
	_curb_faces=PackedVector3Array()
	return faces

func finish_geometry(art:RefCounted, native_panj_curb:=false)->Dictionary:
	_art=art;_native_panj_curb=native_panj_curb
	for road in 2:_curb_run(road)
	_tactile_rows()
	_forecourt_landscape()
	return {"stones":_placed_street_count,"linear_m":_path_m,"flush_cut_stones":_cut_slabs}

var _visit_part:=0

func begin_visit_geometry(art:RefCounted, native_panj_curb:=false) -> void:
	_art=art;_native_panj_curb=native_panj_curb
	_visit_part=0

func advance_visit_geometry() -> bool:
	# Each call adds one small part in the original order. Neither the mesh
	# group nor an in-flight signal callback can outlive the owning visit.
	match _visit_part:
		0,1,2,3: _curb_run(_visit_part/2,-1.0 if _visit_part%2==0 else 1.0)
		4: _tactile_rows()
		5: _forecourt_landscape()
	_visit_part+=1
	return _visit_part>=6

func visit_geometry_report()->Dictionary:
	return {"stones":_placed_street_count,"linear_m":_path_m,"flush_cut_stones":_cut_slabs}

func _ground(at:Vector2,dy:float)->Vector3:
	return Vector3(at.x-ORIGIN.x,Rural.height(at.x,at.y)-92.0+dy,at.y-ORIGIN.y)

func _v2(p:Vector3)->Vector2:
	return Vector2(p.x,p.z)

func _edge(a:Vector2,b:Vector2)->Vector2:
	var d:=b-a
	return Vector2(d.y,-d.x).normalized()

func _crest(points:Array,i:int,side:float)->Vector2:
	var here:=_v2(points[i])
	var e0:=_edge(_v2(points[maxi(i-1,0)]),here if i>0 else _v2(points[1]))
	var e1:=_edge(here if i<points.size()-1 else _v2(points[i-1]),_v2(points[mini(i+1,points.size()-1)]))
	var bisector:Vector2=(e0+e1).normalized()
	return bisector*side/maxf(.77,bisector.dot(e0))

func _curb_run(i:int,only_side:float=0.0)->void:
	var street:Dictionary=Rural.CHASHMASOR_STREETS[i]
	var points:Array=street.points
	var road_width:float=street.width
	var length:=0.0
	for j in range(1,points.size()):length+=_v2(points[j-1]).distance_to(_v2(points[j]))
	for side:float in ([-1.0,1.0] if only_side==0.0 else [only_side]):
		var travelled:=0.0
		for j in range(1,points.size()):
			var a:=_v2(points[j-1])
			var b:=_v2(points[j])
			var len:=a.distance_to(b)
			var n:=maxi(1,roundi(len/1.25))
			var left:=_crest(points,j-1,side)
			var right:=_crest(points,j,side)
			for k in n:
				var ca:float=(k+.013)/n
				var cb:float=(k+.987)/n
				var a_side:=left.lerp(right,ca)
				var b_side:=left.lerp(right,cb)
				var start:=a.lerp(b,ca)+a_side*(road_width+.017)
				var end:=a.lerp(b,cb)+b_side*(road_width+.017)
				var t:=travelled+k*len/n
				# Both ends stay open where the two bypasses join the valley.
				if t<4.5 or t>length-4.5:continue
				var mid:=start.lerp(end,.5)
				var distance:=INF
				for z:float in CUTS[i]:
					distance=minf(distance,minf(absf(start.y-z),absf(end.y-z)))
				var rise:=lerpf(.017,.081,smoothstep(1.21,2.28,distance))
				if distance<1.80:_cut_slabs+=1
				var tint:Color=LIMESTONE.lerp(CHALK,.52+.32*sin(t*4.11+side+i*2.7))
				# Reuse exactly the already-baked visual bevel/floor. Keep the
				# full accessible lowered crossing and both street ends unchanged.
				var support:=(_native_panj_curb and i==1 and side<0. and rise>=MIN_SOLID_RISE
					and mid.y>=SOLO_CURB_REACH.x and mid.y<=SOLO_CURB_REACH.y)
				_stone(start,end,a_side,b_side,rise,tint,support)
				_placed_street_count+=1
				_path_m+=start.distance_to(end)
				if side>0 and j in [5,10,12] and k==0 and distance>3.0:
					_drain(mid,a_side.normalized(),(end-start).normalized())
			travelled+=len

func _stone(a:Vector2,b:Vector2,ao:Vector2,bo:Vector2,h:float,tint:Color,solid:bool)->void:
	# Six triangles per block. Each stone has a weathered pale top and bevel.
	# Double-sided is not needed: winding switches on east vs west bends.
	var low_a:=_ground(a,.0132)
	var low_b:=_ground(b,.0132)
	var shoulder_a:=_ground(a+ao*.023,h*.71)
	var shoulder_b:=_ground(b+bo*.023,h*.71)
	var top_a:=_ground(a+ao*.063,h)
	var top_b:=_ground(b+bo*.063,h)
	var heel_a:=_ground(a+ao*.171,h-.0025)
	var heel_b:=_ground(b+bo*.171,h-.0025)
	var flip:bool=(b-a).cross(ao)<0.0
	_quad(low_a,low_b,shoulder_b,shoulder_a,tint.darkened(.32),flip)
	_quad(shoulder_a,shoulder_b,top_b,top_a,tint.darkened(.10),flip)
	_quad(top_a,top_b,heel_b,heel_a,tint,flip)
	if solid and _curb_faces.size()+18<=MAX_CURB_FACES*3:
		_curb_quad(low_a,low_b,shoulder_b,shoulder_a,flip)
		_curb_quad(shoulder_a,shoulder_b,top_b,top_a,flip)
		_curb_quad(top_a,top_b,heel_b,heel_a,flip)

func _curb_quad(a:Vector3,b:Vector3,c:Vector3,d:Vector3,flip:bool)->void:
	if flip:_curb_faces.append_array([d,c,b,d,b,a])
	else:_curb_faces.append_array([a,b,c,a,c,d])

func _quad(a:Vector3,b:Vector3,c:Vector3,d:Vector3,tint:Color,flip:bool)->void:
	if flip:_art.quad(d,c,b,a,tint,"stone")
	else:_art.quad(a,b,c,d,tint,"stone")

func _drain(at:Vector2,side:Vector2,span:Vector2)->void:
	var yaw:=atan2(span.x,span.y)
	var basis:=Basis(Vector3.UP,yaw)
	var p:=_ground(at-side*.177,.030)
	_art.box(p,Vector3(.225,.020,.472),GRATE,"matte",basis)
	for i in 6:
		_art.box(p+Vector3(span.x,0.014,span.y)*float(i-2.5)*.069+Vector3.UP*.0138,
			Vector3(.211,.009,.021),Color("655f52"),"metal",basis)

func _tactile_rows()->void:
	# Disabled-access cuts are aligned to the useful civic and market crossings.
	# The shallow stylised faces do not add colliders or reduce usable width.
	for side_x:float in [266.4,293.6,268.0,292.0]:
		var z:=1519.25 if side_x in [266.4,293.6] else 1530.0
		for shoulder:float in [-1.,1.]:
			var p:=_ground(Vector2(side_x+2.44*shoulder,z),.025)
			_art.box(p,Vector3(.46,.021,1.50),TACTILE,"stone")
			for i in 6:
				for j in 2:
					var nub:=p+Vector3((j-.5)*.215,.018,(i-2.5)*.219)
					_art.panel(nub,Vector3(.049,0,0),Vector3(0,0,-.047),CHALK.lerp(TACTILE,.55),"matte")

func _forecourt_landscape()->void:
	# Four small dry-climate courts set back from mapped door routes. Soils
	# are recessed visual details, not invisible collision obstructions.
	for row in [
			[272.72,1536.05,1.32,3.65,-.106],[288.49,1536.11,1.32,3.47,.114],
			[275.27,1546.93,2.12,1.10,-.092],[285.83,1547.16,2.10,1.09,.118],
			[258.59,1526.70,1.06,2.00,.028],[301.87,1533.09,1.07,2.16,-.10]]:
		_bed(Vector2(row[0],row[1]),Vector2(row[2],row[3]),float(row[4]))

func _bed(where:Vector2,extent:Vector2,yaw:float)->void:
	var center:=_ground(where,.034)
	var spin:=Basis(Vector3.UP,yaw)
	var tangent:=spin.x
	var span:=spin.z
	for side:float in [-1,1]:
		# Cut stone strips hold gravel round the smaller local shrubs.
		_art.box(center+tangent*(extent.x*.5)*side,Vector3(.096,.103,extent.y+.12),CHALK,"stone",spin)
		_art.box(center+span*(extent.y*.5)*side,Vector3(extent.x+.09,.098,.095),CHALK,"stone",spin)
	_art.panel(center+Vector3.UP*.012,tangent*extent.x*.5,-span*extent.y*.5,EARTH,"stone")
	var rng:=RandomNumberGenerator.new()
	rng.seed=roundi(where.x*200.13+where.y*31.06)
	for j in range(6+floori(extent.length())):
		var local:=Vector3(rng.randf_range(-.41,.41)*extent.x,0,rng.randf_range(-.40,.40)*extent.y)
		var at:=center+spin*local+Vector3.UP*.020
		_crop(at,rng,j%4)
	for j in 10:
		var at:=center+tangent*rng.randf_range(-.45,.45)*extent.x+span*rng.randf_range(-.42,.42)*extent.y
		var dark:=MORTAR.lerp(CHALK,rng.randf_range(.07,.51))
		_art.panel(at+Vector3.UP*.019,tangent*rng.randf_range(.016,.049),-span*.026,dark,"matte")

func _crop(at:Vector3,rng:RandomNumberGenerator,form:int)->void:
	var stem:=.19+float(form)*.043
	var tint:=LEAF.lerp(SAGE,rng.randf_range(.1,.98))
	for w in 5:
		var phi:=TAU*float(w)/5.0+float(rng.randf_range(.05,.79))
		var forward:=Vector3(sin(phi),0,cos(phi))
		var across:=Vector3(cos(phi),0,-sin(phi))
		var point:=at+forward*float(rng.randf_range(.13,.245))+Vector3.UP*(stem+rng.randf_range(-.06,.04))
		var mid:=at.lerp(point,.52)+Vector3.UP*.014
		var leaf_width:=.027+float(form)*.004
		_leaf_face(at,mid-across*leaf_width,point,tint)
		_leaf_face(point,mid+across*leaf_width,at,tint.lightened(.07))
		if form<2 and w%2==0:
			_art.panel(point+Vector3.UP*.017,across*.023,Vector3.UP*.021,TERRACOTTA.lerp(COPPER,float(form)*.44))



func _leaf_face(a:Vector3,b:Vector3,c:Vector3,tint:Color)->void:
	if (c-a).cross(b-a).y>=0.0:_art.triangle(a,b,c,tint)
	else:_art.triangle(a,c,b,tint)

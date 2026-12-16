extends RefCounted
## Isolated source candidate. This code is not wired into WorldStream.
## It accepts only a synchronous contribution to the current LOD0 draft.
## It never launches jobs, reuses terrain, or attaches/finalizes resources.
const Rural=preload("res://game/rural_layout.gd")
const CELL_SIZE:=64.0
const PHYSICS_RADIUS:=80.0
const MIDDLE_RADIUS:=192.0

static func _exposes_streamed_area(rect: Rect2) -> bool:
	# Exact Boolean projection of MeshBuilder.parts(rect). The stock builder
	# and its ordered actual left/right/top/bottom parts are not replaced.
	if not rect.has_area():return false
	var overlap:=rect.intersection(Rural.LEGACY_BOUNDS)
	if not overlap.has_area():return true
	return overlap.position.x>rect.position.x or overlap.end.x<rect.end.x \
		or overlap.position.y>rect.position.y or overlap.end.y<rect.end.y

static func cell_for(at:Vector3) -> Vector2i:
	return Vector2i(floori((at.x-Rural.BOUNDS.position.x)/CELL_SIZE),floori((at.z-Rural.BOUNDS.position.y)/CELL_SIZE))

static func _cell_rect(cell:Vector2i) -> Rect2:
	return Rect2(Rural.BOUNDS.position+Vector2(cell)*CELL_SIZE,Vector2.ONE*CELL_SIZE).intersection(Rural.BOUNDS)

static func _distance(rect:Rect2,point:Vector3) -> float:
	var nearest:=Vector2(clampf(point.x,rect.position.x,rect.end.x),clampf(point.z,rect.position.y,rect.end.y))
	return nearest.distance_to(Vector2(point.x,point.z))

static func contribute_physical(wanted:Dictionary,at:Vector3,radius:float,physical:bool,visible:bool) -> bool:
	# A false result is an applicability hold. The existing stock caller
	# would keep its stock path; leave its input untouched in this branch.
	if not physical or visible or wanted.is_read_only() or not at.is_finite() or not is_finite(radius) \
			or radius<0.0 or radius>PHYSICS_RADIUS or not Rural.BOUNDS.has_point(Vector2(at.x,at.z)):
		return false
	var a:=cell_for(at-Vector3(radius,0,radius))
	var b:=cell_for(at+Vector3(radius,0,radius))
	for x in range(maxi(a.x,0),mini(b.x,ceili(Rural.BOUNDS.size.x/CELL_SIZE)-1)+1):
		for z in range(maxi(a.y,0),mini(b.y,ceili(Rural.BOUNDS.size.y/CELL_SIZE)-1)+1):
			var cell:=Vector2i(x,z)
			var rect:=_cell_rect(cell)
			var distance:=_distance(rect,at)
			if distance>radius or not _exposes_streamed_area(rect):continue
			var lod:=0 if physical else (1 if distance<MIDDLE_RADIUS else 2)
			var priority:=distance+(0.0 if physical else (10000.0 if lod==1 else 20000.0))
			if wanted.has(cell):
				var old:Dictionary=wanted[cell]
				old.lod=mini(int(old.lod),lod)
				old.physics=bool(old.physics) or physical
				old.visible=bool(old.visible) or visible
				old.priority=minf(float(old.priority),priority)
			else:wanted[cell]={"cell":cell,"rect":rect,"lod":lod,"physics":physical,"visible":visible,"priority":priority}
	return true

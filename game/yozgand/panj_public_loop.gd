extends RefCounted
## Shared, physical Panj road loop. Same 174.86 m geometry for existing Solo
## taxi, Solo and Friends service vehicles; derived from authored streets.
const Rural:=preload("res://game/rural_layout.gd")

static func build(town:Node3D)->Curve3D:
	var road:=Curve3D.new()
	var east:Array=Rural.CHASHMASOR_STREETS[1].points
	var west:Array=Rural.CHASHMASOR_STREETS[0].points
	# Start at the east stand; circle via the south junction, return via the north.
	# Rounded corners stay within the asphalt strip, not a U-turn on a footpath.
	var knots:=PackedVector3Array()
	for i in range(5,east.size()):knots.append(east[i]-town.LEGACY_ARRIVAL)
	for i in range(west.size()-2,-1,-1):knots.append(west[i]-town.LEGACY_ARRIVAL)
	for i in range(1,5):knots.append(east[i]-town.LEGACY_ARRIVAL)
	for _pass in 2:
		var next:=PackedVector3Array()
		for i in knots.size():
			var a:=knots[i];var b:=knots[(i+1)%knots.size()]
			next.append(a.lerp(b,.24));next.append(a.lerp(b,.76))
		knots=next
	road.bake_interval=.28
	for p:Vector3 in knots:road.add_point(p)
	road.add_point(knots[0])
	return road

static func pose(town:Node3D,road:Curve3D,loop_length:float,s:float)->Transform3D:
	var a:=road.sample_baked(fposmod(s,loop_length))
	var back:=road.sample_baked(fposmod(s-.58,loop_length))
	var ahead:=road.sample_baked(fposmod(s+.58,loop_length))
	return town.global_transform*Transform3D(Basis.looking_at((ahead-back).normalized(),Vector3.UP),a+Vector3.UP*.025)

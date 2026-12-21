extends SceneTree
## Isolated copied source-track station contracts, not a ride simulation.
const R:=preload("res://game/yozgand/regional_traffic_route.gd")
const S:=preload("res://game/yozgand/regional_shared_shuttle.gd")
func _initialize()->void:
	var a:=R.Track.new();var b:=R.Track.new()
	for i in 101:a.append(Vector3(0,0,-i),5.)
	for i in 121:b.append(Vector3(0,0,-100-i),6.)
	var forward:=S.StreetLeg.new(a,4.,76.)
	var back:=S.StreetLeg.new(b,0.,96.,a,24.)
	var pull_in:=S.StreetLeg.new(a,4.,76.,null,0.,0.,2.7)
	var pull_out:=S.StreetLeg.new(b,0.,96.,a,24.,2.7,0.)
	var checks:=[
		forward.limit_m==72.,
		back.limit_m==120.,
		forward.pose(72.).origin.is_equal_approx(back.pose(0.).origin),
		forward.pose(72.).basis.is_equal_approx(back.pose(0.).basis),
		back.pose(24.).origin.is_equal_approx(b.pose(0.).origin),
		back.pose(23.98).origin.distance_to(back.pose(24.02).origin)<.045,
		back.pose(-4.).origin.is_equal_approx(back.pose(0.).origin),
		back.pose(124.).origin.is_equal_approx(back.pose(120.).origin),
		is_equal_approx(back.cap(10.),5.),
		is_equal_approx(back.cap(50.),6.),
		back.pose(120.).origin.is_equal_approx(b.pose(96.).origin),
		pull_in.pose(72.).origin.is_equal_approx(pull_out.pose(0.).origin),
		(-pull_in.pose(72.).basis.z).dot(-pull_out.pose(0.).basis.z)>.99,
		is_equal_approx(pull_out.pose(0.).origin.x,2.7),
		absf(pull_out.pose(16.).origin.x)<.0001,
		is_equal_approx(pull_out.cap(0.),2.65)]
	var ok:=checks.count(true)
	print("SHUTTLE_TRACK_CONTRACT ",ok,"/",checks.size());quit(0 if ok==checks.size() else 1)

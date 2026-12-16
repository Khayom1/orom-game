extends RefCounted
## Exact stock IDs; geometry is a proposed witness envelope, not a delivered new bay.
const BASE := "b4b69a392ca76e466fcdce5cdce02d6bed38a5a1"
const OWNER := "9ae867f456c9e22bdc71b61f5ef97e4ec7d0a8d4"
const STAGE := "exact90_stock_dry_parking_observer_v3_2"
const IDS := ["beach","family_01_car","family_03_car","bogiston_pickup"]
const REQUIRED_FRAMES := 90
const MAX_LEASE_MS := 8000
const MAX_STAMP_AGE_MS := 160
const GROUND_TOLERANCE_M := 0.055
const BODY_ABOVE_GROUND_MIN_M := 0.40
const BODY_ABOVE_GROUND_MAX_M := 0.89
const SUV_ANCHORS := [Vector3(-1.0,.18,-1.45),Vector3(1.0,.18,-1.45),Vector3(-1.0,.18,1.45),Vector3(1.0,.18,1.45)]
const PICKUP_ANCHORS := [Vector3(-.96,.18,-1.55),Vector3(.96,.18,-1.55),Vector3(-.96,.18,1.80),Vector3(.96,.18,1.80)]
const SUV_RAY_M := 1.10
const PICKUP_RAY_M := 1.095
# Source-exact springs from vehicle.gd and rural_pickup.gd. This is an
# analytical rejection guard, not a sampled vehicle reaction force.
const SUV_WHEEL_RADIUS_M := .44
const SUV_REST_M := .54
const SUV_TRAVEL_M := .66
const PICKUP_WHEEL_RADIUS_M := .405
const PICKUP_REST_M := .56
const PICKUP_TRAVEL_M := .69
const MIN_MODELED_COMPRESSION_M := .02
const STOCK_COMPRESSION_TOLERANCE_M := .030
const ROWS := {
	"beach":{"slot":0,"owner":"","home":"","household":"","center":Vector2(12.0,12.5)},
	"family_01_car":{"slot":1,"owner":"navruz","home":"home_01","household":"family_01","center":Vector2(-17.0,132.0),
		"ground_y":6.5,"yaw":-PI/2.0,"shore_child":46,"cell":Vector2i(-1,-1),"review_half":Vector2(1.85,3.65),
		"footprint":Vector3(1.16,2.34,2.46)},
	"family_03_car":{"slot":2,"owner":"bahrom","home":"home_03","household":"family_03","center":Vector2(-17.0,174.0),
		"ground_y":6.5,"yaw":-PI/2.0,"shore_child":48,"cell":Vector2i(-1,-1),"review_half":Vector2(1.85,3.65),
		"footprint":Vector3(1.16,2.34,2.49)},
	"bogiston_pickup":{"slot":3,"owner":"bog_aziz","home":"bog_home_03","household":"bog_family_03","center":Vector2(-235.0,840.0),
		"ground_y":34.0,"yaw":0.0,"shore_child":-1,"cell":Vector2i(8,13),"review_half":Vector2(1.95,4.05),
		"footprint":Vector3(1.17,2.49,3.28)}
}

static func bay(id: String) -> Dictionary:
	var r: Variant = ROWS.get(id)
	return r.duplicate(true) if r is Dictionary else {}

static func lease_window(issued_ms: int, age_limit_ms: int, now_ms: int) -> bool:
	return issued_ms>=0 and age_limit_ms>=2200 and age_limit_ms<=MAX_LEASE_MS and now_ms>=issued_ms and now_ms-issued_ms<=age_limit_ms

static func pose_fits(r: Dictionary, t: Transform3D, stock_y: float) -> bool:
	if r.is_empty() or r["owner"]=="" or not t.is_finite() or not is_finite(stock_y) \
			or absf(stock_y-float(r["ground_y"]))>GROUND_TOLERANCE_M or absf(t.basis.determinant()-1.0)>.025 \
			or absf(t.basis.x.length_squared()-1.0)>.025 or absf(t.basis.y.length_squared()-1.0)>.025 \
			or absf(t.basis.z.length_squared()-1.0)>.025 or absf(t.basis.x.dot(t.basis.z))>.025 \
			or absf(t.basis.x.dot(t.basis.y))>.025 or absf(t.basis.z.dot(t.basis.y))>.025:
		return false
	var lift: float = t.origin.y-stock_y
	if lift<BODY_ABOVE_GROUND_MIN_M or lift>BODY_ABOVE_GROUND_MAX_M or t.basis.y.dot(Vector3.UP)<.985:
		return false
	var c: Vector2 = r["center"]
	var yaw: float = r["yaw"]
	var a: float = atan2(t.basis.z.x,t.basis.z.z)
	if minf(absf(angle_difference(a,yaw)),absf(angle_difference(a,yaw+PI)))>.17 \
			or Vector2(t.origin.x,t.origin.z).distance_to(c)>.82:
		return false
	var support: Vector3 = r["footprint"]
	var bounds: Vector2 = r["review_half"]
	var ct: float = cos(yaw)
	var st: float = sin(yaw)
	for sx: float in [-support.x,support.x]:
		for sz: float in [-support.y,support.z]:
			var p: Vector3 = t*Vector3(sx,0,sz)
			var d: Vector2 = Vector2(p.x,p.z)-c
			if absf(ct*d.x-st*d.y)>bounds.x or absf(st*d.x+ct*d.y)>bounds.y:
				return false
	return true

static func support_fits(r: Dictionary, hit: Vector3, n: Vector3, exact_height: float, water_y: float) -> bool:
	return not r.is_empty() and r["owner"]!="" and hit.is_finite() and n.is_finite() \
		and n.y>=.94 and is_finite(exact_height) and absf(exact_height-float(r["ground_y"]))<=GROUND_TOLERANCE_M \
		and absf(hit.y-exact_height)<=GROUND_TOLERANCE_M and (water_y==-INF or (is_finite(water_y) and hit.y-water_y>=.15))

static func same_sample(lease: int, now_lease: int, alive: bool, role: String, start_ms: int, end_ms: int) -> bool:
	return lease>0 and lease==now_lease and alive and role=="isolated_offline_dry_observer" \
		and end_ms>=start_ms and end_ms-start_ms<=MAX_STAMP_AGE_MS


static func positive_spring_model(slot: int, ray_distance_m: float, stock_compression: Variant) -> float:
	if slot<1 or slot>3 or not is_finite(ray_distance_m) or ray_distance_m<=0.0 \
			or not stock_compression is float or not is_finite(stock_compression):
		return -1.0
	var radius := PICKUP_WHEEL_RADIUS_M if slot==3 else SUV_WHEEL_RADIUS_M
	var rest := PICKUP_REST_M if slot==3 else SUV_REST_M
	var travel := PICKUP_TRAVEL_M if slot==3 else SUV_TRAVEL_M
	var limit := PICKUP_RAY_M if slot==3 else SUV_RAY_M
	if ray_distance_m>limit:
		return -1.0
	var spring_length := clampf(ray_distance_m-radius,.08,travel)
	var modeled := rest-spring_length
	if modeled<MIN_MODELED_COMPRESSION_M or stock_compression<MIN_MODELED_COMPRESSION_M \
			or absf(stock_compression-modeled)>STOCK_COMPRESSION_TOLERANCE_M:
		return -1.0
	return modeled

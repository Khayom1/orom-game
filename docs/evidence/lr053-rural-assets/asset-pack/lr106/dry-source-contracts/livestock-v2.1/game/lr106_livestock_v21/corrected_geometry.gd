extends RefCounted
## World geometry is a source reservation only. All shapes below are metrical XZ or local UV data, never instantiated.
const HOME := "bog_home_03"
const HOUSE := "bog_family_03"
const ACTOR := "bog_aziz"
const SITE := "bogiston"
const GROUP := "lr060_bog_family_03_goat"
const SHELTER := "lr060_bog_family_03_goat_shelter"
const IDS := ["lr060_bog_family_03_goat_01","lr060_bog_family_03_goat_02","lr060_bog_family_03_goat_03"]
const WORLD_PEN := Rect2(-298.0,821.0,5.0,10.0)
const CARE_PATH := [Vector2(-266.3,820.4),Vector2(-266.5,820.4),Vector2(-266.5,811.8),Vector2(-295.0,811.8),Vector2(-295.0,820.1)]
const PEN := Rect2(0.0,0.0,10.0,5.0)
const BARN := Rect2(0.0,1.0,3.0,3.0)
const PORTAL := Vector2(3.0,2.5)
const IN_TROUGH := Rect2(.24,1.58,.38,1.84)
const OUT_TROUGH := Rect2(5.86,.35,2.28,.36)
const INSIDE_DRINK := [Vector2(1.04,1.72),Vector2(1.04,2.50),Vector2(1.04,3.28)]
const OUTSIDE_DRINK := [Vector2(6.10,1.22),Vector2(6.95,1.22),Vector2(7.80,1.22)]
const STALLS := [Vector2(1.70,1.57),Vector2(1.70,3.43),Vector2(1.70,2.50)]
const FORAGE := [Vector2(4.23,1.02),Vector2(6.19,3.86),Vector2(4.76,2.96)]
const STOCK_MEDIA_SHA := "eed1400677f998e3be4dda299238a5b7a954d821000594583df707cc60a7c2c3"

static func project(local_uv: Vector2) -> Vector2:
	return Vector2(-298.0+local_uv.y,831.0-local_uv.x)

static func _in_axis(value: float, low: float, high: float, high_inclusive: bool) -> bool:
	return value>=low and (value<high or (high_inclusive and value==high))

static func _doorway_centerline(p: Vector2) -> bool:
	return _in_axis(p.x,PORTAL.x-.30,PORTAL.x,false) and _in_axis(p.y,PORTAL.y-.36,PORTAL.y+.36,true)

static func area_ok(p: Vector2) -> bool:
	if not p.is_finite() or not PEN.grow(-.34).has_point(p):return false
	# Adult-proxy .23 m radius plus .08 m margin also constrains the smaller kid.
	if IN_TROUGH.grow(.31).has_point(p) or OUT_TROUGH.grow(.31).has_point(p):return false
	return p.x>=PORTAL.x or BARN.grow(-.26).has_point(p) or _doorway_centerline(p)

## A parametric interval is [low, high, low_included, high_included] or [].
## Rect2 is lower-inclusive / upper-exclusive; the doorway band has closed y edges.
static func _interval_and(left: Array,right: Array) -> Array:
	if left.is_empty() or right.is_empty():return []
	var lo: float=maxf(left[0],right[0])
	var hi: float=minf(left[1],right[1])
	var keep_lo: bool=(lo>left[0] or left[2]) and (lo>right[0] or right[2])
	var keep_hi: bool=(hi<left[1] or left[3]) and (hi<right[1] or right[3])
	if lo>hi or (lo==hi and not (keep_lo and keep_hi)):return []
	return [lo,hi,keep_lo,keep_hi]

static func _axis_interval(a: float,b: float,lo: float,hi: float,high_inclusive: bool) -> Array:
	var unit: Array=[0.0,1.0,true,true]
	if a==b:return unit if _in_axis(a,lo,hi,high_inclusive) else []
	var u: float=(lo-a)/(b-a)
	var v: float=(hi-a)/(b-a)
	var slab: Array=[u,v,true,high_inclusive] if a<b else [v,u,high_inclusive,true]
	return _interval_and(unit,slab)

static func _rectangle_interval(a: Vector2,b: Vector2,rect: Rect2) -> Array:
	return _interval_and(_axis_interval(a.x,b.x,rect.position.x,rect.end.x,false),_axis_interval(a.y,b.y,rect.position.y,rect.end.y,false))

static func _unit_covered(spans: Array) -> bool:
	# At most three intervals. If both meeting ends are open, the point between is not covered.
	var frontier: float=0.0
	var retained: bool=false
	for pass_index in range(spans.size()):
		for span in spans:
			if span.is_empty() or span[0]>frontier or (span[0]==frontier and not (retained or span[2])):continue
			if span[1]>frontier:
				frontier=span[1]
				retained=span[3]
			elif span[1]==frontier:
				retained=retained or span[3]
	return frontier==1.0 and retained

static func segment_clear(a: Vector2,b: Vector2) -> bool:
	if not area_ok(a) or not area_ok(b):return false
	# The shrunken outer pen is convex: both endpoints imply every intermediate point.
	var blocked_in: Array=_rectangle_interval(a,b,IN_TROUGH.grow(.31))
	var blocked_out: Array=_rectangle_interval(a,b,OUT_TROUGH.grow(.31))
	if not blocked_in.is_empty() or not blocked_out.is_empty():return false
	var room: Array=_rectangle_interval(a,b,BARN.grow(-.26))
	var portal: Array=_interval_and(_axis_interval(a.x,b.x,PORTAL.x-.30,PORTAL.x,false),
		_axis_interval(a.y,b.y,PORTAL.y-.36,PORTAL.y+.36,true))
	var run: Array=_axis_interval(a.x,b.x,PORTAL.x,PEN.grow(-.34).end.x,false)
	return _unit_covered([room,portal,run])

static func neighbor_clear(a: Vector2,b: Vector2,neighbor: Vector2,floor_m: float) -> bool:
	if not a.is_finite() or not b.is_finite() or not neighbor.is_finite() or not is_finite(floor_m) or floor_m<=0:return false
	# Project onto the entire displacement; vector components are converted into scalar arithmetic.
	var ux: float=float(b.x)-float(a.x)
	var uy: float=float(b.y)-float(a.y)
	var vx: float=float(neighbor.x)-float(a.x)
	var vy: float=float(neighbor.y)-float(a.y)
	var length2: float=ux*ux+uy*uy
	var t: float=0.0
	if length2>0.0:t=clampf((vx*ux+vy*uy)/length2,0.0,1.0)
	var dx: float=vx-ux*t
	var dy: float=vy-uy*t
	var gap2: float=dx*dx+dy*dy
	return is_finite(gap2) and gap2>=floor_m*floor_m

static func seed_intent() -> Dictionary:
	return {"owner_household":HOUSE,"caretaker_id":ACTOR,"home_id":HOME,"site_id":SITE,"animal_plan_ids":IDS.duplicate(),
		"paper_caregiver_route":CARE_PATH.duplicate(),"physical_latch_implemented":false,"verified_live_owner":false,
		"native_present_bodies":0,"native_admission":false,"placement_state":"SOURCE_ALLOCATION_ONLY_NATIVE_HOLD"}

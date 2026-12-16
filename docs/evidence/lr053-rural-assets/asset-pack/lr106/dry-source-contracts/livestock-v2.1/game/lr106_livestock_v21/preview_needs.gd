extends RefCounted
## Bounded scheduled needs demonstrator, not a world actor or a save writer.
const Geo=preload("res://game/lr106_livestock_v21/corrected_geometry.gd")
const MAX_WATER:=45
const MAX_FEED:=45
const MAX_TICK:=1000000000
var _rows:Array[Dictionary]=[]
var _tick:=0
var _minute:=-1
var _last_refill_epoch:=-1
var _water_in:=MAX_WATER
var _water_out:=MAX_WATER
var _feed:=MAX_FEED

func begin_paper() -> bool:
	if not _rows.is_empty():return false
	for i in Geo.IDS.size():
		_rows.append({"id":Geo.IDS[i],"at":Geo.STALLS[i],"mode":"stall","hunger":161+i*37,"thirst":155+i*36,"fatigue":75,"debited_drinks":0})
	return true

static func _window(minute: int) -> int:
	if minute>=360 and minute<395:return 0
	if minute>=720 and minute<755:return 1
	if minute>=1060 and minute<1095:return 2
	return -1

func paper_refill(expected_slot: int) -> bool:
	# Explicit model input only, not a claimed completed walk, in-world actor, fixture receipt or durable stock.
	if _rows.is_empty() or _minute<0:return false
	var window: int=_window(_minute%1440)
	if window<0:return false
	@warning_ignore("integer_division")
	var epoch: int=(_minute/1440)*3+window
	if expected_slot!=epoch or epoch<=_last_refill_epoch:return false
	_last_refill_epoch=epoch
	_water_in=MAX_WATER
	_water_out=MAX_WATER
	_feed=MAX_FEED
	return true

func _local_goal(at: Vector2,requested: Vector2) -> Vector2:
	if Geo.segment_clear(at,requested):return requested
	if at.x<Geo.PORTAL.x and requested.x>=Geo.PORTAL.x:
		if absf(at.y-Geo.PORTAL.y)>.25:return Geo.PORTAL-Vector2(.04,0)
		return Geo.PORTAL+Vector2(.14,0)
	if at.x>=Geo.PORTAL.x and requested.x<Geo.PORTAL.x:
		if absf(at.y-Geo.PORTAL.y)>.25:return Geo.PORTAL+Vector2(.04,0)
		return Geo.PORTAL-Vector2(.14,0)
	return at

func _separated(i: int,at: Vector2,there: Vector2) -> bool:
	for j in _rows.size():
		if i==j:continue
		var p: Vector2=_rows[j].at
		# Keep the existing margins over .23+.23 adult and .23+.17 juvenile capsule sums.
		var floor: float=.49 if i!=2 and j!=2 else .42
		if not Geo.neighbor_clear(at,there,p,floor):return false
	return true

func advance_paper(serial: int, minute: int, rain: float, wind: float, storm: bool) -> bool:
	if _rows.size()!=Geo.IDS.size() or serial!=_tick+1 or not (0<=minute and minute<=100000000 and minute>=_minute) or serial>MAX_TICK:return false
	if not is_finite(rain) or not is_finite(wind) or not (0.0<=rain and rain<=1.0 and 0.0<=wind and wind<=1.0):return false
	_tick=serial
	_minute=minute
	var day: int=minute%1440
	var shelter: bool=storm or rain>.08 or wind>.73 or day<420 or day>=1020
	for i in Geo.IDS.size():_advance_one(i,shelter)
	return true

func _advance_one(i: int,shelter: bool) -> void:
	var r: Dictionary=_rows[i]
	var at: Vector2=r.at
	var thirst: int=mini(1000,int(r.thirst)+2)
	var hunger: int=mini(1000,int(r.hunger)+1)
	var tired: int=mini(1000,int(r.fatigue)+1)
	var mode: String="stall" if shelter else "forage"
	var goal: Vector2=Geo.STALLS[i] if shelter else Geo.FORAGE[i]
	if thirst>=180 or (r.mode in ["drink","drink_unavailable"] and thirst>35):
		mode="drink"
		goal=Geo.INSIDE_DRINK[i] if shelter else Geo.OUTSIDE_DRINK[i]
		var available: int=_water_in if shelter else _water_out
		if available<=0:mode="drink_unavailable"
		elif at.distance_to(goal)<.15:
			# Every successful hydration requires a real unit from exactly the occupied zone's preview stock.
			if shelter:_water_in-=1
			else:_water_out-=1
			thirst=maxi(0,thirst-22)
			r.debited_drinks=int(r.debited_drinks)+1
	elif (hunger>=290 or (r.mode=="feed" and hunger>60)) and _feed>0:
		mode="feed"
		goal=Geo.STALLS[i]
		if at.distance_to(goal)<.15:
			hunger=maxi(0,hunger-14)
			_feed-=1
	elif tired>=780:
		mode="stall"
		goal=Geo.STALLS[i]
	elif i==2 and not shelter:
		var dam: Vector2=_rows[0].at
		if dam.distance_to(at)>1.0:
			var behind: Vector2=dam+(at-dam).normalized()*.72
			if Geo.area_ok(behind):
				mode="kid_follow"
				goal=behind
	if at.distance_to(goal)<.17 and mode=="forage":hunger=maxi(0,hunger-3)
	if at.distance_to(goal)<.15 and mode=="stall":tired=maxi(0,tired-18)
	r.hunger=hunger;r.thirst=thirst;r.fatigue=tired;r.mode=mode
	var there: Vector2=at.move_toward(_local_goal(at,goal),.31 if i==2 else .39)
	# A 'near' flag does not exist here: missing native bodies never freeze the cheap motion model.
	if Geo.segment_clear(at,there) and _separated(i,at,there):r.at=there

func preview_value() -> Dictionary:
	return {"tick":_tick,"minute":_minute,"rows":_rows.duplicate(true),"indoor":_water_in,"outdoor":_water_out,"feed":_feed,
		"last_refill_epoch":_last_refill_epoch,"native_bodies":0,"real_care_or_durable_owner":false,"no_sidecar_writes":true}

extends SceneTree
const Solo := preload("res://game/yozgand/regional_traffic.gd")
const Room := preload("res://game/yozgand/room_road_traffic.gd")

class Trip:
	var track: RefCounted
	var s: float
	var depart := 342
	func release() -> void: pass

func _initialize() -> void:
	var solo := Solo.new()
	var room := Room.new()
	var trip := Trip.new()
	trip.track = solo.route.outbound
	for i in 1801:
		trip.track.append(Vector3(i * 4, 0, 0), 4.0 + i % 10)
	solo.route.inbound = trip.track
	var worst := 0.0
	var count := 0
	for station in [0.0, 0.125, 3.9, 4.0, 109.375, 2456.25, 7199.5]:
		trip.s = station
		solo._now = trip.depart + trip.track.seconds + 10.
		room._stamp = solo._now
		solo.live[0] = trip
		room.live[0] = trip
		solo._drop(0, false)
		room._release(0, false)
		for delays in [solo._delays, room._delays]:
			for row in Solo.Times.candidates(solo._now, solo.route, delays):
				if row.id == 0:
					count += 1
					worst = maxf(worst, absf(row.station - station))
	print("Reloaded trips %d, maximum station error %.6f m" % [count, worst])
	solo.free()
	room.free()
	quit(int(count != 14 or worst > .001))

extends SceneTree
## Compare the bounded search with a full two-day scan, including delayed
## trips, exact departure times, expiry, midnight and negative day IDs.
const Route := preload("res://game/yozgand/regional_traffic_route.gd")
const Day := preload("res://game/yozgand/regional_traffic_day.gd")

func exhaustive(now:float, route:RefCounted, delays:Dictionary, solo:bool)->Array:
	var rows := []
	var today := floori(now / Day.DAY)
	for day:int in [today - 1, today]:
		for direction in 2:
			var track:RefCounted = route.outbound if direction == 0 else route.inbound
			var first := Day.FIRST + direction * 23
			var n := 0
			for minute in range(first, Day.LAST + 1, Day.CADENCE):
				var depart:int = day * Day.DAY + minute
				var id:int = day * 100 + direction * 32 + n
				Day._append(rows, now, track, delays, direction, depart, id)
				if solo:
					if n % 2 == 0 and minute + 28 <= Day.LAST:
						var extra:int = day * 100 + 64 + direction * 16 + floori(n * .5)
						Day._append(rows, now, track, delays, direction, depart + 28, extra)
					var gaps := [14, 43] if n % 2 == 0 else [19, 38]
					for k in 2:
						if minute + gaps[k] <= Day.LAST:
							var dense:int = Day.DENSE_ID_BASE + day * Day.DENSE_DAY_STRIDE + direction * 64 + n * 2 + k
							Day._append(rows, now, track, delays, direction, depart + gaps[k], dense)
				n += 1
	return rows

func _initialize()->void:
	var route := Route.new()
	for i in 1801:
		route.outbound.append(Vector3(i * 4, 0, 0), 9.)
		route.inbound.append(Vector3(i * 4, 0, 0), 12.)
	var count := 0
	for minute in range(-50, 2950):
		for solo:bool in [false, true]:
			for delays:Dictionary in [{}, {0:600., 32:515., 1000000000:455., 102:3.5}]:
				var expected := exhaustive(minute, route, delays, solo)
				if Day.candidates(minute, route, delays, solo) != expected:
					printerr("Timetable mismatch at ", minute, " solo=", solo, " delays=", delays)
					quit(1)
					return
				count += 1
	print("Timetable comparisons passed ", count)
	quit()

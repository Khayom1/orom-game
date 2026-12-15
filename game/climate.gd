extends RefCounted
## One game minute per foreground second. The forecast and the live scene sample
## the same continuous weather fronts, including the tail of yesterday's rain.
const START_HOUR := 8.2
const SECONDS_PER_HOUR := 60.0
const CYCLE_HOURS := 96.0
# Hours of arrival, duration and strength over four days. Some days stay dry.
const FRONTS := [Vector3(11.85, 2.15, 0.92), Vector3(42.8, 3.3, 0.74), Vector3(77.0, 2.7, 1.0)]
var elapsed_seconds := 0.0
var conditions: Dictionary

func _init() -> void:
	conditions = sample(START_HOUR)

func advance(foreground_seconds: float) -> void:
	elapsed_seconds += maxf(0.0, foreground_seconds)
	conditions = forecast(0.0)

func forecast(hours_ahead: float) -> Dictionary:
	return sample(START_HOUR + elapsed_seconds / SECONDS_PER_HOUR + hours_ahead)

static func _pulse(start: float, peak: float, fall: float, end: float, t: float) -> float:
	return smoothstep(start, peak, t) * (1.0 - smoothstep(fall, end, t))

static func sample(total_hours: float) -> Dictionary:
	var hour := fposmod(total_hours, 24.0)
	var day := floori(total_hours / 24.0)
	var phase := (hour - 6.0) * TAU / 24.0
	var elevation := sin(phase) * 0.86 + 0.09
	var daylight := smoothstep(-0.17, 0.18, elevation)
	var twilight := (1.0 - smoothstep(0.02, 0.42, absf(elevation))) * smoothstep(-0.22, -0.04, elevation)
	var sun := Vector3(cos(phase), elevation, -0.48 - 0.14 * sin(phase)).normalized()
	var cloud_front := 0.0
	var rain := 0.0
	var wetness := 0.0
	var gust := 0.0
	var fog := 0.0
	var until_rain := CYCLE_HOURS
	for front: Vector3 in FRONTS:
		var t := fposmod(total_hours - front.x + 12.0, CYCLE_HOURS) - 12.0
		until_rain = minf(until_rain, fposmod(front.x - total_hours, CYCLE_HOURS))
		cloud_front = maxf(cloud_front, _pulse(-2.8, -0.38, front.y - 0.2, front.y + 2.35, t))
		gust = maxf(gust, _pulse(-2.1, -0.15, front.y - 0.8, front.y + 0.84, t) * front.z)
		var pulse := _pulse(0, 0.44, front.y - 0.6, front.y, t)
		rain = maxf(rain, pulse * front.z * (0.91 + 0.09 * sin(t * 9.4)))
		wetness = maxf(wetness, _pulse(0, 0.56, front.y, front.y + 3.7, t) * front.z)
		fog = maxf(fog, _pulse(front.y - 0.5, front.y + 0.4, front.y + 0.65, front.y + 2.3, t) * 0.37)
	var weather_phase := total_hours * TAU / CYCLE_HOURS
	var haze := _pulse(3.0, 5.1, 6.0, 8.4, hour) * (0.64 - 0.29 * cos(weather_phase))
	fog = maxf(fog, haze)
	var fair_cloud := 0.22 + 0.12 * cos(weather_phase * 5.0) + 0.09 * sin(weather_phase * 8.0)
	var cloud := lerpf(fair_cloud, 0.97, cloud_front)
	var wind := clampf(0.18 + 0.09 * sin(total_hours * 1.48) + 0.08 * daylight + gust * 0.69, 0.06, 1.0)
	var temperature := 15.0 + 11.0 * smoothstep(-0.69, 0.95, sin(phase - 0.61)) - rain * 5.0 - fog * 1.7
	var description := "Соф"
	if rain > 0.025: description = "Борон" if rain < 0.62 else "Борони шадид"
	elif fog > 0.43: description = "Туман"
	elif wind > 0.67: description = "Шамоли сахт"
	elif cloud > 0.65: description = "Абрнок"
	elif cloud > 0.28: description = "Қисман абрнок"
	return {
		"day": day, "hour": hour, "sun": sun, "daylight": daylight, "twilight": twilight,
		"cloud": cloud, "front": cloud_front, "wind": wind, "rain": rain, "fog": fog,
		"wetness": wetness, "temperature": temperature, "description": description,
		"rain_in": 0.0 if rain > 0.001 else until_rain,
		"night": daylight < 0.3, "shelter": daylight < 0.38 or rain > 0.08 or wind > 0.73 or fog > 0.55
	}

static func display_time(hour: float) -> String:
	var minutes := floori(fposmod(hour, 24.0) * 60.0 + 0.000001) % 1440
	return "%02d:%02d" % [minutes / 60, minutes % 60]

extends RefCounted
## Original synthetic material Foley. Two shared monophonic PCM samples,
## rendered once on first use. Not speech, recordings, or adaptive ambience.
const RATE := 22050
const CONTACT := &"rural_seat_contact"
const RELEASE := &"rural_seat_release"
var _contact: AudioStreamWAV
var _release: AudioStreamWAV

func stream_for(kind: StringName) -> AudioStreamWAV:
	if kind == CONTACT:
		if _contact == null: _contact = _render(true)
		return _contact
	if kind == RELEASE:
		if _release == null: _release = _render(false)
		return _release
	return null

func _render(settled: bool) -> AudioStreamWAV:
	var duration := 0.235 if settled else 0.165
	var frames := roundi(RATE * duration)
	var data := PackedByteArray()
	data.resize(frames * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 2717 if settled else 5243
	var smoothed := 0.0
	var low := 0.0
	for i in frames:
		var t := float(i) / RATE
		# Low, soft textile band, clear of brighter key/phone Foley.
		smoothed += (rng.randf_range(-1.0,1.0) - smoothed) * 0.32
		low += (smoothed - low) * 0.036
		var rustle := (smoothed - low) * sin(PI * t / duration) * exp(-7.0 * t)
		# Small damped wooden-frame load, with a lighter release.
		var hit := maxf(0.0,t - (0.038 if settled else 0.019))
		var attack := smoothstep(0.0,0.009,hit)
		var wood := (sin(TAU * hit * 218.0) + 0.46 * sin(TAU * hit * 439.0) + 0.22 * sin(TAU * hit * 679.0)) * exp(-(34.0 if settled else 51.0) * hit) * attack
		var end := smoothstep(0.0,0.012,duration-1.0/RATE-t)
		var sample := (rustle * (0.41 if settled else 0.54) + wood * (0.33 if settled else 0.12)) * end
		data.encode_s16(i * 2,roundi(clampf(sample,-1.0,1.0) * 32767.0))
	var wave := AudioStreamWAV.new()
	wave.resource_name = String(CONTACT if settled else RELEASE)
	wave.mix_rate = RATE
	wave.format = AudioStreamWAV.FORMAT_16_BITS
	wave.data = data
	return wave

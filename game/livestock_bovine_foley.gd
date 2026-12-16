extends Node3D
## Standalone bovine Foley; caller owns actual contact and chew-phase events.
## Does not create animals, simulation schedules, buses, or default sounds.
const DIRECTORY:="res://assets/audio/livestock_foley_lr060/"
const GROUP:=&"orom_bovine_foley_pool"
const VOICES:=4
const KEEP_EVENTS:=32
const SAMPLE_COUNT:=6
const SAMPLE_RATE:=22050
const HOOF_NEAR_M:=15.0
const FORAGE_NEAR_M:=8.0
const HOOF_GAP_MS:=96
const FORAGE_GAP_MS:=250

@export var output_bus: StringName = &"Effects"
var _active:=true
var _eligible:=false
var _voices:Array[AudioStreamPlayer3D]=[]
var _reserved_until:Array[int]=[]
var _streams:Dictionary={}
var _seen:Dictionary={}
var _order:Array[String]=[]
var _plays:=0
var _peak:=0
var _drops:Dictionary={}

func _ready()->void:
	if get_tree().get_first_node_in_group(GROUP)!=null:return
	add_to_group(GROUP)
	_eligible=true
	for i in VOICES:
		var player:=AudioStreamPlayer3D.new()
		player.name="BovineFoley%d"%i
		player.bus=output_bus
		player.unit_size=3.5
		player.max_db=-9.0
		player.max_polyphony=1
		player.attenuation_model=AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		add_child(player)
		_voices.append(player)
		_reserved_until.append(0)

func set_enabled(enabled:bool)->void:
	_active=enabled
	if not enabled:_silence()

func _silence()->void:
	for voice in _voices:
		if voice.playing:voice.stop()
	_reserved_until.fill(0)

func _drop(reason:String)->String:
	_drops[reason]=int(_drops.get(reason,0))+1
	return reason

func _clip(species:StringName,phase:StringName,ground:StringName)->String:
	if species not in [&"cow",&"calf"]:return ""
	if phase==&"forage":return str(species)+"_forage" if ground==&"none" else ""
	if phase!=&"hoof" or ground not in [&"soil",&"firm"]:return ""
	return str(species)+"_hoof_"+str(ground)

func _sample(stem:String)->AudioStreamWAV:
	if _streams.has(stem):return _streams[stem] as AudioStreamWAV
	if _streams.size()>=SAMPLE_COUNT:return null
	var path:=DIRECTORY+stem+".wav"
	var resource:AudioStreamWAV=null
	if ResourceLoader.exists(path,"AudioStreamWAV"):resource=ResourceLoader.load(path,"AudioStreamWAV") as AudioStreamWAV
	if resource!=null and (resource.stereo or resource.mix_rate!=SAMPLE_RATE \
			or resource.format!=AudioStreamWAV.FORMAT_16_BITS \
			or resource.loop_mode!=AudioStreamWAV.LOOP_DISABLED \
			or resource.get_length()<.15 or resource.get_length()>.5):resource=null
	_streams[stem]=resource
	return resource

func _valid_actor(actor:String)->bool:
	if actor.is_empty() or actor.length()>48:return false
	for i in actor.length():
		var c:=actor.unicode_at(i)
		if not (c>=48 and c<=57 or c>=65 and c<=90 or c>=97 and c<=122 or c==95):return false
	return true

## Emit once for a real observed hoof or forage phase. Caller provides the
## actual listener position for admission and monotonically increasing event
## sequence per actor/phase. No queues, repeated timer, random cry, or retrigger.
func emit_contact(actor:String,species:StringName,phase:StringName,ground:StringName,
		position_world:Vector3,listener_world:Vector3,sequence:int,intensity:float)->String:
	if not _eligible or not is_inside_tree():return _drop("disabled")
	var bus_index:=AudioServer.get_bus_index(output_bus)
	if not _active or bus_index<0 or AudioServer.is_bus_mute(bus_index) or AudioServer.is_bus_mute(0):
		_silence()
		return _drop("muted")
	var stem:=_clip(species,phase,ground)
	if stem.is_empty() or not _valid_actor(actor) or sequence<0 or not is_finite(intensity) \
			or intensity<=0.0 or intensity>1.0 or not position_world.is_finite() \
			or not listener_world.is_finite():
		return _drop("invalid")
	var distance:=FORAGE_NEAR_M if phase==&"forage" else HOOF_NEAR_M
	if position_world.distance_squared_to(listener_world)>=distance*distance:return _drop("far")
	var stamp:=Time.get_ticks_msec()
	var key:=actor+":"+str(phase)
	if _seen.has(key):
		var previous:Array=_seen[key]
		var gap:=FORAGE_GAP_MS if phase==&"forage" else HOOF_GAP_MS
		if sequence<=int(previous[0]) or stamp-int(previous[1]):return _drop("duplicate")
	var slot:=-1
	for i in _voices.size():
		if not _voices[i].playing and stamp>=_reserved_until[i]:
			slot=i
			break
	if slot<0:return _drop("full")
	var voice:AudioStreamPlayer3D=_voices[slot]
	var stream:=_sample(stem)
	if stream==null:return _drop("missing_sample")
	if not _seen.has(key) and _order.size()>=KEEP_EVENTS:
		_seen.erase(_order.pop_front())
	_order.erase(key);_order.append(key)
	# Full-width int stamp/sequence; avoid narrowed Vector2i on long sessions.
	_seen[key]=[sequence,stamp]
	voice.bus=output_bus
	voice.global_position=position_world
	voice.max_distance=distance
	voice.stream=stream
	voice.pitch_scale=1.0
	voice.volume_db=(-19.0 if phase==&"forage" else -14.0)+linear_to_db(clampf(intensity,.08,1.0))
	_reserved_until[slot]=stamp+ceili(1000.0*stream.get_length())+18
	voice.play()
	_plays+=1
	_peak=maxi(_peak,_busy())
	return "played"

func _busy()->int:
	var count:=0
	var now:=Time.get_ticks_msec()
	for i in _voices.size():
		if _voices[i].playing or now<_reserved_until[i]:count+=1
	return count

func diagnostics()->Dictionary:
	return {"voices":_voices.size(),"active":_busy(),"peak":_peak,"played":_plays,
		"cache_records":_streams.size(),"recent_records":_seen.size(),"drops":_drops.duplicate()}

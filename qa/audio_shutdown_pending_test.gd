extends SceneTree
## A real Spatial/Vorbis playback queued before physics used to stay owned by
## a stopped Godot 4.6 AudioStreamPlayer3D even after its stream was cleared.
const Soundscape:=preload("res://game/audio_manager.gd")
const RECORDING:="res://assets/audio/water_recorded.ogg"
const VARIANTS:=["playing","paused","pending","loop_rollovers"]
const LIMIT_MS:=2000
var passed:=0

func _initialize()->void:
	run.call_deferred()

func run()->void:
	Engine.max_fps=30
	for variant: String in VARIANTS:
		if await trial(variant):
			passed+=1
	print("OROM_AUDIO_SHUTDOWN_", "OK" if passed==VARIANTS.size() else "FAILED", " ",passed,"/",VARIANTS.size())
	quit(int(passed!=VARIANTS.size()))

func trial(variant:String)->bool:
	var manager:=Soundscape.new()
	manager.enabled=false
	root.add_child(manager)
	var stream:=AudioStreamOggVorbis.load_from_file(ProjectSettings.globalize_path(RECORDING))
	if stream==null:
		manager.queue_free()
		return false
	stream.loop=true
	var emitters:Array[Node]=[]
	var emitter_refs:Array[WeakRef]=[]
	for i in 6:
		var emitter:Node=AudioStreamPlayer3D.new() if i%2==0 else AudioStreamPlayer.new()
		manager.add_child(emitter)
		emitter.stream=stream
		emitter.play()
		manager.layer_players[i]=emitter
		emitters.append(emitter)
		emitter_refs.append(weakref(emitter))
	for i in 5:await process_frame
	if variant=="paused":
		manager._notification(Node.NOTIFICATION_APPLICATION_PAUSED)
		manager._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
		for i in 5:await process_frame
	elif variant=="loop_rollovers":
		# Replace an old loop after the real mixer has handled its earlier use.
		for i in 30:await process_frame
		var loop:AudioStreamPlayer=emitters[1]
		loop.seek(stream.get_length()-.12)
		for i in 12:await process_frame
	elif variant=="pending":
		# Stop and replay a spatial source and immediately tear everything down
		# in the same frame, before a single physics update can register it.
		var spatial:AudioStreamPlayer3D=emitters[0]
		spatial.stop()
		spatial.play()
	var held:Array[WeakRef]=[]
	for emitter:Node in emitters:
		if emitter.has_stream_playback():
			held.append(weakref(emitter.get_stream_playback()))
	var started:=Time.get_ticks_msec()
	var retiring:int=manager.shutdown()
	var drained:=false
	while Time.get_ticks_msec()-started<LIMIT_MS:
		await process_frame
		drained=held.all(func(r:WeakRef):return r.get_ref()==null) and manager.playbacks_retired()
		if drained:break
	manager._notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	manager._notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	var released:=emitter_refs.all(func(r:WeakRef):return r.get_ref()==null)
	var clean:=drained and released and held.size()==6 and retiring==6 and manager.shutdown()==0 and manager.get_child_count()==0
	print("OROM_AUDIO_RETIRE ",variant," ", "PASS" if clean else "FAIL"," elapsed_ms=",Time.get_ticks_msec()-started," actual_refs=",held.size()," drained=",drained," emitters_freed=",released)
	manager.queue_free()
	for i in 3:await process_frame
	return clean

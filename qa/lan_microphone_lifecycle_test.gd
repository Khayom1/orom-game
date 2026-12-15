extends SceneTree
## Real propagated SceneTree notifications and actual child-list mutation with
## an explicit native-input spy. OS capture itself is not supplied by this test.
## This validates consent/lifecycle logic, never a physical microphone.
const LAN = preload("res://game/lan_session.gd")

class CaptureSpy extends "res://game/lan_session.gd":
	var permission_granted := false
	var permission_requests := 0
	var capture_opens := 0
	var native_open_succeeds := true
	var native_stream_open := false
	var server_input_active := false
	var adopted_jni_streams := 0
	func _ready() -> void:
		super()
		voice_available = true
	func _has_microphone_permission() -> bool:
		return permission_granted
	func _request_microphone_permission() -> void:
		permission_requests += 1
	func _uses_android_permission_capture() -> bool:
		return true
	func _set_native_input_active(active: bool) -> Error:
		# Model the external 4.6.3 AudioServer/OpenSL ownership contract, including
		# JNI starting the driver without setting the server flag. No real input
		# is supplied; child attachment below still exercises the actual engine.
		if server_input_active == active:
			return OK
		server_input_active = active
		if not active:
			native_stream_open = false
			return OK
		if native_stream_open:
			adopted_jni_streams += 1
			return ERR_ALREADY_IN_USE
		if not native_open_succeeds:
			return ERR_CANT_OPEN
		native_stream_open = true
		return OK
	func _open_microphone_capture() -> bool:
		capture_opens += 1
		if _set_native_input_active(true) != OK:
			return false
		# Exercise the production create-and-attach operation. A no-op spy hid the
		# Android propagated-notification child-list lock in the previous gate.
		_mic_player = AudioStreamPlayer.new()
		add_child(_mic_player)
		return _mic_player.is_inside_tree()
	func _start_speaker() -> void:
		pass

var service: CaptureSpy
var checks := 0
var failures: Array[String] = []

func _initialize() -> void:
	_run.call_deferred()

func check(condition: bool, label: String) -> void:
	checks += 1
	print(("PASS " if condition else "FAIL ") + label)
	if not condition:
		failures.append(label)
		push_error(label)

func grant(value: bool) -> void:
	service.permission_granted = value
	if value:
		# JNI runs this before the permission signal, regardless of call consent.
		service.native_stream_open = service.native_open_succeeds
	on_request_permissions_result.emit(LAN.MIC_PERMISSION, value)

func _run() -> void:
	service = CaptureSpy.new()
	service.storage_path = "user://OROM-microphone-lifecycle-qa.json"
	root.add_child(service)
	check(not service._start_microphone() and service.capture_opens == 0, "No call or consent cannot open native input")
	service._update_call("outgoing", 2)
	check(service.set_microphone_enabled(true) == ERR_BUSY and service.permission_requests == 1,
		"Explicit outgoing call requests the missing permission once")
	check(service._microphone_requested and service._microphone_permission_pending and service.capture_opens == 0,
		"Pending permission records consent without opening input")
	service.set_microphone_enabled(true)
	check(service.permission_requests == 1, "Repeated call action cannot stack permission dialogs")
	root.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	root.propagate_notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	check(service._microphone_requested and not service.microphone_enabled, "Permission pause preserves explicit intent while capture stays closed")
	grant(true)
	service._update_call("active", 2)
	check(not service.native_stream_open and not service.server_input_active and service.adopted_jni_streams == 1,
		"Background grant adopts and immediately closes JNI's unowned native stream")
	check(service.capture_opens == 0 and not service._start_microphone(), "Grant and accepted-call callback cannot open input while backgrounded")
	root.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	check(service.capture_opens == 0, "Focus gain before activity resume cannot bypass pause")
	root.propagate_notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	check(not service.microphone_enabled and service.capture_opens == 0,
		"Propagated resume defers child-list mutation until the notification unwinds")
	await process_frame
	check(service.microphone_enabled and service.capture_opens == 1, "Foreground resumes only the explicitly consented accepted call")
	root.propagate_notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	check(not service.microphone_enabled and service._microphone_requested, "Active-call pause closes capture immediately without inventing a new call")
	root.propagate_notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	await process_frame
	check(service.microphone_enabled and service.capture_opens == 2, "Same accepted call can resume its prior explicit consent")
	root.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	root.propagate_notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	check(not service.microphone_enabled and service.capture_opens == 2, "Resume before focus gain keeps input closed")
	root.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	await process_frame
	check(service.microphone_enabled and service.capture_opens == 3, "Both lifecycle conditions are required before restarting input")
	var before_duplicate := service.capture_opens
	var old_player: WeakRef = weakref(service._mic_player)
	grant(true)
	check(not service.microphone_enabled and not service.native_stream_open and service._microphone_requested,
		"Duplicate grant retires active playback and closes native input while preserving explicit intent")
	await process_frame
	check(service.microphone_enabled and service.native_stream_open and service.capture_opens == before_duplicate + 1 and old_player.get_ref() == null,
		"Duplicate grant restarts a fresh owned playback only after deferred consent checks")
	# Subsequent count assertions refer to the observed successful open count.
	var settled_opens := service.capture_opens
	service.set_microphone_enabled(false)
	grant(true)
	root.propagate_notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	root.propagate_notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	check(not service.microphone_enabled and not service._microphone_requested and service.capture_opens == settled_opens,
		"Manual mute cannot be undone by a late grant or resume")
	service.set_microphone_enabled(true)
	grant(false)
	check(not service.microphone_enabled and not service._microphone_requested, "Permission denial closes active capture and revokes intent")
	var opened := service.capture_opens
	grant(true)
	root.propagate_notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	check(service.capture_opens == opened, "Later grant cannot undo denial without a new explicit action")
	service._update_call("ended", 2)
	service.permission_granted = false
	service._update_call("outgoing", 2)
	service.set_microphone_enabled(true)
	service.end_call()
	grant(true)
	service._update_call("active", 2)
	check(not service._microphone_requested and not service.microphone_enabled and service.capture_opens == opened,
		"Hangup revokes pending consent even if grant and accepted-call callbacks arrive late")
	check(not service.native_stream_open and not service.server_input_active,
		"Late grant after hangup closes JNI capture before any PCM can be owned")
	service._update_call("ended", 2)
	service.permission_granted = false
	service._update_call("outgoing", 2)
	service.set_microphone_enabled(true)
	service.leave()
	grant(true)
	check(not service.microphone_enabled and not service._microphone_requested and service.capture_opens == opened,
		"Disconnect revokes pending permission intent")
	check(not service.native_stream_open and not service.server_input_active,
		"Late grant after disconnect also closes the JNI-started recorder")
	service._update_call("outgoing", 2)
	service.set_microphone_enabled(true)
	check(service.capture_opens == opened, "Granted permission still requires an accepted call")
	service._update_call("active", 2)
	check(service.microphone_enabled and service.capture_opens == opened + 1, "Acceptance opens input after a prior foreground grant")
	service._update_call("active", 3)
	check(not service.microphone_enabled and not service._microphone_requested, "A different peer cannot inherit microphone consent")
	service._update_call("ended", 3)
	service._update_call("outgoing", 3)
	service.permission_granted = false
	service.set_microphone_enabled(true)
	on_request_permissions_result.emit("android.permission.CAMERA", true)
	check(service._microphone_permission_pending and not service.microphone_enabled, "An unrelated permission result cannot grant microphone access")
	service.set_microphone_enabled(false)
	root.propagate_notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	var requests := service.permission_requests
	check(service.set_microphone_enabled(true) == ERR_BUSY and not service._microphone_requested and service.permission_requests == requests,
		"A new request cannot originate while backgrounded")
	root.propagate_notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	service.permission_granted = true
	service.native_open_succeeds = false
	service._update_call("active", 3)
	check(service.set_microphone_enabled(true) == ERR_CANT_OPEN and not service.microphone_enabled and not service._microphone_requested,
		"Native input failure never appears as an active microphone")
	check(not service.server_input_active and not service.native_stream_open,
		"Failed native start cannot leave AudioServer ownership marked active")
	opened = service.capture_opens
	root.propagate_notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	check(service.capture_opens == opened, "Native failure cannot silently retry after resume")
	# The deferred operation must re-evaluate current consent and lifecycle,
	# rather than capture the authorization that was true when it was queued.
	service.native_open_succeeds = true
	for cancellation in ["mute", "denial", "hangup", "disconnect", "background", "peer change"]:
		service.set_microphone_enabled(false)
		service.permission_granted = true
		root.propagate_notification(Node.NOTIFICATION_APPLICATION_RESUMED)
		root.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
		await process_frame
		service._update_call("active", 2)
		service.set_microphone_enabled(true)
		opened = service.capture_opens
		root.propagate_notification(Node.NOTIFICATION_APPLICATION_PAUSED)
		root.propagate_notification(Node.NOTIFICATION_APPLICATION_RESUMED)
		match cancellation:
			"mute": service.set_microphone_enabled(false)
			"denial": grant(false)
			"hangup": service.end_call()
			"disconnect": service.leave()
			"background": root.propagate_notification(Node.NOTIFICATION_APPLICATION_PAUSED)
			"peer change": service._update_call("active", 3)
		await process_frame
		check(not service.microphone_enabled and service.capture_opens == opened,
			"Queued resume cannot bypass intervening " + cancellation)
	service.set_microphone_enabled(false)
	root.propagate_notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	service.permission_granted = false
	service._update_call("outgoing", 2)
	service.set_microphone_enabled(true)
	service._update_call("active", 2)
	opened = service.capture_opens
	grant(true)
	check(not service.microphone_enabled and service.capture_opens == opened,
		"Permission callback also defers native scene mutation")
	service.end_call()
	await process_frame
	check(not service.microphone_enabled and service.capture_opens == opened,
		"Queued permission-grant start cannot outlive hangup")
	service.leave()
	service.queue_free()
	await process_frame
	var report := {"checks": checks, "failures": failures, "native_capture": "explicit spy with real AudioStreamPlayer scene mutation", "notifications": "root.propagate_notification", "physical_microphone_tested": false}
	var file := FileAccess.open("res://build/lan-microphone-lifecycle.json", FileAccess.WRITE)
	file.store_string(JSON.stringify(report, "\t")); file.close()
	print("OROM_LAN_MICROPHONE_LIFECYCLE_OK" if failures.is_empty() else "OROM_LAN_MICROPHONE_LIFECYCLE_FAILED")
	quit(0 if failures.is_empty() else 1)

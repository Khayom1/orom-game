extends SceneTree
## Real service notifications/callbacks with an explicit native-input spy.
## This validates consent/lifecycle logic, never a physical microphone.
const LAN = preload("res://game/lan_session.gd")

class CaptureSpy extends "res://game/lan_session.gd":
	var permission_granted := false
	var permission_requests := 0
	var capture_opens := 0
	var native_open_succeeds := true
	func _ready() -> void:
		super()
		voice_available = true
	func _has_microphone_permission() -> bool:
		return permission_granted
	func _request_microphone_permission() -> void:
		permission_requests += 1
	func _open_microphone_capture() -> bool:
		capture_opens += 1
		return native_open_succeeds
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
	service.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	service.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	check(service._microphone_requested and not service.microphone_enabled, "Permission pause preserves explicit intent while capture stays closed")
	grant(true)
	service._update_call("active", 2)
	check(service.capture_opens == 0 and not service._start_microphone(), "Grant and accepted-call callback cannot open input while backgrounded")
	service.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	check(service.capture_opens == 0, "Focus gain before activity resume cannot bypass pause")
	service.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	check(service.microphone_enabled and service.capture_opens == 1, "Foreground resumes only the explicitly consented accepted call")
	service.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	check(not service.microphone_enabled and service._microphone_requested, "Active-call pause closes capture immediately without inventing a new call")
	service.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	check(service.microphone_enabled and service.capture_opens == 2, "Same accepted call can resume its prior explicit consent")
	service.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	service.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	check(not service.microphone_enabled and service.capture_opens == 2, "Resume before focus gain keeps input closed")
	service.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	check(service.microphone_enabled and service.capture_opens == 3, "Both lifecycle conditions are required before restarting input")
	service.set_microphone_enabled(false)
	grant(true)
	service.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	service.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	check(not service.microphone_enabled and not service._microphone_requested and service.capture_opens == 3,
		"Manual mute cannot be undone by a late grant or resume")
	service.set_microphone_enabled(true)
	grant(false)
	check(not service.microphone_enabled and not service._microphone_requested, "Permission denial closes active capture and revokes intent")
	var opened := service.capture_opens
	grant(true)
	service.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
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
	service._update_call("ended", 2)
	service.permission_granted = false
	service._update_call("outgoing", 2)
	service.set_microphone_enabled(true)
	service.leave()
	grant(true)
	check(not service.microphone_enabled and not service._microphone_requested and service.capture_opens == opened,
		"Disconnect revokes pending permission intent")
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
	service.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	var requests := service.permission_requests
	check(service.set_microphone_enabled(true) == ERR_BUSY and not service._microphone_requested and service.permission_requests == requests,
		"A new request cannot originate while backgrounded")
	service.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	service.permission_granted = true
	service.native_open_succeeds = false
	service._update_call("active", 3)
	check(service.set_microphone_enabled(true) == ERR_CANT_OPEN and not service.microphone_enabled and not service._microphone_requested,
		"Native input failure never appears as an active microphone")
	opened = service.capture_opens
	service.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	check(service.capture_opens == opened, "Native failure cannot silently retry after resume")
	service.leave()
	service.queue_free()
	await process_frame
	var report := {"checks": checks, "failures": failures, "native_capture": "explicit spy", "physical_microphone_tested": false}
	var file := FileAccess.open("res://build/lan-microphone-lifecycle.json", FileAccess.WRITE)
	file.store_string(JSON.stringify(report, "\t")); file.close()
	print("OROM_LAN_MICROPHONE_LIFECYCLE_OK" if failures.is_empty() else "OROM_LAN_MICROPHONE_LIFECYCLE_FAILED")
	quit(0 if failures.is_empty() else 1)

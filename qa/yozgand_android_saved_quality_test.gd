extends SceneTree
## Run under a fresh XDG_DATA_HOME. Uses the stock Android title's settings loader.
const Menu = preload("res://game/yozgand/district_start_menu.gd")
var failed := 0
var checked := 0

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	if FileAccess.file_exists(Menu.CONFIG):
		printerr("Use a fresh test profile; existing settings were not touched.")
		quit(2)
		return
	for row in [[0,0,-1], [1,1,-1], [2,1,-1], [0,0,1], [1,1,1], [2,2,1], [3,1,1], [3,3,2], [4,1,2], [-7,1,2]]:
		var prior := ConfigFile.new()
		prior.set_value("menu", "quality", row[0])
		prior.set_value("menu", "audio_enabled", false)
		if row[2]>=0:prior.set_value("menu","mobile_quality_version",row[2])
		if prior.save(Menu.CONFIG)!=OK:quit(2);return
		var menu := Menu.new()
		menu.mobile_startup_profile=true
		root.add_child(menu)
		var actual: Dictionary=menu.get_settings()
		checked+=1
		if actual.quality!=row[1] or actual.audio_enabled:
			printerr("ANDROID_SAVED_QUALITY_FAIL prior=",row[0]," schema=",row[2]," expected=",row[1]," got=",actual)
			failed+=1
		menu.queue_free()
		await process_frame
		await process_frame
	DirAccess.remove_absolute(Menu.CONFIG)
	print("ANDROID_SAVED_QUALITY ", checked-failed, "/", checked)
	quit(1 if failed else 0)

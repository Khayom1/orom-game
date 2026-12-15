extends "res://qa/grip_capture.gd"
## Same existing input/inspection sequence, with actual skin and clock telemetry.
const ActualSkin=preload("res://qa/hand_skin.gd")

func run()->void:
	if not is_equal_approx(Engine.time_scale,1.0) or Engine.physics_ticks_per_second!=60:
		push_error("Hand comparison requires ordinary time scale1 and physics60");quit(2);return
	await super.run()

func capture(id:String,caption:String,inspection:=true)->void:
	await super.capture(id,caption,inspection)
	var row:Dictionary=rows.back()
	row["time_scale"]=Engine.time_scale
	row["physics_ticks_per_second"]=Engine.physics_ticks_per_second
	row["camera_transform"]=str(root.get_camera_3d().global_transform)
	row["handset_visible"]=phone.model.visible
	if phone.model.visible:
		row["weighted_skin_contact"]=ActualSkin.phone_contacts(game.player.avatar,phone.model.global_transform,ActualSkin.points(game.player.avatar,"R"))

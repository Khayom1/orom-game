extends SceneTree

func _initialize() -> void:
	run.call_deferred()

func xyz(v: Vector3) -> Array:
	return [v.x, v.y, v.z]

func run() -> void:
	var world := load("res://game/yozgand/yozgand_real.tscn").instantiate() as Node3D
	root.add_child(world)
	if not world.build_ok or not is_instance_valid(world.panj):
		push_error("Code33 Panj failed to load")
		quit(1)
		return
	var panj:Node3D=world.panj
	var origin:Vector3=panj.approach_origin
	panj.update_focus(origin)
	for i in range(120):
		if panj.art.has("bazaar"):
			break
		await process_frame
	if not panj.art.has("bazaar"):
		push_error("Panj bazaar never mounted")
		quit(2)
		return
	var road=world.corridor
	var market:Node3D=panj.art["bazaar"]
	var lines:Array=[]
	var extent:float=road.length_m
	for i in range(161):
		var station:float=extent-80.0+0.5*i
		var j:=clampi(road.station.bsearch(station)-1,0,road.frames.size()-2)
		var t:float=(station-road.station[j])/(road.station[j+1]-road.station[j])
		lines.append(xyz(road.point_at(station)-origin)+[lerpf(road.widths[j],road.widths[j+1],t)])
	var apron:Array=[]
	if road.terminal_apron:
		var k:int=road.frames.size()-2
		apron=[road.station[k]-extent,xyz(road.frames[k-1]-origin),xyz(road.frames[k]-origin),road.widths[k]]
	var args := OS.get_cmdline_user_args()
	if args.size()!=1:
		quit(3)
		return
	var file:=FileAccess.open(args[0],FileAccess.WRITE)
	if not file:
		quit(4)
		return
	file.store_string(JSON.stringify({"market_center_delta_m":xyz(market.global_position-origin),"market_entrance_delta_m":xyz(panj.gates["bazaar"]-origin),"civic_yaw_deg_godot":rad_to_deg(panj.global_rotation.y),"market_yaw_deg_godot":rad_to_deg(market.global_rotation.y),"approach_smoothed_delta_m":lines,"terminal_apron":apron},"  ")+"\n")
	quit(0)

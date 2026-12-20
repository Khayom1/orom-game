extends SceneTree
## Active district vs the unmodified metered workshop; stock multiplayer
## checkpoint validation/migration and explicitly attributed contact damage.
const Fleet=preload("res://game/yozgand/district_fleet.gd")
const Condition=preload("res://game/yozgand/fleet/runtime/condition/vehicle_condition.gd")
var total:=0
var failed:=0
func check(ok:bool,label:String)->void:
	total+=1
	if not ok: failed+=1;push_error(label)
func sample(frame:int, distance:int, ignition:bool, powered:bool, brake:bool, impact:=false)->Dictionary:
	return {"frame":frame,"distance_mm":distance,"ignition":ignition,"powered":powered,"hard_brake":brake,
		"load_bp":9700 if powered else 0,"roughness_bp":8000,"coolant_deci_c":900,"overrev":false,"towed":false,
		"impact_id":1 if impact else 0,"impact_delta_v_mm_s":8000 if impact else 0,"impact_zone":"front" if impact else "none"}
func _initialize()->void:
	var district:=Fleet.new()
	var store= district.condition
	var source:Dictionary=JSON.parse_string(FileAccess.get_file_as_string("res://game/yozgand/district_fleet_roster.json"))
	check(source.vehicles.size()==4,"current district must exercise four authored cars")
	for row:Dictionary in source.vehicles:
		var id:String=row.instance_id
		var made:Dictionary=store.create_vehicle_for_trim(id,row.model_key,row.trim_id)
		check(made.ok,id+" authored")
		var initial:Dictionary=made.view.condition
		var r:Dictionary={}
		var transitions_ok:=true
		for tick in range(1,1801):
			var phase:=tick%180
			var powered:=phase<84
			var rolling:=phase<122
			var input:=sample(tick,450 if rolling else 0,true,powered,rolling and not powered)
			r=store.tick_vehicle(id,input)
			if not r.ok or not r.view.combustion or r.view.cut_reason!="none":
				transitions_ok=false;break
		check(transitions_ok,id+" running through takeoff, service-brake and idle cycles")
		if not r.get("ok",false):continue
		var v:Dictionary=r.view
		check(v.condition.fuel_ml==initial.tank_ml and v.condition.fuel_remainder==0 and r.delta.fuel_burned_ml==0,id+" no fuel consumed")
		check(v.condition.components==initial.components and v.odometer_mm>540000,id+" road distance without passive wear")
		r=store.tick_vehicle(id,sample(1801,0,false,false,false))
		check(r.ok and not r.view.combustion and r.view.cut_reason=="switched_off",id+" deliberate ignition-off still honored")
		r=store.tick_vehicle(id,sample(1802,0,true,false,false))
		check(r.ok and r.view.combustion,id+" restart")
		r=store.tick_vehicle(id,sample(1803,0,true,false,false,true))
		check(r.ok and r.delta.impact_severity_bp>0 and r.view.condition.components.body<initial.components.body and r.view.damage_zone=="front",id+" explicit contact still damages body")
		var old:=Condition.new()
		check(old.create_vehicle_for_trim(id,row.model_key,row.trim_id,1).ok,id+" metered fixture")
		var classic:Dictionary={}
		for j in range(1,70):classic=old.tick_vehicle(id,sample(j,1000,true,true,false))
		check(classic.ok and classic.view.condition.fuel_ml==0 and not classic.view.combustion,id+" old policy genuinely depleted")
		var raw:=old.checkpoint_one(id)
		check(store.validate_checkpoint_one(id,raw),id+" valid legacy empty checkpoint")
		check(not store.validate_checkpoint_one(id,"{}".to_utf8_buffer()),id+" invalid checkpoint stays rejected")
		var migrated:Dictionary=store.restore_checkpoint_one(id,raw)
		check(migrated.condition.fuel_ml==initial.tank_ml and migrated.cut_reason!="fuel" and migrated.odometer_mm==classic.view.odometer_mm,id+" rejoined without losing distance or remaining stranded")
		r=store.tick_vehicle(id,sample(70,0,true,false,false))
		check(r.ok and r.view.combustion,id+" legacy car starts on next eligible input")
		var snap:PackedByteArray=old.snapshot()
		var second:=Fleet.new()
		var migrated_store=second.condition
		check(migrated_store.restore(snap,0).ok and migrated_store.project_vehicle(id).condition.fuel_ml==initial.tank_ml,id+" whole-store legacy migration")
		second.free()
	district.free()
	print("DISTRICT_FREE_DRIVE ",total-failed,"/",total)
	quit(0 if failed==0 else 1)

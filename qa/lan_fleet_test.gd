extends SceneTree
## Isolated host policy checks. Real multiplayer/fleet replication has its own
## two-main-scene fixture; these checks do not pretend to be Android evidence.
const Lan=preload("res://game/lan_session.gd")
var checks:=0
var failures:Array[String]=[]

func _initialize() -> void: run.call_deferred()

func check(value: bool,label: String) -> void:
	checks+=1
	if not value: failures.append(label)
	print(("PASS " if value else "FAIL ")+label)

func row(x: float,speed:=0.0,available:=true) -> Dictionary:
	return {"positions":[Vector3(x,1,0),Vector3(x+1,1,0),Vector3(x-1,1,0),Vector3(x,1,1)],"speed":speed,"available":available}

func run() -> void:
	var service:=Lan.new()
	service.storage_path="user://OROM-qa-fleet.json"
	root.add_child(service)
	check(service.host("Fleet QA",24795)==OK,"Real host socket starts")
	service.player_states[1]={"position":Vector3(40,1,0)}
	service.configure_fleet_access([row(0,15),row(40,0,false),row(80)])
	check(service._vehicle_seats.size()==12,"All three bounded safety rows are configured")
	service.request_seat(4)
	check(service.seat_owners.is_empty(),"Household driver seat requires explicit loan")
	service.configure_fleet_access([row(0,15),row(40),row(80)])
	service.request_seat(4)
	check(service.seat_owners.get(4)==1,"Stopped borrowed car can board while another car is moving")
	check(service.driver_vehicle(1)==1,"Driver vehicle is inferred from authoritative global seat")
	service.player_states[1].position=Vector3(80,1,0)
	service.request_seat(8)
	check(service.seat_owners.size()==1 and service.seat_owners.get(4)==1,"One peer cannot occupy two different cars")
	var controls:Array=[]
	service.vehicle_control_received.connect(func(id:int,t:float,s:float,b:float):controls.append([id,t,s,b,service.driver_vehicle(id)]))
	service._accept_controls(1,0.8,-0.2,0.0)
	check(controls.size()==1 and controls[0][4]==1,"Input is routed to the driver's car without a client car ID")
	service._accept_controls(8,1.0,0.0,0.0)
	check(controls.size()==1,"An unseated sender cannot drive any fleet member")
	var acks:Array=[]
	service.seat_result.connect(func(id:int,index:int,accepted:bool,reason:String):acks.append([id,index,accepted,reason]))
	service.configure_fleet_access([row(0),row(40,9),row(80)])
	service.release_seat()
	check(service.seat_owners.get(4)==1 and not acks.back()[2],"Exit checks the occupied car speed, even when beach car is stopped")
	service.configure_fleet_access([row(0,9),row(40),row(80)])
	service.release_seat()
	check(service.seat_owners.is_empty() and acks.back()[1]==-1 and acks.back()[2],"Safe release ACK is independent of another moving car")
	service.request_seat(9)
	check(service.seat_owners.get(9)==1 and service.driver_vehicle(1)==-1,"Passenger seat in third car is not a driver")
	service._accept_controls(1,1.0,0.0,0.0)
	check(controls.size()==1,"Passenger cannot steer the household car")
	service.release_seat()
	service.request_seat(8)
	check(service.driver_vehicle(1)==2,"Third car driver ownership works")
	service.configure_fleet_access([row(0),row(40),row(80,11)])
	service._release_seat_host(1,true)
	check(service.seat_owners.is_empty(),"Forced disconnect cleanup releases moving-car reservations")
	service.player_states[1].position=Vector3(0,1,0)
	service.request_seat(4)
	check(service.seat_owners.is_empty(),"A valid fleet index does not bypass proximity")
	check(service.request_seat(12)==ERR_INVALID_PARAMETER,"Out-of-range fourth-car request is rejected")
	var previous:=service._vehicle_seats.duplicate()
	var invalid:=row(100)
	invalid.positions[2]=Vector3(NAN,0,0)
	service.configure_fleet_access([row(0),invalid,row(80)])
	check(service._vehicle_seats==previous,"Invalid car row cannot partially replace safety tables")
	service.configure_fleet_access([row(0),row(40),row(80),row(120)])
	check(service._vehicle_seats==previous,"Fleet size is bounded to three vehicles")
	service._receive_seats({0:1,4:1})
	check(service.seat_owners.is_empty(),"Malformed snapshot cannot duplicate one peer across cars")
	service._receive_seats({12:2})
	check(service.seat_owners.is_empty(),"Malformed snapshot cannot create a fourth-car seat")
	service._receive_seats({4:1,9:2})
	check(service.seat_owners.size()==2 and service.driver_vehicle(1)==1,"Valid bounded multi-car ownership snapshot is retained")
	service._release_seat_host(1,true)
	service._release_seat_host(2,true)
	service.player_states[1].position=Vector3(40,1,0)
	service.configure_fleet_access([row(0),row(40),row(80)])
	service.before_vehicle_action=func():service.configure_fleet_access([row(0),row(40,12),row(80)])
	service.request_seat(4)
	check(service.seat_owners.is_empty(),"Entry refreshes live car speed instead of trusting an older snapshot")
	service.before_vehicle_action=func():service.configure_fleet_access([row(0),row(40),row(80)])
	service.request_seat(4)
	service.before_vehicle_action=func():service.configure_fleet_access([row(0),row(40,12),row(80)])
	service.release_seat()
	check(service.seat_owners.get(4)==1 and not acks.back()[2],"Release refreshes live car speed before its authoritative ACK")
	service.leave()
	check(service.seat_owners.is_empty() and service._vehicle_speeds.is_empty(),"Leave clears all fleet safety and ownership state")
	service.queue_free()
	await process_frame
	var report={"checks":checks,"failures":failures,"protocol":Lan.PROTOCOL_VERSION,"scope":"Host policy; no physical devices or mocked transport success"}
	var file:=FileAccess.open("res://build/lan-fleet.json",FileAccess.WRITE)
	if file!=null:file.store_string(JSON.stringify(report,"\t"))
	print("OROM_LAN_FLEET_OK" if failures.is_empty() else "OROM_LAN_FLEET_FAILED")
	quit(0 if failures.is_empty() else 1)

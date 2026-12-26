extends RefCounted
## Shared actual registered native seat markers. Capacity follows the source
## model, never assumes a sedan's four seats when this is a two-seat GT car.
static func register(car:RigidBody3D,sockets:Array)->void:
	var visual_root:Node3D=car.get_node("FleetVisual")
	var points:Array[Marker3D]=[]
	for i:int in sockets.size():
		var marker:=visual_root.get_node("DriverSeat") as Marker3D if i==0 else Marker3D.new()
		if i>0:
			marker.name=["DriverSeat","FrontPassengerSeat","RearLeftSeat","RearRightSeat"][i]
			visual_root.add_child(marker)
		marker.position=sockets[i]
		points.append(marker)
	car.set_meta("district_seat_markers",points)

static func capacity(car:RigidBody3D)->int:
	if not is_instance_valid(car):return 0
	return (car.get_meta("district_seat_markers",[]) as Array).size()

static func valid(car:RigidBody3D,seat:int)->bool:
	return seat>=0 and seat<capacity(car)

static func local(car:RigidBody3D,seat:int)->Vector3:
	if not valid(car,seat):return Vector3.INF
	var points:Array=car.get_meta("district_seat_markers")
	return car.get_visual_datum_local_m()+(points[seat] as Marker3D).position

# Exit search may try the opposite door, then the other row only for a
# vehicle which genuinely owns those seats/doors. A GT3 RS cannot exit via
# a fictitious rear opening; peer passenger authorization stays one door.
static func exit_candidates(car:RigidBody3D,seat:int,peer:bool,allow_other_rows:bool)->Array[int]:
	var out:Array[int]=[]
	if not valid(car,seat):return out
	out.append(seat)
	if not peer:
		if valid(car,seat^1):out.append(seat^1)
		if allow_other_rows:
			if valid(car,seat^2):out.append(seat^2)
			if valid(car,seat^3):out.append(seat^3)
	return out

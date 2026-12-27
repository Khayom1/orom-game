extends RefCounted
## A signed steering sample piggybacks only on negotiated car snapshots.
## Lower five public lamp/engine bits and RPC signatures remain unchanged.
const BASE := 31
const PRESENT := 1 << 13
const Grip := preload("res://game/yozgand/district_wheel_grip.gd")
const Source := preload("res://game/yozgand/district_source_steering.gd")

static func pack_angle(flags:int,angle:float)->int:
	if (flags&1)==0 or not is_finite(angle):return flags&BASE
	return (flags&BASE)|PRESENT|((127+roundi(clampf(angle,-1.,1.)*127.))<<5)

static func valid(flags:int,permitted:bool)->bool:
	if flags>=0 and flags<=BASE:return true
	return permitted and flags>=0 and flags<2*PRESENT and (flags&PRESENT)!=0 and (flags&1)!=0 and ((flags>>5)&255)!=255

static func decode_angle(flags:int)->float:
	return float(((flags>>5)&255)-127)/127. if (flags&PRESENT)!=0 else 0.

static func wire_flags(flags:int,lamp:bool,steering:bool)->int:
	if lamp:return flags if steering else flags&BASE
	return flags&7 if (flags&1)!=0 else flags&3

static func wheel(car:RigidBody3D,angle:float)->void:
	# Frozen networking proxies have no drivetrain ticks. Rotate their actual
	# art only. Never drive a local body or overwrite its telemetry/physics.
	if not car.freeze:return
	var art:Dictionary=car._art
	if art.has("instruments"):
		var rim:=art.instruments.get("Steering") as Node3D
		if is_instance_valid(rim):rim.rotation.z=angle*15.
	if car.model_key=="porsche_911_gt3_rs":car._visual_cache.update_porsche_steering(art,angle)
	Source.update(art,angle)

extends RefCounted
## A live LAN guest checkpoint. No world, object, audio, inventory or scene is
## deserialized. The host keeps this bounded primitive receipt in memory only.
const WIDTH:=9
const TOKEN_LEN:=64

static func token_ok(token:String)->bool:
	return token.length()==TOKEN_LEN and token.is_valid_hex_number(false)

static func position_ok(world:Node3D,at:Vector3)->bool:
	if not is_instance_valid(world) or not at.is_finite() or absf(at.x)>20000. or absf(at.z)>20000. or absf(at.y)>4000.:return false
	return bool(world.call("valid_visit_position",at)) if world.has_method("valid_visit_position") else true

static func transform_ok(world:Node3D,t:Transform3D)->bool:
	if not t.is_finite() or not position_ok(world,t.origin):return false
	var b:=t.basis
	return b.y.y>.35 and absf(b.determinant()-1.)<.035 and absf(b.x.length_squared()-1.)<.035 and absf(b.y.length_squared()-1.)<.035 and absf(b.z.length_squared()-1.)<.035 and absf(b.x.dot(b.y))<.035 and absf(b.x.dot(b.z))<.035 and absf(b.y.dot(b.z))<.035

static func read(world:Node3D,raw:Array)->Array:
	if raw.size()!=WIDTH or not raw[0] is Vector3 or not raw[1] is float or not raw[2] is float or not raw[3] is Vector3 or not raw[4] is bool or not raw[5] is int or not raw[7] is Vector3 or not raw[8] is Vector3:return []
	var at:Vector3=raw[0]; var yaw:float=raw[1]; var pitch:float=raw[2]; var v:Vector3=raw[3]
	var seated:bool=raw[4];var seat:int=raw[5]
	var linear:Vector3=raw[7];var angular:Vector3=raw[8]
	if not position_ok(world,at) or not is_finite(yaw) or not is_finite(pitch) or absf(pitch)>2. or not v.is_finite() or v.length_squared()>22500. or seat< -1 or seat>3:return []
	if not linear.is_finite() or linear.length_squared()>15625. or not angular.is_finite() or angular.length_squared()>1296.:return []
	var transform:Variant=null
	if raw[6] is Transform3D and transform_ok(world,raw[6]):
		transform=raw[6]
	elif raw[6]!=null and not raw[6] is Transform3D:return []
	# A faulty or flipped car never invalidates an otherwise safe foot point.
	if transform==null:seat=-1;linear=Vector3.ZERO;angular=Vector3.ZERO
	return [at,wrapf(yaw,-PI,PI),pitch,v,seated,seat,transform,linear,angular]

static func capture(actor:CharacterBody3D,fleet:Node)->Array:
	var car:Array=[]
	if is_instance_valid(fleet) and fleet.has_method("checkpoint_guest_car"):
		car=fleet.checkpoint_guest_car()
	var at:Vector3=actor.global_position
	if is_instance_valid(fleet) and fleet.has_method("passenger_resume_position"):
		at=fleet.passenger_resume_position()
	return [at,float(actor.get("yaw")),float(actor.get("pitch")) if "pitch" in actor else 0.0,actor.velocity,bool(actor.get("sitting")),
		car[0] if not car.is_empty() else -1,car[1] if not car.is_empty() else null,
		car[2] if not car.is_empty() else Vector3.ZERO,car[3] if not car.is_empty() else Vector3.ZERO]

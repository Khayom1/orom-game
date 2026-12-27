extends RefCounted
## Fixed envelope: 20 bytes for current 159 roster leases and at most three
## observed chassis. No passenger names, Variant decoding, money or input.
const Runtime:=preload("room_transit_service.gd")
const Calendar:=preload("res://game/people/district_schedule.gd")
const Book:=preload("school_taxi_register.gd")
const BusSeats:=preload("school_minibus_cabin.gd")
const MAGIC:=0x3143564f
const FRAME:=6
const BYTES:=30
static func mask_bytes()->int:return ceili(float(Calendar.PEOPLE.data.size())/8.)
static func make(rows:Array,mask:PackedByteArray,seq:int)->PackedByteArray:
	var buf:=PackedByteArray()
	if rows.size()>Runtime.MAX_MODELS or mask.size()!=mask_bytes():return buf
	var head:=8+mask.size();buf.resize(head+rows.size()*BYTES)
	buf.encode_u32(0,MAGIC);buf[4]=FRAME;buf.encode_u16(5,seq);buf[7]=rows.size()
	for j in mask.size():buf[8+j]=mask[j]
	for i in rows.size():
		var row:Array=rows[i];var k:=head+i*BYTES;buf[k]=row[0];buf[k+1]=row[1]
		var pose:Transform3D=row[2];var pos:=pose.origin;var rot:=pose.basis.orthonormalized().get_rotation_quaternion()
		buf.encode_float(k+2,pos.x);buf.encode_float(k+6,pos.y);buf.encode_float(k+10,pos.z)
		var parts:=Vector4(rot.x,rot.y,rot.z,rot.w)
		for j in 4:buf.encode_s16(k+14+2*j,roundi(parts[j]*32760.))
		buf.encode_u16(k+22,clampi(roundi(row[3]*100.),0,5000))
		for j in 6:buf[k+24+j]=row[4][j]
	return buf
static func read(buf:PackedByteArray)->Dictionary:
	var head:=8+mask_bytes()
	if buf.size()<head or buf.decode_u32(0)!=MAGIC or buf[4]!=FRAME or buf[7]>Runtime.MAX_MODELS or buf.size()!=head+int(buf[7])*BYTES:return {}
	var rows:=[];var fleet_seen:={};var riders_seen:={}
	for i in int(buf[7]):
		var k:=head+BYTES*i;var id:=int(buf[k]);var kind:=int(buf[k+1])
		if id>10 or fleet_seen.has(id) or kind>=Runtime.PHASES.size():return {}
		var p:=Vector3(buf.decode_float(k+2),buf.decode_float(k+6),buf.decode_float(k+10))
		if not p.is_finite() or absf(p.x)>20000. or absf(p.z)>20000. or absf(p.y)>4000.:return {}
		var parts:=Vector4.ZERO
		for j in 4:parts[j]=float(buf.decode_s16(k+14+2*j))/32760.
		var q:=Quaternion(parts.x,parts.y,parts.z,parts.w)
		if absf(q.length_squared()-1.)>.015 or buf.decode_u16(k+22)>5000:return {}
		var seats:=buf.slice(k+24,k+30)
		for slot in 6:
			var ordinal:=int(seats[slot]);if ordinal==255:continue
			if ordinal>=Calendar.PEOPLE.data.size() or riders_seen.has(ordinal):return {}
			var person:Dictionary=Calendar.PEOPLE.data[ordinal]
			if id==10:
				if String(person.id) not in Book.MINIBUS_PUPILS or not BusSeats.allowed(person,slot):return {}
			elif not Book.allowed_seat(person,slot):return {}
			riders_seen[ordinal]=true
		fleet_seen[id]=true;rows.append([id,kind,Transform3D(Basis(q.normalized()),p),buf.decode_u16(k+22)*.01,seats])
	return {"rows":rows,"mask":buf.slice(8,head),"seq":buf.decode_u16(5)}

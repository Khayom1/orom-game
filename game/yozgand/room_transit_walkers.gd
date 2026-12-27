extends RefCounted
## Bounded passive observer packet; only real host CharacterBody3Ds of
## leased passengers qualify. No route generation, gameplay or NPC commands.
const Book:=preload("res://game/people/district_schedule.gd")
const MAGIC:=0x3143564f
const FRAME:=7
const N:=5
const WIDTH:=16
const STATES:=["taxi_walk","waiting_taxi","school_walk","return_home"]
static func make(rows:Array,seq:int)->PackedByteArray:
	var b:=PackedByteArray()
	if rows.size()>N:return b
	b.resize(8+WIDTH*rows.size());b.encode_u32(0,MAGIC);b[4]=FRAME;b.encode_u16(5,seq);b[7]=rows.size()
	for i in rows.size():
		var r:Array=rows[i];var k:=8+i*WIDTH;var p:Vector3=r[1]
		b[k]=r[0];b[k+1]=r[4]|(4 if r[3] else 0)
		b.encode_float(k+2,p.x);b.encode_float(k+6,p.y);b.encode_float(k+10,p.z);b.encode_s16(k+14,roundi(wrapf(float(r[2]),-PI,PI)*32760./PI))
	return b
static func read(b:PackedByteArray)->Dictionary:
	if b.size()<8 or b.decode_u32(0)!=MAGIC or b[4]!=FRAME or b[7]>N or b.size()!=8+int(b[7])*WIDTH:return {}
	var rows:=[];var used:={}
	for i in int(b[7]):
		var k:=8+i*WIDTH;var j:=int(b[k]);var flags:=int(b[k+1])
		if j>=Book.PEOPLE.data.size() or used.has(j) or flags>7:return {}
		var p:=Vector3(b.decode_float(k+2),b.decode_float(k+6),b.decode_float(k+10))
		if not p.is_finite() or absf(p.x)>20000. or absf(p.z)>20000. or absf(p.y)>4000.:return {}
		used[j]=true;rows.append([String(Book.PEOPLE.data[j].id),p,b.decode_s16(k+14)*PI/32760.,(flags&4)!=0,STATES[flags&3]])
	return {"rows":rows,"seq":b.decode_u16(5)}

extends RefCounted
## Fictional residential lane, in Panj arrival-local metres. It is not a
## survey of real families. Shared source for the baked exterior and map.
const STREET_Z := -97.0
const START := Vector2(0.,-89.)
const ENDS := Vector2(-53.,52.)
# x, z, facade width, house depth. No occupied shell crosses the lane.
const LOTS := [
	Vector4(-47.,-109.0,10.4,7.), Vector4(-28.,-108.4,11.6,7.4),
	Vector4(-10.,-110.1,9.0,7.), Vector4(9.,-108.7,10.6,6.6),
	Vector4(27.,-109.8,11.8,7.2), Vector4(46.,-109.,9.4,6.8)]
const FLOORS := [1,2,1,1,2,1]
const SEEDS := [246,914,170,1206,572,344]
static func footprint(i:int)->PackedVector2Array:
	var l:Vector4=LOTS[i]
	var x:=l.x;var z:=l.y;var w:=l.z*.5;var d:=l.w*.5
	# Longest/front face first: the actual door faces the lane.
	var ring:=PackedVector2Array([Vector2(x+w,z+d),Vector2(x-w,z+d),Vector2(x-w,z-d)])
	if i==1 or i==3 or i==5:
		ring.append_array(PackedVector2Array([Vector2(x+w-2.8,z-d),Vector2(x+w-2.8,z-d+1.2),Vector2(x+w,z-d+1.2)]))
	else:ring.append(Vector2(x+w,z-d))
	return ring
static func door(i:int)->Vector2:
	var l:Vector4=LOTS[i]
	var bays:=clampi(floori((l.z-.35)/3.15),1,5)
	return Vector2(l.x+l.z*.5-(float(bays>>1)+.5)*l.z/bays,l.y+l.w*.5)

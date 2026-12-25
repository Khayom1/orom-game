extends RefCounted
## Morning/evening walks start and end at an existing resident's own threshold.
## A walk is booked around driving, receiving visitors, and visiting another
## household. A real outing is NOT minted on demand because the camera arrived.
const Map:=preload("res://game/people/street_outings.json")
const Cars:=preload("res://game/people/private_car_owners.gd")
var paths:={}
var index:={}
var guests:={}
var itineraries:={}
var day:=-1
var nearby:Array=[]
# The route calendar is immutable within the simulated day. Only keep
# itineraries intersecting this small time block; never scan every nearby
# household or duplicate its current path at each 0.29-second poll.
const BLOCK_MINUTES:=24
var _block_day:=-2147483648
var _block_minute:=-1
var _block_events:Array=[]
var _sample_stamp:=-2147483648
var _suffix_cache:Dictionary={}
# Diagnostic counters count actual calendar and suffix work, not frames.
var block_builds:=0
var window_records:=0
var suffix_samples:=0

var current_cell:=Vector2i(2147483647,0)
func _v(x:Array)->Vector3:return Vector3(x[0],0,x[1])
func _cell(p:Vector3)->Vector2i:return Vector2i(floori(p.x/48.),floori(p.z/48.))
func load_map(home:RefCounted)->void:
	for h:Dictionary in home.homes.values():
		if not guests.has(h.neighbor):guests[h.neighbor]=[]
		guests[h.neighbor].append(h)
	for id:String in Map.data:
		var h:Dictionary=home.homes[id];var paths0:Array=[]
		for way:Array in Map.data[id]:
			var path:=PackedVector3Array()
			for src:Array in h.path+way:
				var q:=_v(src)
				if path.is_empty():path.append(q);continue
				var prev:=path[-1];var span:=prev.distance_to(q)
				if span<.03:continue
				var n:=maxi(1,ceili(span/2.5))
				for j in range(1,n+1):path.append(prev.lerp(q,float(j)/n))
			if path.size()<3:continue
			for k in path.size():
				var cell:=_cell(path[k])
				if not index.has(cell):index[cell]={}
				index[cell][id]=true
			var back:=path.duplicate();back.reverse();back.remove_at(0)
			path.append_array(back)
			var length:=0.
			for k in range(1,path.size()):length+=path[k-1].distance_to(path[k])
			paths0.append([path,length])
		if not paths0.is_empty():paths[id]=paths0

func _clip_windows(win:Array,booked:Array,span:int)->Array[Vector2i]:
	var result:Array[Vector2i]=[]
	for w:Vector2i in win:
		var parts:Array[Vector2i]=[w]
		for b:Vector2i in booked:
			var next:Array[Vector2i]=[]
			for z:Vector2i in parts:
				if z.x<=mini(z.y,b.x-span-2):next.append(Vector2i(z.x,mini(z.y,b.x-span-2)))
				if maxi(z.x,b.y+2)<=z.y:next.append(Vector2i(maxi(z.x,b.y+2),z.y))
			parts=next
		result.append_array(parts)
	return result

func _schedule(h:Dictionary,home:RefCounted,stamp:int)->Array:
	if itineraries.has(h.id):return itineraries[h.id]
	var ans:Array=[];itineraries[h.id]=ans
	var seed:=posmod(String(h.id).hash(),100019);var choices:Array=paths[h.id]
	var person:Dictionary=home.person(h)
	var speed:=(.80 if person.category=="elder" else 1.12)+float(posmod(String(person.id).hash(),997))/997.*.14
	var booked:Array=[]
	var own:Dictionary=Cars.FACADE.data.get(h.resident_id,{})
	if not own.is_empty():booked.append(Vector2i(floori(own.start),ceili(own.finish)))
	if int(h.visit_day)==posmod(day,2):
		var visit:Vector3i=home.timing(h,stamp)
		if visit.y>0:booked.append(Vector2i(visit.x,visit.z+visit.y))
	for guest:Dictionary in guests.get(h.id,[]):
		if int(guest.visit_day)==posmod(day,2):
			var t:Vector3i=home.timing(guest,stamp)
			if t.y>0:booked.append(Vector2i(t.x+t.y,t.z))
	# Young/older adults have their own habits. At most two outings in the
	# long outdoor day, never repeated loops or people walking all night.
	for slot in 2:
		var pick:=posmod(seed+day+slot,choices.size())
		var spec:Array=choices[pick];var span:=ceili(float(spec[1])/speed)
		var lo:=390 if slot==0 else 720
		var hi:=782 if slot==0 else 1185
		if span>hi-lo:continue
		var free:=_clip_windows([Vector2i(lo,hi-span)],booked,span)
		var count:=0
		for w:Vector2i in free:count+=w.y-w.x+1
		if count<=0:continue
		var offset:=posmod(seed*(7 if slot==0 else 17)+day*23+slot*29,count)
		for w:Vector2i in free:
			if offset<=w.y-w.x:
				var begin:=w.x+offset
				ans.append({"begin":begin,"end":begin+span,"path":spec[0],"speed":speed,"slot":slot})
				booked.append(Vector2i(begin,begin+span));break
			offset-=w.y-w.x+1
	return ans

func _prepare_block(home:RefCounted,stamp:int,minute:int)->void:
	var block:=floori(float(minute)/BLOCK_MINUTES)
	if _block_day==day and _block_minute==block:return
	_block_day=day;_block_minute=block;_block_events.clear();block_builds+=1
	var lower:=block*BLOCK_MINUTES;var upper:=lower+BLOCK_MINUTES
	# Keep the existing cell-order and slot-order (including tied costs).
	# The half-open overlap cannot admit a walk at its ending minute.
	for hid:String in nearby:
		var h:Dictionary=home.homes[hid]
		for event:Dictionary in _schedule(h,home,stamp):
			window_records+=1
			if int(event.begin)<upper and int(event.end)>lower:_block_events.append([h,event])

func collect(d:Node3D,journeys:RefCounted,here:Vector3,stamp:int,out:Array)->void:
	var next:=floori(float(stamp)/1440.)
	if day!=next:day=next;itineraries.clear()
	var cell:=_cell(here)
	if current_cell!=cell:
		current_cell=cell;_block_minute=-1
		var members:={}
		for x in range(-3,4):
			for z in range(-3,4):
				var k:=cell+Vector2i(x,z);if index.has(k):members.merge(index[k])
		nearby=members.keys()
	var m:=posmod(stamp,1440)
	_prepare_block(d.home_life,stamp,m)
	if _sample_stamp!=stamp:
		_sample_stamp=stamp;_suffix_cache.clear()
	for record:Array in _block_events:
		var h:Dictionary=record[0];var event:Dictionary=record[1]
		if m<event.begin or m>=event.end:continue
		var id:String=h.resident_id
		# These mutable checks are deliberately NOT cached, even during the
		# same minute when a taxi claim, completion or body mount changes.
		if d.walkers.has(id) or d.taxi_claims.has(id) or d.taxi_visits.has(id) or not Cars.scheduled_duty(id,stamp).is_empty():continue
		var key:=id+":walk:"+str(day)+":"+str(event.slot)
		if journeys.completed.has(key):continue
		# `_suffix` still performs the original exact distance interpolation.
		# Duplicate at successful admission only: callers may mutate a
		# PackedVector3Array in place, so do not expose shared cache storage.
		if not _suffix_cache.has(key):
			_suffix_cache[key]=journeys._suffix(event.path,float(m-event.begin)*float(event.speed))
			suffix_samples+=1
		var suffix:PackedVector3Array=_suffix_cache[key]
		if suffix.size()<2:continue
		var feet:=suffix[0];var gap:=Vector2(feet.x-here.x,feet.z-here.z).length_squared()
		if gap>95.*95.:continue
		out.append({"id":id,"h":h,"trip":key,"inward":true,"endpoint":"facade_"+String(h.id),"other":"public_verge_"+String(h.road),"purpose":"neighborhood_walk","path":suffix.duplicate(),"cost":gap+36.,"until":day*1440+int(event.end),"road_id":h.road})

extends Node3D
## The authored Panj school is a one-room building with twelve **double** desks.
## Stream all 24 seat owners as a small number of batches. A body or seated
## instance may own an identity, never both. Chairs are measured, not a grid.
const Chairs:=preload("res://game/people/chairs.json")
const Art:=preload("res://game/people/people_art.gd")
var slots:Array=[]
var people_art:RefCounted
var school:Node3D
var seated:={}
var groups:={}
var batches:={}
var signature:=""
var seated_count:=0
var near_seats:={}
var near_view:=Vector3.INF
var _reset_before_refresh:=false
var refreshes:=0
func configure(building:Node3D,cache:RefCounted,authored:Array=[])->void:
	school=building;people_art=cache;slots=Chairs.data if authored.is_empty() else authored
	global_transform=school.global_transform
func point(slot:int)->Vector3:
	var c:Array=slots[slot]
	return to_global(Vector3(c[0],c[1],c[2]))
func set_observer(viewer:Vector3)->void:near_view=viewer
func _closeups(enrolled:Array,active:Dictionary,section:int)->void:
	if not near_view.is_finite():return
	var sorted:=[]
	for p:Dictionary in enrolled:
		if active.has(p.id):continue
		var q:=point(p.seat).distance_squared_to(near_view)
		if q<(5.2*5.2 if near_seats.has(p.id) else 3.9*3.9):sorted.append([q,p])
	sorted.sort_custom(func(a:Array,b:Array)->bool:return a[0]<b[0])
	var keep:={}
	for i in mini(2,sorted.size()):keep[sorted[i][1].id]=sorted[i][1]
	for id:String in near_seats.keys():
		if keep.has(id):continue
		var old:Node3D=near_seats[id];old.hide();old.queue_free();near_seats.erase(id);_reset_before_refresh=true
	for id:String in keep:
		var p:Dictionary=keep[id];var note:=posmod(int(p.seat)+section,4)!=0
		if near_seats.has(id):
			near_seats[id].driver.note=note;continue
		var sc:PackedScene=people_art.get_scene(p.art,true)
		if not sc:continue
		var n:=preload("res://game/people/seated_near.gd").new()
		add_child(n)
		var chair:Array=slots[p.seat];n.position=Vector3(chair[0],chair[1],chair[2]);n.rotation.y=float(chair[3])
		n.setup(p,sc,note);near_seats[id]=n;_reset_before_refresh=true;break
func draw_class(enrolled:Array,active:Dictionary,stamp:int)->void:
	var marks:PackedStringArray=[];var rows:=[];var occupied_slots:={}
	for p:Dictionary in enrolled:
		if active.has(p.id) or occupied_slots.has(int(p.seat)):continue
		occupied_slots[int(p.seat)]=true;marks.append(p.id);rows.append(p)
	var section:=floori(float(posmod(stamp,1440))/8.)
	_closeups(enrolled,active,section)
	var sig:="|".join(marks)+"_"+str(section)
	if sig==signature and not _reset_before_refresh:return
	_reset_before_refresh=false
	var sets:={}
	var new_seated:={}
	for p:Dictionary in rows:
		if near_seats.has(p.id):new_seated[p.id]=int(p.seat);continue
		var note:=posmod(int(p.seat)+section,4)!=0
		var k:=String(p.art)+("_write" if note else "_listen")
		if not sets.has(k):
			var mesh:ArrayMesh=people_art.seated_mesh(p.art,note)
			if not mesh:continue
			sets[k]=[]
			if not batches.has(k):
				var mm:=MultiMesh.new();mm.transform_format=MultiMesh.TRANSFORM_3D
				mm.use_colors=true;mm.use_custom_data=true;mm.mesh=mesh;mm.instance_count=24;mm.visible_instance_count=0
				var batch:=MultiMeshInstance3D.new();batch.name=k;batch.multimesh=mm
				# Inside a fully roofed classroom, directly beneath the roof.
				batch.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				add_child(batch);batches[k]=batch
		sets[k].append(p);new_seated[p.id]=int(p.seat)
	for k:String in batches:
		var mm:MultiMesh=batches[k].multimesh;var arr:Array=sets.get(k,[])
		for i in arr.size():
			var row:Dictionary=arr[i];var chair:Array=slots[row.seat]
			var b:=Basis(Vector3.UP,chair[3]).scaled(Vector3.ONE*Art.adult_scale(row))
			mm.set_instance_transform(i,Transform3D(b,Vector3(chair[0],chair[1],chair[2])))
			mm.set_instance_color(i,Art.palette(row))
			mm.set_instance_custom_data(i,Art.style(row))
		mm.visible_instance_count=arr.size()
	seated=new_seated;seated_count=seated.size();refreshes+=1
	if seated_count==rows.size():signature=sig
func release()->void:
	for id:String in near_seats:
		var old:Node3D=near_seats[id];old.hide();old.queue_free()
	near_seats.clear()
	for n:MultiMeshInstance3D in batches.values():n.multimesh.visible_instance_count=0
	seated.clear();seated_count=0;signature=""

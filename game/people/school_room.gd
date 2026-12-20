extends Node3D
## The authored Panj school is a one-room building with twelve **double** desks.
## Stream all 24 seat owners as a small number of batches. A body or seated
## instance may own an identity, never both. Chairs are measured, not a grid.
const Chairs:=preload("res://game/people/chairs.json")
const Art:=preload("res://game/people/people_art.gd")
var people_art:RefCounted
var school:Node3D
var seated:={}
var groups:={}
var batches:={}
var signature:=""
var seated_count:=0
var refreshes:=0
func configure(building:Node3D,cache:RefCounted)->void:
	school=building;people_art=cache
	global_transform=school.global_transform
func point(slot:int)->Vector3:
	var c:Array=Chairs.data[slot]
	return to_global(Vector3(c[0],c[1],c[2]))
func draw_class(enrolled:Array,active:Dictionary,stamp:int)->void:
	var marks:PackedStringArray=[];var rows:=[]
	for p:Dictionary in enrolled:
		if active.has(p.id):continue
		marks.append(p.id);rows.append(p)
	var section:=floori(float(posmod(stamp,1440))/8.)
	var sig:="|".join(marks)+"_"+str(section)
	if sig==signature:return
	var sets:={}
	var new_seated:={}
	for p:Dictionary in rows:
		var note:=posmod(int(p.seat)+section,4)!=0
		var k:=String(p.art)+("_write" if note else "_listen")
		if not sets.has(k):
			var mesh:ArrayMesh=people_art.seated_mesh(p.art,note)
			if not mesh:continue
			sets[k]=[]
			if not batches.has(k):
				var mm:=MultiMesh.new();mm.transform_format=MultiMesh.TRANSFORM_3D
				mm.use_colors=true;mm.mesh=mesh;mm.instance_count=24;mm.visible_instance_count=0
				var batch:=MultiMeshInstance3D.new();batch.name=k;batch.multimesh=mm
				# Inside a fully roofed classroom, directly beneath the roof.
				batch.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				add_child(batch);batches[k]=batch
		sets[k].append(p);new_seated[p.id]=int(p.seat)
	for k:String in batches:
		var mm:MultiMesh=batches[k].multimesh;var arr:Array=sets.get(k,[])
		for i in arr.size():
			var row:Dictionary=arr[i];var chair:Array=Chairs.data[row.seat]
			var b:=Basis(Vector3.UP,chair[3]).scaled(Vector3.ONE*Art.adult_scale(row))
			mm.set_instance_transform(i,Transform3D(b,Vector3(chair[0],chair[1],chair[2])))
			mm.set_instance_color(i,Art.palette(row))
		mm.visible_instance_count=arr.size()
	seated=new_seated;seated_count=seated.size();refreshes+=1
	if seated_count==rows.size():signature=sig
func release()->void:
	for n:MultiMeshInstance3D in batches.values():n.multimesh.visible_instance_count=0
	seated.clear();seated_count=0;signature=""

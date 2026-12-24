extends "res://qa/cabin_attachment_geometry.gd"
## CPU-skin real player hands; cross-test edges of hand and wheel triangles.
## Neither closed-mesh assumptions nor distance-to-the-wrist can pass a crossing.
const Grip=preload("res://game/yozgand/district_wheel_grip.gd")
var packets:=[]
var f_count:=0
func bake(a:Node3D)->void:
	var sk:Skeleton3D=a.skeleton
	for node:MeshInstance3D in a.body.find_children("*","MeshInstance3D",true,false):
		if not node.skin:continue
		for s:int in node.mesh.get_surface_count():
			var arr:=node.mesh.surface_get_arrays(s)
			var v:PackedVector3Array=arr[Mesh.ARRAY_VERTEX];var idx:PackedInt32Array=arr[Mesh.ARRAY_INDEX]
			var w:PackedFloat32Array=arr[Mesh.ARRAY_WEIGHTS];var b:PackedInt32Array=arr[Mesh.ARRAY_BONES]
			if w.is_empty():continue
			var near:=PackedByteArray();near.resize(v.size())
			@warning_ignore("integer_division")
			var stride:=w.size()/v.size()
			for i in v.size():
				for k in stride:
					if w[i*stride+k]<.01:continue
					var n:=str(node.skin.get_bind_name(b[i*stride+k]))
					if n.ends_with(" Hand") or " Finger" in n:near[i]=1;break
			var pts:Dictionary={};var faces:=PackedInt32Array()
			for t in range(0,idx.size(),3):
				if not (near[idx[t]] or near[idx[t+1]] or near[idx[t+2]]):continue
				for j in 3:
					var vi:=idx[t+j]
					if not pts.has(vi):
						var infs:Array=[]
						for k in stride:
							var wi:=w[vi*stride+k]
							if wi>.00001:
								var bi:=b[vi*stride+k]
								infs.append([sk.find_bone(node.skin.get_bind_name(bi)),node.skin.get_bind_pose(bi)*v[vi],wi])
						pts[vi]=[pts.size(),infs]
					faces.append(int(pts[vi][0]))
			if not pts.is_empty():packets.append([pts.values(),faces])
func bound(p:Vector3,q:Vector3,r:Vector3)->AABB:
	return AABB(p,Vector3.ZERO).expand(q).expand(r).grow(.00003)
func rim_mesh(car:Node3D,frame:Transform3D,rad:float)->Array:
	var tris:Array=[];var matname:String={"opel_astra_g":"Cockpit Leather","toyota_corolla_s_2012":"Cabin · leather","bmw_m5_cs":"Cabin | M Alcantara textile"}[car.model_key]
	for m:MeshInstance3D in car.find_children("*","MeshInstance3D",true,false):
		if not m.mesh or not m.is_visible_in_tree():continue
		var t:=frame.affine_inverse()*m.global_transform
		for s:int in m.mesh.get_surface_count():
			var mat:=m.mesh.surface_get_material(s)
			if not mat or mat.resource_name!=matname:continue
			var arr:=m.mesh.surface_get_arrays(s);var v:PackedVector3Array=arr[Mesh.ARRAY_VERTEX];var idx:PackedInt32Array=arr[Mesh.ARRAY_INDEX]
			for i in range(0,idx.size(),3):
				var a:=t*v[idx[i]];var b:=t*v[idx[i+1]];var c:=t*v[idx[i+2]]
				var avg:Vector3=(a+b+c)/3.
				if absf(avg.z)>.048 or absf(Vector2(avg.x,avg.y).length()-rad)>.042:continue
				tris.append([a,b,c,bound(a,b,c)])
	return tris
func pierce(a:Vector3,b:Vector3,c:Vector3,u:Vector3,v:Vector3,w:Vector3)->bool:
	return hits_face(a,b,u,v,w) or hits_face(b,c,u,v,w) or hits_face(c,a,u,v,w)
func hits_face(p:Vector3,q:Vector3,a:Vector3,b:Vector3,c:Vector3)->bool:
	var ab:=b-a;var ac:=c-a;var dir:=q-p;var h:=dir.cross(ac);var det:=ab.dot(h)
	if absf(det)<1e-14:return false
	var d:=p-a;var u:=d.dot(h)/det
	if u<0. or u>1.:return false
	var k:=d.cross(ab);var v:=dir.dot(k)/det
	if v<0. or u+v>1.:return false
	var t:=ac.dot(k)/det
	return t>0. and t<1.
const CELL:=.032
func cell(v:Vector3)->Vector3i:return Vector3i((v/CELL).floor())
func grid(tri:Array)->Dictionary:
	var bins:={}
	for face:Array in tri:
		var lo:=cell(face[3].position);var hi:=cell(face[3].end)
		for x in range(lo.x,hi.x+1):
			for y in range(lo.y,hi.y+1):
				for z in range(lo.z,hi.z+1):
					var k:=Vector3i(x,y,z)
					if not bins.has(k):bins[k]=[]
					bins[k].append(face)
	return bins
func face_candidates(bins:Dictionary,bb:AABB)->Array:
	var result:Array=[];var lo:=cell(bb.position);var hi:=cell(bb.end)
	for x in range(lo.x,hi.x+1):
		for y in range(lo.y,hi.y+1):
			for z in range(lo.z,hi.z+1):
				var k:=Vector3i(x,y,z)
				if bins.has(k):result.append_array(bins[k])
	return result
func eval_skin(a:Node3D,frame:Transform3D,bins:Dictionary,offset:=0.)->int:
	var sk:Skeleton3D=a.skeleton;var t:=frame.affine_inverse()*sk.global_transform;var hits:=0;f_count=0
	for pack:Array in packets:
		var p:=PackedVector3Array();p.resize(pack[0].size())
		for rec:Array in pack[0]:
			var point:=Vector3.ZERO
			for inf:Array in rec[1]:point+=(sk.get_bone_global_pose(inf[0])*Vector3(inf[1]))*float(inf[2])
			p[rec[0]]=t*point
			if offset!=0.:
				var v:=p[rec[0]];var u:=Vector3(v.x,v.y,0).normalized()*.169
				p[rec[0]]=v.move_toward(u,offset)
		var fs:PackedInt32Array=pack[1]
		for i in range(0,fs.size(),3):
			f_count+=1
			var p0:=p[fs[i]];var p1:=p[fs[i+1]];var p2:=p[fs[i+2]]
			var bb:=bound(p0,p1,p2)
			for face:Array in face_candidates(bins,bb):
				if not bb.intersects(face[3]):continue
				if pierce(p0,p1,p2,face[0],face[1],face[2]) or pierce(face[0],face[1],face[2],p0,p1,p2):hits+=1;break
	return hits
func run()->void:
	var f:=Fleet.new();var art:=Visual.new();var store:=Conditions.new(true);var link:=Seat.new()
	var a:=Visitor.new();root.add_child(a);a.avatar=Avatar.new();a.add_child(a.avatar);bake(a.avatar)
	for row:Dictionary in [f.Roster.data.vehicles[0],f.Roster.data.vehicles[2],f.BMW.ROW]:
		var car:=Vehicle.new();car.freeze=true;car.init_stage(row,art,store)
		root.add_child(car);car.far_visual(false);f._register_cabin(car)
		link.attach(a,car,f._seat_local(car,0),f.seat_local_visual_frame(car,0))
		a.avatar.set_instant_vehicle_pose(true,false)
		var pro:Array=Grip.COLUMN[car.model_key]
		var frame:=car.global_transform*Transform3D(Basis(Vector3.RIGHT,-float(pro[1])),car.get_visual_datum_local_m()+Vector3(pro[0]))
		for step:int in range(-32,33):
			var steer:float=float(step)*.022
			if car._art.has("instruments"):car._art.instruments.Steering.rotation.z=steer*15.
			var tri:=rim_mesh(car,frame,float(pro[2]))
			for i in 20:
				Grip.apply(a.avatar,car,steer);a.avatar.update_motion(1./45.,Vector3.ZERO,true,false,true,0.,false)
			var bins:=grid(tri);var hits:=eval_skin(a.avatar,frame,bins);print("GRIP ",car.model_key," ",steer," skin=",f_count," rim=",tri.size()," crosses=",hits)
			if step==0:
				var control:=eval_skin(a.avatar,frame,bins,.018)
				check(control>0,"deliberate intrusion detected "+car.model_key+" crossed "+str(control))
			check(f_count>300 and tri.size()>150 and hits==0,"skin crosses "+car.model_key+str(steer)+" "+str(hits))
		link.release(a);car.free()
	a.free();f.free()
	print("DISTRICT_GRIP_SURFACE ",cases-failed,"/",cases);quit(1 if failed else 0)

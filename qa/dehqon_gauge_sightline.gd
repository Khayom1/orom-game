extends SceneTree
## Driver eye-to-original dial face checks using only physical cabin triangles.
## Existing steering wheel can naturally occlude portions; tested separately by stock render.
const Pickup=preload("res://game/rural_pickup.gd")
func _initialize() -> void: run.call_deferred()

func run() -> void:
	var world:=Node3D.new()
	root.add_child(world)
	var car:=Pickup.new()
	car.configure_owned({"id":"dehqon-sightline","owner":"","home":"","color":Color(.60,.34,.13)},func(_x:float,_z:float)->float:return 0.)
	car.freeze=true
	car.audio_enabled=false
	world.add_child(car)
	var shell:=car.art.find_child("Cabin",true,false) as MeshInstance3D
	assert(shell!=null and shell.mesh!=null)
	var eye:Vector3=car.camera_transform(true,0).origin
	var faces:PackedVector3Array=shell.mesh.get_faces()
	var count:=0
	var blocked_labels:Array[String]=[]
	var center_clear:Dictionary={}
	for x in [-.59,-.39]:
		for j in 18:
			var a:=deg_to_rad(125.0-j*15.625)
			var radius:=0.055 if j<17 else 0.
			var p:Vector3=car.global_transform*Vector3(x+cos(a)*radius,.62+sin(a)*radius,-.4690)
			var dir:Vector3=(p-eye).normalized()
			var distance:float=p.distance_to(eye)
			var blocked:=false
			for i in range(0,faces.size(),3):
				var v=Geometry3D.ray_intersects_triangle(eye,dir,shell.to_global(faces[i]),shell.to_global(faces[i+1]),shell.to_global(faces[i+2]))
				if v!=null and eye.distance_to(v)<distance-.0015:
					blocked=true
					break
			if j==17:center_clear[str(x)]=not blocked
			if blocked:blocked_labels.append("%s/%d" % [x,j])
			else:count+=1
	print("GAUGE_SIGHTLINE ",JSON.stringify({"clear_count":count,"total":36,"blocked":blocked_labels,"centers_clear":center_clear}))
	quit(0)

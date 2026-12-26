extends SceneTree
## Measure actual engine gravity on physical bodies independently of the
## manually integrated CharacterBody player and game-specific chassis.
var checks:=0
var failures:=0
func ck(ok:bool,label:String)->void:
	checks+=1;if not ok:failures+=1
	print("PASS " if ok else "FAIL ",label)
func _initialize()->void:run.call_deferred()
func run()->void:
	var floor:=StaticBody3D.new();var c:=CollisionShape3D.new();var slab:=BoxShape3D.new();slab.size=Vector3(20,1,20);c.shape=slab;floor.add_child(c);floor.position.y=-.5;root.add_child(floor)
	var ball:=RigidBody3D.new()
	ball.mass=1.;ball.linear_damp_mode=RigidBody3D.DAMP_MODE_REPLACE;ball.linear_damp=0.;ball.angular_damp_mode=RigidBody3D.DAMP_MODE_REPLACE;ball.angular_damp=0.
	var shape:=CollisionShape3D.new();var sphere:=SphereShape3D.new();sphere.radius=.15;shape.shape=sphere;ball.add_child(shape);ball.position=Vector3(0,10.15,0);root.add_child(ball)
	ck(absf(float(ProjectSettings.get_setting("physics/3d/default_gravity"))-9.81)<.00001,"configured native world gravity 9.81")
	var prev:=0.;var samples:Array[float]=[];var elapsed:=0;var landed:=false;var peak:=0.
	for i in 120:
		await physics_frame;elapsed+=1
		var v:=ball.linear_velocity.y
		peak=minf(peak,v)
		if prev< -1. and v<prev and ball.position.y>.4:samples.append((prev-v)*60.)
		if ball.position.y<.18 and v> -1.:landed=true;break
		prev=v
	var avg:=0.
	for x:float in samples:avg+=x
	avg/=maxi(1,samples.size())
	print("RIGID_EARTH measured=",avg," seconds=",elapsed/60.," peak_velocity=",peak)
	ck(samples.size()>35 and absf(avg-9.81)<.07,"actual independent 3D rigid-body acceleration matches Earth gravity")
	ck(landed and elapsed>=80 and elapsed<=92 and peak< -12.,"ten-metre real sphere collision descent around 1.43 s")
	print("VEYLROAD_EARTH_GRAVITY ",checks-failures,"/",checks)
	quit(1 if failures else 0)

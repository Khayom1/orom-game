extends SceneTree
## Pure checkpoint rules. Entry-point reconnect is covered separately.
const Receipt=preload("res://game/yozgand/district_resume.gd")

class Fixture:
	extends Node3D
	func valid_visit_position(at:Vector3)->bool:
		return absf(at.x)<100. and absf(at.z)<100.

var world:=Fixture.new()
var result:=0
var total:=0

func _initialize()->void:
	run.call_deferred()

func expect(ok:bool,what:String)->void:
	total+=1
	if ok:result+=1
	else:printerr("RESUME_RECEIPT_FAIL ",what)

func run()->void:
	root.add_child(world)
	var at:=Vector3(32.,7.,-8.)
	var t:=Transform3D(Basis(Vector3.UP,.9),at+Vector3(1.,0.,2.))
	var valid:Array=[at,TAU+.4,-.21,Vector3.ZERO,false,3,t,Vector3.ZERO,Vector3.ZERO]
	var normalized:=Receipt.read(world,valid)
	expect(normalized.size()==9 and normalized[0]==at and is_equal_approx(normalized[1],.4) and normalized[5]==3 and normalized[6]==t,"preserves valid guest foot, facing and authored passenger state")
	var seated:Array=valid.duplicate()
	seated[4]=true;seated[5]=-1;seated[6]=null
	expect(Receipt.read(world,seated)[4] and Receipt.read(world,seated)[5]==-1,"seated on foot isn't assigned a car")
	for bad: Array in [[0,Vector3.INF],[0,Vector3(110.,7.,-8.)],[1,INF],[2,2.1],[3,Vector3(151.,0.,0.)],[4,1],[5,4],[6,"not a transform"],[7,Vector3(126.,0.,0.)],[8,Vector3(0.,37.,0.)]]:
		var sample:=valid.duplicate()
		sample[bad[0]]=bad[1]
		expect(Receipt.read(world,sample).is_empty(),"invalid field "+str(bad[0])+" denied")
	for bad_transform:Transform3D in [
		Transform3D(Basis.from_scale(Vector3(1.3,1.,1.)),at),
		Transform3D(Basis(Vector3.FORWARD,PI),at),
		Transform3D(Basis.IDENTITY,Vector3(120.,0.,0.)),
	]:
		var sample:=valid.duplicate()
		sample[6]=bad_transform
		var safe:=Receipt.read(world,sample)
		expect(safe.size()==9 and safe[0]==at and safe[5]==-1 and safe[6]==null and safe[7]==Vector3.ZERO,"unsafe car cannot invalidate safe foot location")
	expect(Receipt.read(world,valid.slice(0,-1)).is_empty(),"unexpected receipt width rejected")
	expect(Receipt.token_ok("ab0123ef".repeat(8)) and not Receipt.token_ok("z".repeat(64)) and not Receipt.token_ok("ab"),"only fixed-width hexadecimal token accepted")
	print("YOZGAND_RESUME_RECEIPT ",result,"/",total)
	world.queue_free()
	await process_frame
	quit(0 if result==total else 1)

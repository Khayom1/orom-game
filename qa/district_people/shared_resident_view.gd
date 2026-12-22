extends SceneTree
const View:=preload("res://game/people/shared_resident_view.gd")
class Session extends CanvasLayer:
	var visitor:Node3D
var good:=0
var bad:=0
func check(ok:bool,n:String)->void:
	if ok:good+=1
	else:bad+=1;printerr("SHARED_RESIDENT_FAIL ",n)
func _initialize()->void:run.call_deferred()
func waitframes(n:int)->void:
	for i in n:await process_frame
func run()->void:
	var s:=Session.new();root.add_child(s);s.visitor=Node3D.new();root.add_child(s.visitor)
	var a:=View.new();root.add_child(a);a.setup(s)
	a.apply_shared_residents([["navruz",Vector3.ZERO,0.,false,"family"],["bog_rustam",Vector3(3.,0,0),.52,true,"baker"]]);await waitframes(43)
	check(a.visible_ids()==["bog_rustam","navruz"],"two causally supplied canonical household bodies")
	check(a.find_children("*","CollisionObject3D",true,false).is_empty() and a.find_children("*","AudioStreamPlayer3D",true,false).is_empty(),"presentation makes neither physics nor sound")
	var f:Node3D=a.people.navruz;var same:=f.get_instance_id()
	check(f.anim!=null and f.anim.has_animation("idle") and f.anim.has_animation("walk") and f.person.address==121,"native skin, two real authored clips and correct address")
	a.apply_shared_residents([["navruz",Vector3(.72,0,0),.6,true,"gardening"],["bog_rustam",Vector3(3.,0,0),.52,false,"baker"]])
	await waitframes(4);check(f.position.x>0.0 and f.position.x<.72 and f.clip=="walk","between two real authority positions, never jumps forward one packet")
	await waitframes(33);check(f.position.is_equal_approx(Vector3(.72,0,0)) and is_equal_approx(f.rotation.y,.6) and f.get_instance_id()==same,"one body remains at last authority position")
	await waitframes(165);check(f.clip=="idle" and f.position.is_equal_approx(Vector3(.72,0,0)),"lost updates end gait and never extrapolate location")
	a.apply_shared_residents([["farhod",Vector3.ZERO,0.,false,"family"],["bad",Vector3.ZERO,0.,false,"family"],["navruz",Vector3(NAN,0,0),0.,true,"family"],["family_01_n01",Vector3.ZERO,0.,false,"class"]]);await waitframes(3)
	check(a.visible_ids().is_empty(),"drop stale, unknown people, class duplicates, invalid positions and canonical Farhod")
	var many:=[]
	for id:String in a.register:
		if id!="farhod" and a.register[id].category=="adult":many.append([id,Vector3.ZERO,0.,false,"family"])
	a.apply_shared_residents(many);await waitframes(52);check(a.visible_ids().size()==5 and a.people.size()==5,"hard five-identity bound: actual=%d/%d"%[a.visible_ids().size(),a.people.size()])
	a.apply_shared_residents([]);await waitframes(4);check(a.visible_ids().is_empty(),"clears on disconnect or empty observer interest")
	a.queue_free();s.queue_free();s.visitor.queue_free();await waitframes(3)
	print("SHARED_RESIDENT_NATIVE ",good,"/",good+bad);quit(1 if bad else 0)

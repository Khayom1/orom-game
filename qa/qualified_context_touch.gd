extends SceneTree
## Native touch router exercise (no simulated button signals). Game systems own
## their body/roster identifiers; the shared hand must never transfer a touch.
const Controls=preload("res://game/yozgand/visit_controls.gd")
var c:Control
var actions:Array[StringName]=[]
var checks:=0
var failed:=0
func _initialize()->void:call_deferred("run")
func check(v:bool,label:String)->void:
	checks+=1
	if not v:failed+=1;print("FAIL ",label," observed=",actions)
func offer(kind:StringName,label:String,id:String)->void:
	c.context_action=kind;c.context_label=label
	if kind==&"district_vehicle_enter":c.set_meta("qualified_vehicle_identity",id)
	elif c.has_meta("qualified_vehicle_identity"):c.remove_meta("qualified_vehicle_identity")
	if id.is_empty():
		if c.has_meta("qualified_context_identity"):c.remove_meta("qualified_context_identity")
	else:c.set_meta("qualified_context_identity",id)
func touch(at:Vector2,down:bool,cancel:=false,index:=4)->void:
	var e:=InputEventScreenTouch.new()
	e.index=index;e.position=at;e.pressed=down;e.canceled=cancel;Input.parse_input_event(e);Input.flush_buffered_events()
func drag(at:Vector2)->void:
	var e:=InputEventScreenDrag.new()
	e.index=4;e.position=at;Input.parse_input_event(e);Input.flush_buffered_events()
func expect(n:int,label:String)->void:check(actions.size()==n,label);actions.clear()
func run()->void:
	root.size=Vector2i(1280,720);c=Controls.new();root.add_child(c);await process_frame
	c.action_requested.connect(func(a:StringName)->void:actions.append(a))
	var at:Vector2=c.action_centers()[&"context"]
	var away:=Vector2(650,36)
	for offer_row:Array in [[&"district_vehicle_enter","Савор","vehicle:101:0","vehicle:101:2"],[&"district_vehicle_enter","Савор","vehicle:101:0","vehicle:202:0"],[&"solo_shared_taxi_board","","taxi:101","taxi:102"],[&"solo_shared_taxi_board","","taxi:101:0:1","taxi:101:3:1"],[&"solo_shared_taxi_board","","taxi:101:2:1","taxi:101:2:-1"],[&"district_people_talk","Шаҳрванд","person:17","person:18"],[&"talk","Духтур","room-person:clinic","room-person:hospital"]]:
		var kind:StringName=offer_row[0];var label:String=offer_row[1];var one:String=offer_row[2];var two:String=offer_row[3]
		offer(kind,label,one);touch(at,true);expect(0,"no action on "+str(kind)+" finger down")
		touch(at,false);check(actions==[kind],"commit single original "+str(kind));actions.clear()
		touch(at,true);offer(kind,label,two);touch(at,false);expect(0,"same caption new identity")
		touch(at,true);offer(kind,label,"");touch(at,false);expect(0,"target gone")
		touch(at,true);offer(kind,label,one);touch(at,false);expect(0,"no retroactive qualification")
		touch(at,true);drag(away);drag(at);touch(at,false);expect(0,"drag away and back")
		touch(at,true);touch(at,false,true);expect(0,"Android cancellation")
		touch(at,true);touch(away,false);expect(0,"different release location")
		touch(at,true);c.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT);c.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN);touch(at,false);expect(0,"focus loss clears held target")
		touch(at,true);c.menu_open=true;touch(at,false);c.menu_open=false;touch(at,false);expect(0,"menu closes gesture")
		touch(at,true);touch(at,true,false,8);touch(at,false,false,8);expect(0,"other finger cannot commit");touch(at,false);expect(1,"original finger alone commits")
	for invalid:String in ["","person:17","taxi:","taxi:bogus","taxi:-3","taxi:0","taxi:101:4:1","taxi:101:0:0","taxi:101:0","taxi:101:zero:1","taxi:0:0:1"]:
		offer(&"solo_shared_taxi_board","",invalid);touch(at,true);touch(at,false);expect(0,"invalid taxi token "+invalid)
	offer(&"district_people_talk","","person:15");touch(at,true);touch(at,false);expect(0,"empty person caption not eligible")
	offer(&"district_market_docket","Варақа","");touch(at,true);expect(0,"market waits");offer(&"district_market_docket","Ҳисоб","");touch(at,false);expect(0,"market old offer expired")
	touch(at,true);touch(at,false);expect(1,"same market offer commits")
	offer(&"district_opening","","");c.opening_target_token=101;touch(at,true);expect(0,"opening waits");c.opening_target_token=102;touch(at,false);expect(0,"opening original distinct token preserved");touch(at,true);touch(at,false);expect(1,"original opening path still commits")
	print("QUALIFIED_CONTEXT ",checks-failed,"/",checks)
	quit(1 if failed else 0)

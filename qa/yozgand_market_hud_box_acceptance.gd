extends "res://qa/yozgand_real_life_cross_region_test.gd"
## Run three processes with the same isolated XDG_DATA_HOME and phases
## --pickup, --after-hours, --restart. No assignment to save fields and no
## synthetic signals: actual touch controls trigger every economic action.
const SaveTest:=preload("res://game/yozgand/market_checkpoint.gd")
const DayTest:=preload("res://game/yozgand/market_day.gd")
const MARKET:=&"district_market_docket"
var director:Node3D
var box:StaticBody3D
var changes:=0
var events:Array[Dictionary]=[]

func test_notice(excerpt:String)->bool:
	var label:Label=visit.layer_ui.get_node_or_null("DistrictMarketFeedback")
	if not is_instance_valid(label):return false
	events.append({"caption":controls.context_label,"feedback":label.text,"paid":director.clock.payments})
	return label.visible and excerpt in label.text

func seek_forward(absolute_minute:int)->void:
	var now:int=director.clock.now()
	if absolute_minute>now:director.clock.advance(float(absolute_minute-now)+.01)
	await tick(33)

func layout_has(expected:String)->bool:
	if controls.context_label!=expected or controls.context_action!=MARKET or not controls.has_method("_market_context_layout"):return false
	var layout:Dictionary=controls._market_context_layout()
	if layout.is_empty():return false
	var text:PackedStringArray=layout.lines
	var screen:=Rect2(Vector2.ZERO,controls.viewport_size())
	var summary:={"label":" ".join(text),"lines":text.size(),"right":layout.ink.end.x,"top":layout.ink.position.y}
	result["caption"]=summary
	if " ".join(text)!=expected or text.size()>2 or not screen.encloses(layout.ink):return false
	for line:String in text:
		if layout.font.get_string_size(line,HORIZONTAL_ALIGNMENT_LEFT,-1,layout.px).x>layout.width:return false
	return true

func shop_start()->void:
	var shop:Vector3=director.desk_position(&"loader")
	# Stage at the previously authored shop checkpoint, not at an invented
	# hitbox. The invoice is never accepted by setup; only real touch commits.
	await place(ground(shop+Vector3(0,0,1.30)))
	await tick(24)
	result["shop_stage"]={"foot":str(actor.global_position),"desk":str(shop),"mode":str(director._advertised),"supported":actor.is_on_floor()}
	check(actor.is_on_floor() and director._advertised==&"loader","real shop pedestrian checkpoint exposes the existing hand")

func market_start()->void:
	await place(ground(world.panj.approach_origin))
	for i in 460:
		await tick()
		if director.anchors.has(&"seller"):break
	box=world.panj.find_child("PanjInvoiceDropBox",true,false) as StaticBody3D
	check(is_instance_valid(box) and director.anchors.has(&"seller"),"real drop box and bazaar on lazy-loaded Panj map")

func seller_front()->Vector3:
	var p:Vector3=director.desk_position(&"seller")
	var points:PackedVector3Array=director.anchors[&"seller"]
	var tangent:Vector3=(points[0]-p).normalized()
	return ground(p-Vector3(tangent.z,0,-tangent.x)*1.30)

func touch_many(n:int)->void:
	for i in n:await tap_action(&"context");await tick(2)

func tap_edge(index:int,at:Vector2,down:bool,cancel:=false)->void:
	var t:=InputEventScreenTouch.new()
	t.index=index;t.position=at;t.pressed=down;t.canceled=cancel
	Input.parse_input_event(t);Input.flush_buffered_events();await tick(4)

func run_pickup()->void:
	check(not FileAccess.file_exists(SaveTest.SAVE_PATH) and director.clock.docket_day<0 and director.clock.payments==0,"fresh sandbox starts with no invoice or wallet")
	await shop_start()
	check(layout_has("Гирифтани варақаи бор"),"actual user sees complete Tajik pickup caption, fits small HUD")
	var old_slots:Array=controls.action_centers().keys()
	check(director.clock.docket_day<0,"walking nearby does not take the invoice")
	await tap_action(&"context")
	check(test_notice("Варақа гирифта шуд") and changes==1 and director.clock.docket_day==0 and director.clock.payments==0,"real normal touch accepts exactly one optional job")
	var record:=SaveTest.read_file(SaveTest.SAVE_PATH)
	check(record.get("docket_day",-99)==0 and record.get("payments",-1)==0,"accepted-but-not-paid state already on disk before process exits")
	await touch_many(3)
	check(changes==1 and controls.action_centers().keys()==old_slots and SaveTest.read_file(SaveTest.SAVE_PATH)==record,"repeat and existing hitbox leave save unchanged")

func run_night()->void:
	check(director.clock.docket_day==0 and director.clock.payments==0,"new Solo process restored carried but unpaid invoice from native touch")
	await seek_forward(511)
	await market_start()
	if not is_instance_valid(box):return
	var front:=ground(box.to_global(Vector3(0,0,1.25)))
	var back:=ground(box.to_global(Vector3(0,0,-1.12)))
	var ray:=PhysicsRayQueryParameters3D.create(box.to_global(Vector3(0,.8,1.1)),box.to_global(Vector3(0,.8,-.2)),1,[actor.get_rid()])
	var hit:=box.get_world_3d().direct_space_state.intersect_ray(ray)
	check(hit.get("collider")==box and is_instance_valid(box.get_node_or_null("InvoicePlate")),"new visible box is a real authored colliding object at market, not a hidden trigger")
	await place(front)
	check(layout_has("Қуттии варақаҳо"),"daytime box explains open counter using visible hand caption")
	await tap_action(&"context")
	check(test_notice("ба фурӯшанда диҳед") and changes==0 and director.clock.docket_day==0 and director.clock.payments==0,"daytime box cannot replace open counter")
	await seek_forward(1055)
	await place(seller_front())
	check(layout_has("Вазъи бозор"),"closed seller has status only")
	await tap_action(&"context")
	check(test_notice("қуттии назди даромадгоҳ") and changes==0 and director.clock.docket_day==0 and director.clock.payments==0,"closed counter points to box but never pays")
	await place(back)
	check(controls.context_action!=MARKET and director.clock.docket_day==0,"cannot hand through box from the back")
	await place(ground(box.to_global(Vector3(0,0,3.05))))
	var approach:=await along(front,.14,110)
	check(approach.arrived and not approach.discontinuous,"normal walking to the front of the real box")
	check(layout_has("Гузоштани варақа ба қуттӣ"),"complete deposit intent visible, never a clipped unidentified hand")
	var click_at:Vector2=Vector2(controls.action_centers()[&"context"])*Vector2(root.size)/controls.viewport_size()
	await tap_edge(4,click_at,true)
	check(changes==0 and director.clock.docket_day==0,"touch down does not commit pending invoice")
	await tap_edge(4,click_at,false,true)
	check(changes==0 and director.clock.docket_day==0 and director.clock.payments==0,"canceled touch cannot deposit or pay")
	await tap_edge(4,click_at,true)
	await tap_edge(5,click_at,true)
	await tap_edge(5,click_at,false)
	check(changes==0 and director.clock.payments==0,"second finger cannot complete a pending first finger tap")
	var drag:=InputEventScreenDrag.new()
	drag.index=4;drag.position=click_at+Vector2(-110,0)
	Input.parse_input_event(drag);Input.flush_buffered_events();await tick(4)
	await tap_edge(4,click_at,false)
	check(changes==0 and director.clock.payments==0,"dragging off and releasing back on hand cannot deposit")
	await tap_action(&"context")
	check(test_notice("Варақа ба қуттӣ расид. +12 сомонӣ.") and changes==1 and director.clock.docket_day<0 and director.clock.payments==1,"one real after-hours touch hands in and credits 12 exactly")
	var record:=SaveTest.read_file(SaveTest.SAVE_PATH)
	check(record.get("docket_day",88)==-1 and record.get("payments",88)==1 and record.get("last_completion_day",88)==0,"actual completion saved immediately before process restart")
	await touch_many(3)
	check(changes==1 and director.clock.earned_somoni==12 and SaveTest.read_file(SaveTest.SAVE_PATH)==record,"repeated real taps do not change ledger or completed save")

func run_restart()->void:
	check(director.clock.now()>=1055 and director.clock.docket_day<0 and director.clock.payments==1 and director.clock.earned_somoni==12,"fresh process restores exact after-hours total/time and no carried invoice")
	await market_start()
	if not is_instance_valid(box):return
	await place(ground(box.to_global(Vector3(0,0,1.25))))
	check(layout_has("Қуттии варақаҳо"),"reloaded completed deposit advertises box status, not an available hand-in")
	await touch_many(3)
	check(test_notice("Ин қуттӣ") and changes==0 and director.clock.earned_somoni==12,"empty or previously completed paperwork cannot earn a second reward")
	await seek_forward(DayTest.DAY+511)
	await shop_start()
	check(layout_has("Гирифтани варақаи бор"),"following day permits a new distinct optional job")
	await tap_action(&"context")
	check(director.clock.docket_day==1 and director.clock.payments==1,"new day acceptance does not duplicate yesterday's reward")
	await place(seller_front())
	await tick(33)
	check(layout_has("Вазъи бозор"),"second day's genuine late load keeps counter closed")
	await tap_action(&"context")
	check(director.clock.payments==1 and director.clock.docket_day==1,"early second-day counter never pays")
	await seek_forward(DayTest.DAY+523)
	check(layout_has("Супоридани варақаи бор"),"day counter hand-in intent shown after sorted shipment")
	await tap_action(&"context")
	check(test_notice("Варақа қабул шуд. +12 сомонӣ.") and director.clock.payments==2 and director.clock.earned_somoni==24 and director.clock.docket_day<0,"daytime counter works normally after independent late-loaded delivery")
	await touch_many(2)
	check(changes==2 and director.clock.earned_somoni==24 and SaveTest.read_file(SaveTest.SAVE_PATH).get("last_completion_day",-1)==1,"next-day economic events fire exactly once each")

func run()->void:
	root.size=Vector2i(640,360)
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	await tick(5);game=current_scene
	var button:=game.find_child("SoloButton",true,false) as Button
	if not check(is_instance_valid(button) and button.is_visible_in_tree(),"native small-window title"):await end_acceptance();return
	await tap_at(root.get_final_transform()*button.get_global_rect().get_center())
	for i in 2500:
		await tick();visit=game.get("session")
		if is_instance_valid(visit) and visit.active() and not game._loading:break
	if not check(is_instance_valid(visit) and visit.active(),"stock Solo entered by native touch"):await end_acceptance();return
	world=visit.world;actor=visit.visitor;controls=visit.visit_controls
	director=world.get_node_or_null("DistrictMarketLife")
	if not check(is_instance_valid(director),"real market director mounted"):await end_acceptance();return
	director.market_docket_changed.connect(func()->void:changes+=1)
	await tick(24)
	var args:=OS.get_cmdline_user_args()
	if "--pickup" in args:await run_pickup()
	elif "--after-hours" in args:await run_night()
	elif "--restart" in args:await run_restart()
	else:check(false,"select a private test phase")
	await end_acceptance()

func end_acceptance()->void:
	print("R4_MARKET_HUD_ACCEPTANCE ",JSON.stringify({"args":OS.get_cmdline_user_args(),"checks":checks,"failed":failures,"changes":changes,"result":result,"events":events,"physical_size":str(root.size),"staged":placements}))
	if is_instance_valid(game):game.queue_free()
	await tick(4)
	quit(0 if failures==0 else 1)

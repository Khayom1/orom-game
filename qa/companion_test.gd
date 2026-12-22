extends SceneTree
## Native phone touchscreen and real host/local world persistence. The final
## client-display branch uses an explicit role fixture, not a LAN transport claim.
const Scene=preload("res://game/main.tscn")
class ClientRole extends Node:
	func _client() -> bool:return true
var game: Node3D
var checks: Array[Dictionary]=[]
func _initialize() -> void:_run.call_deferred()
func frames(n: int) -> void:
	for i in n:await physics_frame
func check(label: String,ok: bool,detail: Variant="") -> void:
	checks.append({"test":label,"passed":ok,"detail":detail});print(("PASS " if ok else "FAIL ")+label+" "+str(detail))
func labels(node: Node) -> String:
	var text: String=node.text+"\n" if node is Label else ""
	for child in node.get_children():text+=labels(child)
	return text
func button(node: Node,text: String) -> Button:
	if node is Button and node.text==text:return node
	for child in node.get_children():
		var found:=button(child,text)
		if found!=null:return found
	return null
func tap(at: Vector2) -> void:
	var phone=game.products.phone
	var event:=InputEventScreenTouch.new();event.index=25;event.position=phone.focus_camera.unproject_position(phone.screen_to_global(at));event.pressed=true
	Input.parse_input_event(event);Input.flush_buffered_events();await frames(2)
	event.pressed=false;Input.parse_input_event(event);Input.flush_buffered_events();await frames(2)
func _run() -> void:
	root.size=Vector2i(1280,720);game=Scene.instantiate();game.inspection=true;root.add_child(game);Engine.max_fps=0
	await frames(8)
	var phone=game.products.phone
	game.player.first_person=false
	game.products.handle_action(&"phone");game.products.handle_action(&"camera");game.products.handle_action(&"camera")
	await frames(60)
	check("real phone focus settles before Companion touch",phone.focus_mode)
	phone.ui.show_home(1);await frames(2);await tap(Vector2(70,317))
	check("second home page opens Companion through physical-screen touch",phone.ui.current_app=="companion")
	await tap(Vector2(401,485))
	check("first village route button opens its own live map destination",phone.ui.current_app=="maps" and phone.ui._map.destination=="bogiston")
	phone.open_app("companion");await frames(2);await tap(Vector2(401,627))
	check("second village route button does not capture the first destination",phone.ui.current_app=="maps" and phone.ui._map.destination=="chashmasor")
	# One supplied fixture portion isolates the UI action. Separate physical
	# counter/stock gates prove how that portion is obtained in gameplay.
	game.rural_life.inventory.bread=1
	var hosted: Error=game.products.lan.host("Ҳамроҳ",27665)
	check("a real local ENet host starts for the authoritative UI case",hosted==OK and game.products.lan.is_host())
	phone.open_app("companion");await frames(2);await tap(Vector2(154,289))
	var eat:=button(phone.ui.content,"Нон хӯрдан")
	check("host touch consumes once and immediately refreshes count and disabled button",game.rural_life.inventory.bread==0 and game.rural_life.inventory.meals==1 and eat!=null and eat.disabled and labels(phone.ui.content).contains("Нон · 0 порча"),labels(phone.ui.content))
	game.products.lan.leave();await frames(4)
	game.world_save.path="user://companion-qa-"+str(Time.get_ticks_usec())+".save";game.world_save.enabled=true
	phone.open_app("companion");await frames(2);await tap(Vector2(225,872))
	var saved: Dictionary=game.world_save.read_file(game.world_save.path)
	check("explicit phone save persists the consumed portion in the real atomic world file",not saved.is_empty() and saved.rural_life.inventory.bread==0 and saved.rural_life.inventory.meals==1)
	# Client-visible history must not be inferred from the offline copy which
	# is deliberately preserved while visiting another host.
	game.rural_life.records.bog_rustam.encounters=3
	var role:=ClientRole.new();root.add_child(role)
	var actual_products: Node=phone.products;phone.products=role
	phone.open_app("companion");await frames(2)
	check("guest display never presents offline encounters as host relationships",not labels(phone.ui.content).contains("1 нафар шуморо мешиносанд") and labels(phone.ui.content).contains("Муносибатҳо ҳангоми суҳбат нишон дода мешаванд"),labels(phone.ui.content))
	phone.products=actual_products;role.queue_free()
	game.world_save.enabled=false
	for suffix in ["",".bak"]:
		var path: String=game.world_save.path+suffix
		if FileAccess.file_exists(path):DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var passed:=checks.all(func(row):return row.passed)
	var file:=FileAccess.open("res://build/companion.json",FileAccess.WRITE);file.store_string(JSON.stringify({"passed":passed,"checks":checks,"scope":"Native viewport touches, actual ENet host and atomic local save; isolated client role display fixture, not Android or peer transport proof"},"\t"));file.close()
	phone.put_away();game.queue_free();await frames(12)
	print("OROM_COMPANION_"+("OK" if passed else "FAIL")+" "+str(checks.size()));quit(0 if passed else 1)

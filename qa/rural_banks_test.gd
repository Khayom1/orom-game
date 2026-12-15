extends SceneTree
const Banks=preload("res://game/rural_banks.gd")
const Rural=preload("res://game/rural_layout.gd")
var scene:Node3D
var viewer:Node3D
var banks:Node3D
var checks:Array[Dictionary]=[]
var ready:=true
func _initialize() -> void:run.call_deferred()
func check(ok:bool,label:String,detail:Variant="") -> void:
	checks.append({"test":label,"passed":ok,"detail":detail});print(("PASS " if ok else "FAIL ")+label+" "+str(detail))
func frame() -> void:await process_frame;await physics_frame
func fingerprint() -> String:
	var values:Array=[]
	var keys:Array=banks._active.keys();keys.sort()
	for key:int in keys:
		for kind in ["reeds","pebbles"]:
			for row:Dictionary in banks._active[key][kind]:values.append([key,kind,str(row.transform),str(row.color),str(row.custom)])
	var hash:=HashingContext.new();hash.start(HashingContext.HASH_SHA256);hash.update(JSON.stringify(values).to_utf8_buffer());return hash.finish().hex_encode()
func settle() -> int:
	var count:=0
	while count<700:
		banks._process(.016);count+=1
		if banks._job.is_empty() and banks._active.size()==banks._wanted.size():break
		await frame()
	return count
func run() -> void:
	Engine.max_fps=0
	scene=Node3D.new();root.add_child(scene);viewer=Node3D.new();scene.add_child(viewer)
	viewer.position=Vector3(420,84.5,1472.5)
	banks=Banks.new();scene.add_child(banks);banks.setup(viewer,func(_at:Vector3):return ready);banks.set_process(false)
	check(Banks.placement_allowed(Vector3(421.55,84,1472.5),0),"Shallow creek margin accepts emergent rushes")
	check(not Banks.placement_allowed(Vector3(420,84,1472.5),0),"Open water centre stays free of reeds")
	check(Banks.placement_allowed(Vector3(423.2,84,1472.5),1),"Exposed near-bank ground accepts small pebbles")
	check(not Banks.placement_allowed(Vector3(421.3,84,1472.5),1),"Submerged ribbon rejects floating pebble clusters")
	check(not Banks.placement_allowed(Vector3(431,84,1472.5),0),"Dry distant hillside rejects wetland plants")
	check(not Banks.placement_allowed(Vector3(0,0,10),0),"Original lakeshore rectangle stays untouched")
	check(not Banks.placement_allowed(Vector3(234,0,-10),1),"Lake-owned stream mouth has no added bank geometry")
	var excluded:=true
	for bridge:Dictionary in Rural.BRIDGES:excluded=excluded and not Banks.placement_allowed(bridge.center,0) and not Banks.placement_allowed(bridge.center,1)
	check(excluded,"All three actual bridge decks and abutments stay clear")
	check(not Banks.placement_allowed(Vector3(405,81,1400),0) and not Banks.placement_allowed(Vector3(405,81,1400),1),"Existing meadow road stays clear")
	check(not Banks.placement_allowed(Vector3(395.7,77,1362),0) and not Banks.placement_allowed(Vector3(395.7,77,1362),1),"Actual goat drinking muzzle and approach corridor stays empty")
	check(not Banks.placement_allowed(Vector3(309,92,1554),0),"Inhabited yards and service entrances stay clear")
	ready=false;banks._process(.25)
	check(banks._job.is_empty() and banks._active.is_empty(),"No details build before terrain coverage is ready")
	ready=true;var count:=await settle()
	check(count>1 and count<700 and banks._active.size()>0,"Nearby banks finish over multiple bounded frames",count)
	var reeds:=0;var pebbles:=0;var valid:=true;var supported:=true
	for entry:Dictionary in banks._active.values():
		reeds+=entry.reeds.size();pebbles+=entry.pebbles.size()
		for type in [0,1]:
			for row:Dictionary in entry.reeds if type==0 else entry.pebbles:
				var at:Vector3=row.transform.origin
				valid=valid and Banks.placement_allowed(at,type)
				supported=supported and absf(at.y-Rural.height(at.x,at.z))<=.027
	check(reeds>20 and pebbles>20,"Both actual instanced geometry types populate the visible creek",{"rushes":reeds,"pebbles":pebbles})
	check(valid and supported,"Every native instance obeys actual ground and exclusion tests")
	check(banks.find_children("*","CollisionObject3D",true,false).is_empty(),"Cosmetic detail adds no invisible collision or navigation obstacles")
	check(banks._active.size()<=Banks.MAX_REACHES and banks._instance_count()<=Banks.MAX_REACHES*Banks.CANDIDATES,"Reach and total instance caps hold",banks.diagnostics())
	var first:=fingerprint()
	banks.update_climate({"wetness":.8,"wind":.9})
	check(is_equal_approx(float(banks._reed_material.get_shader_parameter("wetness")),.8) and banks._stone_material.roughness<.7,"Rain and wind update real shared materials")
	banks.clear();await frame();await frame();await settle()
	check(first==fingerprint(),"Unloading and reloading reproduces identical positions and material variation",first)
	var refs:Array[WeakRef]=[]
	for node:MultiMeshInstance3D in banks.find_children("*","MultiMeshInstance3D",true,false):refs.append(weakref(node.multimesh))
	viewer.position=Vector3(-500,25,500);banks._process(.25);await frame();await frame()
	check(banks._active.is_empty() and banks._job.is_empty(),"Leaving the stream retires all near-only reaches")
	check(refs.all(func(ref):return ref.get_ref()==null),"Retired native MultiMesh instance buffers are released")
	viewer.position=Vector3(420,84,1472.5);banks._process(.25)
	check(not banks._job.is_empty(),"A new reach can be interrupted while genuinely staged")
	viewer.position=Vector3(-500,25,500);banks._process(.25)
	check(banks._job.is_empty() and int(banks.diagnostics().cancelled)>0,"Moving away cancels unfinished work immediately")
	viewer.position=Vector3(420,84,1472.5);banks._process(.25)
	var mesh_ref:WeakRef=weakref(banks._reed_mesh);var material_ref:WeakRef=weakref(banks._reed_material)
	var metrics:Dictionary=banks.diagnostics();scene.queue_free();await frame();await frame()
	check(mesh_ref.get_ref()==null and material_ref.get_ref()==null,"Scene exit during unfinished work releases shared resources")
	var ok:=checks.all(func(row):return row.passed)
	FileAccess.open("res://build/rural-banks.json",FileAccess.WRITE).store_string(JSON.stringify({"passed":ok,"checks":checks,"engine":Engine.get_version_info().string,"diagnostics":metrics,"physical_A35":false,"scope":"Actual native geometry, staged lifetime and placement; timings are soft CPU budgets, not phone FPS."},"\t"))
	print("OROM_RURAL_BANKS_"+("OK " if ok else "FAILED ")+str(checks.size()));quit(0 if ok else 1)

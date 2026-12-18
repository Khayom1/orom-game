extends SceneTree
## Native numerical regression for the three-corner ground sampler; no phone timing.
const Terrain = preload("res://assets/panj_yozgand_real/terrain/terrain.gd")
class Counter extends Terrain:
	var decoded := 0
	var graded := 0
	func _grid_point(ix: int, iz: int) -> float:
		decoded += 1
		return super._grid_point(ix,iz)
	func _graded(x: float, z: float, ids: Array) -> float:
		graded += 1
		return super._graded(x,z,ids)
class Original extends Counter:
	# Frozen four-corner semantics from 820dc19. Eager reads are intentional.
	func tri(a:float,b:float,c:float,d:float,fx:float,fz:float)->float:
		if fx>=fz: return a*(1.0-fx)+b*(fx-fz)+d*fz
		return a*(1.0-fz)+c*(fz-fx)+d*fx
	func ungraded_height_local(x:float,z:float)->float:
		if not contains_xz(x,z): return NAN
		var i:=_cell(x);var j:=_cell(z)
		return tri(_grid_point(i,j),_grid_point(i+1,j),_grid_point(i,j+1),_grid_point(i+1,j+1),(x+HALF)/STEP-i,(z+HALF)/STEP-j)
	func height_local(x:float,z:float)->float:
		if not contains_xz(x,z): return NAN
		var i:=_cell(x);var j:=_cell(z)
		var ids:Array=_bins.get(j*(COUNT-1)+i,[])
		if ids.is_empty(): return ungraded_height_local(x,z)
		var step_m:=STEP/float(SUBDIV)
		var ox:=i*STEP-HALF;var oz:=j*STEP-HALF
		var px:=ox+clampi(floori((x-ox)/step_m),0,SUBDIV-1)*step_m
		var pz:=oz+clampi(floori((z-oz)/step_m),0,SUBDIV-1)*step_m
		return tri(_graded(px,pz,ids),_graded(px+step_m,pz,ids),_graded(px,pz+step_m,ids),_graded(px+step_m,pz+step_m,ids),(x-px)/step_m,(z-pz)/step_m)
var mismatches:=0
var samples:=0
func compare(control:Original,candidate:Counter,p:Vector2)->void:
	var a:=control.height_local(p.x,p.y);var b:=candidate.height_local(p.x,p.y)
	if a!=b and not(is_nan(a) and is_nan(b)): mismatches+=1
	samples+=1
func _initialize()->void:
	call_deferred("run")
func run()->void:
	var a:=Original.new();var b:=Counter.new()
	var pads:Array=preload("res://world/yozgand/family_sites.json").data.pads.duplicate()
	for site in preload("res://game/yozgand/civic.json").data: pads.append(site.pad)
	a.configure_pads(pads);b.configure_pads(pads)
	for t in [a,b]: t.decoded=0;t.graded=0
	for z in range(-960,961,15):
		for x in range(-960,961,15):
			compare(a,b,Vector2(x,z))
			compare(a,b,Vector2(x+.25,z+.25))
			compare(a,b,Vector2(x+.17,z+.93))
			compare(a,b,Vector2(x-.52,z-.13))
	for pad in pads:
		var mid:=Vector2(pad.center[0],pad.center[1])
		for dz in range(-19,20,2):
			for dx in range(-19,20,2): compare(a,b,mid+Vector2(dx+.37,dz+.81))
	var ops:=[a.decoded,b.decoded,a.graded,b.graded]
	var fewer:bool=b.decoded<a.decoded and b.graded<a.graded
	# The actual terrain mesh and concave colliders share this sampler.
	root.add_child(a);root.add_child(b)
	var chunks:=a._terrain_root.get_child_count()
	if chunks!=16 or chunks!=b._terrain_root.get_child_count(): mismatches+=1
	for i in mini(chunks,b._terrain_root.get_child_count()):
		var av:MeshInstance3D=a._terrain_root.get_child(i);var bv:MeshInstance3D=b._terrain_root.get_child(i)
		var aa:=av.mesh.surface_get_arrays(0);var ba:=bv.mesh.surface_get_arrays(0)
		for k in [Mesh.ARRAY_VERTEX,Mesh.ARRAY_NORMAL,Mesh.ARRAY_TEX_UV,Mesh.ARRAY_INDEX]:
			if aa[k]!=ba[k]: mismatches+=1
		if av.get_node("SoilBody").get_child(0).shape.get_faces()!=bv.get_node("SoilBody").get_child(0).shape.get_faces(): mismatches+=1
	print("YOZGAND_TRIANGLE_PARITY ",JSON.stringify({"samples":samples,"mismatches":mismatches,"mesh_and_collision_chunks":chunks,"control_and_candidate_grid_reads":ops.slice(0,2),"control_and_candidate_pad_grades":ops.slice(2,4)}))
	a.free();b.free();quit(0 if fewer and mismatches==0 else 1)

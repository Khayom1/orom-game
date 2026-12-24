extends SceneTree
## Run with the engine matching the Android export:
## godot --headless --path . --script qa/code37_ground_cache.gd
const Terrain=preload("res://assets/panj_yozgand_real/terrain/terrain.gd")
const Source=preload("res://assets/panj_yozgand_real/terrain/grid.gd")
const Homes=preload("res://world/yozgand/family_sites.json")
const Civic=preload("res://game/yozgand/civic.json")
var failures:=0
var checks:=0
var t:Terrain
func grade_reference(x:float,z:float)->float:
	var ix:int=t._cell(x)
	var iz:int=t._cell(z)
	var ids:Array=t._bins.get(iz*64+ix,[])
	if ids.is_empty():return t.ungraded_height_local(x,z)
	var xo:=ix*30.-960.
	var zo:=iz*30.-960.
	var i:=clampi(floori((x-xo)/3.),0,9)
	var j:=clampi(floori((z-zo)/3.),0,9)
	var px:=xo+i*3.
	var pz:=zo+j*3.
	var fx:=(x-px)/3.
	var fz:=(z-pz)/3.
	var a:float=t._graded(px,pz,ids)
	var d:float=t._graded(px+3.,pz+3.,ids)
	if fx>=fz:return a*(1.-fx)+float(t._graded(px+3.,pz,ids))*(fx-fz)+d*fz
	return a*(1.-fz)+float(t._graded(px,pz+3.,ids))*(fz-fx)+d*fx
func check_point(x:float,z:float)->void:
	checks+=1
	if t.height_local(x,z)!=grade_reference(x,z):failures+=1
func _initialize()->void:
	t=Terrain.new()
	var bytes:=Marshalls.base64_to_raw(Source.OFFSETS_B64)
	for iz in 65:
		for ix in 65:
			checks+=1
			if t._grid_point(ix,iz)!=float(bytes.decode_s16(2*(iz*65+ix)))*.01:failures+=1
	var pads:Array=Homes.data.pads.duplicate(true)
	for row:Dictionary in Civic.data:
		if row.has("pad"):pads.append(row.pad)
	t.configure_pads(pads)
	for key:int in t._bins.keys():
		var x:=float(key%64)*30.-960.
		var z:=floorf(float(key)/64.)*30.-960.
		for i in 21:
			for j in 21:
				check_point(x+i*1.5,z+j*1.5)
				if i<20 and j<20:check_point(x+i*1.5+.991,z+j*1.5+.179)
	var before:float=t.height_local(24.,-15.)
	t.configure_pads([{"center":[24.,-15.],"size":[25.,55.],"y":before+14.}])
	check_point(24.,-15.);checks+=1
	if t.height_local(24.,-15.)==before:failures+=1
	t.configure_pads([])
	check_point(24.,-15.);checks+=1
	if not is_nan(float(t.height_local(1000.,0.))):failures+=1
	t.free()
	print("Code37 native grade equivalence ",checks-failures,"/",checks)
	quit(1 if failures else 0)

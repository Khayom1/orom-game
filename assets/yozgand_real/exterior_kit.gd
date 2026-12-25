extends Node3D
## Exterior-only village envelopes, metric X east / Z south / +Y up. No GPS or imagery needed at runtime.
const SHADER = preload("exterior.gdshader")
const SURFACE_TILE = preload("surface_relief.png")
const SOURCE_SASH:JSON = preload("real_architecture/sash_mesh.json")
const SOURCE_DOOR:JSON = preload("real_architecture/door_mesh.json")
const SOURCE_SASH_COLOR = preload("real_architecture/sash_color_rough.webp")
const SOURCE_SASH_DETAIL = preload("real_architecture/sash_normal_ao_metal.webp")
const CELL = 44.0
const NEAR_DISTANCE = 95.0
const EPS = .001
const STARTUP_BATCH_CELLS := 6
const STARTUP_SOFT_USEC := 55_000
# Curated plaster families for one coherent OROM lane. IDs bind existing
# background envelopes only; this is not a record of real facade treatments.
const EAST_LANE_FINISH := {
	"049f5939745882":1.0,"480e0338d3bd69":2.0,"484f42ef1ae18b":1.0,
	"581c7fb728df9f":3.0,"5f09f670b910dd":2.0,"e39d797170d74c":3.0,"fccd89829c74a3":1.0
}
const WALL = ["b2a184","b6ab91","a9977e","b3ab9c","a68873","bdb197","a5a794","b19a87","b1a496"]
const ROOF = ["526463","858980","4b6670","764f42","828479","627671","777d78","616c72","715d4e"]
const TRIM = ["608084","879682","7a6251","55727b","668b86","8a6960","6d797e"]
# Seven already mapped exterior envelopes around the stock visitor spawn.
# Profile: 1 = family threshold / ventilator, 2 = stronger timber canopy,
# 3 = plain utility structure. No assertion about privately owned real houses.
const WEST_ENTRY_FIT := {
	"14954047143484":Vector2(3,3),"2bc751e42d6858":Vector2(1,3),"3eef72e04b411d":Vector2(1,2),
	"59aabdeb703a97":Vector2(1,1),"bac347b8c350f3":Vector2(2,1),
	"d1eb2dce327af9":Vector2(2,2),"da0956fd7949f6":Vector2(3,3)
}
const WEST_GATE_MARK := 195835003
# Seven game envelopes on the east-west walk from the visitor spawn to
# the mosque approach. Feature family / observed GAME edge / paint family.
# No names or uses inferred for real homes. Shell/lot/collision remains fixed.
const CENTRAL_STREET_FIT := {
	"438326627f3d43":Vector3i(1,2,2),"37beab2ab4f805":Vector3i(2,3,1),
	"967193a72e7e61":Vector3i(3,0,3),"7bd0836c25ca9d":Vector3i(4,3,3),
	"a65a104357da4a":Vector3i(5,1,1),"97a7a7d54ecf46":Vector3i(4,3,3),
	"4b08c1b615b9f9":Vector3i(5,2,2)
}
# Approved eastern envelope edges chosen opposite their existing local approach,
# based on game footprints. motif / edge index / existing plaster family.
# Five dwellings and two auxiliary shells. No factual claim that these courts
# or fixtures are found at any specific real home.
const REAR_COURT_FINISH := {
	"4604dd8934c19f":Vector3i(1,2,1),"18a1642be16dce":Vector3i(2,2,2),
	"ecfa3991771358":Vector3i(2,3,3),"1213cf83c01998":Vector3i(1,1,1),
	"88986bb4b04748":Vector3i(2,0,2),"58a16e6556d158":Vector3i(3,0,3),
	"87d87e3d104dc7":Vector3i(3,2,3)
}
const REAR_BOUNDARY_FINISH := [73420248,25826882,248488857,18955512,143230651]
var _cells := {}
var _stats := {}
var _mat := ShaderMaterial.new()
var _center := Vector3.ZERO
var _surfs: Array
var _slot := 0
var _art_profile := 0.
var _ultra_frontages := false
# Per-building, only the authored Panj mapped quarter and lower lane.
var _panj_architecture := false
# Shared fitted architectural detail, opted in by the live regional scene and offline West baker.
var regional_architecture := false
# Independent near-only visual detail; test can compare exact previous meshes.
var world_facade_finish := true
# CC0 human-made frame meshes adapted to mapped apertures. A/B test can
# select the exact previous rails. No runtime downloads or prefab nodes.
var real_sash_assets := true
var real_door_assets := true
var _fitted_architecture := false
var _solid := false
var _phys := PackedVector3Array()
var _yard_options := {}
var _apron_by_seed := {}

func _valid_number(v) -> bool:
	return (typeof(v) == TYPE_FLOAT or typeof(v) == TYPE_INT) and is_finite(float(v))

func _zone(k: Vector2i) -> Dictionary:
	if not _cells.has(k):
		_cells[k] = {"bags":[{"v":[],"n":[],"c":[],"u":[],"t":[],"ix":[]},{"v":[],"n":[],"c":[],"u":[],"t":[],"ix":[]}],"phys":[]}
	return _cells[k]

func _tri(a:Vector3,b:Vector3,c:Vector3,hint:Vector3,col:Color,tag:float,uv:PackedVector2Array):
	var raw=(b-a).cross(c-a)
	if raw.length_squared()<.00000001: return
	var normal=raw.normalized()
	var swap=normal.dot(hint)>=0.
	if not swap: normal=-normal
	var bag:Dictionary=_surfs[_slot]
	var pp=[a,b,c]
	var order=[0,2,1] if swap else [0,1,2]
	for k in order:
		var p:Vector3=pp[k]-_center
		bag.ix.append(bag.v.size()); bag.v.append(p); bag.n.append(normal); bag.c.append(col); bag.u.append(uv[k]); bag.t.append(Vector2(tag,_art_profile))
		if _solid: _phys.append(p)

func _quad(a:Vector3,b:Vector3,c:Vector3,d:Vector3,hint:Vector3,col:Color,tag:float=0.,u0:Vector2=Vector2.ZERO,u1:Vector2=Vector2.ZERO):
	var extent=u1
	if extent==Vector2.ZERO: extent=Vector2(a.distance_to(b),a.distance_to(d))
	var t=[u0,u0+Vector2(extent.x,0),u0+extent,u0+Vector2(0,extent.y)]
	var raw=(b-a).cross(c-a);var other=(c-a).cross(d-a)
	# One copy of each corner for a planar quad (including its seam/material-specific normal),
	# not six: preserve winding and keep concave/non-planar input on exact triangle path.
	if raw.length_squared()<.00000001 or other.length_squared()<.00000001 or raw.normalized().dot(other.normalized())<.9999:
		_tri(a,b,c,hint,col,tag,PackedVector2Array([t[0],t[1],t[2]]))
		_tri(a,c,d,hint,col,tag,PackedVector2Array([t[0],t[2],t[3]]))
		return
	var normal=raw.normalized();var swap=normal.dot(hint)>=0.
	if not swap:normal=-normal
	var bag:Dictionary=_surfs[_slot]
	var first=bag.v.size();var pp=[a-_center,b-_center,c-_center,d-_center]
	for i in 4:
		bag.v.append(pp[i]);bag.n.append(normal);bag.c.append(col);bag.u.append(t[i]);bag.t.append(Vector2(tag,_art_profile))
	for i in ([0,2,1,0,3,2] if swap else [0,1,2,0,2,3]):
		bag.ix.append(first+i)
		if _solid:_phys.append(pp[i])

func _point(a:Vector2,y:float)->Vector3: return Vector3(a.x,y,a.y)
func _shell_rect(center:Vector3,tan:Vector3,n:Vector3,w:float,h:float,d:float,col:Color,tag:float=0.):
	var l=tan*w*.5; var u=Vector3.UP*h*.5; var f=n*d*.5
	var a=center-l-u+f;var b=center+l-u+f;var c=center+l+u+f;var dd=center-l+u+f
	_quad(a,b,c,dd,n,col,tag)
	_quad(a-f*2.,a,dd,dd-f*2.,-tan,col.darkened(.07),tag)
	_quad(b,b-f*2.,c-f*2.,c,tan,col.darkened(.05),tag)
	_quad(dd,c,c-f*2.,dd-f*2.,Vector3.UP,col.lightened(.03),tag)
	_quad(b,a,a-f*2.,b-f*2.,Vector3.DOWN,col.darkened(.10),tag)
	_quad(b-f*2.,a-f*2.,dd-f*2.,c-f*2.,-n,col,tag)

# One-sided architectural trim fixed to a wall: do not upload the back face buried in the wall.
func _applied(center:Vector3,t:Vector3,n:Vector3,w:float,h:float,d:float,col:Color,tag:float=0.):
	var l=t*w*.5;var u=Vector3.UP*h*.5;var f=n*d*.5
	var a=center-l-u+f;var b=center+l-u+f;var c=center+l+u+f;var dd=center-l+u+f
	_quad(a,b,c,dd,n,col,tag)
	_quad(a-f*2.,a,dd,dd-f*2.,-t,col.darkened(.05),tag)
	_quad(b,b-f*2.,c-f*2.,c,t,col.darkened(.04),tag)
	_quad(dd,c,c-f*2.,dd-f*2.,Vector3.UP,col.lightened(.02),tag)
	_quad(b,a,a-f*2.,b-f*2.,Vector3.DOWN,col.darkened(.10),tag)

func _face(center:Vector3,t:Vector3,n:Vector3,w:float,h:float,col:Color,tag:float=0.):
	var l=t*w*.5;var u=Vector3.UP*h*.5
	_quad(center-l-u,center+l-u,center+l+u,center-l+u,n,col,tag)

func _clip(poly:PackedVector2Array,axis:Vector2,k:float)->PackedVector2Array:
	var out:=PackedVector2Array()
	if not poly.size(): return out
	var prev=poly[-1];var pd=axis.dot(prev)+k
	for q in poly:
		var nd=axis.dot(q)+k
		if (pd>=-.000001)!=(nd>=-.000001):
			out.append(prev.lerp(q,clampf(pd/(pd-nd),0.,1.)))
		if nd>=-.000001: out.append(q)
		prev=q;pd=nd
	return out

func _value(plane:Vector3,p:Vector2)->float: return plane.x*p.x+plane.y*p.y+plane.z
func _top(planes:Array,p:Vector2,slope:float)->float:
	var h=INF
	for f in planes: h=minf(h,_value(f,p))
	return maxf(0,h)*slope

# Narrow sash strips end in the adjoining head/jamb/mullion. Keep the
# three actually visible faces; their two buried end caps and back cannot be
# seen from any exterior angle. This is not distance based quality scaling.
func _panj_sash_rail(center:Vector3,t:Vector3,n:Vector3,w:float,h:float,col:Color)->void:
	var a=center-t*w*.5-Vector3.UP*h*.5+n*.012
	var b=center+t*w*.5-Vector3.UP*h*.5+n*.012
	var c=center+t*w*.5+Vector3.UP*h*.5+n*.012
	var d=center-t*w*.5+Vector3.UP*h*.5+n*.012
	var back=n*.024
	_quad(a,b,c,d,n,col,4.)
	if h>w:
		_quad(a-back,a,d,d-back,-t,col.darkened(.10),4.)
		_quad(b,b-back,c-back,c,t,col.darkened(.07),4.)
	else:
		_quad(d,c,c-back,d-back,Vector3.UP,col.lightened(.05),4.)
		_quad(b,a,a-back,b-back,Vector3.DOWN,col.darkened(.13),4.)

# Extracted source window frames: real beveled profile mesh, source atlas UVs,
# and original smoothly shaded corner normals. Mapping to existing wall-local
# coordinates stays inside the original .112m reveal. Append into FacadeNear
# without a second material, shadow pass, mesh instance or collision.
func _source_sash(base:Vector3,t:Vector3,n:Vector3,w:float,h:float,paint:Color)->void:
	# Real single-frame variant is sufficient for ordinary 1.14m bays;
	# wider double variant reserved for genuinely broad openings.
	var source:Dictionary=SOURCE_SASH.data["wide" if w>1.22 and w/h>1.0 else "small"]
	var bag:Dictionary=_surfs[_slot]
	var start:int=bag.ix.size()
	var depth:=.059
	var center:=base+n*.056
	bag.ix.append_array(_source_sash_indices(source.near,bag,center,t,n,w,h,depth,paint))
	# Same material and single surface; lower triangle index buffer only at
	# source-measured subpixel geometric error. Never alter the visible pane.
	if not bag.has("sash_lod_spans"):bag.sash_lod_spans=[]
	bag.sash_lod_spans.append([start,bag.ix.size(),_source_sash_indices(source.far,bag,center,t,n,w,h,depth,paint)])
	_stats.source_sashes+=1
	_stats.source_sash_triangles+=int(source.near.triangles)
	_stats.source_sash_far_triangles+=int(source.far.triangles)

func _source_sash_indices(source:Dictionary,bag:Dictionary,center:Vector3,t:Vector3,n:Vector3,w:float,h:float,depth:float,paint:Color,tag:float=24.)->Array:
	var first:int=bag.v.size()
	for r:Array in source.vertices:
		bag.v.append(center+t*(float(r[0])*w)+Vector3.UP*(float(r[1])*h)+n*(float(r[2])*depth)-_center)
		bag.n.append((t*(float(r[3])/w)+Vector3.UP*(float(r[4])/h)+n*(float(r[5])/depth)).normalized())
		bag.c.append(paint)
		bag.u.append(Vector2(r[6],r[7]))
		bag.t.append(Vector2(tag,_art_profile))
	var indices:=[]
	# glTF outward faces are CCW. Godot uses CW.
	var reversed:=t.cross(Vector3.UP).dot(n)<0.
	for i in range(0,source.indices.size(),3):
		indices.append(first+int(source.indices[i]))
		indices.append(first+int(source.indices[i+1 if reversed else i+2]))
		indices.append(first+int(source.indices[i+2 if reversed else i+1]))
	return indices

# Applied lime render, chamfered returns and single opaque sash backing keep envelopes sealed.
# Four strips have actual depth; no overlapping full-size plates or transparent materials.
func _window(base:Vector3,t:Vector3,n:Vector3,w:float,h:float,paint:Color,shutters:bool,subtle:bool=false):
	var u=Vector3.UP
	var half_w=w*.5;var half_h=h*.5
	var outer_w=half_w+.087;var outer_h=half_h+.063
	var reveal=.112
	var p=base+n*.018
	var A=p-t*half_w-u*half_h;var B=p+t*half_w-u*half_h
	var C=p+t*half_w+u*half_h;var D=p-t*half_w+u*half_h
	var head=Color("b5ab94").darkened(.080 if subtle else 0.)
	var jamb=Color("c6baa0").darkened(.105 if subtle else 0.)
	var a=base-t*outer_w-u*outer_h+n*reveal;var b=base+t*outer_w-u*outer_h+n*reveal
	var c=base+t*outer_w+u*outer_h+n*reveal;var d=base-t*outer_w+u*outer_h+n*reveal
	_quad(a,A,D,d,t,jamb.darkened(.13))
	_quad(B,b,c,C,-t,jamb.darkened(.09))
	_quad(D,C,c,d,Vector3.DOWN,head.darkened(.26))
	_quad(a,b,B,A,Vector3.UP,jamb)
	# Taper the thin plaster lip back to the exterior wall, no floating or cut-through frame.
	_quad(a-t*.057-n*reveal,a,d,d-t*.057-n*reveal,-t,jamb)
	_quad(b,b+t*.057-n*reveal,c+t*.057-n*reveal,c,t,jamb)
	var glass=Color("617575") if not shutters else Color("73827d")
	var sty=absf(base.x*.71+base.z*.537)
	var glass_type=5.0+float(int(floor(sty))%4)*.07+(.28 if subtle else 0.)
	# One opaque normalized quad, exactly as in High. The material can infer a
	# shallow view-ray offset behind each sash without a transparent second pane.
	# Wide living-room sashes / covered bays and small yard-facing privacy lights
	# are not dressed alike. These are art classes, not observations of residents.
	if _ultra_frontages or _fitted_architecture:
		var motif:=2 if subtle and w<.86 else (1 if shutters else (int(floor(sty))%3))
		var reversed:=t.cross(u).dot(n)<0.
		glass_type=16.+float(motif)+(.25 if reversed else 0.)
		if _ultra_frontages:_stats.ultra_window_panes+=1
		if _panj_architecture:_stats.panj_fitted_windows+=1
		if _fitted_architecture:_stats.fitted_windows+=1
	_quad(A,B,C,D,n,glass,glass_type,Vector2.ZERO,Vector2.ONE)
	# Source modules are fitted to the actual existing street-facing openings;
	# back/side rails retain their previous geometry, and no shell is moved.
	if real_sash_assets and _fitted_architecture and not subtle:
		_source_sash(base,t,n,w,h,paint)
	else:
		# Panj sashes are physical extrusions with shadowed returns, not flat tape.
		# The maximum depth remains below the original .112 m plaster reveal.
		var rails:=[]
		for side in [-1.,1.]:
			rails.append([p+t*side*(half_w-.031)+n*.014,.062,h])
			rails.append([p+u*side*(half_h-.037)+n*.016,w-.124,.074])
		rails.append([p+n*.020,.047,h-.11])
		rails.append([p+u*h*.23+n*.024,w-.11,.057])
		for rail:Array in rails:
			if _fitted_architecture:
				_panj_sash_rail(rail[0]+n*.006,t,n,float(rail[1]),float(rail[2]),paint)
			else:
				_face(rail[0],t,n,float(rail[1]),float(rail[2]),paint)
		if _fitted_architecture:
			# Existing shut glazed recess only. Two small hinge plates and a latch.
			var hardware:=Color("60635d")
			for ht:float in [-.30,.28]:
				_face(p-t*(half_w-.039)+u*h*ht+n*.038,t,n,.032,.059,hardware,10.22)
			_face(p+t*.073-u*h*.09+n*.034,t,n,.029,.077,Color("b6ab93"),10.22)
	# Wide sloping projecting sill: one top, one front and two folded returns.
	var low_a=a-u*.065+n*.091-t*.055;var low_b=b-u*.065+n*.091+t*.055
	_quad(a-t*.055,b+t*.055,low_b,low_a,Vector3.UP,Color("c2b69d"))
	_quad(low_a-u*.07,low_b-u*.07,low_b,low_a,n,Color("ac9e83"))
	_quad(low_a-u*.07,low_a,a-t*.055,a-t*.055-u*.09,-t,jamb)
	_quad(b+t*.055-u*.09,b+t*.055,low_b,low_b-u*.07,t,jamb)
	_applied(base+n*.062+u*(half_h+.117),t,n,w+.265,.097,.15,head)
	if shutters:
		for side in [-1.,1.]:
			var loc=base+t*side*(outer_w+.158)+n*.036
			_applied(loc,t,n,.202,h+.079,.073,paint.darkened(.09),4.)
			for off in [-.34,.34]: _face(loc+u*off+n*.046,t,n,.198,.037,paint.lightened(.08))
			_face(loc+t*side*.065+n*.048,t,n,.030,h*.72,paint.darkened(.21))
# Render the edge of a seated casing without pretending the sealed background
# home can be entered. Front lip and three depth returns replace two coplanar
# silhouettes. Back and buried trim faces are not submitted.
func _ultra_door_lining(mid:Vector3,t:Vector3,n:Vector3,w:float,h:float,paint:Color,service:bool)->void:
	var up:=Vector3.UP
	var left:=mid-t*w*.5
	var right:=mid+t*w*.5
	var sill:=-up*h*.5
	var top:=up*h*.5
	var fore:=n*(.082 if service else .118)
	var back:=n*.040
	var strip:=.066 if service else .084
	var stain:=Color("776b5b") if service else paint.darkened(.23)
	var face:=Color("999388") if service else paint.lightened(.20)
	for sign_x:float in [-1.,1.]:
		var inner:=left if sign_x<0. else right
		var outer:=inner+t*sign_x*strip
		_quad(inner+sill+back,inner+sill+fore,inner+top+fore,inner+top+back,-t*sign_x,stain,10.)
		_quad(outer+sill+fore,inner+sill+fore,inner+top+fore,outer+top+fore,n,face,10.)
		_quad(outer+sill+n*.003,outer+sill+fore,outer+top+fore,outer+top+n*.003,t*sign_x,stain,10.)
	var a:=left+top;var b:=right+top
	_quad(a+back,b+back,b+fore,a+fore,-up,stain.darkened(.27),10.)
	var lo:=a-t*strip;var hi:=b+t*strip
	_quad(lo+fore,hi+fore,hi+fore+up*strip,lo+fore+up*strip,n,face,10.)
	_quad(lo+fore+up*strip,hi+fore+up*strip,hi+n*.003+up*strip,lo+n*.003+up*strip,up,face,10.)
	if _ultra_frontages:_stats.ultra_seated_thresholds+=1
	if _panj_architecture:_stats.panj_fitted_doors+=1
	if _fitted_architecture:_stats.fitted_doors+=1

# Original residential door leaf and metal lever, source UVs and normal maps.
# Match the existing sealed doorway. No additional surfaces, nodes or bodies.
func _source_door(mid:Vector3,t:Vector3,n:Vector3,w:float,h:float,paint:Color) -> void:
	var bag:Dictionary=_surfs[_slot]
	var source:Dictionary=SOURCE_DOOR.data
	var start:int=bag.ix.size()
	var center:=mid+n*.068
	bag.ix.append_array(_source_sash_indices(source.near,bag,center,t,n,w,h,.098,paint,24.0625))
	if not bag.has("sash_lod_spans"):bag.sash_lod_spans=[]
	bag.sash_lod_spans.append([start,bag.ix.size(),_source_sash_indices(source.far,bag,center,t,n,w,h,.098,paint,24.0625)])
	_stats.source_doors+=1

func _door(base:Vector3,t:Vector3,n:Vector3,w:float,h:float,paint:Color,service:bool):
	var mid=base+Vector3.UP*h*.5
	if _ultra_frontages or _fitted_architecture:
		_ultra_door_lining(mid,t,n,w,h,paint,service)
	else:
		_face(mid+n*.013,t,n,w+.19,h+.12,Color("82705a"))
		_face(mid+n*.027,t,n,w+.09,h+.05,Color("dcd1b6"))
	var source_leaf:bool=_fitted_architecture and not service and real_door_assets
	if source_leaf:
		_source_door(mid,t,n,w,h,paint)
	else:
		_face(mid+n*.037,t,n,w,h,paint,4.)
		var inset=paint.lightened(.07)
		for sig in [-1,1]:
			var x=t*sig*w*.234
			for val in [.25,.67]:
				var cent=base+x+Vector3.UP*h*val+n*.049
				if service or val<.5:
					_face(cent,t,n,w*.38,h*.28,inset,4)
					_face(cent+n*.010,t,n,w*.28,h*.19,paint.darkened(.055),4)
				else:
					# Build raised and fielded door joinery on the two eye-level panels.
					var l=t*w*.189;var u=Vector3.UP*h*.142
					var bl=cent-l-u;var br=cent+l-u;var tr=cent+l+u;var tl=cent-l+u
					var il=l*.71;var iu=u*.78;var face=cent+n*.030
					var p0=face-il-iu;var p1=face+il-iu;var p2=face+il+iu;var p3=face-il+iu
					_quad(bl,br,p1,p0,-Vector3.UP,paint.darkened(.13),4)
					_quad(tl,p3,p2,tr,Vector3.UP,inset,4)
					_quad(bl,p0,p3,tl,-t,paint.darkened(.08),4)
					_quad(p1,br,tr,p2,t,paint.lightened(.06),4)
					_quad(p0,p1,p2,p3,n,paint.darkened(.03),4)
	if service and w>1.55:
		_face(base+n*.057+Vector3.UP*h*.52,t,n,.026,h*.96,paint.darkened(.40))
		for level in [.13,.81]:
			_applied(base+Vector3.UP*h*level+n*.07,t,n,w*.86,.062,.05,Color("56574a"))
			for p in [-.40,-.13,.13,.40]:
				_face(base+t*p*w+Vector3.UP*h*level+n*.1,t,n,.026,.026,Color("a79b7e"))

	if not service:
		_applied(base+Vector3.UP*(h+.14)+n*.15,t,n,w+.36,.09,.36,Color("8a8674"))
		_shell_rect(base+n*.16+Vector3.UP*.065,t,n,w+.19,.13,.32,Color("948c7a"),3)
	if source_leaf:
		return # Source hardware is part of the leaf, never draw the old latch twice.
	if _fitted_architecture:
		# Powder-coated steel/bronze latch assembly fitted to the existing leaf;
		# no entry interaction or collision changes. Hinge straps on the opposite jamb.
		var metal:=Color("ac9673") if not service else Color("73786f")
		var lock:=base+t*w*.31+Vector3.UP*1.03+n*.055
		_applied(lock,t,n,.054,.151,.018,metal.darkened(.14),10.22)
		_applied(lock+n*.027+Vector3.UP*.011-t*.055,t,n,.139,.034,.029,metal,10.22)
		_face(lock+n*.016-Vector3.UP*.042,t,n,.015,.024,metal.darkened(.67))
		for level:float in [.18,.78]:
			_face(base-t*w*.45+Vector3.UP*h*level+n*.082,t,n,.065,.108,metal.darkened(.32),10.22)
	else:
		_applied(base+t*w*.31+Vector3.UP*1.03+n*.07,t,n,.045,.13,.065,Color("c8b694"))

func _roof_uv(p:Vector2,axis:Vector2,perp:Vector2)->Vector2: return Vector2(p.dot(axis),p.dot(perp))
# Folded ridge/hip caps are clipped to the same existing roof facet polygons.
# A distance band is bisected against adjacent bands at hip intersections;
# overlay triangles stay on the source footprint and never become colliders.
func _roof_caps(seg:PackedVector2Array, planes:Array, fi:int, origin:Vector2, axis:Vector2,
		perp:Vector2, eave:float, slope:float, roof:Color, metal:bool) -> void:
	var f:Vector3=planes[fi]
	var bands:Array[Vector3]=[]
	for fj in planes.size():
		if fj==fi: continue
		var g:Vector3=planes[fj]-f
		bands.append(g/Vector2(g.x,g.y).length())
	var width:=.118 if metal else .145
	var cap:=roof.lerp(Color("7e8177"),.30).darkened(.13)
	_slot=1;_solid=false
	for band in bands:
		var strip:=_clip(seg,-Vector2(band.x,band.y),width-band.z)
		if strip.size()<3:continue
		for other in bands:
			if band==other:continue
			var d:=other-band
			strip=_clip(strip,Vector2(d.x,d.y),d.z)
			if strip.size()<3:break
		for k in range(1,strip.size()-1):
			var positions:=PackedVector3Array()
			var uv:=PackedVector2Array()
			for q in [strip[0],strip[k],strip[k+1]]:
				var bend:=1.-clampf(_value(band,q)/width,0.,1.)
				var y:=eave+.13+_top(planes,q,slope)+.018+.037*bend
				positions.append(_point(q+origin,y))
				uv.append(_roof_uv(q,axis,perp))
			_tri(positions[0],positions[1],positions[2],Vector3.UP,cap,10.,uv)
	_slot=0;_solid=true

# A metal trough reads as a separate part under the sheet edge. The soffit,
# timber, and rolled front use the existing near batch; all are visual only.
func _eave_assembly(c0:Vector3,c1:Vector3,t:Vector3,n:Vector3,roof:Color,rooftag:float,
		trim:Color,service:bool,seed:int, with_gutter:bool) -> Vector3:
	var lip:=.145 if service else .235
	var lead0:=c0+n*lip-Vector3.UP*.055
	var lead1:=c1+n*lip-Vector3.UP*.055
	var lower0:=lead0-Vector3.UP*.081
	var lower1:=lead1-Vector3.UP*.081
	var fascia:=trim.lerp(Color("827565"),.40)
	_quad(c0,c1,lead1,lead0,Vector3.UP,roof,rooftag)
	_quad(lower0,lower1,lead1,lead0,n,fascia,10.)
	_quad(c1-Vector3.UP*.097,c0-Vector3.UP*.097,lower0,lower1,Vector3.DOWN,fascia.darkened(.31),4.)
	# The first few visible rafter tails keep a real shadow line at eye level;
	# short utilitarian roofs retain a plain fascia.
	if not service:
		var span:=c0.distance_to(c1)
		var count:=clampi(floori(span/.94),2,14)
		for j in count:
			var p:=c0.lerp(c1,(float(j)+.5)/count)-Vector3.UP*.112
			var o:=p+n*(lip-.077)
			var d:=t*.035
			var wood:=fascia.lightened(.045 if (seed+j)%3==1 else .0)
			_quad(p-d,p+d,o+d-Vector3.UP*.036,o-d-Vector3.UP*.036,Vector3.DOWN,wood,4.)
			_quad(o-d-Vector3.UP*.036,o+d-Vector3.UP*.036,o+d+Vector3.UP*.037,o-d+Vector3.UP*.037,n,wood.darkened(.12),10.)
	if not with_gutter:return Vector3.INF
	# Four sloping strips: inner back wall, recessed bowl, front lip and hem.
	# The rolled lip ends at the old visual eave projection; nothing hangs
	# lower than the existing tall eave except the reused wall-side downpipe.
	var metal:=Color("747a72") if seed%3!=0 else Color("766b5c")
	var profile:=PackedVector2Array([Vector2(-.123,-.068),Vector2(-.116,-.143),
		Vector2(-.064,-.188),Vector2(-.019,-.169),Vector2(-.003,-.093),Vector2(.006,-.087)])
	var tones:=[metal.darkened(.17),metal.darkened(.34),metal.darkened(.06),metal,metal.lightened(.25)]
	for i in range(profile.size()-1):
		var a:=profile[i];var b:=profile[i+1]
		var u:=n*a.x+Vector3.UP*a.y;var v:=n*b.x+Vector3.UP*b.y
		var normal:=Vector3.UP if i<=1 else n
		_quad(lead0+u,lead1+u,lead1+v,lead0+v,normal,tones[i],10.)
	# The real gutter termination has a small stop-end, not an open gap.
	for end in [0,1]:
		var p:=lead0 if end==0 else lead1
		var close:=-t if end==0 else t
		for j in range(1,profile.size()-1):
			var a:=profile[0];var b:=profile[j];var c:=profile[j+1]
			var pts:=PackedVector2Array([a,b,c])
			_tri(p+n*a.x+Vector3.UP*a.y,p+n*b.x+Vector3.UP*b.y,
				p+n*c.x+Vector3.UP*c.y,close,metal.darkened(.13),10.,pts)
	return lead0+t*.20-n*.077-Vector3.UP*.174

func _rainpipe(top:Vector3,foot:Vector3,t:Vector3,n:Vector3,trim:Color,seed:int) -> void:
	var pipe:=trim.lerp(Color("757b73"),.53).darkened(.09)
	var length:=top.y-foot.y
	if length<1.8:return
	# Coupled roof elbow, wall-side pipe and kicked toe above the old apron.
	var stem:=top-n*.079-Vector3.UP*.19
	var low:=Vector3(stem.x,foot.y+.35,stem.z)
	var toe:=low+n*.112-Vector3.UP*.115
	var centers:=PackedVector3Array([top,top-Vector3.UP*.055,stem,low,toe])
	for j in range(centers.size()-1):
		var a:=centers[j];var b:=centers[j+1]
		for i in 6:
			var angle0:=float(i)*TAU/6.;var angle1:=float(i+1)*TAU/6.
			var u:=t*cos(angle0)+n*sin(angle0);var v:=t*cos(angle1)+n*sin(angle1)
			_quad(a+u*.039,b+u*.039,b+v*.039,a+v*.039,(u+v).normalized(),pipe,10.)
	# A socket collar below the elbow and two shallow wall clips.
	var high_y:=lerpf(low.y,stem.y,.78)
	var ring:=Vector3(stem.x,high_y,stem.z)
	for i in 6:
		var angle0:=float(i)*TAU/6.;var angle1:=float(i+1)*TAU/6.
		var u:=t*cos(angle0)+n*sin(angle0);var v:=t*cos(angle1)+n*sin(angle1)
		_quad(ring+u*.049,ring+v*.049,ring+v*.049+Vector3.UP*.046,
			ring+u*.049+Vector3.UP*.046,(u+v).normalized(),pipe.lightened(.21),10.)
	var clamp_color:=pipe.lightened(.12 if seed%2==0 else .18)
	for pct in [.31,.68]:
		var mount:=low.lerp(stem,pct)+n*.020
		_applied(mount,t,n,.142,.046,.05,clamp_color,10.)
	_face(toe+n*.018-Vector3.UP*.012,t,n,.067,.033,pipe.darkened(.38))

func _one(row:Dictionary,elevation:Callable,zkey:Vector2i)->bool:
	var id:=str(row.get("id",""))
	_panj_architecture=id.begins_with("pr:") or id.begins_with("panj_lane_")
	_fitted_architecture=_panj_architecture or regional_architecture
	var pp:=PackedVector2Array()
	for item in row.get("footprint",[]):
		var v:Vector2
		if typeof(item)==TYPE_VECTOR2: v=item
		elif (typeof(item)==TYPE_ARRAY or typeof(item)==TYPE_PACKED_FLOAT32_ARRAY or typeof(item)==TYPE_PACKED_FLOAT64_ARRAY) and item.size()==2 and _valid_number(item[0]) and _valid_number(item[1]): v=Vector2(item[0],item[1])
		else: return false
		if not v.is_finite(): return false
		if pp.is_empty() or pp[-1].distance_to(v)>.04: pp.append(v)
	if pp.size()>2 and pp[0].distance_to(pp[-1])<.04: pp.remove_at(pp.size()-1)
	if pp.size()<3: return false
	var idx=Geometry2D.triangulate_polygon(pp)
	if idx.size()<3: return false
	var origin=Vector2.ZERO;var longest=-1.;var facade=0;var area=0.
	for i in pp.size():
		origin+=pp[i]
		var next=pp[(i+1)%pp.size()]
		area+=pp[i].cross(next)
		if pp[i].distance_squared_to(next)>longest: longest=pp[i].distance_squared_to(next);facade=i
	if absf(area)<3. or longest<1.: return false
	origin/=pp.size()
	_center=Vector3(zkey.x*CELL,0,zkey.y*CELL)
	var zone=_zone(zkey)
	_surfs=zone.bags
	_phys=PackedVector3Array()
	var west:Vector2=WEST_ENTRY_FIT.get(str(row.id),Vector2.ZERO)
	var east:Vector3i=REAR_COURT_FINISH.get(str(row.id),Vector3i.ZERO)
	var central:Vector3i=CENTRAL_STREET_FIT.get(str(row.id),Vector3i.ZERO)
	_art_profile=west.y if west.y>.5 else float(EAST_LANE_FINISH.get(str(row.id),0.0))
	if east.x>0:_art_profile=east.z
	if central.x>0:_art_profile=central.z
	var seed=absi(int(row.get("seed",str(row.get("id","")).hash())))
	var axis=(pp[(facade+1)%pp.size()]-pp[facade]).normalized();var perp=Vector2(-axis.y,axis.x)
	var xlo=INF;var xhi=-INF;var zlo=INF;var zhi=-INF
	var ylo=INF;var yhi=-INF
	var lp:=PackedVector2Array()
	for q in pp:
		var local=q-origin
		lp.append(local)
		var x=local.dot(axis);var z=local.dot(perp)
		xlo=minf(xlo,x);xhi=maxf(xhi,x);zlo=minf(zlo,z);zhi=maxf(zhi,z)
		var sy=float(elevation.call(q.x,q.y)) if elevation.is_valid() else float(row.get("base_y",0.))
		if not is_finite(sy): return false
		ylo=minf(ylo,sy);yhi=maxf(yhi,sy)
	var kind=str(row.get("kind","dwelling"));var service=kind in ["outbuilding","auxiliary","shed","barn","store"]
	# The laneless footprint source does not give real doors. Where an approved
	# apron exists, use its direction only to place decorative yard-facing bays.
	# The existing gameplay door approximation and physics envelope do not move.
	var gate_side=facade
	var access=_apron_by_seed.get(seed,Vector2.INF)
	if access != Vector2.INF:
		var align_best=-INF
		for fi in pp.size():
			var edge=(pp[(fi+1)%pp.size()]-pp[fi]).normalized()
			var out=Vector2(edge.y,-edge.x)*signf(area)
			var midpoint=(pp[(fi+1)%pp.size()]+pp[fi])*.5
			var towards=(Vector2(access)-midpoint).normalized()
			var align=out.dot(towards)
			if align>align_best and pp[fi].distance_to(pp[(fi+1)%pp.size()])>=2.8:
				gate_side=fi;align_best=align
	var entry_face=facade
	if service:
		var af:Dictionary=_yard_options.get("auxiliary_faces",{})
		entry_face=clampi(int(af.get(str(row.id),facade)),0,pp.size()-1)

	var floors=clampi(int(row.get("floors",1)),1,2)
	var wall_h=2.34+float(seed%23)/100. if service else (2.83+float(seed%27)/100.)
	var base=yhi+(.16 if service else .34)
	var eave=base+floors*wall_h
	var zspan=zhi-zlo
	var hip=(seed%3==0 and not service and (xhi-xlo)>zspan*1.1)
	var shed=(service and (zspan<4.8 or seed%3!=1))
	var slope=clampf((.18 if shed else .35)+float(seed%13)/100.,.16,3.2/maxf(1.,zspan*.5))
	var planes:Array=[Vector3(perp.x,perp.y,-zlo)]
	if not shed: planes.append(Vector3(-perp.x,-perp.y,zhi))
	if hip:
		planes.append(Vector3(axis.x,axis.y,-xlo))
		planes.append(Vector3(-axis.x,-axis.y,xhi))
	var paint=Color(TRIM[(seed>>4)%TRIM.size()])
	var wall=Color(WALL[seed%WALL.size()]).darkened(.105 if service else 0.)
	var basecol=Color("8b826f") if seed%3!=1 else Color("9e8771")
	var metal=seed%17==0
	var roofcol=Color(["77817c","69706c","77776f","858581","72786f","7b7669","6a6b64","80918b"][(seed>>7)%8]) if not metal else Color(ROOF[(seed>>7)%ROOF.size()])
	var rooftag=7. if metal else 1.
	var trim=paint.darkened(.12) if seed%3==0 else Color("887e69")
	_slot=0;_solid=true
	for j in range(0,idx.size(),3):
		var tri=PackedVector2Array([lp[idx[j]],lp[idx[j+1]],lp[idx[j+2]]])
		# The roof is cut on all hips/ridges, not approximated by lifting footprint corners.
		for fi in planes.size():
			var seg=tri
			var f:Vector3=planes[fi]
			for fj in planes.size():
				if fi==fj: continue
				var diff:Vector3=planes[fj]-f
				seg=_clip(seg,Vector2(diff.x,diff.y),diff.z)
				if seg.size()<3: break
			for k in range(1,seg.size()-1):
				var v=PackedVector3Array();var uv=PackedVector2Array()
				for knot in [seg[0],seg[k],seg[k+1]]:
					v.append(_point(knot+origin,eave+.13+_top(planes,knot,slope)))
					uv.append(_roof_uv(knot,axis,perp))
				_tri(v[0],v[1],v[2],Vector3.UP,roofcol,rooftag,uv)
			if not shed and seg.size()>=3:
				_roof_caps(seg,planes,fi,origin,axis,perp,eave,slope,roofcol,metal)
	for i in pp.size():
		var j=(i+1)%pp.size();var a=lp[i];var b=lp[j]
		var t2=(b-a).normalized();var t=Vector3(t2.x,0,t2.y)
		var n=Vector3(t2.y,0,-t2.x)*signf(area)
		var le=a.distance_to(b)
		var p0=_point(pp[i],ylo-.50);var p1=_point(pp[j],ylo-.50)
		var q0=_point(pp[i],base);var q1=_point(pp[j],base)
		_slot=0;_solid=true
		_quad(p0,p1,q1,q0,n,basecol,3.)
		var front=i==entry_face or (i==gate_side and not service)
		var longside=(absf(t2.dot(axis))>.68)
		var rear=not front and longside
		var side_profile=(seed>>6)%3
		var surface=2.0 if front else (2.09 if rear else 2.17)
		var tone=wall if front else (wall.darkened(.028) if rear else wall.darkened(.052))
		# Alpha is inert in this opaque material. Encode only the full straight
		# render face under a real, level overhanging eave (never a gable end).
		# Use a private copy: smaller applied trims must not inherit wall metadata.
		var face_tone:Color=tone
		if _ultra_frontages and not shed and le>=1.55 and absf(t2.dot(axis))>.92:
			var r0:=_top(planes,a,slope)
			var r1:=_top(planes,b,slope)
			if absf(r0-r1)<.035 and maxf(r0,r1)<.05:
				face_tone.a=clampf(float(eave-base)/8.,.01,.94)
		_quad(q0,q1,_point(pp[j],eave),_point(pp[i],eave),n,face_tone,surface)
		# Walk each edge through roof-plane changes. Gable ends/dog-leg outlines stay sealed.
		var cuts=[0.,1.]
		for fi in planes.size():
			for fj in range(fi+1,planes.size()):
				var delta:Vector3=planes[fi]-planes[fj]
				var d0=_value(delta,a);var d1=_value(delta,b)
				if d0*d1<0 and absf(d0-d1)>EPS: cuts.append(d0/(d0-d1))
		cuts.sort()
		for it in range(cuts.size()-1):
			if cuts[it+1]-cuts[it]<.0001: continue
			var s=a.lerp(b,cuts[it]);var end=a.lerp(b,cuts[it+1])
			var s0=_point(origin+s,eave-.002);var s1=_point(origin+end,eave-.002)
			var top0=_point(origin+s,eave+.13+_top(planes,s,slope));var top1=_point(origin+end,eave+.13+_top(planes,end,slope))
			_quad(s0,s1,top1,top0,n,tone.darkened(.039),2.33)
			_solid=false
			_quad(top0+n*.035-Vector3.UP*.11,top1+n*.035-Vector3.UP*.11,top1+n*.035,top0+n*.035,n,trim)
			if absf(top0.y-top1.y)>.075:
				# A bargeboard follows the gable rake through the existing cuts.
				_slot=1
				var r0:Vector3=top0+n*.056-Vector3.UP*.03
				var r1:Vector3=top1+n*.056-Vector3.UP*.03
				_quad(r0-Vector3.UP*.114,r1-Vector3.UP*.114,r1,r0,n,trim.darkened(.21),10.)
				_quad(r0,r1,top1,top0,Vector3.UP,trim.lightened(.13),10.)
				_slot=0
			_solid=true
		_slot=1;_solid=false
		var mid=_point((pp[i]+pp[j])*.5,base)
		if le<1.55: continue
		# Only these two GAME-facing elevations receive the optional joinery. Keep
		# it inside the existing FacadeNear batch; never self-shadow or enter physics.
		var gallery_face:=_ultra_frontages and str(row.id)=="bac347b8c350f3" and i==3
		var blue_face:=_ultra_frontages and str(row.id)=="d1eb2dce327af9" and i==6
		if gallery_face:
			_ultra_window_gallery(q0,t,n,le,wall_h)
		if gallery_face or blue_face:
			_ultra_splash_repair(q0,t,n,.95 if gallery_face else 2.7)
		var central_face=central.x>0 and central.y==i
		if central_face and service and le>2.35:
			_central_utility_eave(mid,t,n,le,central.x==5,trim,roofcol)
		# Storage is an applied exterior kit, never a room or a path.
		if east.x>0 and east.y==i and i!=entry_face and le>3.24:
			_rear_work_strip(mid,t,n,le,east.x,paint,tone,roofcol,seed)
		# Keeping decoration close to the shell avoids projecting fictional land parcels onto roads.
		var depth=.105
		# Drain only where a genuinely low roof edge discharges; no detached
		# pipes on a raked gable or decorative wall without a gutter above it.
		if absf(t2.dot(axis))>.92 and not shed:
			var c0:=_point(pp[i],eave+.13+_top(planes,a,slope))
			var c1:=_point(pp[j],eave+.13+_top(planes,b,slope))
			if absf(c0.y-c1.y)<.035 and maxf(c0.y,c1.y)<eave+.18:
				var drains:=le>4.5 and not service
				var outlet:=_eave_assembly(c0,c1,t,n,roofcol,rooftag,trim,service,seed,drains)
				if drains:_rainpipe(outlet,q0,t,n,trim,seed)
		if world_facade_finish and le>3.15:
			_world_facade_course(q0,q1,t,n,base,wall_h,floors,le,wall,seed,i,service,front)
		var band=mid+Vector3.UP*(wall_h*floors-.14)+n*.065
		_applied(band,t,n,le,.15,depth,trim)
		if floors>1:
			var fascia=mid+Vector3.UP*(wall_h-.066)+n*.037
			_face(fascia,t,n,le,.105,wall.lightened(.12),10.)
			_quad(fascia-t*le*.5-Vector3.UP*.047,fascia+t*le*.5-Vector3.UP*.047,
				fascia+t*le*.5-Vector3.UP*.062-n*.05,fascia-t*le*.5-Vector3.UP*.062-n*.05,Vector3.DOWN,trim.darkened(.09))
		if rear and not service and le>=5.5:
			# Believable maintenance of adobe/plaster: shallow exposed masonry along
			# the wet courtyard base, broken up by slight height and colour variation.
			var strip_y=base+.18+float(seed%6)*.018
			var foot=q0+t*.025+n*.016
			var end=q1-t*.025+n*.016
			_quad(foot,end,Vector3(end.x,strip_y+.04,end.z),Vector3(foot.x,strip_y,foot.z),n,wall.darkened(.13),3.)
		if not front and not longside and le>4.6 and not service and side_profile!=1 and hip:
			var vent=mid+Vector3.UP*(wall_h*floors-.41)+n*.030
			# A sealed, painted vent grille rather than a hole you can peer through.
			_face(vent,t,n,.65,.235,trim.darkened(.27),9.)
			_face(vent+n*.007-Vector3.UP*.133,t,n,.72,.050,tone.lightened(.08))
			_face(vent+n*.007+Vector3.UP*.135,t,n,.76,.047,tone.lightened(.13))
		if service and not front and le>=3.4 and (seed+i)%2==0:
			var patch=mid+n*.020+Vector3.UP*(wall_h*.43)+t*le*.10
			_face(patch,t,n,minf(le*.44,2.8),wall_h*.51,tone.darkened(.072),11.)
		var bays=clampi(floori((le-.35)/(3.15 if not service else 4.0)),1,5)
		var doorindex=(bays>>1) if seed%2==0 else maxi(bays-2,0)
		if not longside and le<2.8 and i!=entry_face: continue
		for fl in floors:
			for bay in bays:
				var along=(bay+.5)*le/bays
				var at=_point(pp[i],base+fl*wall_h)+t*along
				if i==entry_face and fl==0 and bay==doorindex:
					_door(at,t,n,minf((2.1 if seed%3==0 else 1.41) if service else 1.04,le*.62),2.04 if service else 2.14,paint,service)
					if central_face and central.x==3 and not service:
						_central_portal(at,t,n,paint,tone)
					if world_facade_finish and not service and le/bays>2.5:
						_world_entry_finish(at,t,n,paint,seed)
					continue
				if service:
					if bay%2==0 and le>2.4:
						var vent=at+Vector3.UP*(wall_h-.48)+n*.029
						_face(vent,t,n,.62,.30,Color("564d42"))
						for vn in 3: _face(vent+n*.014+Vector3.UP*(vn-1)*.078,t,n,.57,.034,Color("a99b80"))
					continue
				if not longside and not central_face and (bay+fl+seed)%2==1: continue
				var wh=1.30 if longside else 1.06
				var ww=1.14 if longside else .83
				var sill=.89
				var shutters=(seed+i)%4==0 and le/bays>2.15
				if west.x==2 and front and bay%2==0 and le/bays>2.15: shutters=true
				if rear:
					# Only sheltered upper panes align with the front sash width.
					wh=(1.12 if fl>0 else .97)+float(side_profile)*.075
					ww=(.77 if fl>0 else .66)+float(side_profile)*.080
					sill=1.25 if fl==0 else 1.12
					shutters=false
					if not central_face and fl==0 and bays>2 and (bay+side_profile)%3==2:
						_face(at+Vector3.UP*1.94+n*.013,t,n,.63,.266,tone.darkened(.20),9.)
						continue
				elif not front and not longside:
					wh=.74+float(side_profile)*.10
					ww=.50+float(side_profile)*.13
					sill=1.26
					shutters=false
				if central_face:
					# Calm non-identical openings. Compact screened openings
					# are high, broad family sashes have lower, sheltered sills.
					if central.x==1:
						var recess=bay%3==2
						ww=.79 if recess else 1.31
						wh=1.12 if recess else 1.192
						sill=1.05 if recess else .82
						shutters=not recess and le/bays>2.23
					elif central.x==2:
						ww=.535 if bay%2==0 else .779
						wh=.880 if bay%2==0 else 1.196
						sill=1.18 if bay%2==0 else .99
						shutters=false
					else:
						ww=1.02 if bay%2==0 else 1.27
						wh=1.15 if bay%2==0 else 1.10
						sill=.90
						shutters=bay%2==1 and le/bays>2.31
				var sash=at+Vector3.UP*(sill+.5*wh)
				var sash_width=minf(ww,le*.54)
				_window(sash,t,n,sash_width,wh,paint,shutters,not front)
				if world_facade_finish and (front or (seed+bay+i)%3==0):
					_world_window_finish(sash,t,n,sash_width,wh,paint,tone,(seed+bay+fl+i)%4)

				if fl==0 and ((gallery_face and bay<=1) or (blue_face and bay<=4)):
					_ultra_sash_joinery(sash,t,n,sash_width,wh,blue_face,shutters,bay)
				if central_face and bay%2==0:
					_central_sill(sash,t,n,sash_width,wh,tone,trim,central.x==2)
				if west.x==2 and front and bay%2==0:
					var rails=at+Vector3.UP*(sill+.014)+n*.079
					_face(rails,t,n,minf(ww,le*.54)+.15,.045,trim.darkened(.17),10.)
		# Shallow timber drip canopy over a door only; no fake interior or furniture.
		var west_canopy=west.x==2 and i==entry_face and not service and le>6.6
		if west_canopy:
			var door_at=q0+t*((doorindex+.5)*le/bays)
			_west_ayvan(door_at,t,n,minf(le*.44,3.91),paint,roofcol)
		elif west.x==3 and i==entry_face and service and le>2.8:
			var work_at=q0+t*((doorindex+.5)*le/bays)
			_west_service(work_at,t,n,minf(2.40,le*.7),trim,roofcol)
		elif i==facade and not service and seed%3!=0 and le>4.1 and not (le>7.3 and seed%5 in [1,2,4]):
			var pos=q0+t*((doorindex+.5)*le/bays)+Vector3.UP*2.54+n*.08
			var aw=1.69 if seed%2 else 1.88
			var back=pos+Vector3.UP*.095; var fore=pos+n*.52-Vector3.UP*.055
			_quad(back-t*aw*.5,back+t*aw*.5,fore+t*aw*.5,fore-t*aw*.5,Vector3.UP,roofcol.darkened(.10),rooftag)
			_quad(fore-t*aw*.5-Vector3.UP*.08,fore+t*aw*.5-Vector3.UP*.08,fore+t*aw*.5,fore-t*aw*.5,n,trim)
			for s in [-1,1]:
				var st=pos+t*s*aw*.33
				_quad(st-Vector3.UP*.30,st+n*.43-Vector3.UP*.06,st+n*.43,st-Vector3.UP*.22,t,paint)
		if not west_canopy and not service and i==facade and le>7.3 and seed%5 in [1,2,4]:
			# Timber entrance gallery: bracketed fascia, cap blocks and turned-post silhouette.
			# An applied façade only, reaches 0.56 m from the source footprint.
			var aw=minf(le*.48,4.0)
			var cen=q0+t*clampf((doorindex+.5)*le/bays,aw*.51,le-aw*.51)
			var at=cen+Vector3.UP*2.48
			var fore=at+n*.57;var rear_canopy=at+n*.02+Vector3.UP*.12
			_quad(rear_canopy-t*aw*.5,rear_canopy+t*aw*.5,fore+t*aw*.5,fore-t*aw*.5,Vector3.UP,roofcol.lightened(.04),rooftag)
			_shell_rect(fore-Vector3.UP*.065,t,n,aw+.08,.13,.13,paint)
			_shell_rect(fore-Vector3.UP*.145,t,n,aw+.14,.045,.16,paint.lightened(.23))
			for sg in [-1,1]:
				var post=cen+t*sg*(aw*.5-.15)+n*.49
				_shell_rect(post+Vector3.UP*.86,t,n,.115,1.75,.115,paint,4.)
				_shell_rect(post+Vector3.UP*.13,t,n,.21,.30,.21,basecol,3.)
				_shell_rect(post+Vector3.UP*2.12,t,n,.095,.82,.095,paint,4.)
				for step in [[1.73,.16,.11],[2.26,.15,.09],[2.33,.24,.08]]:
					_shell_rect(post+Vector3.UP*float(step[0]),t,n,float(step[1]),float(step[2]),float(step[1]),paint.lightened(.12))
				var leg=post+Vector3.UP*2.04
				var node=leg+Vector3.UP*.28-t*sg*.29
				_quad(leg,leg+Vector3.UP*.09,node+Vector3.UP*.09,node,n,paint)
		if not service and not longside and le>3.9 and not hip:
			var vm=mid+Vector3.UP*(wall_h*floors+.33)+n*.023
			var dw=.50;var dh=.21
			if (west.x>.5 or (central_face and central.x==2)) and _top(planes,(a+b)*.5,slope)>.51:
				_west_loft(vm,t,n,tone,paint)
			else:
				_face(vm,t,n,dw+.13,dh+.09,wall.darkened(.19))
				_face(vm+n*.01,t,n,dw,dh,Color("524c42"))
				_face(vm+n*.02,t,n,dw,dh,trim.darkened(.18),9.)
	# Modest cold-weather flue where plausible; no luxurious roof furniture or random towers.
	if not service and seed%4==1 and absf(area)>75.:
		var ridge_pos=lp[idx[0]].lerp(lp[idx[1]],.2).lerp(lp[idx[2]],.25)
		var foot=_point(ridge_pos+origin,eave+.13+_top(planes,ridge_pos,slope))
		_shell_rect(foot+Vector3.UP*.28,Vector3.RIGHT,Vector3.BACK,.34,.92,.37,Color("977e67"),3)
		_shell_rect(foot+Vector3.UP*.74,Vector3.RIGHT,Vector3.BACK,.44,.09,.46,Color("a99e86"))
	zone.phys.append_array(_phys)
	_stats["buildings"]+=1
	_stats["storeys_"+str(floors)]+=1
	_stats["outbuildings" if service else "dwellings"]+=1
	return true


# Shallow mineral cornice/foot course, corner pilasters and distinct joinery
# are bound to the true wall plane. No new paths, rooms, solid body or door.
func _world_facade_course(a:Vector3,b:Vector3,t:Vector3,n:Vector3,base:float,story_h:float,floors:int,length:float,tone:Color,seed:int,side:int,service:bool,front:bool)->void:
	var u:=Vector3.UP
	var h:=story_h*floors
	var lime:=tone.lightened(.17 if not service else .09)
	var shadow:=tone.darkened(.13)
	var shape:=float((seed+side)%3)
	var cap:=a.lerp(b,.5)+u*(.14+shape*.018)+n*.026
	if not front:
		_applied(cap,t,n,length-.11,.078,.052,shadow,20.0)
		_applied(cap+u*.059+n*.007,t,n,length-.10,.038,.066,lime,20.0)
	# Low weatherproof collar and a rail beneath the existing eave. The
	# maximum .071m reach is less than the original window/door sills.
	var upper:=a.lerp(b,.5)+u*(h-.29)+n*.039
	_applied(upper,t,n,length-.10,.10,.062,lime,20.0)
	_applied(upper-u*.055+n*.012,t,n,length-.10,.032,.072,tone.lightened(.06),20.0)
	if not service and (front or shape>0.):
		for sign_:float in [-1.,1.]:
			var p:=a.lerp(b,.5)+t*sign_*(length*.5-.175)+u*(h*.5)+n*.026
			var width:=.15+shape*.026
			_applied(p,t,n,width,h-.66,.052,lime,20.0)
			_applied(p-u*(h*.5-.36)+n*.011,t,n,width+.070,.11,.072,tone.lightened(.055),20.0)
			_applied(p+u*(h*.5-.32)+n*.011,t,n,width+.071,.11,.072,lime,20.0)
	_stats.world_facade_courses+=1

func _world_window_finish(at:Vector3,t:Vector3,n:Vector3,w:float,h:float,paint:Color,tone:Color,variant:int)->void:
	# Distinct painted mortared head with real bevel edges and weather lip.
	# Above/below the original frame only; leave the glazing and sill intact.
	var stone:=tone.lightened(.22)
	var u:=Vector3.UP
	var crown:=at+u*(h*.5+.188)+n*.044
	_applied(crown,t,n,w+.305,.043,.082,stone,20.0)
	if variant in [0,2]:
		for sign_:float in [-1.,1.]:
			_applied(at-u*(h*.5+.171)+t*sign_*w*.31+n*.101,t,n,.081,.10,.061,tone.darkened(.17),20.0)
	# Powder-coated insect-screen fittings and restrained metal hinge plates;
	# no duplicate full sash or new glass layer.
	if variant==1:
		_applied(at+u*(h*.5+.087)+n*.116,t,n,w+.22,.035,.059,paint.darkened(.12),20.2)
	_stats.world_window_finishes+=1

func _world_entry_finish(at:Vector3,t:Vector3,n:Vector3,paint:Color,seed:int)->void:
	# A compact household bell enclosure, cable conduit and a capped meter
	# plate on the original wall, never on a gate or a playable door prompt.
	var u:=Vector3.UP
	var side:=1. if seed%2==0 else -1.
	var p:=at+t*side*.84+u*1.36+n*.036
	_applied(p,t,n,.185,.228,.065,Color("#827c6d"),20.2)
	_applied(p+u*.041+n*.039,t,n,.114,.102,.018,Color("#65777a"),20.2)
	_applied(p-u*.052+n*.038,t,n,.068,.027,.016,Color("#bdb299"),20.2)
	_applied(p+u*.34,t,n,.026,.46,.032,paint.darkened(.16),20.2)
	_stats.world_entry_finishes+=1

# A two-window shade on the sunny, yard side. Keep posts off the walking
# surface: these hand-cut cantilever brackets bear directly on the wall.
# Source footprints, floor count, doors and collision remain unchanged.
func _ultra_beam(a:Vector3,b:Vector3,side:Vector3,width:float,depth:float,tone:Color) -> void:
	var e:=(b-a).normalized()
	var c:=side.normalized()*width*.5
	var v:=e.cross(side).normalized()*depth*.5
	_quad(a-c+v,b-c+v,b+c+v,a+c+v,v,tone,4.)
	_quad(a+c-v,b+c-v,b-c-v,a-c-v,-v,tone.darkened(.13),4.)
	_quad(a+c+v,b+c+v,b+c-v,a+c-v,c,tone.lightened(.025),4.)
	_quad(a-c-v,b-c-v,b-c+v,a-c+v,-c,tone.darkened(.10),4.)
	_quad(b-c+v,b-c-v,b+c-v,b+c+v,e,tone.darkened(.16),4.)

func _ultra_window_gallery(anchor:Vector3,t:Vector3,n:Vector3,length:float,story_h:float) -> void:
	var u:=Vector3.UP
	var lower:=anchor+t*.91
	var span:=length*.40-1.12
	var h:=story_h-.03
	var rear:=lower+n*.082+u*h
	var fore:=lower+n*1.075+u*(h-.255)
	var board:=Color("776043");var timber:=Color("735535")
	var enamel:=Color("507567");var tin:=Color("737c73")
	# Bent sheet against wall, sloped galvanized skin, soffit and folded drip.
	_quad(rear,rear+t*span,rear+t*span+u*.13,rear+u*.13,n,tin.darkened(.16),10.)
	_quad(rear,rear+t*span,fore+t*span,fore,u,tin,7.)
	var low:=fore-u*.045
	_quad(fore,fore+t*span,low+t*span,low,n,tin.lightened(.15),10.)
	_quad(low+t*span,low,rear-u*.055,rear+t*span-u*.055,Vector3.DOWN,board.darkened(.24),4.)
	for k in [0.,span]:
		var shift:=t*float(k)
		_quad(rear+shift,fore+shift,low+shift,rear+shift-u*.055,t if k>0. else -t,board,4.)
	# A gallery visible as a changed silhouette at street scale. Pieces are
	# substantial enough to read on a phone; no alpha/screen texture/shadow pass.
	var cap:=fore+t*(span*.5)-u*.115+n*.005
	_applied(cap,t,n,span+.04,.14,.108,timber,4.)
	_applied(cap+u*.045+n*.060,t,n,span+.08,.040,.041,enamel,10.)
	var yoke:=fore-u*.47
	_applied(yoke+t*(span*.5),t,n,span-.03,.065,.085,enamel.darkened(.18),4.)
	# Pierced zigzag timber fret. Real negative space under the hood, no image card.
	var panels:=clampi(roundi(span/.79),6,13)
	var unit:=span/float(panels)
	for j in panels:
		var a:=yoke+t*((float(j)+.045)*unit)+u*.012
		var b:=a+t*.45*unit+u*.264
		var c:=a+t*.90*unit
		_ultra_beam(a,b,n,.050,.061,enamel)
		_ultra_beam(c,b,n,.050,.061,enamel.lightened(.04))
	# Short paired rafter tails/shaped corbels over the piers *between* sashes.
	for k in [.13,span*.465,span-.13]:
		var v:=t*float(k)
		var post:=lower+v+n*.084
		_applied(post+u*(h-.61),t,n,.18,.91,.132,timber,4.)
		_applied(post+u*(h-1.01)+n*.020,t,n,.221,.083,.166,timber.lightened(.12),4.)
		var arm:=post+u*(h-.69)
		var nose:=fore+v-n*.107-u*.114
		_ultra_beam(arm,nose,t,.108,.127,timber)
		_ultra_beam(nose-n*.02,fore+v+n*.081-u*.098,t,.151,.172,board)
		_applied(post+u*(h-.32),t,n,.206,.074,.175,enamel,10.)

func _ultra_sash_joinery(at:Vector3,t:Vector3,n:Vector3,w:float,h:float,blue:bool,has_shutters:bool,index:int) -> void:
	var u:=Vector3.UP
	var p:=at+n*.067
	var dark:=Color("435854") if blue else Color("655344")
	var light:=Color("87978a") if blue else Color("a8977a")
	# Window handle/meeting strip sits IN the recess, not on the wall plane.
	_applied(p-u*(h*.14),t,n,.050,h*.62,.036,dark,10.)
	_applied(p+t*.052-u*.035+n*.019,t,n,.088,.032,.045,light,10.)
	var sill:=at-u*(h*.5+.165)+n*.05
	_applied(sill,t,n,w+.26,.090,.105,light.darkened(.14),10.)
	for sign_ in [-1.,1.]:
		var corbel:=sill+t*(w*.41)*float(sign_)-u*.065
		_applied(corbel,t,n,.104,.161,.105,light.darkened(.14),10.)
	# Hinged louver shutters (partly folded, showing real thickness and slat gaps).
	# The brown elevation already has shutters on alternate bays: leave them alone.
	if has_shutters or (not blue and index!=1):return
	for sign_ in [-1.,1.]:
		var sg:=float(sign_)
		var hinge:=at+t*sg*(w*.5+.115)+n*.078
		var open_angle:=.32 if (index%2==0)==(sg>0.) else .55
		var axis:=(t*sg*cos(open_angle)+n*sin(open_angle)).normalized()
		var facing:=(n*cos(open_angle)-sg*t*sin(open_angle)).normalized()
		var width:=clampf(w*.45,.24,.47)
		var center:=hinge+axis*(width*.5)
		var paint:=dark.lerp(light,.23)
		for edge in [-1.,1.]:
			_applied(center+axis*float(edge)*(width*.5-.027),axis,facing,.048,h+.023,.050,paint,4.)
			_applied(center+u*float(edge)*(h*.5-.024),axis,facing,width-.085,.071,.044,paint,4.)
		for j in 9:
			var lam:=center+u*((float(j)+.5)/9.-.5)*(h-.132)
			var a:=lam-axis*(width*.5-.038)
			var b:=lam+axis*(width*.5-.038)
			var lift:=u*((h-.132)/21.)-facing*.034
			_quad(a-lift,b-lift,b+lift,a+lift,facing,paint.lightened(.035*float(j%2)),4.)
		for z in [-.33,.33]:
			_applied(hinge+axis*.041+u*(h*float(z))+facing*.032,axis,facing,.101,.034,.019,Color("5f6056"),10.)

# One localized splashback repair near each wall's base, from troweled render
# down to worn earth-colored masonry. Irregular profile, not repeating decals.
func _ultra_splash_repair(origin:Vector3,t:Vector3,n:Vector3,start:float) -> void:
	var base:=origin+t*start+n*.028+Vector3.UP*.086
	var edge:=[.18,.24,.21,.35,.32,.41,.34,.36,.23,.24,.12,.15,.07]
	for i in range(edge.size()-1):
		var a:=base+t*(float(i)*.136)
		var b:=a+t*.136
		var ua:=a+Vector3.UP*float(edge[i]);var ub:=b+Vector3.UP*float(edge[i+1])
		_quad(a,b,ub,ua,n,Color("a88d6c"),12.,Vector2(float(i)*.136,0.),Vector2(.136,maxf(float(edge[i]),.03)))
		_quad(ua,ub,ub+Vector3.UP*.023,ua+Vector3.UP*.023,n,Color("a99d84"),10.)

# All Western Street art is in existing FacadeNear batches, no new material,
# collision, nav, or footprint. Roof projections here stay inside .57 m.
func _west_ayvan(floor_point:Vector3,t:Vector3,n:Vector3,width:float,wood:Color,tin:Color):
	var rear=floor_point+Vector3.UP*2.62+n*.018
	var front=floor_point+Vector3.UP*2.49+n*.548
	_quad(rear-t*width*.5,rear+t*width*.5,front+t*width*.5,front-t*width*.5,Vector3.UP,tin,7.)
	_quad(front+t*width*.48,front-t*width*.48,rear-t*width*.48,rear+t*width*.48,Vector3.DOWN,wood.darkened(.34),4.)
	_applied(front-Vector3.UP*.065,t,n,width+.041,.131,.038,wood.darkened(.15),4.)
	_face(front+n*.027-Vector3.UP*.084,t,n,width+.035,.030,wood.lightened(.18),10.)
	for j in range(1,7):
		var offset=(float(j)/7.-.5)*width
		var edge=front+t*offset-Vector3.UP*.152
		# Shadow-side ends of painted rafters, no fully buried boxes.
		_face(edge,t,n,.068,.066,wood.darkened(.26),4.)
	for side in [-1.,1.]:
		var x=t*side*(width*.5-.20)
		var post=floor_point+x+n*.455
		_shell_rect(post+Vector3.UP*1.12,t,n,.114,2.29,.124,wood.darkened(.075),4.)
		_shell_rect(post+Vector3.UP*.115,t,n,.198,.24,.17,Color("9d927b"),3.)
		_applied(post+Vector3.UP*2.295,t,n,.164,.121,.158,wood.lightened(.09),4.)
		var k=post+Vector3.UP*1.95
		var node=k-t*side*.35+Vector3.UP*.37
		_quad(k,k+Vector3.UP*.09,node+Vector3.UP*.07,node,n,wood,4.)
		_quad(node-n*.055,node+Vector3.UP*.07-n*.055,k+Vector3.UP*.09-n*.055,k-n*.055,-n,wood.darkened(.14),4.)

func _west_service(base:Vector3,t:Vector3,n:Vector3,w:float,trim:Color,tin:Color):
	var a=base+Vector3.UP*2.25+n*.021
	var b=base+Vector3.UP*2.18+n*.32
	_quad(a-t*w*.5,a+t*w*.5,b+t*w*.5,b-t*w*.5,Vector3.UP,tin,7.)
	_applied(b-Vector3.UP*.045,t,n,w,.09,.038,trim.darkened(.12),4.)
	# Galvanized mounting straps; rustic, not a second doorway.
	for i in [-1.,1.]:
		_face(base+t*i*(w*.28)+Vector3.UP*1.78+n*.083,t,n,.104,.34,trim.darkened(.38),10.)

func _west_loft(at:Vector3,t:Vector3,n:Vector3,plaster:Color,paint:Color):
	var a=at-Vector3.UP*.139
	# Shallow pitched masonry head and deep opaque vent, not an interior cut.
	_face(at,t,n,.67,.28,plaster.darkened(.18))
	_face(at+n*.017,t,n,.544,.230,paint.darkened(.49),9.)
	_applied(a+n*.060,t,n,.74,.065,.108,plaster.lightened(.05),3.)
	var e=at+Vector3.UP*.133
	var l=e-t*.351;var r=e+t*.351;var peak=e+Vector3.UP*.161
	_tri(l+n*.049,r+n*.049,peak+n*.032,n,plaster.lightened(.04),0.,
		PackedVector2Array([Vector2.ZERO,Vector2(.70,0.),Vector2(.351,.16)]))
	for sg in [-1.,1.]:
		_face(at+t*sg*.304+n*.030,t,n,.054,.256,paint.lightened(.052),4.)

func _west_open_gate(court:Vector2,toward:Vector2,elevation:Callable):
	# Two leaves folded back parallel to the existing inner walls. These are
	# above-grade trim on approved border posts, not a new fence or trigger.
	var inward=toward.normalized()
	if inward.is_zero_approx(): return
	var tangent=Vector2(inward.y,-inward.x)
	var n=Vector3(-inward.x,0.,-inward.y)
	var t=Vector3(tangent.x,0.,tangent.y)
	var wood=Color("676a61")
	var rail=Color("5a6767")
	for side in [-1.,1.]:
		var mark=court+tangent*side*2.24+inward*.10
		var foot=_point(mark,_yard_height(elevation,mark))
		var root=foot+Vector3.UP*.09
		var leaf=root+t*side*.87+Vector3.UP*.70
		# Narrow folded leaves stay beyond the opening plane (≥2.21 m from center).
		_face(leaf,t,n,1.69,1.404,wood,4.)
		for h in [.10,.70,1.37]:
			_applied(root+t*side*.87+Vector3.UP*h+n*.020,t,n,1.72,.067,.038,rail,10.)
		for x in [.038,1.69]:
			_applied(root+t*side*x+Vector3.UP*.70+n*.015,t,n,.057,1.43,.047,rail)
		var a=root+t*side*.08+n*.044+Vector3.UP*.18
		var b=root+t*side*1.67+n*.044+Vector3.UP*1.27
		_quad(a-Vector3.UP*.039,a+Vector3.UP*.039,b+Vector3.UP*.039,b-Vector3.UP*.039,n,rail.darkened(.20),10.)
		for h in [.23,.84]:
			_shell_rect(root+t*side*.017+n*.043+Vector3.UP*h,t,n,.094,.228,.078,Color("686356"),10.)
		# Folded sheet and top rail catch different light; a secondary slender
		# band aids recognition over the existing lower masonry wall.
		_face(root+t*side*.87+Vector3.UP*1.34+n*.041,t,n,1.63,.029,rail.lightened(.19))
		var knob=root+t*side*1.63+n*.04+Vector3.UP*.76
		_shell_rect(knob,t,n,.128,.059,.048,rail.lightened(.14))

## Low depth wall-limited workshop strips: corrugated ridge, bracket shadow and
## coherent side/rear treatment. Source edge and roof contour remain where they were.
func _rear_work_strip(mid:Vector3,t:Vector3,n:Vector3,length:float,kind:int,paint:Color,lime:Color,roof:Color,seed:int):
	var w=minf(length*.68,3.61 if kind==1 else (2.63 if kind==2 else 1.79))
	var place=mid+t*minf(.37,(length-w)*.23)*(1.0 if seed%2==0 else -1.0)
	var board=Color("786958").lerp(paint,.34)
	var iron=Color("635f53")
	var fascia=Color("8b8579").lerp(lime,.28)
	if kind==3:
		# Raised opaque slats, only on a service shell with no fitted interior.
		var panel=place+Vector3.UP*1.22+n*.065
		_applied(panel,t,n,w,.79,.095,board.darkened(.12),4.)
		for x in [-.44,.44]:
			_applied(panel+t*x*w+n*.062,t,n,.093,.87,.061,board.lightened(.06),4.)
		for y in [-.29,.29]:
			_applied(panel+Vector3.UP*y+n*.064,t,n,w+.06,.063,.074,iron,10.)
		var hood=place+Vector3.UP*1.72
		var lip=hood+n*.259-Vector3.UP*.07
		_quad(hood-t*w*.59,hood+t*w*.59,lip+t*w*.59,lip-t*w*.59,Vector3.UP,roof,7.)
		_applied(lip-Vector3.UP*.034,t,n,w*1.18,.068,.031,iron,10.)
		return
	# Narrow rear eave protects work shelf/air drying. Fascia and brackets create
	# a legible silhouette without imposing porch columns on useful paths.
	var deck=place+Vector3.UP*(2.385 if kind==1 else 2.355)+n*.018
	var front=deck+n*(.515 if kind==1 else .396)-Vector3.UP*.11
	_quad(deck-t*w*.5,deck+t*w*.5,front+t*w*.5,front-t*w*.5,Vector3.UP,roof.lightened(.043),7.)
	_quad(front-t*w*.49,front+t*w*.49,deck+t*w*.49,deck-t*w*.49,Vector3.DOWN,iron.darkened(.13),4.)
	_applied(front-Vector3.UP*.053,t,n,w+.052,.099,.053,fascia,10.)
	_face(front+n*.033-Vector3.UP*.068,t,n,w+.05,.027,iron,10.)
	for side in [-1.,1.]:
		var hoist=place+t*side*(w*.50-.11)+Vector3.UP*(1.98 if kind==1 else 1.935)+n*.018
		var foot=hoist+Vector3.UP*.38+n*(.47 if kind==1 else .353)
		_quad(hoist,hoist+Vector3.UP*.086,foot+Vector3.UP*.129,foot,t,board,4.)
		_quad(foot,foot+Vector3.UP*.129,hoist+Vector3.UP*.086,hoist,-t,board.darkened(.12),4.)
		_applied(hoist-Vector3.UP*.023,t,n,.085,.115,.09,iron,10.)
	if kind==1:
		# Low cap and a pair of lidded, sealed storage panels with framed edges.
		var shelf=place+Vector3.UP*.72+n*.228
		_applied(shelf,t,n,w*.827,.104,.40,board.lightened(.085),10.)
		for side in [-1.,1.]:
			var panel=place+t*side*w*.20+Vector3.UP*.896+n*.085
			_applied(panel,t,n,w*.382,.594,.095,board,10.)
			_face(panel+n*.063,t,n,w*.291,.43,board.lightened(.115),10.)
			for x in [-.146,.146]:
				_face(panel+t*x*w+n*.067,t,n,.051,.488,board.darkened(.26),10.)
			_face(panel+t*side*.17+n*.081,t,n,.035,.118,iron,10.)
		for side in [-1.,1.]:
			var ledger=place+t*side*w*.31
			var heel=ledger+n*.044+Vector3.UP*.29
			var toe=ledger+n*.377+Vector3.UP*.669
			_applied(heel+Vector3.UP*.071,t,n,.181,.25,.075,iron,10.)
			_applied(toe,t,n,.106,.092,.087,iron,10.)
			_quad(heel,heel+Vector3.UP*.098,toe+Vector3.UP*.041,toe-Vector3.UP*.044,t,iron,10.)
			_quad(toe-Vector3.UP*.044,toe+Vector3.UP*.041,heel+Vector3.UP*.098,heel,-t,iron.darkened(.13),10.)

	else:
		# Narrow two-height lath rack for airing tools or drying a small harvest.
		# It reads as a built-in light structure, not an arrangement of loose props.
		for y in [.51,.88]:
			var tray=place+Vector3.UP*y+n*.177
			_applied(tray,t,n,w*.741,.067,.314,board,4.)
			_face(tray+n*.168-Vector3.UP*.020,t,n,w*.708,.035,iron,10.)
		for side in [-1.,1.]:
			var frame=place+t*side*w*.356+Vector3.UP*.716+n*.109
			_applied(frame,t,n,.078,.835,.142,board.darkened(.14),4.)
			for x in [0.100,0.239]:
				_face(frame+n*x+Vector3.UP*.039,t,n,.056,.611,board,4.)

## Applied lime sills are shallow wall trim in the existing near batch;
## each included face still uses the original envelope plus a closed pane.
func _central_sill(at:Vector3,t:Vector3,n:Vector3,w:float,h:float,tone:Color,trim:Color,vented:bool):
	var along=t*(w*.50+.099);var bottom=at-Vector3.UP*(h*.50+.129)
	if vented:
		var pin=at+Vector3.UP*(h*.50+.209)+n*.014
		_face(pin,t,n,w+.130,.089,tone.darkened(.26),9.)
	else:
		var rail=bottom+n*.062
		_face(rail,t,n,w+.214,.064,trim.darkened(.13),10.)
		for sign_x:float in [-1.,1.]:
			var q=bottom+t*sign_x*(w*.37)+n*.053
			_applied(q-Vector3.UP*.045,t,n,.085,.106,.103,tone.darkened(.11))
	_quad(bottom-along+n*.044,bottom+along+n*.044,bottom+along+n*.116,bottom-along+n*.116,
		Vector3.DOWN,tone.darkened(.18))

func _central_portal(foot:Vector3,t:Vector3,n:Vector3,paint:Color,tone:Color):
	var upper=foot+Vector3.UP*2.359+n*.083
	_applied(upper,t,n,1.34,.113,.083,paint.darkened(.11),10.)
	var sill=upper-Vector3.UP*.050
	_face(sill+n*.049,t,n,1.24,.050,tone.lightened(.08))
	# Small turned casing blocks above the existing frame; no added doorstep.
	for side in [-1.,1.]:
		var p=foot+t*side*.563+Vector3.UP*1.61+n*.071
		_applied(p,t,n,.086,1.103,.074,paint.darkened(.067),10.)
		_face(p+Vector3.UP*.48+n*.040,t,n,.119,.084,tone.lightened(.16))
		_face(p-Vector3.UP*.30+n*.040,t,n,.090,.032,paint.lightened(.15))

func _central_utility_eave(mid:Vector3,t:Vector3,n:Vector3,le:float,packed:bool,trim:Color,metal:Color):
	# Thin service sheds get differentiated outside vents/covers, not sham
	# residential window bars or an invented shopfront. Walls stay opaque.
	var width=minf(le*.71,3.09 if packed else 1.72)
	var at=mid+Vector3.UP*(2.28 if packed else 2.30)
	var lip=at+n*(.291 if packed else .164)-Vector3.UP*.052
	_quad(at-t*width*.5,at+t*width*.5,lip+t*width*.5,lip-t*width*.5,Vector3.UP,metal,7.)
	var edge=lip-Vector3.UP*.048
	_applied(edge,t,n,width+.034,.096,.028,trim.darkened(.20),10.)
	_face(edge+n*.018-Vector3.UP*.026,t,n,width+.015,.021,trim.lightened(.15))
	for side in [-1.,1.]:
		var brace=mid+t*side*width*.36+Vector3.UP*2.095+n*.032
		var hi=brace+n*(.24 if packed else .12)+Vector3.UP*.13
		_quad(brace,brace+Vector3.UP*.065,hi+Vector3.UP*.052,hi,t,trim.darkened(.23),10.)
		_quad(hi,hi+Vector3.UP*.052,brace+Vector3.UP*.065,brace,-t,trim.darkened(.30),10.)

func _xz_for(a:Array)->Vector2: return Vector2(float(a[0]),float(a[1]))
func _yard_height(e:Callable,q:Vector2)->float:
	return float(e.call(q.x,q.y)) if e.is_valid() else 0.
func _yard_add(item:Dictionary,k:Vector2i,elevation:Callable,apron:bool):
	_panj_architecture=false
	_fitted_architecture=false
	_art_profile=0.
	var a=_xz_for(item.points[0]);var b=_xz_for(item.points[1])
	if a.distance_to(b)<1.: return
	var t2=(b-a).normalized();var n2=Vector2(t2.y,-t2.x)
	var t=Vector3(t2.x,0,t2.y);var n=Vector3(n2.x,0,n2.y)
	var length=a.distance_to(b)
	var key=int(item.seed)
	var z=_zone(k)
	_surfs=z.bags;_center=Vector3(k.x*CELL,0,k.y*CELL)
	_slot=0;_solid=false
	if apron:
		var color=Color("938975") if key%3!=1 else Color("aca18b")
		var count=maxi(2,ceili(length/.52))
		# Keep the previous plan-view width but drape the finish along the grade.
		# Thin at the margins; the 5–21 mm offset lets the finish sit on the ground.
		# Mesh only: every existing underfoot surface remains the real ground/road.
		for i in count:
			var x=float(i)/count;var y=float(i+1)/count
			var r=a.lerp(b,x);var e=a.lerp(b,y)
			var w0=lerpf(.76,.50,x);var w1=lerpf(.76,.50,y)
			for side in [-1,1]:
				var q0=r+n2*w0*side;var q1=e+n2*w1*side
				var eh0=.005
				var mh0=.009+sin(PI*x)*.012;var mh1=.009+sin(PI*y)*.012
				var p0=_point(q0,_yard_height(elevation,q0)+eh0)
				var p1=_point(r,_yard_height(elevation,r)+mh0)
				var p2=_point(e,_yard_height(elevation,e)+mh1)
				var p3=_point(q1,_yard_height(elevation,q1)+eh0)
				if side<0:
					_quad(p0,p1,p2,p3,Vector3.UP,color,8.1,Vector2(0.,x*length),Vector2(.50,(y-x)*length))
				else:
					_quad(p1,p0,p3,p2,Vector3.UP,color,8.1,Vector2(.50,x*length),Vector2(.50,(y-x)*length))
		if key==WEST_GATE_MARK:
			_slot=1
			_west_open_gate(a,b-a,elevation)
		_stats.yard_aprons+=1
		return
	var design=str(item.kind)
	var height=.99+float((key>>3)%5)*.107
	var wall=Color("a69875") if key%2 else Color("b0a28b")
	var tag=2.
	if design=="masonry":
		wall=Color("9c9788");tag=3.
	elif design=="brick":
		wall=Color("95715e");tag=3.
	elif design=="rail":
		wall=Color("817970");tag=4.;height=.93
	# The village manifest already distinguishes fired brick from concrete block.
	# Allocate the material by its authored kind, not by cardinal direction or RNG.
	var finish=12. if design=="brick" else (13. if design=="masonry" else tag)
	var masonry_face=finish>11.
	var coping=design=="masonry" and (regional_architecture or (_ultra_frontages and key==WEST_GATE_MARK))
	if masonry_face:
		# Different kiln lots stay consistent across the two sides of the same gate.
		wall=wall.darkened(float((key >> 3) % 7) * .014)
	var ys=_yard_height(elevation,a);var ye=_yard_height(elevation,b)
	var num=maxi(1,ceili(length/3.05));var thick=.135 if design!="rail" else .09
	_phys=PackedVector3Array();_solid=true
	for i in num:
		var start=a.lerp(b,float(i)/num);var end=a.lerp(b,float(i+1)/num)
		var h0=_yard_height(elevation,start);var h1=_yard_height(elevation,end)
		var h=.94 if design=="rail" else height
		var lip=(.50 if design=="rail" else -.05)
		var foot0=_point(start,h0+lip);var foot1=_point(end,h1+lip)
		var top0=_point(start,h0+h);var top1=_point(end,h1+h)
		var coping_u=start.dot(t2)
		var coping_span=start.distance_to(end)
		if masonry_face:
			# Continuous face-local metres across all splits. World-metre course heights
			# in the shader remain horizontal as the bottom of a wall follows the ground.
			var u=start.dot(t2)
			var span=start.distance_to(end)
			# Measured from the authored wall foot (5 cm buried). The shader
			# reads cap height from the existing, otherwise unused alpha byte.
			var facing_color:Color=wall
			if _ultra_frontages or coping:facing_color.a=clampf((h-lip)/2.,.01,.94)
			_art_profile=4. if coping else 0.
			_quad(foot0+n*thick,foot1+n*thick,top1+n*thick,top0+n*thick,n,facing_color,finish,Vector2(u,0.),Vector2(span,h-lip))
			_quad(foot1-n*thick,foot0-n*thick,top0-n*thick,top1-n*thick,-n,facing_color.darkened(.03),finish,Vector2(u+span,0.),Vector2(-span,h-lip))
			_art_profile=0.
		else:
			_quad(foot0+n*thick,foot1+n*thick,top1+n*thick,top0+n*thick,n,wall,tag)
			_quad(foot1-n*thick,foot0-n*thick,top0-n*thick,top1-n*thick,-n,wall.darkened(.03),tag)
		_quad(top0+n*thick,top1+n*thick,top1-n*thick,top0-n*thick,Vector3.UP,wall.darkened(.09),tag)
		var cap_tag=14. if coping else 10.
		var cap_uv=Vector2(coping_u,0.) if coping else Vector2.ZERO
		if design!="rail":
			_art_profile=coping_u if coping else 0.
			_quad(top0+n*.025+n*thick+Vector3.UP*.065,top1+n*.025+n*thick+Vector3.UP*.065,top1-n*.025-n*thick+Vector3.UP*.065,top0-n*.025-n*thick+Vector3.UP*.065,Vector3.UP,wall.lightened(.10),cap_tag,cap_uv,Vector2(coping_span,2.*(thick+.025)) if coping else Vector2.ZERO)
			_art_profile=0.
		# Close the thin overhang at eye level only (95 m near batch); the far
		# representation, visible face count at a distance and colliders stay unchanged.
		if masonry_face:
			var cap=wall.lightened(.04)
			_solid=false
			_slot=1
			_art_profile=coping_u if coping else 0.
			for side:float in [-1.,1.]:
				var off=n*side*(thick+.025)
				_quad(top0+off,top1+off,top1+off+Vector3.UP*.065,top0+off+Vector3.UP*.065,n*side,cap,cap_tag,cap_uv,Vector2(coping_span,.065) if coping else Vector2.ZERO)
			_art_profile=0.
			_slot=0
			_solid=true
	# Two end posts, one closed prism each; no unseen double cap prism.
	for q in [a,b]:
		var q2:Vector2=q
		var p=_point(q2,_yard_height(elevation,q2))
		_shell_rect(p+Vector3.UP*(height*.50+.025),t,n,.27,height+.16,.32,wall.darkened(.08),tag)
	z.phys.append_array(_phys)
	_solid=false;_stats.yard_borders+=1
	_stats.yard_border_m+=length
	# Flashing of the courtyard boundary uses the exact existing cap edges.
	# No wall height or border collider changes. Dry cap top turns down
	# on the inside, where the weathered lime drips are visible at eye height.
	if key in REAR_BOUNDARY_FINISH and design!="rail":
		_slot=1
		var fa=_point(a,ys+height+.060)-n*(thick+.020)
		var fb=_point(b,ye+height+.060)-n*(thick+.020)
		_quad(fb,fa,fa-Vector3.UP*.102,fb-Vector3.UP*.102,-n,wall.darkened(.15),10.)
		for x in [.21,.79]:
			var p=a.lerp(b,x)
			var face=_point(p,_yard_height(elevation,p)+height*.64)-n*(thick+.009)
			_face(face,t,-n,.076,.26,wall.darkened(.10),10.)
	# A few near-only rusted brackets on street-facing concrete caps.
	if key%3==0:
		_slot=1
		var p=_point(a,ys+height*.82)+n*.19
		_face(p,t,n,.146,.058,Color("716d5e"))

func _mesh(b:Dictionary)->ArrayMesh:
	var ar=[];ar.resize(Mesh.ARRAY_MAX)
	ar[Mesh.ARRAY_INDEX]=PackedInt32Array(b.ix)
	ar[Mesh.ARRAY_VERTEX]=PackedVector3Array(b.v)
	ar[Mesh.ARRAY_NORMAL]=PackedVector3Array(b.n)
	ar[Mesh.ARRAY_COLOR]=PackedColorArray(b.c)
	ar[Mesh.ARRAY_TEX_UV]=PackedVector2Array(b.u)
	ar[Mesh.ARRAY_TEX_UV2]=PackedVector2Array(b.t)
	var m=ArrayMesh.new()
	var lods:Dictionary={}
	if b.has("sash_lod_spans"):
		var lower:=PackedInt32Array()
		var cursor:=0
		for span:Array in b.sash_lod_spans:
			lower.append_array(PackedInt32Array(b.ix.slice(cursor,int(span[0]))))
			lower.append_array(PackedInt32Array(span[2]))
			cursor=int(span[1])
		lower.append_array(PackedInt32Array(b.ix.slice(cursor)))
		# Measured source-to-low surface deviation <=28mm. Use a conservative
		# 45mm screen-error key; Godot accounts for viewport, distance, FOV.
		lods[.045]=lower
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,ar,[],lods)
	m.surface_set_material(0,_mat)
	return m

# Per-visit material; no global shader state, camera or frame callback.
func set_shelter_daylight(enabled:bool) -> void:
	_mat.set_shader_parameter("sky_shelter_day",enabled and _ultra_frontages)

func build(records:Array,elevation:Callable=Callable(),excluded_ids:Array=[],yard_options:Dictionary={},stagger_initial_build:=false)->Dictionary:
	# Reentrant API: only clear children owned by this module; no effects on surrounding OROM map.
	for ch in get_children():
		if ch.has_meta("yoz_exterior_zone"): remove_child(ch);ch.free()
	_cells.clear()
	_yard_options=yard_options
	_ultra_frontages=is_inside_tree() and get_viewport().get_meta(&"orom_ultra",false)
	_apron_by_seed.clear()
	for apron in yard_options.get("gate_aprons",[]):
		if apron.has("seed") and apron.points.size()>=2:
			_apron_by_seed[int(apron.seed)]=_xz_for(apron.points[0])
	_stats={"render_vertices":0,"index_bytes":0,"buildings":0,"storeys_1":0,"storeys_2":0,"outbuildings":0,"dwellings":0,"skipped_excluded":0,"skipped_invalid":0,"duplicates":0,"cells":0,"base_triangles":0,"detail_triangles":0,"collision_triangles":0,"surfaces":0,"detail_distance_m":NEAR_DISTANCE,"yard_borders":0,"yard_aprons":0,"yard_border_m":0.}
	_stats.panj_fitted_windows=0
	_stats.panj_fitted_doors=0
	_stats.fitted_windows=0
	_stats.fitted_doors=0
	_stats.source_sashes=0
	_stats.source_doors=0
	_stats.source_sash_triangles=0
	_stats.source_sash_far_triangles=0
	_stats.world_facade_courses=0
	_stats.world_window_finishes=0
	_stats.world_entry_finishes=0
	if _ultra_frontages:
		_stats.ultra_window_panes=0
		_stats.ultra_seated_thresholds=0
	var excluded={};var seen={}
	for e in excluded_ids: excluded[str(e)]=true
	_mat.shader=SHADER
	_mat.set_shader_parameter("surface_relief",SURFACE_TILE)
	_mat.set_shader_parameter("fitted_roof_skin",true)
	_mat.set_shader_parameter("roof_sheet",preload("res://assets/yozgand_real/materials/roof_sheet.webp"))
	_mat.set_shader_parameter("gable_board",preload("res://assets/yozgand_real/materials/gable_boards.webp"))
	_mat.set_shader_parameter("plaster_study",preload("res://assets/yozgand_real/materials/lime_plaster.webp"))
	_mat.set_shader_parameter("sash_color_rough",SOURCE_SASH_COLOR)
	_mat.set_shader_parameter("sash_normal_ao_metal",SOURCE_SASH_DETAIL)
	var all_panj:=not records.is_empty()
	for rec in records:
		if typeof(rec)!=TYPE_DICTIONARY:
			all_panj=false
			break
		var rid:=str(rec.get("id",""))
		if not (rid.begins_with("pr:") or rid.begins_with("panj_lane_")):
			all_panj=false
			break
	_mat.set_shader_parameter("panj_architecture_pbr",all_panj or regional_architecture)
	var bins={}
	for row in records:
		if typeof(row)!=TYPE_DICTIONARY or not row.has("id"): _stats.skipped_invalid+=1;continue
		var id=str(row.id)
		if excluded.has(id): _stats.skipped_excluded+=1;continue
		var ring=row.get("footprint",[])
		if typeof(ring)!=TYPE_ARRAY and typeof(ring)!=TYPE_PACKED_VECTOR2_ARRAY: _stats.skipped_invalid+=1;continue
		if ring.size()<3: _stats.skipped_invalid+=1;continue
		var xz=Vector2.ZERO
		var nv=0
		for p in ring:
			if typeof(p)==TYPE_VECTOR2 and p.is_finite(): xz+=p;nv+=1
			elif typeof(p)==TYPE_ARRAY and p.size()==2 and _valid_number(p[0]) and _valid_number(p[1]): xz+=Vector2(p[0],p[1]);nv+=1
		if nv<3: _stats.skipped_invalid+=1;continue
		var k=Vector2i(floori(xz.x/(nv*CELL)),floori(xz.y/(nv*CELL)))
		if not bins.has(k):bins[k]=[]
		bins[k].append(row)
	var ys:={}
	for prop in ["borders","gate_aprons"]:
		var apron=(prop=="gate_aprons")
		for item in _yard_options.get(prop,[]):
			var c=(_xz_for(item.points[0])+_xz_for(item.points[1]))*.5
			var k=Vector2i(floori(c.x/CELL),floori(c.y/CELL))
			if not bins.has(k):bins[k]=[]
			if not ys.has(k):ys[k]=[]
			ys[k].append([item,apron])
	var batch := 0
	var batch_started := Time.get_ticks_usec() if stagger_initial_build else 0
	for k in bins:
		# A cell closes its own geometry and collider before the next one.
		# Only yield here; traversal/order, vertices and physics stay exact.
		if stagger_initial_build:
			if batch > 0 and (batch >= STARTUP_BATCH_CELLS or Time.get_ticks_usec() - batch_started >= STARTUP_SOFT_USEC):
				await get_tree().process_frame
				if not is_inside_tree() or is_queued_for_deletion(): return {}
				batch = 0
				batch_started = Time.get_ticks_usec()
			batch += 1
		for row in bins[k]:
			var id=str(row.id)
			if seen.has(id):_stats.duplicates+=1; continue
			if not _one(row,elevation,k):_stats.skipped_invalid+=1;continue
			seen[id]=true
		for entry in ys.get(k,[]): _yard_add(entry[0],k,elevation,entry[1])
		if not _cells.has(k):continue
		var zone=_cells[k]
		if not zone.bags[0].v.size():continue
		var group=Node3D.new();group.name="ShellCell_%d_%d"%[k.x,k.y]
		group.set_meta("yoz_exterior_zone",true);group.position=Vector3(k.x*CELL,0,k.y*CELL)
		add_child(group);_stats.cells+=1
		for i in 2:
			var bag=zone.bags[i]
			if bag.v.is_empty(): continue
			var vis=MeshInstance3D.new();vis.name="Envelopes" if i==0 else "FacadeNear"
			vis.mesh=_mesh(bag)
			if i==1: vis.visibility_range_end=NEAR_DISTANCE+CELL*.7072;vis.visibility_range_end_margin=8.;vis.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			group.add_child(vis)
			_stats["base_triangles" if i==0 else "detail_triangles"]+=bag.ix.size()/3
			_stats["render_vertices"]+=bag.v.size()
			_stats["index_bytes"]+=bag.ix.size()*(2 if bag.v.size()<=65536 else 4)
			_stats.surfaces+=1
		if not zone.phys.is_empty():
			var body=StaticBody3D.new();body.name="ClosedShell"
			var shape=ConcavePolygonShape3D.new();shape.backface_collision=true;shape.set_faces(PackedVector3Array(zone.phys))
			var hit=CollisionShape3D.new();hit.shape=shape
			body.add_child(hit);group.add_child(body)
			_stats.collision_triangles+=zone.phys.size()/3
		_cells.erase(k); _surfs=[]; _phys=PackedVector3Array()
	_cells.clear(); _surfs=[]; _phys=PackedVector3Array()
	return _stats.duplicate()

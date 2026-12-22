extends "res://qa/drainage/field_gate.gd"
## Existing runtime map caching and actual home #139, not a surveyed accessibility model.
const SITES=preload("res://world/yozgand/family_sites.json")
const MAP=preload("res://game/yozgand/yozgand.json")
func pairs(data:Array)->PackedVector2Array:
 var p:=PackedVector2Array()
 for row:Array in data:p.append(v2(row))
 return p
func run()->void:
 await mount_solo()
 var ok:bool=is_instance_valid(game) and is_instance_valid(game.session) and game.mount_stage=="ready" and game.session.lan_role.is_empty()
 if not check(ok,"actual district Solo ready"):quit(1);return
 world=game.session.world;actor=game.session.visitor
 var mini:Control=game.session.district_map
 var baseline:bool="--baseline" in OS.get_cmdline_user_args()
 var found:=0;var mask:=0
 for shape:Dictionary in mini.lines:
  if shape.layer==mini.Layer.WATER and shape.points==pairs(MAP.data.north_ditch):mask+=1
  if shape.layer!=mini.Layer.FIELD:continue
  for row:Array in Layout.LINES:
   if shape.points==pairs(row):found+=1
 check(mask==(1 if baseline else 0) and found==(0 if baseline else 3),"stock indexed map uses exact expected provenance and reaches")
 var travel:={}
 var home:Node3D=world.get_node("TwentyEnterableFamilyHomes")
 for row:Dictionary in SITES.data.placements:
  var address:=int(row.address)
  if address not in [128,130,134,139]:continue
  var road:=v2(row.road_join_xz);var g:Vector3=home.gates[address];var gate:=Vector2(g.x,g.z)
  var d:=road.direction_to(gate);var inner:=gate+d*.75;var outer:=road-d*.45
  var path:=[[outer.x,outer.y],[gate.x,gate.y],[inner.x,inner.y]]
  for j in 2:
   if j:path.reverse()
   var tr:Dictionary=await walk(path);travel[str(address)+"/"+str(j)]=tr
   check(tr.end>=tr.length-.45 and tr.grounded==tr.ticks and tr.worst_step<.20 and tr.lateral<.85,"native gate both ways #"+str(address)+"/"+str(j))
 print("DISTRICT_JOIN ",JSON.stringify({"current_mask":mask,"field_reaches":found,"indexed_lines":mini.lines.size(),"baseline":baseline,"walks":travel,"checks":checks,"failed":failures}))
 game.return_to_menu();await ticks(12);quit(1 if failures else 0)

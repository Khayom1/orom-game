extends SceneTree
## Native Control geometry/label regression. No renderer screenshots or FPS claims.
const MAP=preload("res://game/yozgand/district_minimap.gd")
const H=preload("res://world/dehbaland/house_sites.json")
class District extends Node3D:
 var corridor:Node3D
 var route_context:Node3D
 var panj:Node3D
var checks:=0;var failures:=0
func ensure(v:bool,t:String)->void:
 checks+=1;if not v:failures+=1;printerr("FAIL ",t)
func digest(value:Variant)->String:
 var ctx:=HashingContext.new();ctx.start(HashingContext.HASH_SHA256);ctx.update(var_to_bytes(value));return ctx.finish().hex_encode()
func _initialize()->void:call_deferred("run")
func run()->void:
 var land:=District.new();root.add_child(land)
 var actor:=Node3D.new();land.add_child(actor)
 var chart:=MAP.new();root.add_child(chart)
 root.size=Vector2i(1280,720);await process_frame;chart.size=Vector2(1280,720)
 chart.setup(land,actor)
 var native_hash:=digest(chart.lines)
 var civic_hash:=digest(chart.pins)
 var line_index:=chart._map_all_ids.duplicate();var controls:=chart.get_child_count()
 ensure(chart._home_chart.is_empty(),"absent houses do not appear on regional chart")
 var marker:=Node3D.new();marker.name="DehbalandHouseholds";land.add_child(marker);chart.setup(land,actor)
 ensure(chart._home_chart.size()==6,"six authored registered plots")
 ensure(native_hash==digest(chart.lines) and civic_hash==digest(chart.pins) and chart._map_all_ids==line_index,"stock GIS layers, pins and small map index unchanged byte-for-byte")
 ensure(chart.get_child_count()==controls,"no new HUD control, canvas node or timer")
 var center:=Vector2(640,360);var origin:=Vector2(-292,432);var area:=Rect2(-452,292,348,296)
 ensure(chart._visible_home_plots(area,9.).is_empty(),"small HUD has zero new geometry even at extreme query zoom")
 chart.large=true
 ensure(chart._visible_home_plots(area,.84).is_empty(),"no overview clutter")
 var plots:Array[Dictionary]=chart._visible_home_plots(area,2.9)
 ensure(plots.size()==6 and chart._visible_home_plots(Rect2(2500,2500,200,180),2.9).is_empty(),"only the neighborhood in view")
 var correct:=true
 for i in range(6):
  var p:Dictionary=plots[i];var r:Dictionary=H.data.sites[i]
  correct=correct and p.number==int(r.address) and p.ring.size()==5 and p.ring[0]==p.ring[4] and p.walk.size()==2
  for j in 4:correct=correct and p.ring[j].distance_to(Vector2(r.corners[j][0],r.corners[j][1]))<.002
  correct=correct and p.walk[0].distance_to(Vector2(r.gate_xz[0],r.gate_xz[1]))<.002 and p.walk[1].distance_to(Vector2(r.road_edge_xz[0],r.road_edge_xz[1]))<.002
 ensure(correct,"each polygon is its game lot and each apron joins exact native gate and public road edge")
 var font:=chart.get_theme_default_font();var empty:Array[Rect2]=[]
 ensure(chart._home_numbers(plots,font,center,origin,2.74,empty).is_empty(),"no house numbers below close-zoom threshold")
 var labels:Array[Dictionary]=chart._home_numbers(plots,font,center,origin,2.9,empty);var names:=[]
 for i in labels.size():
  names.append(labels[i].text)
  for j in i:correct=correct and not labels[i].box.intersects(labels[j].box)
 ensure(correct and len(names)==6 and names.has("№141") and names.has("№146"),"six distinct game numbers fit with no overlaps at local zoom")
 var cropped:Array[Dictionary]=chart._home_numbers(plots,font,center,Vector2(-292,443),2.9,empty)
 ensure(cropped.size()==5 and cropped.all(func(l:Dictionary)->bool:return l.text!="№145"),"north home label is correctly suppressed when it would collide with map header")
 var reserve:Array[Rect2]=[Rect2(0,0,1280,720)];ensure(chart._home_numbers(plots,font,center,origin,2.9,reserve).is_empty(),"existing civic/chrome reserved boxes always take priority")
 chart.large=false;ensure(chart._home_numbers(plots,font,center,origin,9.,empty).is_empty(),"never number homes on moving minimap")
 chart.setup(land,actor);ensure(chart._home_chart.size()==6,"repeated setup does not append duplicate houses")
 print("DEHB_CHART ",JSON.stringify({"checks":checks,"failed":failures,"large_view_numbers":names,"native_line_count":chart.lines.size(),"unchanged_existing_map_sha256":native_hash,"new_hud_controls":chart.get_child_count()-controls}))
 chart.queue_free();land.queue_free();await process_frame;quit(1 if failures else 0)

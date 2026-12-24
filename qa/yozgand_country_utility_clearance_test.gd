extends SceneTree
## Conservative cable-to-canopy envelope guard for the combined art.
const AREA=preload("res://game/yozgand/yozgand_real.tscn")
func _initialize()->void:run.call_deferred()
func run()->void:
 var area:=AREA.instantiate() as Node3D;root.add_child(area)
 var line:Node3D=area.corridor.get_node("RouteDistributionLine")
 var count:=0;var envelope_hits:=0
 for layer:Node3D in [area.route_context.landscape,area.route_context.country_verges]:
  for cell:Vector2i in layer.spots:
   for k in 2:
    var rows:Array=layer.spots[cell][k]
    if rows.is_empty():continue
    var data:Dictionary=layer._instance_payload(cell,k,rows)
    var offset:Vector2=layer._center(cell)
    for t:Transform3D in data.transforms:
     t.origin+=Vector3(offset.x,0.,offset.y)
     var bounds:AABB=(t*layer.near_mesh[k].get_aabb()).grow(.33)
     if intersects_wire(bounds,line):
      envelope_hits+=1;printerr("COUNTRY CABLE CLASH ",layer.name," ",t.origin," ",bounds)
     count+=1
 var stock_count:=0
 for bin:Dictionary in area.route_context.bins.values():
  for p:Vector2 in bin.trees:
   if area.route_context.landscape.replaces_stock(area.corridor.nearest(p).x):continue
   var seed:=posmod(roundi(p.x*79.+p.y*91.),31)
   var sz:=(.72+float(seed)*.018)*(6.4/10.1)
   var pose:=Transform3D(Basis(Vector3.UP,float(seed)*.45).scaled(Vector3(sz,sz*1.06,sz)),Vector3(p.x,area.corridor.base_height(p),p.y))
   var bound:AABB=(pose*area.route_context._tree_mesh.get_aabb()).grow(.33)
   if intersects_wire(bound,line):
    envelope_hits+=1;printerr("COUNTRY STOCK CABLE CLASH ",p)
   stock_count+=1
 print("COUNTRY_UTILITY_CLEARANCE stock_trees=",stock_count," authored_trees=",count," cable_intersections=",envelope_hits," spans=",line.spans.size())
 quit(0 if envelope_hits==0 and count==151 else 1)


func intersects_wire(bounds:AABB,line:Node3D)->bool:
 # Expanded for shader movement and conductor radii. Test sixteen
 # continuous catenary-chord segments, not just isolated samples.
 for span:Dictionary in line.spans:
  if not (AABB(span.a,Vector3.ZERO).expand(span.b).grow(2.).intersects(bounds)):continue
  var prev:Vector3=span.a
  for i in range(1,17):
   var u:=float(i)/16.
   var p:Vector3=span.a.lerp(span.b,u)-Vector3.UP*(4.*span.sag*u*(1.-u))
   if bounds.intersects_segment(prev,p)!=null:return true
   prev=p
 return false

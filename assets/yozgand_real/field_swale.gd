extends RefCounted
## Original game drainage, not surveyed waterways. Local metres (X east, Z south).
## Two lane gutters meet a shared field collector that dies in a low soil patch.
## Height follows the unchanged DEM and collision, never a straight graded ditch.
const WEST := [[34.85,-322.53],[33.,-332.],[34.,-345.],[34.,-357.]]
const EAST := [[121.93,-367.77],[108.,-366.],[95.,-363.],[80.,-361.],[64.,-358.],[52.,-357.],[42.,-357.],[34.,-357.]]
const COLLECTOR := [[34.,-357.],[32.,-367.],[32.,-375.],[30.,-380.],[28.,-385.],[28.,-390.]]
const LINES := [WEST,EAST,COLLECTOR]
const HALF_M := [0.29,0.32,0.52]

## This same street builder is used in regional streaming pages. Requiring
## both named, native entrance points prevents copies on unrelated local maps.
static func matches_roads(roads:Array)->bool:
 var west:=false;var east:=false
 for road:Variant in roads:
  if not road is Dictionary:continue
  var id:=str(road.get("id",""))
  if id!="osm:377633444:0" and id!="osm:377633440:0":continue
  var points:Array=road.get("points",[])
  if points.size()<2:continue
  var p:Array=points[0] if id=="osm:377633444:0" else points[-1]
  if p.size()!=2:continue
  var end:=Vector2(p[0],p[1])
  if id=="osm:377633444:0":west=west or end.distance_squared_to(Vector2(31.92,-322.01))<.0025
  else:east=east or end.distance_squared_to(Vector2(124.82,-368.51))<.0025
  if west and east:return true
 return false

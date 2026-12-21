extends SceneTree
## End-of-route virtual braking sensors must keep the actual street bearing,
## not the engine identity basis. Does not exercise traffic motion or an APK.
const Roads:=preload("res://game/yozgand/regional_traffic_route.gd")
func _initialize()->void:
 var failures:=0;var checks:=0
 for delta:Vector3 in [Vector3(1.4,.07,1.6),Vector3(-1.3,-.05,1.6)]:
  var track:=Roads.Track.new()
  for i in 8:track.append(Vector3(12.,2.,8.)+delta*i,6.)
  for station:float in [-46.,-1.09,-.02,0.,.1,track.limit_m*.5,track.limit_m-.01,track.limit_m,track.limit_m+1.09,track.limit_m+32.]:
   var x:Transform3D=track.pose(station)
   checks+=1
   if not (x.is_finite() and x.origin.distance_to(track.point(clampf(station,0.,track.limit_m)))<.001 and (-x.basis.z).dot(delta.normalized())>.999 and absf(x.basis.determinant()-1.)<.0001):failures+=1
 print("REGIONAL_TERMINAL_TANGENTS ",checks-failures,"/",checks);quit(1 if failures else 0)

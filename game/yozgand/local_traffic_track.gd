extends RefCounted
## Ground heights are sampled lazily only on nearby charts. Work per query is
## independent of the size of the map; released tracks retain no height cache.
var pts:=PackedVector2Array()
var dist:=PackedFloat32Array()
var limit_m:=0.
var seconds:=0.
var cruise:=4.
var loop:=false
var bounds:=Rect2()
var world:Node3D
var heights:Dictionary={}
func setup(owner:Node3D,row:Dictionary)->void:
 world=owner;loop=row.loop;cruise=4.8 if row.zone=="panj" else 4.05
 for pair:Array in row.points:
  var p:=Vector2(pair[0],pair[1])
  if not pts.is_empty():
   var d:=p.distance_to(pts[-1])
   if d<.025:continue
   limit_m+=d
  pts.append(p);dist.append(limit_m)
  bounds=Rect2(p,Vector2.ZERO) if pts.size()==1 else bounds.expand(p)
 seconds=limit_m/cruise
func _s(s:float)->float:return fposmod(s,limit_m) if loop else clampf(s,0.,limit_m)
func flat(s:float)->Vector2:
 var a:=_s(s);var i:=clampi(dist.bsearch(a)-1,0,pts.size()-2)
 return pts[i].lerp(pts[i+1],clampf((a-dist[i])/maxf(.001,dist[i+1]-dist[i]),0.,1.))
func _y(k:int)->float:
 if not heights.has(k):
  var p:=flat(minf(float(k)*4.,limit_m))
  # visit_floor_at includes the native graded Yozgand and streamed Panj ground.
  heights[k]=world.visit_floor_at(p.x,p.y)+.085
 return heights[k]
func point(s:float)->Vector3:
 var a:=_s(s);var p:=flat(a);var k:=floori(a/4.)
 var h:=lerpf(_y(k),_y(k+1),clampf((a-k*4.)/maxf(.001,minf(4.,limit_m-k*4.)),0.,1.))
 return Vector3(p.x,h,p.y)
func pose(s:float)->Transform3D:
 var a:=_s(s);var v:=point(a+1.04)-point(a-1.04)
 return Transform3D(Basis.looking_at(v.normalized(),Vector3.UP),point(a))
func cap(_s_m:float)->float:return cruise

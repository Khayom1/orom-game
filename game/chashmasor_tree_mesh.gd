extends RefCounted
## Civic same-source real geometry and the deliberately simple lower collision.
## Upper bark, branches, leaves and all shadow representations are visual only.
const ART=preload("res://assets/yozgand_real/anatomical_trees/civic_bank.gd")
const HEIGHT:=5.32

static func resources()->Dictionary:
 return ART.resources()

static func _trunk(t:float)->Vector3:
 return Vector3(.15*sin(4.5*t)+.14*t*t,HEIGHT*t,.05*cos(t*5.2)-.24*t*t)

# Preserve the authored lower axis and conservative radial core, no scaled
# collision body, invisible square, branched hull, foliage or root collider.
static func lower_bark_cylinder(pose:Transform3D)->Dictionary:
 var base:=_trunk(0.0);base.y=-.052
 var tip:=_trunk(1.60/HEIGHT)
 var a:=pose*base;var b:=pose*tip
 var axis:=b-a
 return {"transform":Transform3D(Basis(Quaternion(Vector3.UP,axis.normalized())),(a+b)*.5),
  "radius":.108*minf(pose.basis.x.length(),pose.basis.z.length()),"height":axis.length()}

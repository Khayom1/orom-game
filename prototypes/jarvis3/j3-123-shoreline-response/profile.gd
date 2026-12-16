extends RefCounted
## Local shore patch. Units are metres; high water is a separate static profile.
const X0 := -6.0
const X1 := 6.0
const Z0 := -7.0
const Z1 := 5.0
const N := 49
const GUARD_M := 0.065
const WET_BAND_M := 0.245
const SKIP_DEPTH_M := 0.14
const TICK_HZ := 60

static func contains(p: Vector2) -> bool:
 return p.is_finite() and p.x > X0+0.02 and p.x < X1-0.02 and p.y > Z0+0.02 and p.y < Z1-0.02

static func coast(x: float) -> float:
 # Matches exact b4b69a3:shaders/shore.gdshaderinc; no game.gd dependency.
 return 1.1 + sin(x*0.47)*0.58 + sin(x*1.12)*0.18 + sin(x*0.091)*0.82

static func bank(x: float, z: float) -> float:
 var d := z - coast(x)
 return clampf(d*0.119+minf(d+2.5,0.0)*0.074,-3.6,0.82) \
  + 0.017*sin(x*1.7+z*0.8) + 0.012*sin(x*0.67-z*1.65)

static func category(depth: float) -> String:
 if depth >= GUARD_M:
  return "water"
 if depth > -GUARD_M:
  return "guard"
 if depth >= -WET_BAND_M:
  return "wet"
 return "dry"

static func mesh() -> ArrayMesh:
 var verts := PackedVector3Array()
 var normals := PackedVector3Array()
 var indices := PackedInt32Array()
 for iz in N:
  var z := lerpf(Z0,Z1,float(iz)/(N-1))
  for ix in N:
   var x := lerpf(X0,X1,float(ix)/(N-1))
   verts.append(Vector3(x,bank(x,z),z))
   normals.append(Vector3(bank(x-0.02,z)-bank(x+0.02,z),0.04,
    bank(x,z-0.02)-bank(x,z+0.02)).normalized())
   if iz > 0 and ix > 0:
    var a := (iz-1)*N+ix-1
    indices.append_array([a,a+1,a+N+1,a,a+N+1,a+N])
 var arrays := []
 arrays.resize(Mesh.ARRAY_MAX)
 arrays[Mesh.ARRAY_VERTEX] = verts
 arrays[Mesh.ARRAY_NORMAL] = normals
 arrays[Mesh.ARRAY_INDEX] = indices
 var result := ArrayMesh.new()
 result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
 return result

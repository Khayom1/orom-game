extends RefCounted
## Local-space culling bounds for the native trace shaders. Never depend on
## the main camera; the phone camera independently tests the same batch.
const PAD := .016 # covers quantization at the map limits and coplanar quads

static func sole(tr: Transform3D, quad: AABB) -> AABB:
	return (tr * quad).grow(PAD)

static func dust_lifetime(local_start: Vector3, drift: Vector3, size: float) -> AABB:
	# The shader billboards a unit quad. Half of the diagonal covers its
	# four corners for EVERY camera basis, including orthographic cameras.
	var max_r := .75 * size
	var radius := .5 * Vector2(1.5 * max_r, max_r).length()
	var start := local_start + Vector3.UP * (.19 * size * .45)
	var finish := local_start + drift + Vector3.UP * (max_r * .45 + .22)
	# Both centre and size interpolate linearly over the entire lifetime.
	return AABB(start, Vector3.ZERO).expand(finish).grow(radius + PAD)

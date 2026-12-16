extends RefCounted
## Detached synthetic local metres: x east, z north, y up. No stock placement.

const HALF_LANE: float = 2.25
const HALF_SHOULDER: float = 3.0
const HALF_ROW: float = 4.1
const GRID_EDGE: float = 34.0
const Z_MIN: float = -38.4
const Z_MAX: float = 28.8
const GRID_Z: float = 0.8
const GRID_ROWS: int = 84
const SPLIT_ROW: int = 48 # z=0; overlapping exactly one row
const PAD_HALF := Vector2(3.85, 4.7)
const PAD_BLEND := 1.9
const PLOTS := [Vector2(-12.2, 5.6), Vector2(11.6, -8.0)]
const MIN_CLEARANCE_FROM_ROW: float = 2.0

const ROAD_COLOR := Color("#8c775a")
const SHOULDER_COLOR := Color("#b3a07b")
const VERGE_COLOR := Color("#8a7955")
const PAD_COLOR := Color("#ae966d")
const MEADOW_COLOR := Color("#777549")
const DRY_MEADOW_COLOR := Color("#8b7c50")
const ROCKY_COLOR := Color("#776b59")
const HIGH_COLOR := Color("#8d7c6c")


static func road_center(z: float) -> float:
	return 2.15*sin(z/18.0)+0.55*sin(z/9.0)


static func road_grade(z: float) -> float:
	return 0.041*z + 0.47*sin(z/21.0)


static func crossfall(d: float) -> float:
	return 0.019*minf(d, HALF_LANE) + 0.044*clampf(d-HALF_LANE, 0.0, HALF_SHOULDER-HALF_LANE)


static func forecourt_height(plot: Vector2) -> float:
	return road_grade(plot.y) + 0.24


static func _native_height(x: float, z: float) -> float:
	# Original stylized foothills, not sampled from a real settlement or map.
	# Avoid GLSL/Godot reversed-edge semantics: explicit forward smoothstep.
	var ridge := 1.0-smoothstep(-38.4,-16.0,z)
	var flank := smoothstep(17.0,32.0,absf(x))
	var hillside := flank * (3.25 + 1.55*sin(z/8.2 + x/12.0) + .78*cos(z/4.8-x/8.0))
	return .032*z + .028*x + .42*sin(x/5.4+z/10.5) + .25*cos(z/4.8-x/8.2) + hillside + ridge*(1.2+.95*flank+.8*cos(x/9.5))


static func spur_weight(x: float, z: float, plot: Vector2) -> float:
	var side := signf(plot.x)
	var d := side*(x-road_center(z))
	var end := side*(plot.x-road_center(plot.y))
	return (1.0-smoothstep(1.05,2.0,absf(z-plot.y))) * smoothstep(3.0,4.2,d) * (1.0-smoothstep(end-.4,end+1.0,d))


static func pad_weight(x: float, z: float, plot: Vector2) -> float:
	var along := 1.0-smoothstep(PAD_HALF.x,PAD_HALF.x+PAD_BLEND,absf(x-plot.x))
	var across := 1.0-smoothstep(PAD_HALF.y,PAD_HALF.y+PAD_BLEND,absf(z-plot.y))
	return along*across


static func height_at(x: float,z: float) -> float:
	var d := absf(x-road_center(z))
	var centre_y := road_grade(z)
	var shoulder_y := centre_y-crossfall(HALF_SHOULDER)
	if d <= HALF_SHOULDER:
		return centre_y-crossfall(d)
	# Widen grading beyond the shoulder, meeting ungraded terrain continuously.
	var natural := _native_height(x,z)
	var y := lerpf(shoulder_y-.035*maxf(0.0,d-HALF_SHOULDER),natural,smoothstep(HALF_ROW+.05,8.8,d))
	for plot: Vector2 in PLOTS:
		var side := signf(plot.x)
		var distance := side*(x-road_center(z))
		var end := side*(plot.x-road_center(plot.y))-PAD_HALF.x
		var incline := smoothstep(HALF_SHOULDER,end,distance)
		var path_height := lerpf(shoulder_y,forecourt_height(plot),incline)
		y=lerpf(y,path_height,spur_weight(x,z,plot))
		y=lerpf(y,forecourt_height(plot),pad_weight(x,z,plot))
	return y


static func material_color(x: float,z: float) -> Color:
	# One vertex-color terrain material per tile, zero imported textures.
	var d := absf(x-road_center(z))
	var patterned := 0.50 + .27*sin(x*.62 + z*.35) + .18*sin(x*1.91 - z*1.12)
	var muted := MEADOW_COLOR.lerp(DRY_MEADOW_COLOR,clampf(patterned,0.0,1.0))
	var stony := smoothstep(16.0,34.0,absf(x))*.60+(1.0-smoothstep(-38.4,-24.0,z))*.32
	muted=muted.lerp(ROCKY_COLOR.lerp(HIGH_COLOR,clampf(patterned,0.0,1.0)),clampf(stony,0.0,1.0))
	muted=muted.lerp(VERGE_COLOR, (1.0-smoothstep(HALF_ROW,6.2,d))*.90)
	muted=muted.lerp(SHOULDER_COLOR,1.0-smoothstep(2.7,3.5,d))
	muted=muted.lerp(ROAD_COLOR,1.0-smoothstep(2.02,2.54,d))
	for plot: Vector2 in PLOTS:
		muted=muted.lerp(PAD_COLOR,clampf(spur_weight(x,z,plot)*.84+pad_weight(x,z,plot)*.75,0.0,1.0))
	var light_mottle: float = .945 + .075*(.5 + .5*sin(x*1.62 + z*1.9))
	return Color(muted.r*light_mottle,muted.g*light_mottle,muted.b*light_mottle,1.0)


static func normal_at(x: float,z: float) -> Vector3:
	const E: float = .025
	return Vector3(height_at(x-E,z)-height_at(x+E,z),2.0*E,height_at(x,z-E)-height_at(x,z+E)).normalized()


static func offset_samples() -> PackedFloat32Array:
	# Exact shared breakpoints for both sides of lane/shoulder/ROW.
	var positive := PackedFloat32Array([0.0,.75,1.50,2.25,2.64,3.0,3.5,4.1,4.75,5.4,6.1,6.8,7.55,8.3,9.05,9.8,
		10.55,11.3,12.05,12.8,13.55,14.3,15.05,15.8,16.55,17.3,18.05,19.0,20.0,21.2,22.5,24.,25.5,27.,28.5,30.0,32.0,34.0])
	var all := PackedFloat32Array()
	for i: int in range(positive.size()-1,0,-1):
		all.append(-positive[i])
	all.append_array(positive)
	return all


static func tile_arrays(row_begin: int,row_end: int) -> Array:
	var offsets := offset_samples()
	var w := offsets.size()
	var vertices := PackedVector3Array()
	var norms := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	for k: int in range(row_begin,row_end+1):
		var z := Z_MIN + GRID_Z*k
		for e: float in offsets:
			var x := road_center(z)+e
			vertices.append(Vector3(x,height_at(x,z),z))
			norms.append(normal_at(x,z))
			colors.append(material_color(x,z))
	for k: int in range(row_end-row_begin):
		for j: int in range(w-1):
			var a := k*w+j
			indices.append_array(PackedInt32Array([a,a+1,a+w+1,a,a+w+1,a+w]))
	var data: Array=[]
	data.resize(Mesh.ARRAY_MAX)
	data[Mesh.ARRAY_VERTEX]=vertices
	data[Mesh.ARRAY_NORMAL]=norms
	data[Mesh.ARRAY_COLOR]=colors
	data[Mesh.ARRAY_INDEX]=indices
	return data

extends SceneTree
## Audit the exact local 2 m regular terrain grid (including a halo beyond
## the entire grade), not a proxy for all possible character routes.
## Supply --base=res://build/old_layout.gd (layout from source16).
const Rural=preload("res://game/rural_layout.gd")
const Stream=preload("res://game/world_stream.gd")
const Player=preload("res://game/player.gd")
const X_START:=-240
const X_END:=768
const Z_START:=1790
const Z_END:=2024
const STEP:=2
const WIDTH:=1+(X_END-X_START)/STEP
const ROWS:=1+(Z_END-Z_START)/STEP
const BASE_SHA256:="c88c6230f3f814ed9686c1d4e5a3cb6fcafafca7fd3cdd48da7a79b79c93f513"

func _initialize()->void:_run.call_deferred()

func slopes(heights:PackedFloat32Array,i:int)->Vector2:
	# Both regular triangles in WorldStream join the +X and +Z corners.
	var b:=heights[i+1]
	var c:=heights[i+WIDTH]
	var a:=heights[i]
	var d:=heights[i+WIDTH+1]
	return Vector2(Vector2(b-a,c-a).length(),Vector2(b-d,c-d).length())/STEP

func _run()->void:
	var path:="res://build/old_layout.gd"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--base="):path=arg.trim_prefix("--base=")
	if FileAccess.get_sha256(path)!=BASE_SHA256:
		push_error("Expected the exact source16 rural_layout.gd in "+path)
		quit(2)
		return
	var layout:=load(path) as Script
	var original:=Callable(layout,"height")
	var player:=Player.new()
	root.add_child(player)
	var limit:=tan(player.floor_max_angle)
	player.free()
	var before:=PackedFloat32Array()
	var after:=PackedFloat32Array()
	var outside_changes:=0
	for z in range(Z_START,Z_END+1,STEP):
		for x in range(X_START,X_END+1,STEP):
			var a:float=original.call(x,z)
			var b:=Rural.height(x,z)
			before.append(a)
			after.append(b)
			if a!=b and (not Rural.RIDGE_BOUNDS.has_point(Vector2(x,z)) or z<=Rural.RIDGE_ENTRY_Z or Rural.stream_sample(x,z).x<=5.0):
				outside_changes+=1
	var lost:=0
	var recovered:=0
	var faces:=0
	for row in ROWS-1:
		for col in WIDTH-1:
			var i:=row*WIDTH+col
			var old:=slopes(before,i)
			var now:=slopes(after,i)
			for triangle in 2:
				faces+=1
				if old[triangle]<=limit and now[triangle]>limit:lost+=1
				if old[triangle]>limit and now[triangle]<=limit:recovered+=1
	var passed:=lost==0 and outside_changes==0 and faces==117936 and Stream.GRID_STEPS[0]==STEP \
		and is_equal_approx(limit,tan(deg_to_rad(48.0))) and after.size()==WIDTH*ROWS
	print("OROM_RIDGE_GRADE ",JSON.stringify({"triangles":faces,"newly_over_limit":lost,
		"newly_under_limit":recovered,"outside_changes":outside_changes,
		"layout_sha256":FileAccess.get_sha256("res://game/rural_layout.gd"),"passed":passed}))
	quit(0 if passed else 1)

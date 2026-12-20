extends "res://qa/west_traversal_test.gd"
## Both real Akbar Sharifi branches joined through the existing modeled housing
## lane; one eye/vehicle setup, then uninterrupted movement. --reverse swaps ends.
const QUARTER=preload("res://game/yozgand/panj-quarter.json")
func make_path(_outer:bool)->void:
 var ways:Dictionary={}
 for r in QUARTER.data.roads:ways[r.id]=r.points
 # The artwork coverage boundary is 18 m past each matching source cut.
 var left:Array=ways["panj-quarter:377332205:0"];var right:Array=ways["panj-quarter:377332205:1"]
 var spans:Array=QUARTER.data.game_access
 var a:Array=spans[0].points;var b:Array=spans[1].points
 var seq:Array=[]
 # The west span is very short: its first three source vertices are beyond
 # the 18 m ramp. Do not backtrack over the portion already covered by it.
 for p in left:
  if as3(p).distance_to(as3(left[-1]))>=18.05:seq.append(p)
 for j in range(a.size()-1,-1,-1):seq.append(a[j])
 # Keep the old 2.70 m footway separate: use the new 5 m road at station 92.5.
 for p in b:seq.append(p)
 for p in right:
  if as3(p).distance_to(as3(right[0]))>=18.05:seq.append(p)
 if "--reverse" in OS.get_cmdline_user_args():seq.reverse()
 curve.bake_interval=.4;append_span(seq,0,seq.size()-1)
func stage(car_mode:bool)->void:
 await super.stage(car_mode)
 var q:Node3D=world.panj_quarter
 for i in 1200:
  if is_instance_valid(q.access):break
  await process_frame
 check(is_instance_valid(q.access),"native quarter active (civic buildings stream independently at 290 m)")

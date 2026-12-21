extends SceneTree
## Rows with the actual IDs but translated coordinates are NOT this district.
const S=preload("res://assets/yozgand_real/streets.gd")
const A=preload("res://assets/yozgand_real/field_swale.gd")
const MAP=preload("res://game/yozgand/yozgand.json")
func _initialize()->void:run.call_deferred()
func run()->void:
 var rows:Array=MAP.data.roads.duplicate(true)
 var far:=rows.duplicate(true)
 for r in far:
  for p in r.points:p[0]+=3000
 var samples:=[[],[rows[6]],far,rows]
 var counts:=[]
 for i in samples.size():
  var builder:S=S.new();var report:Dictionary=builder.build(samples[i],[],Callable())
  counts.append(report.get("field_swale_m",-1.));builder.free()
 var ok:bool=counts[0]==0 and counts[1]==0 and counts[2]==0 and counts[3]>157. and counts[3]<158.
 print("REGIONAL_DRAIN_SCOPE ",JSON.stringify({"lengths":counts,"success":ok}))
 quit(0 if ok else 1)

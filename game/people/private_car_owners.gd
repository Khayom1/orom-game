extends RefCounted
## Exact residents, not placeholder drivers or extra player-controlled cars.
## Finite household shopping journeys; each owner has ONE physical car identity
## across both directions. Distances index surveyed directed local road lanes.
const OWNERS:={
 "navruz":{"village":"yozgand","address":121,"model":"opel_astra_g","tint":"969f9c","rig":0,"start":708,"home_out":238.0,"home_in":716.0,"serial":0},
 "p040_n02":{"village":"yozgand","address":140,"model":"toyota_corolla_s_2012","tint":"9b8d81","rig":0,"start":885,"home_out":120.0,"home_in":835.0,"serial":1}
}
const BASE:=1800000
const SHOP_OUT:=453.
const SHOP_IN:=502.
const PAUSE:=30. # Minutes of game time for a short shopping visit.
const FACADE:=preload("res://game/people/private_home_cars.json")
const MODEL_CATALOG:=preload("res://assets/traffic_fleet/roster.json")
static var _batches:Dictionary={}
static func owns_car(id:String)->bool:return OWNERS.has(id) or FACADE.data.has(id)
static func owner_records()->Dictionary:
 var all:=OWNERS.duplicate(true);all.merge(FACADE.data,true);return all
static func _new_legs(index:int)->Array:
 if _batches.is_empty():
  for id:String in FACADE.data:
   var p:Dictionary=FACADE.data[id]
   var zone:="panj" if p.village=="panj" else "village"
   for side in 2:
    var slot:=posmod((int(p.serial)-2)*2+side,26)
    if not _batches.has(slot):_batches[slot]=[]
    _batches[slot].append({"id":BASE+int(p.serial)*2+side,"owner":id,"departure":float(p.back if side==1 else p.start),"returning":side==1,"zone":zone,"roads":[p.road],"loop":false,"points":p.into if side==1 else p.out})
 return _batches.get(index,[])
static func entries(index:int,source:Dictionary)->Array:
 var out:Array=_new_legs(index).duplicate()
 if index not in [3,12]:return out
 for id:String in OWNERS:
  var o:Dictionary=OWNERS[id]
  var returning:=index==3
  var begin:float=SHOP_IN if returning else o.home_out
  var end:float=o.home_in if returning else SHOP_OUT
  var points:Array=[];var at:=0.
  for k in range(1,source.points.size()):
   var av:Array=source.points[k-1];var bv:Array=source.points[k]
   var a:=Vector2(av[0],av[1]);var b:=Vector2(bv[0],bv[1]);var length:=a.distance_to(b)
   if length<.025:continue
   if at+length>begin and at<end:
    if points.is_empty():
     var first:=a.lerp(b,clampf((begin-at)/length,0.,1.));points.append([first.x,first.y])
    var last:=a.lerp(b,clampf((end-at)/length,0.,1.));points.append([last.x,last.y])
   at+=length
   if at>=end:break
  if points.size()<2:continue
  var dep:float=float(o.start)+((SHOP_OUT-float(o.home_out))/4.05+PAUSE if returning else 0.)
  out.append({"id":BASE+int(o.serial)*2+int(returning),"owner":id,"departure":dep,"returning":returning,"zone":source.zone,"loop":false,"roads":source.roads,"points":points})
 return out
static func appearance(id:String,base:Dictionary)->Dictionary:
 var o:Dictionary=OWNERS[id] if OWNERS.has(id) else FACADE.data[id];var spec:=base.duplicate()
 spec.erase("traffic_profile");spec.model=o.model;spec.tint=o.tint
 for profile:Dictionary in MODEL_CATALOG.data.models:
  if String(profile.model)==String(o.model):spec.traffic_profile=profile;break
 spec.role=&"regional_civilian";spec.label="";spec.driver_model=int(o.get("rig",0));spec.driver_id=id
 return spec
static func scheduled_duty(id:String,stamp:int)->Dictionary:
 if FACADE.data.has(id):
  var p:Dictionary=FACADE.data[id];var minute:=fposmod(float(stamp),1440.)
  if minute<p.start or minute>=p.finish:return {}
  if minute>=p.arrival and minute<p.back:return {"site":p.destination,"activity":"indoors","lane":0}
  return {"site":"","activity":"journey","lane":0}
 if not OWNERS.has(id):return {}
 var o:Dictionary=OWNERS[id];var m:=fposmod(float(stamp),1440.)
 var arrival:=float(o.start)+(SHOP_OUT-float(o.home_out))/4.05
 var returning:=arrival+PAUSE;var home:=returning+(float(o.home_in)-SHOP_IN)/4.05
 if m<float(o.start) or m>=home:return {}
 if m>=arrival and m<returning:return {"site":"y_shop","activity":"errand","lane":int(o.serial)}
 return {"site":"","activity":"journey","lane":int(o.serial)}

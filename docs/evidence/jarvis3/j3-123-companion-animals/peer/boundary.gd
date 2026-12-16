extends SceneTree
const Rig:=preload("res://companion.gd")

func _initialize()->void:
 call_deferred("go")

func go()->void:
 var failures:Array[String]=[]
 var rows:Array[Dictionary]=[]
 for test:Dictionary in [
  {"case":"valid dog", "kind":"dog","id":"fixture:valid-dog_7","lod":1,"ok":true},
  {"case":"path ID","kind":"dog","id":"fixture:unsafe/../label","lod":0,"ok":false},
  {"case":"newline ID","kind":"cat","id":"fixture:unsafe\nlabel","lod":0,"ok":false},
  {"case":"non-ASCII ID","kind":"cat","id":"fixture:овоз","lod":0,"ok":false},
  {"case":"empty ID tail","kind":"dog","id":"fixture:","lod":0,"ok":false},
  {"case":"oversized ID","kind":"dog","id":"fixture:"+"q".repeat(90),"lod":0,"ok":false},
  {"case":"negative starting tier","kind":"cat","id":"fixture:bad-start","lod":-1,"ok":false},
  {"case":"overflow starting tier","kind":"dog","id":"fixture:bad-start","lod":7,"ok":false},
  {"case":"unknown species","kind":"zebra","id":"fixture:bad-species","lod":0,"ok":false}]:
  var actor:=Rig.new()
  actor.species=test.kind
  actor.fixture_id=test.id
  actor.starting_lod=test.lod
  root.add_child(actor)
  var meta:Dictionary=actor.inventory()
  var view:=actor.get_node_or_null("OneSurface") as MeshInstance3D
  var ready:bool=meta.get("ready",false)
  var result:={"case":test.case,"ready":ready,"children":actor.get_child_count(),
    "has_active_mesh":view!=null and view.mesh!=null}
  rows.append(result)
  if test.ok:
   if not ready or not result.has_active_mesh or meta.lod!=test.lod:
    failures.append(test.case)
  elif ready or actor.get_child_count()!=0 or result.has_active_mesh:
   failures.append(test.case)
  actor.free()
 print("PEER_BOUNDARY "+JSON.stringify({"results":rows,"failures":failures}))
 quit(0 if failures.is_empty() else 2)

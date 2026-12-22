extends Node3D
## Test-only exterior damage stand. No interior/engine mesh or asset ownership.
const ZONES := ["front","side","rear","underbody"]
const COLORS := {"clean":Color(0.31,0.55,0.58),
 "light":Color(0.46,0.48,0.42),"moderate":Color(0.54,0.36,0.27),"severe":Color(0.35,0.19,0.16)}
var body: MeshInstance3D
var panels := {}
var painted := ""
var active_zone := "none"
var body_material: StandardMaterial3D

func _ready() -> void:
 body = MeshInstance3D.new()
 body.name = "ToyExterior"
 var chassis := BoxMesh.new()
 chassis.size = Vector3(1.6,0.55,2.5)
 body.mesh = chassis
 body.position.y = 0.50
 body_material = StandardMaterial3D.new()
 body_material.albedo_color = COLORS.clean
 body_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
 body.material_override = body_material
 add_child(body)
 var damage := StandardMaterial3D.new()
 damage.albedo_color = Color(0.20,0.104,0.076)
 damage.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
 for i in ZONES.size():
  var zone: String = ZONES[i]
  var p := MeshInstance3D.new()
  var mesh := BoxMesh.new()
  p.name = "ToyDamage_" + zone.capitalize()
  mesh.size = Vector3(0.62,0.16,0.025) if i in [0,2] else Vector3(0.025,0.22,0.60)
  p.mesh = mesh
  p.material_override = damage
  p.position = [Vector3(0,0.54,-1.27),Vector3(0.815,0.59,0),Vector3(0,0.53,1.27),Vector3(0.81,0.243,0)][i]
  p.visible = false
  add_child(p)
  panels[zone] = p

func apply_view(view: Dictionary) -> bool:
 var variant: Variant = view.get("visible_damage")
 var zone: Variant = view.get("damage_zone")
 if body==null or typeof(variant)!=TYPE_STRING or not COLORS.has(variant)    or typeof(zone)!=TYPE_STRING or (zone!="none" and zone not in ZONES):
  return false
 painted = variant
 active_zone = zone if variant!="clean" else "none"
 body_material.albedo_color = COLORS[variant]
 for key in ZONES:
  panels[key].visible = key==active_zone
 return true

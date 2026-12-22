extends Node3D
## Local-only visual. Caller owns equipment, gestures, ammo, input & interactions.
## Mesh is a closed illustration; only the separate, solid arcade refill token moves.
signal draw_finished
signal holster_finished
signal reload_finished
const BODY = preload("res://game/yozgand/props/compact_body.res")
const TOKEN = preload("res://game/yozgand/props/compact_token.res")
const SPARK = preload("res://game/yozgand/props/compact_spark.res")
const SHOT = preload("res://game/yozgand/props/compact_shot.res")
const SWAP = preload("res://game/yozgand/props/compact_swap.res")
const SEAT = preload("res://game/yozgand/props/compact_seat.res")
const FABRIC = preload("res://game/yozgand/props/compact_fabric.res")
const EMPTY = preload("res://game/yozgand/props/compact_empty.res")
const DRAW_TIME := .36
const HOLSTER_TIME := .24
const MAG_HOME := Vector3(0,-3.74,2.51)
const REST := Vector3(.202,-.157,-.438)
const FOCUS := Vector3(.102,-.102,-.47)
const GRIP := Vector3(0.,-3.55,2.0)
enum {STILL, DRAWING, LOWERING, SWAPPING}
var _mode := STILL
var _draw := 0.0
var _reload := 0.0
var _duration := 1.10
var _kick := 0.0
var _flash := 0.0
var _focus := 0.0
var _want_focus := 0.0
var _pivot:Node3D
var _token:MeshInstance3D
var _spark:MeshInstance3D
var _audio:AudioStreamPlayer
var _foley:AudioStreamPlayer

func _ready()->void:
	visible=false
	_pivot=Node3D.new();_pivot.name="Illustration";add_child(_pivot)
	var body:=_part("Shell",BODY)
	_pivot.add_child(body)
	_token=_part("RefillToken",TOKEN);_pivot.add_child(_token)
	_spark=_part("Flash",SPARK);_spark.visible=false;_spark.position=Vector3(0,1.68,-11.82);_pivot.add_child(_spark)
	_audio=AudioStreamPlayer.new();_audio.name="Impulse";add_child(_audio)
	_foley=AudioStreamPlayer.new();_foley.name="ClothAndClicks";add_child(_foley)
	_pose();set_process(false)

func _part(label:String,geo:Mesh)->MeshInstance3D:
	var node:=MeshInstance3D.new();node.name=label;node.mesh=geo
	node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.gi_mode=GeometryInstance3D.GI_MODE_DISABLED
	return node

func draw_prop()->void:
	if _mode==DRAWING or (_mode==STILL and _draw>=1.):return
	_mode=DRAWING;_reload=0.;visible=true;set_process(true)
	_sound(_foley,FABRIC,-7.);_pose()

func holster_prop()->void:
	if _mode==LOWERING or (_draw<=0. and _mode==STILL):return
	_mode=LOWERING;_reload=0.;_want_focus=0.;_kick=0.;_flash=0.
	_sound(_foley,FABRIC,-9.);set_process(true);_pose()

func reset_hidden()->void:
	_mode=STILL;_draw=0.;_reload=0.;_kick=0.;_flash=0.;_want_focus=0.;_focus=0.
	if is_instance_valid(_audio):_audio.stop();_foley.stop()
	visible=false;set_process(false);_pose()

func set_aimed(active:bool)->void:
	_want_focus=1. if active and _mode==STILL and _draw>=1. else 0.
	if _draw>0.:set_process(true)

func play_shot()->void:
	if not visible or _draw<1. or _mode!=STILL:return
	_kick=.135;_flash=.048;set_process(true)
	_sound(_audio,SHOT,-5.0);_pose()

func play_empty()->void:
	if visible and _mode==STILL and _draw>=1.:_sound(_foley,EMPTY,-7.)

func play_reload(duration:float=1.10)->void:
	if not visible or _draw<1. or _mode!=STILL:return
	_mode=SWAPPING;_reload=0.;_want_focus=0.;_duration=maxf(.10,duration)
	_sound(_foley,FABRIC,-9.);set_process(true);_pose()

func hand_contact_world()->Vector3:
	if not is_instance_valid(_pivot):return global_position
	return _pivot.to_global(GRIP)

func wrist_attachment_world()->Transform3D:
	if not is_instance_valid(_pivot):return Transform3D(Basis.IDENTITY,Vector3.INF)
	var axes:=_pivot.global_basis.orthonormalized()
	# Match the posed avatar palm to the closed illustration's hold point.
	# A local art frame, distinct from the prop origin and camera transform.
	return Transform3D(Basis(-axes.z,-axes.x,axes.y),_pivot.to_global(GRIP+Vector3(2.55,-.2,2.55)))

func _sound(player:AudioStreamPlayer,clip:AudioStream,db:float)->void:
	if not is_instance_valid(player):return
	player.stream=clip;player.volume_db=db;player.play()

func _process(dt:float)->void:
	var cue:=-1
	match _mode:
		DRAWING:
			_draw=minf(1.,_draw+dt/DRAW_TIME)
			if _draw>=1.:_mode=STILL;cue=DRAWING
		LOWERING:
			_draw=maxf(0.,_draw-dt/HOLSTER_TIME)
			if _draw<=0.:_mode=STILL;visible=false;cue=LOWERING
		SWAPPING:
			var old:=_reload
			_reload=minf(1.,_reload+dt/_duration)
			if old<.18 and _reload>=.18:_sound(_foley,SWAP,-6.)
			if old<.72 and _reload>=.72:_sound(_foley,SEAT,-5.)
			if _reload>=1.:_mode=STILL;_reload=0.;cue=SWAPPING
	_kick=maxf(0.,_kick-dt);_flash=maxf(0.,_flash-dt)
	_focus=move_toward(_focus,_want_focus,dt*6.)
	_pose()
	if _mode==STILL and _kick<=0. and _flash<=0. and is_equal_approx(_focus,_want_focus):set_process(false)
	match cue:
		DRAWING:draw_finished.emit()
		LOWERING:holster_finished.emit()
		SWAPPING:reload_finished.emit()

func _pose()->void:
	if not is_instance_valid(_pivot):return
	var d:=smoothstep(0.,1.,_draw)
	var swap:=sin(PI*_reload) if _mode==SWAPPING else 0.
	var kick:=smoothstep(0.,1.,_kick/.135)
	_pivot.position=REST.lerp(FOCUS,smoothstep(0.,1.,_focus))+Vector3(.10,-.36,.11)*(1.-d)+Vector3(-.062,.115,-.014)*swap+Vector3(0,.008,.026)*kick
	_pivot.scale=Vector3.ONE*.0164
	_pivot.rotation=Vector3(deg_to_rad(-48.*(1.-d)+8.*swap+6.*kick+2.),deg_to_rad(11.*(1.-_focus)+3.*_focus+24.*swap),deg_to_rad(26.*(1.-d)-31.*swap-3.*(1.-_focus)))
	var travel:=smoothstep(.13,.40,_reload)*(1.-smoothstep(.44,.76,_reload)) if _mode==SWAPPING else 0.
	_token.position=MAG_HOME+Vector3(-2.80,-5.20,.64)*travel
	_token.rotation.z=deg_to_rad(-14.)*travel
	_spark.visible=_flash>0. and _draw>=1.

extends SceneTree
## Uses the actual six shipped near/far residents' animation players to
## reproduce a walk-stop-walk restart from a skipped single physics contact.
const Actor=preload("res://game/people/district_actor.gd")
var checks:=0
var failed:=0
func check(v:bool,s:String)->void:
	checks+=1
	if not v:failed+=1;push_error(s)
func _initialize()->void:_go.call_deferred()
func _go()->void:
	var baseline:bool="--baseline" in OS.get_cmdline_user_args()
	var records:={}
	for art:String in ["F01M01","F01M02","F01M03","F01M04","F02M03","F02M04"]:
		for lod:int in [0,1]:
			var pack:=load("res://game/people/rigs/"+art+"_LOD"+str(lod)+".scn") as PackedScene
			if not pack:push_error("Missing original resident "+art);quit(2);return
			var actor:=Actor.new();actor.person={"art":art};root.add_child(actor);actor.set_physics_process(false);actor.set_process(false)
			actor.body_art=pack.instantiate();actor.add_child(actor.body_art)
			actor.anim=actor.body_art.find_children("*","AnimationPlayer",true,false)[0]
			actor.anim.callback_mode_process=AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
			actor._play(1.18,1./60.);actor._sample(1./30.);actor._flush_samples()
			var changes:=0;var prior:=actor.current_clip
			for tick:int in 80:
				var pace:=0. if tick%6==0 else 1.18
				actor._play(pace,1./60.);actor._sample(1./60.);actor._flush_samples()
				if prior!=actor.current_clip:changes+=1
				prior=actor.current_clip
			check(changes==0,"transient samples must not restart resident stride "+art)
			var until_idle:=0
			while actor.current_clip!="idle" and until_idle<25:
				actor._play(0.,1./60.);actor._sample(1./60.);actor._flush_samples();until_idle+=1
			check(actor.current_clip=="idle" and until_idle<=7,"genuine obstruction settles instead of marching "+art)
			records[art+"-"+str(lod)]=[changes,until_idle]
			actor.free()
	print("RESIDENT_CONTINUITY ",checks-failed,"/",checks," state_changes_and_stop_frames=",records)
	quit(0 if baseline or failed==0 else 1)

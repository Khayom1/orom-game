extends SceneTree
const Session=preload("res://lan_session.gd")

func _initialize() -> void:
 call_deferred("_run")

func _run() -> void:
 var args:=OS.get_cmdline_user_args()
 if args.size()!=2 or args[0] not in ["host","client"] or not args[1].is_valid_int():
  quit(4)
  return
 var port:=args[1].to_int()
 if port<1024 or port>65535:
  quit(4)
  return
 var conf: Variant=JSON.parse_string(FileAccess.get_file_as_string("res://verification-config.json"))
 if not conf is Dictionary:
  quit(4)
  return
 var n:=Session.new()
 n.name="VerificationFleetWire"
 root.add_child(n)
 n.prepare(self,args[0],port,conf)

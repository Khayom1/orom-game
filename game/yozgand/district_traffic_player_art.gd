extends RefCounted
## Shared instantiation of original traffic PackedScenes for an explicitly
## calibrated Solo chassis. Never use a moving NPC instance as a player car.
const WHEELS := ["WheelFL","WheelFR","WheelRL","WheelRR"]

static func populate(parts:Dictionary,target:Array,is_far:bool,near_path:String,far_path:String,mid_z:float)->bool:
	var packed:=load(far_path if is_far else near_path) as PackedScene
	if packed==null:return false
	var shell:=packed.instantiate() as Node3D
	if shell==null:return false
	var parent:Node3D=parts.root
	parent.add_child(shell)
	shell.position.z=-mid_z
	var pivots:Array[Node3D]=[]
	var has_pivots:=is_instance_valid(shell.find_child(WHEELS[0],true,false))
	if not is_far or has_pivots:
		for id:String in WHEELS:
			var w:=shell.find_child(id,true,false) as Node3D
			if w==null:
				shell.free();return false
			pivots.append(w)
		for i in 4:
			var w:Node3D=pivots[i]
			var transform:=w.transform
			var n:=w.get_parent_node_3d()
			while is_instance_valid(n) and n!=parent.get_parent_node_3d():
				transform=n.transform*transform
				n=n.get_parent_node_3d()
			if transform.origin.distance_to(parts.hub_rest[i])>.02:
				push_warning("Traffic source wheel "+str(i)+" registration mismatch "+str(transform.origin)+" vs "+str(parts.hub_rest[i]))
				shell.free();return false
	target.append(shell)
	# Some far scenes have baked wheels. Near wheels must always follow the solver.
	for i in pivots.size():
		var w:Node3D=pivots[i]
		var orient:=w.basis
		w.get_parent().remove_child(w)
		# Runtime reparenting must not retain the original PackedScene owner.
		w.owner=null
		for child:Node in w.find_children("*","Node",true,false):child.owner=null
		if is_far:w.name=String(w.name)+"Far"
		var roll:Node3D=parts.rolls[i]
		roll.add_child(w);w.transform=Transform3D(orient,Vector3.ZERO)
		target.append(w)
	return true

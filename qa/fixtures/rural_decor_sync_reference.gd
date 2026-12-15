extends "res://game/rural_world.gd"
## Retained synchronous937 builder, QA only; samples current geography.

func _build_decor(key: Vector2i) -> void:
	var node:=Node3D.new();node.name="RuralPlanting_%s_%s"%[key.x,key.y]
	node.position=Vector3((key.x+.5)*DECOR_SIZE,0,(key.y+.5)*DECOR_SIZE);add_child(node);_decor[key]=node
	var rng:=RandomNumberGenerator.new();rng.seed=abs(key.x*73856093+key.y*19349663)+17031
	var trees: Array[Transform3D]=[]
	var blades: Array[Transform3D]=[]
	var body:=StaticBody3D.new();body.collision_layer=1;node.add_child(body)
	for i in 18:
		var x:=node.position.x+rng.randf_range(-31,31)
		var z:=node.position.z+rng.randf_range(-31,31)
		var at:=Vector3(x,Rural.height(x,z),z)
		var biome:=Rural.biome(x,z)
		if not _clear_plot(at): continue
		if biome==&"meadow" and i>3: continue
		if biome==&"mountain" and i>1: continue
		if biome==&"pasture" and i>4: continue
		var scale_y:=rng.randf_range(.65,1.10)
		var width:=rng.randf_range(.55,.90)
		if biome==&"riparian": scale_y*=1.22;width*=.62
		var basis:=Basis(Vector3.UP,rng.randf_range(-PI,PI)).scaled(Vector3(width,scale_y,width))
		trees.append(Transform3D(basis,at-node.position))
		Model.collider(body,at-node.position+Vector3.UP*1.5,Vector3(.30,3.0,.30))
	for i in 360:
		var x:=node.position.x+rng.randf_range(-31,31)
		var z:=node.position.z+rng.randf_range(-31,31)
		var at:=Vector3(x,Rural.height(x,z)-.015,z)
		if not _clear_plot(at,false): continue
		var size:=rng.randf_range(.8,2.4)
		blades.append(Transform3D(Basis(Vector3.UP,rng.randf_range(-PI,PI)).scaled(Vector3(size,size,size)),at-node.position))
	_tree_instances(node,trees)
	_instances(node,_grass_mesh,_grass,blades,48,"Groundcover")
	_decor_created+=1


extends RefCounted
## Physical dashboard gauges fitted against measured source fascia/near
## instrument surfaces. Only one near-instance material per panel. The
## original interior, wheels, mirrors and glass stay intact. Game-calibrated
## scale limits are not advertised as exact factory clusters.
const GAUGE_SHADER:=preload("res://game/yozgand/district_live_instruments.gdshader")
const NORMAL:=Vector3(0.,.1685,.9857)
const COROLLA_NEEDLE_CENTERS:=[Vector3(-.4295,.9405,-.531),Vector3(-.2939,.9405,-.531)]
const PANELS:Dictionary={
	"daewoo_nexia":{"max":220.,"faces":[[Vector3(-.409,.84,-.559),Vector2(.175,.034),-.337,0.]]},
	"vaz_2107":{"max":180.,"faces":[[Vector3(-.35,.995,-.720),Vector2(.175,.034),.12,0.]]},
	"lada_niva_4x4":{"max":160.,"faces":[[Vector3(-.356,1.058,-.418),Vector2(.177,.039),0.,0.]]},
	"mercedes_c_class_w202":{"max":240.,"faces":[[Vector3(-.375,.759,-.535),Vector2(.232,.080),0.,0.]]},
	"mercedes_sprinter":{"max":180.,"faces":[[Vector3(-.45,1.32,-1.469),Vector2(.23,.055),0.,0.]]},
	"uaz_452":{"max":140.,"faces":[[Vector3(-.469,1.276,-1.532),Vector2(.270,.070),0.,0.],[Vector3(-.203,1.277,-1.528),Vector2(.061,.061),0.,3.]]},
	"izh_2715":{"max":160.,"faces":[[Vector3(-.359,.932,-.467),Vector2(.103,.103),0.,1.],[Vector3(-.195,.932,-.467),Vector2(.103,.103),0.,2.]]},
	"porsche_911_gt3_rs":{"max":320.,"faces":[[Vector3(-.355,.829,-.228),Vector2(.145,.145),0.,2.],[Vector3(-.492,.829,-.227),Vector2(.118,.118),0.,1.],[Vector3(-.218,.829,-.228),Vector2(.113,.113),0.,3.]]},
}
static func _corolla_split(mesh:Mesh)->Dictionary:
	# Actual 8 triangles per needle, indices validated against the two
	# source clusters. Keep every other source red surface triangle intact.
	if not mesh is ArrayMesh:return {}
	var replacement:=ArrayMesh.new();var needles:Array[ArrayMesh]=[]
	for i in mesh.get_surface_count():
		var a:Array=mesh.surface_get_arrays(i)
		var mat:=mesh.surface_get_material(i)
		if mat!=null and mat.resource_name=="Cabin · red":
			var v:PackedVector3Array=a[Mesh.ARRAY_VERTEX];var ids:PackedInt32Array=a[Mesh.ARRAY_INDEX]
			var rest:=PackedInt32Array();var left:=PackedInt32Array();var right:=PackedInt32Array()
			for j in range(0,ids.size()-2,3):
				var point:Vector3=(v[ids[j]]+v[ids[j+1]]+v[ids[j+2]])/3.
				var is_needle:=point.x>-.52 and point.x<-.22 and point.y>.86 and point.y<1.02 and point.z>-.55 and point.z<-.49
				var target:int=0 if not is_needle else (1 if point.x<-.36 else 2)
				for k in 3:
					if target==1:left.append(ids[j+k])
					elif target==2:right.append(ids[j+k])
					else:rest.append(ids[j+k])
			if left.size()!=24 or right.size()!=24:return {}
			for keys:PackedInt32Array in [left,right]:
				var data:=a.duplicate();data[Mesh.ARRAY_INDEX]=keys
				var needle:=ArrayMesh.new();needle.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data)
				needle.surface_set_material(0,mat);needles.append(needle)
			a[Mesh.ARRAY_INDEX]=rest
		replacement.add_surface_from_arrays(mesh.surface_get_primitive_type(i),a)
		replacement.surface_set_material(i,mat)
		var name_:String=mesh.surface_get_name(i)
		if not name_.is_empty():replacement.surface_set_name(i,name_)
	if needles.size()!=2:return {}
	return {"mesh":replacement,"needles":needles}

## Run on original verified glTF before the constant-colour surface batching.
## Both real needles are separated once and packed with their parent cabin,
## preserving all remaining source triangles and the original material.
static func prepare_corolla(root:Node3D)->bool:
	var cabin:=root.find_child("CorollaCabin",true,false) as MeshInstance3D
	if cabin==null or cabin.mesh==null:return false
	var geometry:=_corolla_split(cabin.mesh)
	if geometry.is_empty():return false
	cabin.mesh=geometry.mesh
	for i in 2:
		var pivot:=Node3D.new();pivot.name="LiveGaugeNeedle"+str(i);pivot.position=COROLLA_NEEDLE_CENTERS[i]
		cabin.add_child(pivot);pivot.owner=root
		var needle:=MeshInstance3D.new();needle.name="SourceNeedle";needle.mesh=geometry.needles[i];needle.position=-COROLLA_NEEDLE_CENTERS[i];needle.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		pivot.add_child(needle);needle.owner=root
	return true

static func bind(parts:Dictionary,shell:Node3D,cache:Dictionary)->void:
	var model:String=parts.model
	if model=="toyota_corolla_s_2012":
		var pivots:Array[Node3D]=[]
		for i in 2:
			var pivot:=shell.find_child("LiveGaugeNeedle"+str(i),true,false) as Node3D
			if pivot==null or pivot.get_child_count()!=1:return
			var needle:=pivot.get_child(0) as MeshInstance3D
			if needle==null or needle.mesh==null:return
			var material:=needle.mesh.surface_get_material(0).duplicate() as BaseMaterial3D
			needle.set_surface_override_material(0,material);pivots.append(pivot)
		parts["corolla_needles"]=pivots
		return
	if not PANELS.has(model):return
	var p:Dictionary=PANELS[model]
	var panels:Array[MeshInstance3D]=[]
	for i in p.faces.size():
		var face:Array=p.faces[i]
		var key:="%s:panel:%s"%[model,i]
		if not cache.has(key):
			var quad:=QuadMesh.new();quad.size=face[1];cache[key]=quad
		var visual:=MeshInstance3D.new();visual.name="LivePhysicalInstrument"+str(i);visual.mesh=cache[key]
		visual.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		visual.visibility_range_end=7.;visual.visibility_range_end_margin=.5
		var material:=ShaderMaterial.new();material.shader=GAUGE_SHADER
		material.set_shader_parameter("face_kind",face[3]);material.set_shader_parameter("panel_ratio",float(face[1].x)/float(face[1].y))
		visual.material_override=material;shell.add_child(visual)
		# Centers are relative to the physical visual datum, while source
		# traffic shells themselves are shifted to their measured axle centre.
		visual.transform=shell.transform.affine_inverse()*Transform3D(Basis(Vector3.RIGHT,float(face[2])),Vector3(face[0]))
		panels.append(visual)
	parts["live_panels"]=panels

static func update(parts:Dictionary,speed_kmh:float,rpm:float,limiter:float,fuel:float,ignition:bool,running:bool,gear:int,beam:int,braking:bool,low:bool)->void:
	var model:String=parts.model
	var ratio_rpm:=clampf(rpm/maxf(limiter,1.),0.,1.) if running else 0.
	if model=="toyota_corolla_s_2012":
		var pivots:Array=parts.get("corolla_needles",[])
		if pivots.size()==2:
			for i in 2:
				var pivot:Node3D=pivots[i]
				var value:=clampf(speed_kmh/220.,0.,1.) if i==0 else ratio_rpm
				pivot.basis=Basis(NORMAL.normalized(),-deg_to_rad(240.*value))
				var needle:=pivot.get_child(0) as MeshInstance3D
				var mat:=needle.get_surface_override_material(0) as BaseMaterial3D
				if mat!=null:
					mat.emission_enabled=ignition and beam>0
					mat.emission=Color("#ee281c");mat.emission_energy_multiplier=.25
	if not PANELS.has(model):return
	for node:MeshInstance3D in parts.get("live_panels",[]):
		if not is_instance_valid(node):continue
		var material:=node.material_override as ShaderMaterial
		material.set_shader_parameter("speed_kmh",maxf(0.,speed_kmh))
		material.set_shader_parameter("speed_ratio",clampf(speed_kmh/float(PANELS[model].max),0.,1.))
		material.set_shader_parameter("rpm_ratio",ratio_rpm)
		material.set_shader_parameter("fuel_ratio",clampf(fuel,0.,1.))
		material.set_shader_parameter("ignition",float(ignition))
		material.set_shader_parameter("running",float(running))
		material.set_shader_parameter("beam",float(beam>0))
		material.set_shader_parameter("brakes",float(braking))
		material.set_shader_parameter("low_fuel",float(low))
		material.set_shader_parameter("gear",float(gear))

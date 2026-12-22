extends RefCounted
## One authored compound-leaf tree family for the Chashmasor civic green.
## All three LODs derive from the same scaffold, so no limb jumps on approach.
## Close tips are curved leaf geometry; low-distance canopy is crossed,
## shaped, alpha-tested sprays rather than wide outlines or solid blobs.
const CANOPY = preload("res://assets/town/chashmasor_canopy.png")
const BARK = preload("res://assets/surfaces/dry_river_pebbles.jpg")
const TREE_SHADER = preload("res://shaders/chashmasor_tree.gdshader")
const WOOD := Color(.30,.238,.153,0.0)
const OLIVE := Color(.165,.255,.082,.46)
const FRESH := Color(.216,.305,.105,.46)
const HEIGHT := 5.32
const TAU_SIX := TAU/6.0
var _branches:Array[Dictionary]=[]
var _sprays:Array[Dictionary]=[]

static func resources()->Dictionary:
	var tree:RefCounted=load("res://game/chashmasor_tree_mesh.gd").new()
	tree._scaffold()
	var mat:=ShaderMaterial.new()
	mat.shader=TREE_SHADER
	var atlas:Image=CANOPY.get_image()
	if not atlas.has_mipmaps():atlas.generate_mipmaps()
	mat.set_shader_parameter("canopy",ImageTexture.create_from_image(atlas))
	mat.set_shader_parameter("bark",BARK)
	return {"meshes":[tree._mesh(0),tree._mesh(1),tree._mesh(2)],"material":mat}

static func _trunk(t:float)->Vector3:
	return Vector3(.15*sin(4.5*t)+.14*t*t,HEIGHT*t,.05*cos(t*5.2)-.24*t*t)

# Conservative inner hull of the lowest two segments of the shared near
# bark. It follows the authored centre line. Ignore roots, branches and leaves
# where geometric gaps are intentional. Pose scale is baked into hull points;
# the PhysicsServer never receives a nonuniformly scaled collision node.
static func lower_bark_hull(pose:Transform3D)->PackedVector3Array:
	var points:=PackedVector3Array()
	for section:Vector2 in [Vector2(0.,.152),Vector2(.12,.126),Vector2(.31,.086)]:
		var center:=_trunk(section.x)
		if section.x==0.:center.y=-.052
		for i in 8:
			var rim:=Vector2.from_angle(TAU*float(i)/8.)*section.y
			points.append(pose.basis*(center+Vector3(rim.x,0.,rim.y)))
	return points

func _limb(root:Vector3,direction:Vector3,len:float,rise:float,t:float,phase:float)->Vector3:
	return root+direction*len*t+Vector3.UP*(rise*t+.17*sin(PI*t))+direction.cross(Vector3.UP)*sin(t*3.4)*phase

func _scaffold()->void:
	var rng:=RandomNumberGenerator.new()
	rng.seed=20480203
	for i in 10:
		var a:=i*2.399+float(rng.randf_range(-.29,.29))
		var radial:=Vector3(cos(a),0,sin(a))
		var tier:=.338+i*.0555
		var p:=_trunk(tier)
		var len:=float(rng.randf_range(2.0,2.67))*lerpf(1.07,.52,i/9.0)
		var rise:=float(rng.randf_range(.60,.99))
		var bend:=float(rng.randf_range(-.29,.3))
		_branches.append({"root":p,"direction":radial,"length":len,"rise":rise,"bend":bend,"radius":lerpf(.114,.057,i/9.0)})
		for side:float in [-1.,1.]:
			var along:=float(rng.randf_range(.60,.79))
			var fork:=_limb(p,radial,len,rise,along,bend)
			var arm:Vector3=radial.rotated(Vector3.UP,side*float(rng.randf_range(.63,1.02)))
			var tip:Vector3=fork+arm*float(rng.randf_range(.49,.81))+Vector3.UP*float(rng.randf_range(.14,.54))
			_sprays.append({"join":fork,"tip":tip,"axis":arm,"hue":rng.randf(),"card":rng.randi_range(0,3),"center":false})
	for s in 4:
		var a:=s*TAU/4.+.25
		var axis:=Vector3(cos(a),0,sin(a))
		var p:=_trunk(.86+float(s%2)*.065)
		_sprays.append({"join":p,"tip":p+axis*.56+Vector3.UP*(.54+float(s%2)*.09),"axis":axis,"hue":rng.randf(),"card":rng.randi_range(0,3),"center":true})

func _mesh(lod:int)->ArrayMesh:
	var st:=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng:=RandomNumberGenerator.new();rng.seed=732007
	var cylinder:=PackedVector3Array()
	var ts:PackedFloat32Array=PackedFloat32Array([0,.12,.31,.58,.80,1] if lod==0 else ([0,.24,.48,.75,1] if lod==1 else [0,.36,.69,1]))
	for t in ts:
		var p:=_trunk(t)
		if t==0:p.y=-.066
		cylinder.append(p)
	_tube(st,cylinder,.25,.023,[9,6,4][lod],1.66)
	if lod==0:
		for i in 5:
			var a:=i*2.399+.27
			var radial:=Vector3(cos(a),0,sin(a))
			var len:=float(rng.randf_range(.33,.71))
			_tube(st,PackedVector3Array([_trunk(.071),radial*len*.51+Vector3.UP*.089,radial*len-Vector3.UP*.04]),.118,.019,6,2.08)
	for i in range(_branches.size()):
		var row:Dictionary=_branches[i]
		# Skip only fine far branches; the crown still includes their tips.
		if lod==2 and i%2==1:continue
		var ps:=PackedVector3Array()
		var steps:int=[4,3,2][lod]
		for n in steps+1:
			ps.append(_limb(row.root,row.direction,row.length,row.rise,float(n)/steps,row.bend))
		_tube(st,ps,row.radius,.014,[6,4,3][lod],1.82)
	for i in _sprays.size():
		var row:Dictionary=_sprays[i]
		var tip:Vector3=row.tip
		var join:Vector3=row.join
		var aim:Vector3=row.axis
		var hue:float=row.hue
		var card:int=row.card
		var center:Vector3=tip+Vector3.UP*.077+aim*.070
		var size:=.95+float(i%4)*.096
		# Avoid a ring of disconnected tufts on bare radial limbs. First sprays
		# grow at their actual branch forks; the crossed tips remain outboard.
		var fork_spray:=join.lerp(tip,.50)+Vector3.UP*.13
		if lod==0:
			_tube(st,PackedVector3Array([join,join.lerp(tip,.58)+Vector3.UP*.075,tip]),.037 if row.center else .029,.005,4,2.7)
			# Firm low-density twig mass, shaded from both sides by actual leaves.
			_card(st,fork_spray,aim,size*.97,card,i,0)
			if not row.center:
				var inner:Vector3=join.lerp(_trunk(clampf(join.y/HEIGHT,0.,1.)),.31)
				_card(st,inner+Vector3.UP*.16,aim,size*.81,(card+1)%4,i+3,2)
			for n in 5:
				var angle:=float(n)*2.399+i*.17
				var spoke:=aim.rotated(Vector3.UP,angle)
				var bend:=float(rng.randf_range(-.17,.37))
				# Distinct narrow stems anchor the foliage at a walker's real
				# height. Do not let leaf clusters float at the branch tip.
				var joint:=tip+spoke*.217+Vector3.UP*(bend*.61)
				var end:=tip+spoke*.481+Vector3.UP*(bend+.082)
				_tube(st,PackedVector3Array([tip,joint,end]),.0087,.0018,3,3.0)
				for j in range(3):
					var t:=float(j+1)/3.1
					for side:float in [-1.,1.]:
						var s:=clampf(t+side*.023,0.0,1.0)*2.0
						var root:=tip.lerp(joint,s) if s<1.0 else joint.lerp(end,s-1.0)
						var leaf_dir:=spoke.rotated(Vector3.UP,side*.82)+Vector3.UP*float(rng.randf_range(-.45,.44))
						var len:=float(rng.randf_range(.104,.218))*(1.08 if i%3 else .90)
						var width:=len*float(rng.randf_range(.21,.32))
						_leaf(st,root,leaf_dir,len,width,lerpf(hue,rng.randf(),.75))
		elif lod==1:
			if i%3!=0:_tube(st,PackedVector3Array([join,tip]),.027,.005,3,2.3)
			_card(st,fork_spray,aim,size*1.12,card,i,0)
			_card(st,center,aim,size*1.16,card,i,1)
		else:
			# The far envelopes already pass the padded clinical-room and road
			# clearances. Preserve vertices exactly; improved atlas/normals apply.
			_card(st,center,aim,size*1.28,card,i,0,true)
			# Fewer crossings in the thin upper canopy; alternation protects
			# the far aerial silhouette without staking expensive overdraw.
			if not row.center:_card(st,center,aim,size*1.30,card,i,2,true)
	st.index()
	return st.commit()

func _v(st:SurfaceTool,p:Vector3,n:Vector3,uv:Vector2,tint:Color)->void:
	st.set_normal(n);st.set_uv(uv);st.set_color(tint);st.add_vertex(p)

func _tube(st:SurfaceTool,ps:PackedVector3Array,start:float,end:float,sides:int,texture_repeat:float)->void:
	var axis_ref:=Vector3.RIGHT if absf((ps[-1]-ps[0]).normalized().dot(Vector3.UP))>.83 else Vector3.UP
	var bases:Array[Basis]=[]
	var dist:=PackedFloat32Array([0.0])
	for i in ps.size():
		var axis:Vector3=(ps[mini(i+1,ps.size()-1)]-ps[maxi(i-1,0)]).normalized()
		var side:=axis.cross(axis_ref).normalized()
		bases.append(Basis(side,axis,side.cross(axis).normalized()))
		if i:dist.append(dist[-1]+ps[i-1].distance_to(ps[i]))
	var hue:=.89+ps[0].y*.025
	for i in range(ps.size()-1):
		var r0:=lerpf(start,end,pow(float(i)/(ps.size()-1),.83))
		var r1:=lerpf(start,end,pow(float(i+1)/(ps.size()-1),.83))
		for j in sides:
			for ix in [0,2,1,1,2,3]:
				var k:int=(j+(ix%2))
				var leg:int=ix/2
				var phase:=TAU*float(k)/sides
				var n:=bases[i+leg].x*cos(phase)+bases[i+leg].z*sin(phase)
				var lobing:float=1.0+.041*sin(phase*3.+dist[i+leg]*4.)
				var tint:Color=WOOD*(hue+.065*cos(phase*2.0+i*.36));tint.a=0.0
				_v(st,ps[i+leg]+n*(r0 if leg==0 else r1)*lobing,n,Vector2(float(k)/sides,dist[i+leg]*texture_repeat),tint)

func _leaf(st:SurfaceTool,root:Vector3,heading:Vector3,len:float,width:float,hue:float)->void:
	var f:=heading.normalized()
	var s:=f.cross(Vector3.UP).normalized()
	var n:=s.cross(f).normalized()
	var skew:float=(hue-.50)*.29
	var points:Array[Vector3]=[
		root,root+.315*f*len+s*width*(.88+skew),
		root+.699*f*len+s*(width*.53)+n*width*.12,
		root+f*len+.29*n*width,
		root+.742*f*len-s*(width*.48)+n*width*.14,
		root+.287*f*len-s*width*(.76-skew)]
	var uv:Array[Vector2]=[
		Vector2(.50,0),Vector2(.95,.315),Vector2(.83,.699),Vector2(.53,1.0),
		Vector2(.18,.742),Vector2(.07,.287)]
	# Both sides retain their distinct fold normals. Four triangles follow
	# the central rib (root→tip), instead of six triangles at a raised dot.
	for i:int in [0,1,3,1,2,3,0,3,5,3,4,5]:
		var shade:float=(uv[i].y-.50)*.20+(i%3-1)*.033
		var tint:=OLIVE.lerp(FRESH,clampf(hue+shade,0.0,1.0))
		var wing:float=(uv[i].x-.50)*.54
		var normal:Vector3=(n+s*wing-f*uv[i].y*.095).normalized()
		_v(st,points[i],normal,uv[i],tint)


func _card(st:SurfaceTool,center:Vector3,radial:Vector3,size:float,id:int,variant:int,tilt:int,keep_envelope:bool=false)->void:
	var direction:=radial.rotated(Vector3.UP,0.83 if tilt==1 else (1.57 if tilt==2 else .17))
	var right:=direction.cross(Vector3.UP).normalized()*size*.58
	var up:Vector3=(Vector3.UP*(.57 if tilt==2 else .74)+direction*(.71 if tilt==2 else .48)).normalized()*size*.52
	if keep_envelope:up=(Vector3.UP*(.71 if tilt==2 else .83)+direction*(.50 if tilt==2 else .23)).normalized()*size*.52
	var angle:=float(variant%6)*.12-.30
	var edge:=right*cos(angle)+up*sin(angle)
	var rise:=up*cos(angle)-right*sin(angle)
	var n:Vector3=(edge.cross(rise).normalized()+Vector3.UP*.75).normalized()
	var coords:=[center-edge-rise,center+edge-rise,center-edge+rise,center+edge+rise]
	var uv:=[Vector2(0,1),Vector2(1,1),Vector2(0,0),Vector2(1,0)]
	var tile:=Vector2(id%2,floori(id*.5))
	for i in [0,2,1,1,2,3]:
		var tint:=Color(.72+.039*(variant%5),.84+.05*(i/2),.70+.031*(variant%6),1.0)
		# A sprig represents a volume of small leaves, not a uniformly
		# lit upright plank. Bend its shading toward the crown and sky.
		var normal:Vector3=(n*.48+Vector3.UP*.61+direction*.33+edge.normalized()*(uv[i].x-.5)*.60+Vector3.UP*(.5-uv[i].y)*.17).normalized()
		_v(st,coords[i],normal,tile*.5+uv[i]*.5,tint)

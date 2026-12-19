extends SceneTree
## Original wall-trained grapevine canopies for both sides of the Panj school.
## Run in Godot 4.6: --headless --script tools/bake_panj_school_trellis.gd -- /absolute/output.res
## Geometry is baked once here, never on a player's phone. All positions are school-local metres.
var surf:=SurfaceTool.new()
var rng:=RandomNumberGenerator.new()
var tris:=0
func tri(a:Vector3,b:Vector3,c:Vector3,ca:Color,cb:Color,cc:Color)->void:
	var n:=(c-a).cross(b-a).normalized()
	for row:Array in [[a,ca],[b,cb],[c,cc]]:
		surf.set_normal(n)
		surf.set_color(row[1])
		surf.add_vertex(row[0])
	tris+=1
func quad(a:Vector3,b:Vector3,c:Vector3,d:Vector3,col:Color)->void:
	tri(a,b,c,col,col,col);tri(a,c,d,col,col,col)
func rod(a:Vector3,b:Vector3,r:float,r2:float,col:Color,sides:int=5)->void:
	var axis:=(b-a).normalized()
	var x:=axis.cross(Vector3.UP if absf(axis.y)<.98 else Vector3.RIGHT).normalized()
	var y:=axis.cross(x).normalized()
	for i in sides:
		var d:=x*cos(i*TAU/sides)+y*sin(i*TAU/sides)
		var e:=x*cos((i+1)*TAU/sides)+y*sin((i+1)*TAU/sides)
		quad(a+d*r,b+d*r2,b+e*r2,a+e*r,col)
func beam(a:Vector3,b:Vector3,width:float,height:float,c:Color)->void:
	# Rectangular local section in true profile including painted ends and a dark underside.
	var axis:=(b-a).normalized()
	var x:=axis.cross(Vector3.UP if absf(axis.y)<.98 else Vector3.RIGHT).normalized()*width*.5
	var y:=x.normalized().cross(axis)*height*.5
	var p:=[-x-y,-x+y,x+y,x-y]
	for i in 4:
		var j:=(i+1)%4
		quad(a+p[i],a+p[j],b+p[j],b+p[i],c.darkened(.13) if i==3 else c)
	quad(a+p[3],a+p[2],a+p[1],a+p[0],c.lightened(.07))
	quad(b+p[0],b+p[1],b+p[2],b+p[3],c.lightened(.07))
func leaf(c:Vector3,angle:float,pitch:float,sz:float,col:Color)->void:
	# Five lobes cut into the outline, with a separate star of folds, no alpha cards.
	var tip:=Vector3(cos(angle)*cos(pitch),-sin(pitch),sin(angle)*cos(pitch))
	var side:=Vector3(-sin(angle),0,cos(angle))
	var lift:=tip.cross(side).normalized()
	if lift.y<0:lift=-lift
	var belly:=c+tip*sz*.36+lift*sz*.15
	var loop:=[Vector2(0,0),Vector2(-.52,-.08),Vector2(-.40,.18),Vector2(-.72,.32),Vector2(-.39,.45),Vector2(-.53,.64),Vector2(-.26,.61),Vector2(.02,1.0),Vector2(.22,.60),Vector2(.49,.64),Vector2(.37,.43),Vector2(.68,.32),Vector2(.37,.17),Vector2(.48,-.06)]
	for i in loop.size():
		var t:Vector2=loop[i];var u:Vector2=loop[(i+1)%loop.size()]
		var a:=c+tip*sz*t.y+side*sz*t.x-lift*sz*(absf(t.x)*.09)
		var b:=c+tip*sz*u.y+side*sz*u.x-lift*sz*(absf(u.x)*.09)
		# Winding faces sky even for hanging leaves; folded normals remain in daylight on a two-sided leaf.
		tri(belly,b,a,col.lightened(.055),col.darkened(.07),col.darkened(.07))
func side_awning(side:float)->void:
	var bark:=Color("65533b")
	var cedar:=Color("8e7253")
	# Ledger and eave stay to the side of the large central identification sign.
	var xs:=[2.1,3.50,5.14,6.70]
	for zz:float in [4.13,5.57]:
		var yy:=3.03 if zz<5. else 2.75
		beam(Vector3(2.01*side,yy,zz),Vector3(6.84*side,yy,zz),.112,.145,cedar)
	for ax:float in xs:
		var xx:=ax*side
		# Shallow forged diagonal brackets mount behind them, all projecting parts above head level.
		beam(Vector3(xx,2.28,4.01),Vector3(xx,2.94,4.045),.105,.085,Color("5f6255"))
		beam(Vector3(xx,2.29,4.05),Vector3(xx,2.80,5.17),.065,.075,Color("596052"))
	for j in 19:
		var xx:float=(2.11+j*.254)*side
		var c:=cedar.lightened(rng.randf_range(.0,.13))
		beam(Vector3(xx,3.14,4.025),Vector3(xx,2.78,5.76+rng.randf_range(-.025,.025)),.105,.082,c)
	# Old growth rises from the soil along an outer pilaster, tight against existing collision.
	var path:=[Vector3(6.76*side,.035,4.030),Vector3(6.70*side,.55,4.028),Vector3(6.78*side,1.02,4.03),Vector3(6.62*side,1.55,4.03),Vector3(6.59*side,2.13,4.06),Vector3(6.42*side,2.73,4.78),Vector3(6.16*side,2.84,5.56)]
	for i in path.size()-1:
		rod(path[i],path[i+1],.054-.003*i,.051-.003*i,bark,6)
	for vine in 3:
		var depth:float=5.62-vine*.55
		var vtx:=Vector3((6.47 if vine==0 else 6.60)*side,2.80+vine*.11,depth)
		var prev:=Vector3(6.44*side,2.80,4.76)
		rod(prev,vtx,.034,.027,bark)
		var reach:float=[4.30,3.60,3.95][vine] if side<0 else [3.55,4.18,3.18][vine]
		for jj in 10:
			var t:float=(jj+1)/10.0
			var n:=Vector3((6.48-reach*t)*side,2.84+vine*.095+.051*sin(t*10.+vine),depth+.077*sin(t*13.+vine))
			rod(vtx,n,lerpf(.030,.009,t),lerpf(.028,.008,t),bark,5)
			var bud:=n+Vector3(rng.randf_range(-.09,.09),rng.randf_range(.045,.19),rng.randf_range(-.22,.23))
			# A few natural gaps leave windows bright; each shoot follows a physical woody runner.
			if (jj+vine*2+(1 if side>0 else 0))%7!=0:
				rod(n,bud,.008,.0035,Color("718047"),4)
				var branch_angle:=rng.randf_range(-PI,PI)
				for k in 3:
					var rotation:=branch_angle+k*1.86
					var off:=Vector3(cos(rotation),rng.randf_range(-.24,.18),sin(rotation))
					var stem_end:=bud+off*.018
					var col:Color=[Color("596e3b"),Color("728245"),Color("879354"),Color("697c42"),Color("8e9859")][rng.randi_range(0,4)]
					leaf(stem_end,rotation,rng.randf_range(.12,1.05),rng.randf_range(.19,.31),col)
			vtx=n
func _initialize()->void:
	var args:=OS.get_cmdline_user_args()
	if args.size()!=1:quit(2);return
	rng.seed=331971
	surf.begin(Mesh.PRIMITIVE_TRIANGLES)
	side_awning(-1.0);side_awning(1.0)
	surf.index()
	var m:=surf.commit()
	var mat:=StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo=true
	mat.vertex_color_is_srgb=true
	mat.roughness=.89
	mat.cull_mode=BaseMaterial3D.CULL_DISABLED
	m.surface_set_material(0,mat)
	var err:=ResourceSaver.save(m,args[0],ResourceSaver.FLAG_COMPRESS)
	print("PANJ_BAKE tris=",tris," bytes=",FileAccess.get_file_as_bytes(args[0]).size()," err=",err)
	quit(0 if err==OK else 2)

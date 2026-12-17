extends RefCounted
## Shared surfaces, deliberately authored for one original Chashmasor home.
const Model=preload("res://game/model.gd")
const Finish=preload("res://shaders/somon_house_finish.gdshader")
const TIMBER:=Color("775c42")
const INK:=Color("39463e")
const BRASS:=Color("a68e62")
const SEA:=Color("58736b")
const LINEN:=Color("a29d86")
const CREAM:=Color("ded4b8")

static func exterior(art:RefCounted)->void:
	for x:float in [-5.80,5.80]:
		for z:float in [-7.10,-5.25]:
			art.box(Vector3(x,.133,z),Vector3(.257,.266,.257),CREAM,"stone")
			art.box(Vector3(x,1.532,z),Vector3(.198,2.54,.198),TIMBER,"cedar")
			art.box(Vector3(x,2.706,z),Vector3(.247,.139,.247),SEA,"cedar")
	art.box(Vector3(0.0,2.855,-7.16),Vector3(11.69,.154,.188),TIMBER,"cedar")
	for j in 12:
		var x:float=-5.10+j*.927
		var z:float=-7.259
		art.quad(Vector3(x,2.809,z),Vector3(x+.11,2.858,z),Vector3(x,2.907,z),Vector3(x-.11,2.858,z),SEA)
		art.box(Vector3(x+.159,2.861,z),Vector3(.023,.027,.008),BRASS)
	for pos in [[0.0,2.2],[3.75,1.9]]:
		var x:float=pos[0];var width:float=pos[1]
		_cut_sill(art,x,width)
		art.box(Vector3(x,2.228,-5.314),Vector3(width+.233,.106,.066),TIMBER,"cedar")
		for side:float in [-1.,1.]:
			# The outer casing is fixed on the masonry. The leaves are swung
			# out and have actual gaps, deep rail ends and visible hinge pins.
			var hinge:=Vector3(x+side*(width*.5+.064),1.55,-5.359)
			art.box(hinge+Vector3(-side*.029,0,.027),Vector3(.051,1.23,.044),TIMBER,"cedar")
			var swing:=Basis(Vector3.UP,side*.62)
			var p:=hinge+swing*Vector3(side*.172,0,0)
			var colors:=[Color("716956"),Color("786c58"),Color("6c6453")]
			for edge:float in [-1.,1.]:
				art.box(p+swing*Vector3(edge*.165,0,0),Vector3(.037,1.196,.041),colors[1],"cedar",swing)
				art.box(p+Vector3.UP*(edge*.567),Vector3(.321,.046,.036),colors[0],"cedar",swing)
			for index in 7:
				var y:float=-.440+index*.147
				var angle:=.392+.043*sin(index*2.8+x*.63)
				var tilt:=swing*Basis(Vector3.RIGHT,-angle)
				var at:=p+swing*Vector3(0,y,-.013+.009*cos(index*2.92+x))
				# Lapped slats retain openings from the side, but their
				# beveled lower edges prevent a striped reflected wall.
				art.box(at,Vector3(.294,.139,.016),colors[index%3],"cedar",tilt)
				art.box(at+tilt*Vector3(0,-.062,-.007),Vector3(.290,.012,.010),colors[index%3].darkened(.098),"cedar",tilt)
			for h:float in [-.392,.376]:
				var head:=hinge+Vector3.UP*h
				art.box(head+Vector3(-side*.011,0,.016),Vector3(.048,.091,.024),Color("71634f"),"metal")
				art.rod(head-Vector3.UP*.033,head+Vector3.UP*.033,.019,Color("665b49"),"metal",5)
				art.rod(head+Vector3.UP*.032,head+Vector3.UP*.044,.020,Color("a38d6a"),"metal",5)
				art.beam(head,head+swing*Vector3(side*.127,0,0),.025,.018,Color("675e50"),"metal")

	# Gable ventilator: a lead flashing, recessed board and broad dark slots.
	# It lies within the existing gable: no wall hole or collider alteration.
	art.box(Vector3(.10,3.672,-5.214),Vector3(1.135,.473,.078),TIMBER,"cedar")
	art.box(Vector3(.10,3.671,-5.264),Vector3(.987,.359,.034),INK,"cedar")
	for i in 4:
		art.box(Vector3(.10,3.538+.076*i,-5.285),Vector3(.928,.036,.051),SEA,"cedar",Basis(Vector3.RIGHT,.28))
	art.box(Vector3(.10,3.938,-5.24),Vector3(1.241,.056,.133),BRASS,"metal",Basis(Vector3.RIGHT,.12))
	for x:float in [-6.55,6.55]:
		art.beam(Vector3(x,2.943,-7.54),Vector3(x,2.943,5.62),.057,.089,Color("67746d"),"metal")
	art.beam(Vector3(6.49,2.93,-7.48),Vector3(5.955,2.66,-7.315),.069,.068,Color("67746d"),"metal")
	art.beam(Vector3(5.955,2.66,-7.315),Vector3(5.955,.235,-7.315),.069,.068,Color("67746d"),"metal")
	art.beam(Vector3(5.955,.235,-7.315),Vector3(5.726,.145,-7.126),.069,.068,Color("67746d"),"metal")
	# Street address at eye level on its own frame, clear of the eaves.
	art.box(Vector3(-3.82,2.424,-5.327),Vector3(2.31,.235,.067),SEA,"cedar")


static func _cut_sill(art:RefCounted,x:float,width:float)->void:
	# A real outward-falling stone cut with a short recessed drip slot;
	# only the window stone, not a carpet of new façade brick.
	var left:=x-width*.5-.104
	var right:=x+width*.5+.104
	var a:=Vector3(left,.882,-5.271)
	var b:=Vector3(left,.853,-5.449)
	var c:=Vector3(right,.853,-5.449)
	var d:=Vector3(right,.882,-5.271)
	art.quad(a,b,c,d,CREAM,"stone")
	art.quad(b-Vector3.UP*.049,c-Vector3.UP*.049,c,b,CREAM,"stone")
	art.box(Vector3(x,.793,-5.398),Vector3(width+.136,.018,.037),Color("85755d"),"matte")
	for side:float in [-1.,1.]:
		var p:=Vector3(x+side*(width*.5+.024),.776,-5.319)
		art.box(p,Vector3(.214,.075,.039),Color("a47c63"),"matte")
		art.box(p+Vector3(-side*.087,-.067,.005),Vector3(.192,.049,.032),Color("99816a"),"matte")

static func recessed_window(art:RefCounted,glass:RefCounted,x:float,width:float,sill:float,top:float,z:float)->void:
	var a:=width*.5-.007
	var b:=a-.124
	var outside:=z-.106
	var pocket:=z+.155
	var lo:=sill+.095
	var hi:=top-.095
	# Smooth plaster returns are real faces oriented into the sightline.
	# Furthest recess stays behind the original physical aperture collider.
	var front:=[Vector3(x-a,sill,outside),Vector3(x+a,sill,outside),Vector3(x+a,top,outside),Vector3(x-a,top,outside)]
	var throat:=[Vector3(x-b,lo,pocket),Vector3(x+b,lo,pocket),Vector3(x+b,hi,pocket),Vector3(x-b,hi,pocket)]
	var normals:=[Vector3.UP,Vector3.LEFT,Vector3.DOWN,Vector3.RIGHT]
	for i in 4:
		var j:=(i+1)%4
		var p:Vector3=front[i];var q:Vector3=front[j]
		var r:Vector3=throat[j];var s:Vector3=throat[i]
		var tint:=Color("c0ab8a") if i==0 else (Color("a09177") if i==2 else Color("aa997f"))
		if (r-p).cross(q-p).dot(normals[i])>0.:art.quad(p,q,r,s,tint,"matte")
		else:art.quad(s,r,q,p,tint,"matte")
	var inner:=pocket+.035
	var h:float=(lo+hi)*.5
	var sash:=Color("536661")
	for side:float in [-1.,1.]:
		art.box(Vector3(x+side*(b-.007),h,inner),Vector3(.056,hi-lo+.049,.064),sash,"cedar")
		art.box(Vector3(x,hi if side>0. else lo,inner),Vector3(b*2+.048,.049,.064),sash,"cedar")
	art.box(Vector3(x,h,inner),Vector3(.037,hi-lo,.060),sash,"cedar")
	art.box(Vector3(x,h+.137,inner),Vector3(b*2,.045,.064),sash,"cedar")
	# Clear upper glass and a subtle cool reflection in the lower panes.
	var split:=h+.137
	glass.panel(Vector3(x,(split+hi)*.5,inner+.016),Vector3.RIGHT*(b-.02),Vector3.UP*(hi-split)*.5,Color(.57,.62,.61,.122),"glass")
	glass.panel(Vector3(x,(lo+split)*.5,inner+.016),Vector3.RIGHT*(b-.02),Vector3.UP*(split-lo)*.5,Color(.46,.58,.56,.172),"glass")
	# Independent folded curtains sit inside, leaving the main view and
	# centre casement open. The folds are geometry, not painted stripes.
	for side:float in [-1.,1.]:
		var edge:=x+side*(b-.022)
		var rod_y:=hi-.031
		var behind:=pocket+.206
		art.rod(Vector3(edge-side*.494,rod_y,behind),Vector3(edge+side*.014,rod_y,behind),.013,BRASS,"metal",6)
		var prior:=[Vector3.ZERO,Vector3.ZERO,Vector3.ZERO]
		var colors:=[Color("998e75"),Color("c1b296"),Color("9c967f"),Color("dbcaac"),Color("a79b84")]
		for k in 9:
			var t:=float(k)/8.
			var z_fold:=behind+sin(k*2.64+side*.19)*.042
			var x0:=edge-side*t*.444
			var points:=[Vector3(x0,rod_y-.011,z_fold),Vector3(x0+side*t*.079,h+.018,z_fold+.014),
				Vector3(x0-side*t*.019,lo+.037+.022*sin(t*3.14159),z_fold+.017)]
			if k>0:
				for row in 2:
					var color:Color=colors[k%colors.size()] if row==0 else colors[k%colors.size()].darkened(.066)
					if side<0.:art.quad(points[row+1],points[row],prior[row],prior[row+1],color)
					else:art.quad(prior[row+1],prior[row],points[row],points[row+1],color)
			prior=points
	art.box(Vector3(x+.099,h-.077,pocket+.007),Vector3(.069,.016,.028),BRASS,"metal")


static func porch_bench(furniture:RefCounted,body:StaticBody3D,at:Vector3)->void:
	# The authored seat and its standing/cushion memory stay in place.
	Model.collider(body,at+Vector3.UP*.32,Vector3(2.5,.64,.54))
	for side:float in [-1.,1.]:
		for z:float in [-.175,.178]:
			furniture.beam(at+Vector3(side*1.12,.015,z),at+Vector3(side*1.002,.456,z),.057,.072,INK,"metal")
		furniture.beam(at+Vector3(side*1.02,.24,.163),at+Vector3(side*.973,.951,.262),.064,.058,TIMBER,"cedar")
		furniture.beam(at+Vector3(side*1.067,.70,-.168),at+Vector3(side*1.02,.70,.204),.051,.055,TIMBER,"cedar")
	for slat in range(3):
		var board:=at+Vector3(0,.426,-.187+slat*.181)
		var aged:=Color("8d7152") if slat==0 else TIMBER
		furniture.soft_box(board,Vector3(2.379,.062,.127),.014,aged,"cedar")
		for end:float in [-1.,1.]:
			furniture.rod(board+Vector3(end*1.046,.031,0),board+Vector3(end*1.046,.033,0),.016,Color("777765"),"metal",6)
	furniture.box(at+Vector3(-.92,.382,-.254),Vector3(.165,.031,.015),Color("615d50"),"metal")
	for slat in range(2):
		furniture.box(at+Vector3(0,.751+.116*slat,.217+.018*slat),Vector3(2.365,.078,.054),TIMBER,"cedar")
	for side:float in [-1.,1.]:
		var pillow:=at+Vector3(side*.535,.476,-.018)
		furniture.soft_box(pillow,Vector3(.967,.083,.397),.036,Color("a29b83"))
		for z:float in [-.170,.171]:
			furniture.box(pillow+Vector3(0,.033,z),Vector3(.935,.007,.008),SEA)

static func label(node:Node3D)->void:
	Model.sign_text(node,Vector3(-3.82,2.421,-5.367),"Хонаи Сомон ва Нигина",.143,CREAM)

static func finishes(mesh:MeshInstance3D,garden:=false)->void:
	# Same material groups and normal stock shadows; no overlay or duplicate
	# wall geometry. Runtime and canonically baked shell receive identical art.
	for slot in mesh.mesh.get_surface_count():
		var name:String=mesh.mesh.surface_get_name(slot)
		if name=="stone" or (name=="plaster" and not garden):
			var mat:=ShaderMaterial.new();mat.shader=Finish
			mat.set_shader_parameter("finish_kind",2 if garden else (1 if name=="stone" else 0))
			mesh.set_surface_override_material(slot,mat)



static func fence_cap(art:RefCounted,at:Vector3,frame:Basis)->void:
	# A few bevel faces replace the old soft-box tessellation, preserving
	# scale and the hand-cut shape where a visitor passes the yard gate.
	var base:=[Vector3(-.057,-.031,-.050),Vector3(.057,-.031,-.050),Vector3(.057,-.031,.050),Vector3(-.057,-.031,.050)]
	var top:=[Vector3(-.035,.040,-.031),Vector3(.035,.040,-.031),Vector3(.035,.040,.031),Vector3(-.035,.040,.031)]
	for i in 4:
		var j:= (i+1)%4
		art.quad(at+frame*base[i],at+frame*base[j],at+frame*top[j],at+frame*top[i],TIMBER,"cedar")
	art.panel(at+Vector3.UP*.040,frame*Vector3(.035,0,0),frame*Vector3(0,0,-.031),TIMBER,"cedar")

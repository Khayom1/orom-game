extends SceneTree
## Authoring geometry uses arbitrary illustration coordinates; none of these shapes
## represent internal parts. All surfaces, colour blocking and audio are original art.
const DIR = "res://game/yozgand/props/"
const RATE = 16000
var tri := SurfaceTool.new()
var tally := 0
var rgb: Color

func col(h: String) -> Color:
	return Color(h)

func face(a:Vector3,b:Vector3,c:Vector3, outward:Vector3) -> void:
	var n := (b-a).cross(c-a).normalized()
	if n.length_squared() < 0.2: return
	if n.dot(outward)<0:
		var v:=b;b=c;c=v;n=-n
	for p:Vector3 in [a,c,b]:
		tri.set_color(rgb); tri.set_normal(n); tri.add_vertex(p)
	tally+=1

func side_face(a:Vector3,b:Vector3,c:Vector3, up:Vector3, ca:Vector3,cb:Vector3,cc:Vector3)->void:
	var n:=(b-a).cross(c-a).normalized()
	if n.length_squared()<.2:return
	if n.dot(up)<0.:
		var v:=b;b=c;c=v
		v=cb;cb=cc;cc=v;n=-n
	for pair:Array in [[a,ca],[c,cc],[b,cb]]:
		var pos:Vector3=pair[0]
		var radial:Vector3=(pos-Vector3(pair[1])).normalized()
		tri.set_color(rgb);tri.set_normal(n.lerp(radial,.46).normalized());tri.add_vertex(pos)
	tally+=1

func section(a:float,b:float)->Array:
	return [Vector2(-a*.63,b),Vector2(a*.63,b),Vector2(a,b*.59),Vector2(a,-b*.59),Vector2(a*.69,-b),Vector2(-a*.69,-b),Vector2(-a,-b*.59),Vector2(-a,b*.59)]

# Join octagonal *solid* rings. axis 0:x, 1:y, 2:z.
func shell(axis:int, rings:Array, tint:String)->void:
	rgb=col(tint)
	var rows:Array=[]
	var centers:Array[Vector3]=[]
	for r:Array in rings:
		var center:=Vector3(r[0],r[1],r[2])
		var ring:Array[Vector3]=[]
		for s:Vector2 in section(r[3],r[4]):
			match axis:
				2:ring.append(center+Vector3(s.x,s.y,0))
				1:ring.append(center+Vector3(s.x,0,s.y))
				0:ring.append(center+Vector3(0,s.y,s.x))
		rows.append(ring);centers.append(center)
	for i:int in rows.size()-1:
		var m:Vector3=(centers[i]+centers[i+1])*.5
		for j:int in 8:
			var k:=(j+1)%8
			var a:Vector3=rows[i][j];var b:Vector3=rows[i][k];var c:Vector3=rows[i+1][k];var d:Vector3=rows[i+1][j]
			var out:Vector3=(a+b+c+d)*.25-m
			side_face(a,b,c,out,centers[i],centers[i],centers[i+1]); side_face(a,c,d,out,centers[i],centers[i+1],centers[i+1])
	for i:int in [0,rows.size()-1]:
		var outward:Vector3=centers[i]-centers[1 if i==0 else i-1]
		for j:int in 8:face(centers[i],rows[i][j],rows[i][(j+1)%8],outward)

func body()->void:
	# Макаров, OROM solo illustration. The softly rounded graphite crown and oxblood
	# palm colour are readable at hand scale without markings or texture maps.
	# All forms are solid, decorative and use the old game's hand-contact envelope.
	# The front closes as one uninterrupted convex cap (no opening or inset).
	shell(2,[[0,1.52,-11.77,.70,.73],[0,1.48,-11.66,1.10,1.11],[0,1.46,-11.38,1.51,1.46],[0,1.48,-10.85,1.77,1.71],[0,1.53,-9.72,1.83,1.78],[0,1.57,-4.45,1.88,1.82],[0,1.54,1.70,1.96,1.85],[0,1.49,2.91,1.93,1.82],[0,1.45,3.60,1.77,1.69],[0,1.39,4.06,1.48,1.43],[0,1.33,4.26,1.05,1.05]],"52606c")
	shell(2,[[0,-.12,-10.52,1.32,.37],[0,-.20,-9.94,1.59,.55],[0,-.28,-5.10,1.68,.68],[0,-.31,-1.25,1.84,.86],[0,-.33,2.35,1.85,.91],[0,-.26,3.73,1.59,.75],[0,-.20,4.32,1.04,.45]],"343e49")
	# Soft folded silhouette at the join, drawn as a continuous dark edging.
	for side:float in [-1.,1.]:
		shell(2,[[side*1.64,.35,-9.80,.075,.085],[side*1.84,.39,-5.30,.095,.10],[side*1.91,.41,1.86,.08,.11],[side*1.69,.37,3.15,.055,.075]],"414a53")
	# Curved palm at the existing wrist anchor; broad colour areas hold up on mobile.
	shell(1,[[0,-6.90,2.55,1.30,1.67],[0,-6.72,2.52,1.51,1.87],[0,-6.24,2.50,1.68,1.99],[0,-5.14,2.36,1.79,2.07],[0,-3.53,2.11,1.84,2.14],[0,-2.21,1.80,1.82,2.23],[0,-1.28,1.54,1.74,2.12],[0,-.64,1.46,1.52,1.99]],"623b36")
	for side:float in [-1.,1.]:
		shell(0,[[side*1.47,-3.68,2.23,1.70,2.49],[side*1.72,-3.73,2.23,1.57,2.34],[side*1.86,-3.72,2.21,1.29,2.08],[side*1.90,-3.73,2.22,1.12,1.91]],"986558")
		# Three broad, purely graphic folds (not a manufacturer's emblem).
		for j:int in 3:
			var h:=float(j)*.54
			shell(2,[[side*1.87,-4.60+h,1.22,.065,.055],[side*1.92,-4.45+h,1.62,.085,.080],[side*1.93,-4.23+h,2.34,.085,.090],[side*1.92,-4.21+h,2.72,.06,.06]],"794d45")
	# A closed polygonal sweep in profile. No moving parts or separate controls.
	shell(1,[[0,-.56,-4.81,.65,.56],[0,-1.25,-4.73,.58,.47],[0,-1.94,-4.48,.50,.41],[0,-2.39,-4.04,.48,.34]],"424c57")
	shell(2,[[0,-2.34,-4.23,.43,.32],[0,-2.60,-3.68,.50,.34],[0,-2.78,-2.72,.54,.34],[0,-2.80,-1.65,.57,.35],[0,-2.61,-.81,.62,.36],[0,-2.27,-.14,.65,.43]],"424c57")

func pack_mesh(file:String, kind:int)->void:
	tri=SurfaceTool.new();tri.begin(Mesh.PRIMITIVE_TRIANGLES);tally=0
	if kind==0:body()
	elif kind==1:
		# A single solid token, not a model of working ammunition.
		shell(1,[[0,-3.4,0,1.39,1.71],[0,-3.07,0,1.58,1.87],[0,-2.73,0,1.39,1.62],[0,.8,-.2,1.26,1.45]],"313e4c")
		shell(1,[[0,-3.38,0,1.42,1.75],[0,-3.17,0,1.55,1.86]],"9e844f")
	else:
		# One opaque double-sided star mesh. No particles, shadows or dynamic light.
		for k:int in 2:
			for i:int in 8:
				var a:=TAU*i/8.;var b:=TAU*(i+1)/8.
				var ra:float=1.36 if i%2==0 else .43
				var rb:float=.43 if i%2==0 else 1.36
				var p:=Vector3(cos(a)*ra,sin(a)*ra,-ra*2.2)
				var q:=Vector3(cos(b)*rb,sin(b)*rb,-rb*2.2)
				rgb=col("fff1ae" if k==0 else "ffb44b")
				face(Vector3(0,0,-4.6 if k==0 else .06),p,q,Vector3.FORWARD)
	var m:=StandardMaterial3D.new()
	m.vertex_color_use_as_albedo=true;m.vertex_color_is_srgb=true
	if kind==2:m.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED;m.cull_mode=BaseMaterial3D.CULL_DISABLED
	else:m.roughness=.46;m.metallic=.24;m.rim_enabled=true;m.rim=.15
	tri.set_material(m);tri.index()
	if kind==0:m.resource_scene_unique_id="Material_Illustration"
	var mesh:=tri.commit()
	var err:=ResourceSaver.save(mesh,DIR+file,ResourceSaver.FLAG_COMPRESS)
	print(file,": ",tally," triangles, result ",err)
	if err!=OK:quit(1)

func pack_sound(label:String, secs:float, seed_value:int)->void:
	var count:=int(RATE*secs)
	var data:=PackedByteArray();data.resize(count*2)
	var rng:=RandomNumberGenerator.new();rng.seed=seed_value
	var lp:=0.;var mid:=0.;var peak:=0.
	for i:int in count:
		var t:=float(i)/RATE
		var raw:=rng.randf_range(-1.,1.)
		lp=lerpf(lp,raw,.135);mid=lerpf(mid,raw,.60)
		var s:=0.
		match label:
			"shot":
				var front:=minf(t/.002,1.0)
				s=front*(.60*(mid-lp)*exp(-46.*t)+.37*sin(TAU*(132.*t+1.8*(1.-exp(-48.*t))))*exp(-23.*t)+.42*lp*exp(-13.*t))
				if t>.056:s+=.14*lp*exp(-21.*(t-.056))
			"swap":
				s=(mid-lp)*(.32*exp(-64.*t)+.27*exp(-26.*t))+.21*sin(TAU*770.*t)*exp(-66.*t)
			"seat":
				s=(mid-lp)*.32*exp(-38.*t)+.28*sin(TAU*287.*t)*exp(-56.*t)+.13*sin(TAU*1550.*t)*exp(-52.*t)
			"fabric":
				s=lp*.65*sin(PI*t/secs)*sin(PI*t/secs)*(.63+.34*cos(41.*t))
			"empty":
				s=.22*sin(TAU*1060.*t)*exp(-155.*t)+.20*(mid-lp)*exp(-114.*t)
		s*=minf(1.,t*1500.)*minf(1.,(secs-t)*100.)
		peak=maxf(peak,absf(s))
		data.encode_s16(i*2,int(clampf(s,-.88,.88)*32767.))
	var wav:=AudioStreamWAV.new()
	wav.mix_rate=RATE;wav.format=AudioStreamWAV.FORMAT_16_BITS;wav.stereo=false;wav.data=data
	var err:=ResourceSaver.save(wav,DIR+"compact_"+label+".res",ResourceSaver.FLAG_COMPRESS)
	print(label,": ",count," PCM samples, peak ",peak,", result ",err)
	if err!=OK:quit(1)

func _initialize()->void:
	pack_mesh("compact_body.res",0)
	if "--body-only" in OS.get_cmdline_user_args():
		quit();return
	pack_mesh("compact_token.res",1);pack_mesh("compact_spark.res",2)
	pack_sound("shot",.27,391);pack_sound("swap",.095,392);pack_sound("seat",.14,393);pack_sound("empty",.06,394);pack_sound("fabric",.16,395)
	quit()

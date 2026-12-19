extends SceneTree
## Authoring geometry uses arbitrary illustration coordinates; none of these shapes
## represent internal parts. The crest, lozenge-panel and audio are original art.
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
	# A single closed metal-coloured casting with a diffuse highlight along its crown.
	shell(2,[[0,1.25,-11.7,1.50,1.34],[0,1.55,-11.2,1.82,1.71],[0,1.6,-7,1.88,1.78],[0,1.6,3.45,1.97,1.81],[0,1.45,4.25,1.66,1.55]],"465566")
	shell(2,[[0,.02,-11.0,1.40,.35],[0,-.08,-10.48,1.72,.63],[0,-.23,-1.0,1.77,.85],[0,-.34,3.66,1.72,.75],[0,-.22,4.4,1.0,.52]],"293642")
	# Two polished rails, rear scalloping and one enamel maker's mark; no moving workings.
	for side:float in [-1.,1.]:
		shell(2,[[side*1.86,.71,-10.8,.065,.095],[side*1.89,.73,.2,.07,.09]],"8b9da6")
		for j:int in 7:
			var z:float=.05+j*.43
			shell(1,[[side*1.94,1.06,z+.17,.055,.10],[side*1.95,2.14,z-.16,.044,.073]],"283641")
		shell(0,[[side*1.86,1.65,-5.45,.95,.29],[side*1.9,1.65,-5.45,.92,.26]],"ad9462")
	shell(2,[[0,3.12,-11.35,.21,.28],[0,3.34,-10.68,.23,.35],[0,3.22,-10.18,.20,.24]],"28323d")
	shell(2,[[0,3.29,2.47,.78,.30],[0,3.38,3.10,.90,.34],[0,3.36,3.67,.77,.28]],"2f3a45")
	# Deep mulberry moulded grip with a shield and two rows of lozenge embossing.
	shell(1,[[0,-6.92,2.45,1.40,1.78],[0,-6.52,2.5,1.66,2.00],[0,-1.79,1.72,1.78,2.10],[0,-.53,1.32,1.60,2.10]],"583731")
	for side:float in [-1.,1.]:
		shell(0,[[side*1.58,-3.55,2.28,1.57,2.59],[side*1.78,-3.55,2.28,1.31,2.38]],"815046")
		shell(0,[[side*1.77,-2.23,2.28,.62,.64],[side*1.83,-2.23,2.28,.51,.52]],"be9a60")
		shell(0,[[side*1.831,-2.23,2.28,.35,.35],[side*1.85,-2.23,2.28,.25,.25]],"5c372b")
		for row:int in 4:
			for j:int in 3:
				shell(0,[[side*1.77,-3.40-row*.43,1.57+j*.62+(row%2)*.21,.17,.12],[side*1.81,-3.40-row*.43,1.57+j*.62+(row%2)*.21,.105,.07]],"956354")
	# Graphic loop silhouette and solid seal at the front; no bore or internal parts.
	shell(1,[[0,-.36,-5.15,.67,.5],[0,-1.9,-4.82,.58,.40],[0,-2.68,-4.25,.51,.36]],"3c4751")
	shell(2,[[0,-2.6,-4.33,.52,.35],[0,-2.92,-3.45,.60,.35],[0,-2.88,-1.16,.65,.32],[0,-2.47,-.18,.65,.40]],"3d4850")
	shell(2,[[0,1.77,-11.74,.79,.83],[0,1.77,-11.78,.65,.66]],"253541")
	# The district avatar supplies the actual wrist and hand (including in third person).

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
	pack_mesh("compact_body.res",0);pack_mesh("compact_token.res",1);pack_mesh("compact_spark.res",2)
	pack_sound("shot",.27,391);pack_sound("swap",.095,392);pack_sound("seat",.14,393);pack_sound("empty",.06,394);pack_sound("fabric",.16,395)
	quit()

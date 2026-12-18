extends Node3D
## Exterior-only village envelopes, metric X east / Z south / +Y up. No GPS or imagery needed at runtime.
const SHADER = preload("exterior.gdshader")
const CELL = 44.0
const NEAR_DISTANCE = 95.0
const EPS = .001
const WALL = ["b2a184","b6ab91","a9977e","b3ab9c","a68873","bdb197","a5a794","b19a87","b1a496"]
const ROOF = ["526463","858980","4b6670","764f42","828479","627671","777d78","616c72","715d4e"]
const TRIM = ["608084","879682","7a6251","55727b","668b86","8a6960","6d797e"]
var _cells := {}
var _stats := {}
var _mat := ShaderMaterial.new()
var _center := Vector3.ZERO
var _surfs: Array
var _slot := 0
var _solid := false
var _phys := PackedVector3Array()
var _yard_options := {}

func _valid_number(v) -> bool:
	return (typeof(v) == TYPE_FLOAT or typeof(v) == TYPE_INT) and is_finite(float(v))

func _zone(k: Vector2i) -> Dictionary:
	if not _cells.has(k):
		_cells[k] = {"bags":[{"v":[],"n":[],"c":[],"u":[],"t":[]},{"v":[],"n":[],"c":[],"u":[],"t":[]}],"phys":[]}
	return _cells[k]

func _tri(a:Vector3,b:Vector3,c:Vector3,hint:Vector3,col:Color,tag:float,uv:PackedVector2Array):
	var raw=(b-a).cross(c-a)
	if raw.length_squared()<.00000001: return
	var normal=raw.normalized()
	var swap=normal.dot(hint)>=0.
	if not swap: normal=-normal
	var bag:Dictionary=_surfs[_slot]
	var pp=[a,b,c]
	var order=[0,2,1] if swap else [0,1,2]
	for k in order:
		var p:Vector3=pp[k]-_center
		bag.v.append(p); bag.n.append(normal); bag.c.append(col); bag.u.append(uv[k]); bag.t.append(Vector2(tag,0))
		if _solid: _phys.append(p)

func _quad(a:Vector3,b:Vector3,c:Vector3,d:Vector3,hint:Vector3,col:Color,tag:float=0.,u0:Vector2=Vector2.ZERO,u1:Vector2=Vector2.ZERO):
	var extent=u1
	if extent==Vector2.ZERO: extent=Vector2(a.distance_to(b),a.distance_to(d))
	var t=[u0,u0+Vector2(extent.x,0),u0+extent,u0+Vector2(0,extent.y)]
	_tri(a,b,c,hint,col,tag,PackedVector2Array([t[0],t[1],t[2]]))
	_tri(a,c,d,hint,col,tag,PackedVector2Array([t[0],t[2],t[3]]))

func _point(a:Vector2,y:float)->Vector3: return Vector3(a.x,y,a.y)
func _shell_rect(center:Vector3,tan:Vector3,n:Vector3,w:float,h:float,d:float,col:Color,tag:float=0.):
	var l=tan*w*.5; var u=Vector3.UP*h*.5; var f=n*d*.5
	var a=center-l-u+f;var b=center+l-u+f;var c=center+l+u+f;var dd=center-l+u+f
	_quad(a,b,c,dd,n,col,tag)
	_quad(a-f*2.,a,dd,dd-f*2.,-tan,col.darkened(.07),tag)
	_quad(b,b-f*2.,c-f*2.,c,tan,col.darkened(.05),tag)
	_quad(dd,c,c-f*2.,dd-f*2.,Vector3.UP,col.lightened(.03),tag)
	_quad(b,a,a-f*2.,b-f*2.,Vector3.DOWN,col.darkened(.10),tag)
	_quad(b-f*2.,a-f*2.,dd-f*2.,c-f*2.,-n,col,tag)

func _face(center:Vector3,t:Vector3,n:Vector3,w:float,h:float,col:Color,tag:float=0.):
	var l=t*w*.5;var u=Vector3.UP*h*.5
	_quad(center-l-u,center+l-u,center+l+u,center-l+u,n,col,tag)

func _clip(poly:PackedVector2Array,axis:Vector2,k:float)->PackedVector2Array:
	var out:=PackedVector2Array()
	if not poly.size(): return out
	var prev=poly[-1];var pd=axis.dot(prev)+k
	for q in poly:
		var nd=axis.dot(q)+k
		if (pd>=-.000001)!=(nd>=-.000001):
			out.append(prev.lerp(q,clampf(pd/(pd-nd),0.,1.)))
		if nd>=-.000001: out.append(q)
		prev=q;pd=nd
	return out

func _value(plane:Vector3,p:Vector2)->float: return plane.x*p.x+plane.y*p.y+plane.z
func _top(planes:Array,p:Vector2,slope:float)->float:
	var h=INF
	for f in planes: h=minf(h,_value(f,p))
	return maxf(0,h)*slope

func _window(base:Vector3,t:Vector3,n:Vector3,w:float,h:float,paint:Color,shutters:bool):
	# Full-size sill, shadow reveal, paired sash, separate transom and shallow cast head.
	_face(base+n*.018,t,n,w+.23,h+.20,Color("8b7e6b"))
	_face(base+n*.026,t,n,w+.115,h+.09,Color("ece2ca"))
	_face(base+n*.032,t,n,w,h,paint)
	_face(base+n*.04,t,n,w-.12,h-.14,Color("344c55"),5)
	_face(base+n*.049,t,n,.055,h-.11,paint)
	_face(base+n*.048+Vector3.UP*(h*.24),t,n,w-.07,.045,paint)
	_shell_rect(base+n*.077-Vector3.UP*(h*.5+.065),t,n,w+.27,.12,.17,Color("c5bba8"))
	if shutters:
		for sign_x in [-1,1]:
			var p=base+t*sign_x*(w*.5+.13)+n*.045
			_shell_rect(p,t,n,.18,h+.05,.07,paint.darkened(.08),4)
			for off in [-.30,0.,.30]: _face(p+Vector3.UP*off+n*.044,t,n,.14,.024,paint.lightened(.10))
	_shell_rect(base+n*.085+Vector3.UP*(h*.5+.08),t,n,w+.18,.085,.19,Color("dfd4be"))

func _door(base:Vector3,t:Vector3,n:Vector3,w:float,h:float,paint:Color,service:bool):
	var mid=base+Vector3.UP*h*.5
	_face(mid+n*.013,t,n,w+.19,h+.12,Color("82705a"))
	_face(mid+n*.027,t,n,w+.09,h+.05,Color("dcd1b6"))
	_face(mid+n*.037,t,n,w,h,paint,4.)
	var inset=paint.lightened(.07)
	for sig in [-1,1]:
		var x=t*sig*w*.234
		for val in [.25,.67]:
			_face(base+x+Vector3.UP*h*val+n*.049,t,n,w*.38,h*.28,inset,4)
			_face(base+x+Vector3.UP*(h*val)+n*.054,t,n,w*.28,h*.19,paint.darkened(.055),4)
	if service and w>1.55:
		_face(base+n*.057+Vector3.UP*h*.52,t,n,.026,h*.96,paint.darkened(.40))
		for level in [.13,.81]:
			_shell_rect(base+Vector3.UP*h*level+n*.07,t,n,w*.86,.062,.05,Color("56574a"))
			for p in [-.40,-.13,.13,.40]:
				_face(base+t*p*w+Vector3.UP*h*level+n*.1,t,n,.026,.026,Color("a79b7e"))

	if not service:
		_shell_rect(base+Vector3.UP*(h+.14)+n*.15,t,n,w+.36,.09,.36,Color("8a8674"))
		_shell_rect(base+n*.16+Vector3.UP*.065,t,n,w+.19,.13,.32,Color("948c7a"),3)
	_shell_rect(base+t*w*.31+Vector3.UP*1.03+n*.07,t,n,.045,.13,.065,Color("c8b694"))

func _roof_uv(p:Vector2,axis:Vector2,perp:Vector2)->Vector2: return Vector2(p.dot(axis),p.dot(perp))
func _one(row:Dictionary,elevation:Callable,zkey:Vector2i)->bool:
	var pp:=PackedVector2Array()
	for item in row.get("footprint",[]):
		var v:Vector2
		if typeof(item)==TYPE_VECTOR2: v=item
		elif (typeof(item)==TYPE_ARRAY or typeof(item)==TYPE_PACKED_FLOAT32_ARRAY or typeof(item)==TYPE_PACKED_FLOAT64_ARRAY) and item.size()==2 and _valid_number(item[0]) and _valid_number(item[1]): v=Vector2(item[0],item[1])
		else: return false
		if not v.is_finite(): return false
		if pp.is_empty() or pp[-1].distance_to(v)>.04: pp.append(v)
	if pp.size()>2 and pp[0].distance_to(pp[-1])<.04: pp.remove_at(pp.size()-1)
	if pp.size()<3: return false
	var idx=Geometry2D.triangulate_polygon(pp)
	if idx.size()<3: return false
	var origin=Vector2.ZERO;var longest=-1.;var facade=0;var area=0.
	for i in pp.size():
		origin+=pp[i]
		var next=pp[(i+1)%pp.size()]
		area+=pp[i].cross(next)
		if pp[i].distance_squared_to(next)>longest: longest=pp[i].distance_squared_to(next);facade=i
	if absf(area)<3. or longest<1.: return false
	origin/=pp.size()
	_center=Vector3(zkey.x*CELL,0,zkey.y*CELL)
	var zone=_zone(zkey)
	_surfs=zone.bags
	_phys=PackedVector3Array()
	var seed=absi(int(row.get("seed",str(row.get("id","")).hash())))
	var axis=(pp[(facade+1)%pp.size()]-pp[facade]).normalized();var perp=Vector2(-axis.y,axis.x)
	var xlo=INF;var xhi=-INF;var zlo=INF;var zhi=-INF
	var ylo=INF;var yhi=-INF
	var lp:=PackedVector2Array()
	for q in pp:
		var local=q-origin
		lp.append(local)
		var x=local.dot(axis);var z=local.dot(perp)
		xlo=minf(xlo,x);xhi=maxf(xhi,x);zlo=minf(zlo,z);zhi=maxf(zhi,z)
		var sy=float(elevation.call(q.x,q.y)) if elevation.is_valid() else float(row.get("base_y",0.))
		if not is_finite(sy): return false
		ylo=minf(ylo,sy);yhi=maxf(yhi,sy)
	var kind=str(row.get("kind","dwelling"));var service=kind in ["outbuilding","auxiliary","shed","barn","store"]
	var entry_face=facade
	if service:
		var af:Dictionary=_yard_options.get("auxiliary_faces",{})
		entry_face=clampi(int(af.get(str(row.id),facade)),0,pp.size()-1)

	var floors=clampi(int(row.get("floors",1)),1,2)
	var wall_h=2.34+float(seed%23)/100. if service else (2.83+float(seed%27)/100.)
	var base=yhi+(.16 if service else .34)
	var eave=base+floors*wall_h
	var zspan=zhi-zlo
	var hip=(seed%3==0 and not service and (xhi-xlo)>zspan*1.1)
	var shed=(service and (zspan<4.8 or seed%3!=1))
	var slope=clampf((.18 if shed else .35)+float(seed%13)/100.,.16,3.2/maxf(1.,zspan*.5))
	var planes:Array=[Vector3(perp.x,perp.y,-zlo)]
	if not shed: planes.append(Vector3(-perp.x,-perp.y,zhi))
	if hip:
		planes.append(Vector3(axis.x,axis.y,-xlo))
		planes.append(Vector3(-axis.x,-axis.y,xhi))
	var paint=Color(TRIM[(seed>>4)%TRIM.size()])
	var wall=Color(WALL[seed%WALL.size()]).darkened(.105 if service else 0.)
	var basecol=Color("8b826f") if seed%3!=1 else Color("9e8771")
	var metal=seed%17==0
	var roofcol=Color(["77817c","69706c","77776f","858581","72786f","7b7669","6a6b64","80918b"][(seed>>7)%8]) if not metal else Color(ROOF[(seed>>7)%ROOF.size()])
	var rooftag=7. if metal else 1.
	var trim=paint.darkened(.12) if seed%3==0 else Color("887e69")
	_slot=0;_solid=true
	for j in range(0,idx.size(),3):
		var tri=PackedVector2Array([lp[idx[j]],lp[idx[j+1]],lp[idx[j+2]]])
		# The roof is cut on all hips/ridges, not approximated by lifting footprint corners.
		for fi in planes.size():
			var seg=tri
			var f:Vector3=planes[fi]
			for fj in planes.size():
				if fi==fj: continue
				var diff:Vector3=planes[fj]-f
				seg=_clip(seg,Vector2(diff.x,diff.y),diff.z)
				if seg.size()<3: break
			for k in range(1,seg.size()-1):
				var v=PackedVector3Array();var uv=PackedVector2Array()
				for knot in [seg[0],seg[k],seg[k+1]]:
					v.append(_point(knot+origin,eave+.13+_top(planes,knot,slope)))
					uv.append(_roof_uv(knot,axis,perp))
				_tri(v[0],v[1],v[2],Vector3.UP,roofcol,rooftag,uv)
	for i in pp.size():
		var j=(i+1)%pp.size();var a=lp[i];var b=lp[j]
		var t2=(b-a).normalized();var t=Vector3(t2.x,0,t2.y)
		var n=Vector3(t2.y,0,-t2.x)*signf(area)
		var le=a.distance_to(b)
		var p0=_point(pp[i],ylo-.50);var p1=_point(pp[j],ylo-.50)
		var q0=_point(pp[i],base);var q1=_point(pp[j],base)
		_slot=0;_solid=true
		_quad(p0,p1,q1,q0,n,basecol,3.)
		_quad(q0,q1,_point(pp[j],eave),_point(pp[i],eave),n,wall,2.)
		# Walk each edge through roof-plane changes. Gable ends/dog-leg outlines stay sealed.
		var cuts=[0.,1.]
		for fi in planes.size():
			for fj in range(fi+1,planes.size()):
				var delta:Vector3=planes[fi]-planes[fj]
				var d0=_value(delta,a);var d1=_value(delta,b)
				if d0*d1<0 and absf(d0-d1)>EPS: cuts.append(d0/(d0-d1))
		cuts.sort()
		for it in range(cuts.size()-1):
			if cuts[it+1]-cuts[it]<.0001: continue
			var s=a.lerp(b,cuts[it]);var end=a.lerp(b,cuts[it+1])
			var s0=_point(origin+s,eave-.002);var s1=_point(origin+end,eave-.002)
			var top0=_point(origin+s,eave+.13+_top(planes,s,slope));var top1=_point(origin+end,eave+.13+_top(planes,end,slope))
			_quad(s0,s1,top1,top0,n,wall.darkened(.045),2.)
			_solid=false
			_quad(top0+n*.035-Vector3.UP*.11,top1+n*.035-Vector3.UP*.11,top1+n*.035,top0+n*.035,n,trim)
			_solid=true
		_slot=1;_solid=false
		var mid=_point((pp[i]+pp[j])*.5,base)
		if le<1.55: continue
		# Keeping decoration close to the shell avoids projecting fictional land parcels onto roads.
		var depth=.12
		var band=mid+Vector3.UP*(wall_h*floors-.14)+n*.065
		_shell_rect(band,t,n,le,.15,depth,trim)
		if floors>1:
			_shell_rect(mid+Vector3.UP*(wall_h-.075)+n*.051,t,n,le,.095,.10,wall.lightened(.16))
		if le>4.5 and not service:
			var pipe=q0+t*.19+n*.060+Vector3.UP*(wall_h*floors*.5)
			_shell_rect(pipe,t,n,.073,wall_h*floors,.082,trim.darkened(.18))
			for s in [.38,.81]:
				_shell_rect(q0+t*.19+n*.067+Vector3.UP*(wall_h*floors*s),t,n,.102,.050,.089,Color("858578"))
		var longside=(absf(t2.dot(axis))>.68)
		var bays=clampi(floori((le-.35)/(3.15 if not service else 4.0)),1,5)
		var doorindex=(bays>>1) if seed%2==0 else maxi(bays-2,0)
		if not longside and le<2.8 and i!=entry_face: continue
		for fl in floors:
			for bay in bays:
				var along=(bay+.5)*le/bays
				var at=_point(pp[i],base+fl*wall_h)+t*along
				if i==entry_face and fl==0 and bay==doorindex:
					_door(at,t,n,minf((2.1 if seed%3==0 else 1.41) if service else 1.04,le*.62),2.04 if service else 2.14,paint,service)
					continue
				if service:
					if bay%2==0 and le>2.4:
						var vent=at+Vector3.UP*(wall_h-.48)+n*.029
						_face(vent,t,n,.62,.30,Color("564d42"))
						for vn in 3: _face(vent+n*.014+Vector3.UP*(vn-1)*.078,t,n,.57,.034,Color("a99b80"))
					continue
				if not longside and (bay+fl+seed)%2==1: continue
				var wh=1.30 if longside else 1.06
				_window(at+Vector3.UP*(.89+.5*wh),t,n,minf(1.14 if longside else .83,le*.54),wh,paint,(seed+i)%4==0 and le/bays>2.15)
		# Shallow timber drip canopy over a door only; no fake interior or furniture.
		if i==facade and not service and seed%3!=0 and le>4.1:
			var pos=q0+t*((doorindex+.5)*le/bays)+Vector3.UP*2.54+n*.08
			var aw=1.69 if seed%2 else 1.88
			var back=pos+Vector3.UP*.095; var fore=pos+n*.52-Vector3.UP*.055
			_quad(back-t*aw*.5,back+t*aw*.5,fore+t*aw*.5,fore-t*aw*.5,Vector3.UP,roofcol.darkened(.10),rooftag)
			_quad(fore-t*aw*.5-Vector3.UP*.08,fore+t*aw*.5-Vector3.UP*.08,fore+t*aw*.5,fore-t*aw*.5,n,trim)
			for s in [-1,1]:
				var st=pos+t*s*aw*.33
				_quad(st-Vector3.UP*.30,st+n*.43-Vector3.UP*.06,st+n*.43,st-Vector3.UP*.22,t,paint)
		if not service and i==facade and le>7.3 and seed%5 in [1,2,4]:
			# Timber entrance gallery: bracketed fascia, cap blocks and turned-post silhouette.
			# An applied façade only, reaches 0.56 m from the source footprint.
			var aw=minf(le*.48,4.0)
			var cen=q0+t*clampf((doorindex+.5)*le/bays,aw*.51,le-aw*.51)
			var at=cen+Vector3.UP*2.48
			var fore=at+n*.57;var rear=at+n*.02+Vector3.UP*.12
			_quad(rear-t*aw*.5,rear+t*aw*.5,fore+t*aw*.5,fore-t*aw*.5,Vector3.UP,roofcol.lightened(.04),rooftag)
			_shell_rect(fore-Vector3.UP*.065,t,n,aw+.08,.13,.13,paint)
			_shell_rect(fore-Vector3.UP*.145,t,n,aw+.14,.045,.16,paint.lightened(.23))
			for sg in [-1,1]:
				var post=cen+t*sg*(aw*.5-.15)+n*.49
				_shell_rect(post+Vector3.UP*.86,t,n,.115,1.75,.115,paint,4.)
				_shell_rect(post+Vector3.UP*.13,t,n,.21,.30,.21,basecol,3.)
				_shell_rect(post+Vector3.UP*2.12,t,n,.095,.82,.095,paint,4.)
				for step in [[1.73,.16,.11],[2.26,.15,.09],[2.33,.24,.08]]:
					_shell_rect(post+Vector3.UP*float(step[0]),t,n,float(step[1]),float(step[2]),float(step[1]),paint.lightened(.12))
				var leg=post+Vector3.UP*2.04
				var node=leg+Vector3.UP*.28-t*sg*.29
				_quad(leg,leg+Vector3.UP*.09,node+Vector3.UP*.09,node,n,paint)
		if not service and not longside and le>3.9 and not hip:
			var vm=mid+Vector3.UP*(wall_h*floors+.33)+n*.023
			var dw=.50;var dh=.21
			_face(vm,t,n,dw+.13,dh+.09,wall.darkened(.19))
			_face(vm+n*.01,t,n,dw,dh,Color("524c42"))
			for i2 in 5:_face(vm+t*(i2-2)*.085+n*.02,t,n,.021,dh,trim)
	# Modest cold-weather flue where plausible; no luxurious roof furniture or random towers.
	if not service and seed%4==1 and absf(area)>75.:
		var ridge_pos=lp[idx[0]].lerp(lp[idx[1]],.2).lerp(lp[idx[2]],.25)
		var foot=_point(ridge_pos+origin,eave+.13+_top(planes,ridge_pos,slope))
		_shell_rect(foot+Vector3.UP*.28,Vector3.RIGHT,Vector3.BACK,.34,.92,.37,Color("977e67"),3)
		_shell_rect(foot+Vector3.UP*.74,Vector3.RIGHT,Vector3.BACK,.44,.09,.46,Color("a99e86"))
	zone.phys.append_array(_phys)
	_stats["buildings"]+=1
	_stats["storeys_"+str(floors)]+=1
	_stats["outbuildings" if service else "dwellings"]+=1
	return true

func _xz_for(a:Array)->Vector2: return Vector2(float(a[0]),float(a[1]))
func _yard_height(e:Callable,q:Vector2)->float:
	return float(e.call(q.x,q.y)) if e.is_valid() else 0.
func _yard_add(item:Dictionary,k:Vector2i,elevation:Callable,apron:bool):
	var a=_xz_for(item.points[0]);var b=_xz_for(item.points[1])
	if a.distance_to(b)<1.: return
	var t2=(b-a).normalized();var n2=Vector2(t2.y,-t2.x)
	var t=Vector3(t2.x,0,t2.y);var n=Vector3(n2.x,0,n2.y)
	var length=a.distance_to(b)
	var key=int(item.seed)
	var z=_zone(k)
	_surfs=z.bags;_center=Vector3(k.x*CELL,0,k.y*CELL)
	_slot=0;_solid=false
	if apron:
		var color=Color("938975") if key%3!=1 else Color("aca18b")
		var tail=.50;var peak=.76
		var am=a-n2*peak;var ap=a+n2*peak;var bm=b-n2*tail;var bp=b+n2*tail
		_quad(_point(am,_yard_height(elevation,am)+.092),_point(ap,_yard_height(elevation,ap)+.092),_point(bp,_yard_height(elevation,bp)+.092),_point(bm,_yard_height(elevation,bm)+.092),Vector3.UP,color,8.)
		_stats.yard_aprons+=1
		return
	var design=str(item.kind)
	var height=.99+float((key>>3)%5)*.107
	var wall=Color("a69875") if key%2 else Color("b0a28b")
	var tag=2.
	if design=="masonry":
		wall=Color("9c9788");tag=3.
	elif design=="brick":
		wall=Color("95715e");tag=3.
	elif design=="rail":
		wall=Color("817970");tag=4.;height=.93
	var ys=_yard_height(elevation,a);var ye=_yard_height(elevation,b)
	var num=maxi(1,ceili(length/3.05));var thick=.135 if design!="rail" else .09
	_phys=PackedVector3Array();_solid=true
	for i in num:
		var start=a.lerp(b,float(i)/num);var end=a.lerp(b,float(i+1)/num)
		var h0=_yard_height(elevation,start);var h1=_yard_height(elevation,end)
		var h=.94 if design=="rail" else height
		var lip=(.50 if design=="rail" else -.05)
		var foot0=_point(start,h0+lip);var foot1=_point(end,h1+lip)
		var top0=_point(start,h0+h);var top1=_point(end,h1+h)
		_quad(foot0+n*thick,foot1+n*thick,top1+n*thick,top0+n*thick,n,wall,tag)
		_quad(foot1-n*thick,foot0-n*thick,top0-n*thick,top1-n*thick,-n,wall.darkened(.03),tag)
		_quad(top0+n*thick,top1+n*thick,top1-n*thick,top0-n*thick,Vector3.UP,wall.darkened(.09),tag)
		if design!="rail":
			_quad(top0+n*.025+n*thick+Vector3.UP*.065,top1+n*.025+n*thick+Vector3.UP*.065,top1-n*.025-n*thick+Vector3.UP*.065,top0-n*.025-n*thick+Vector3.UP*.065,Vector3.UP,wall.lightened(.10))
	# Two end posts, one closed prism each; no unseen double cap prism.
	for q in [a,b]:
		var q2:Vector2=q
		var p=_point(q2,_yard_height(elevation,q2))
		_shell_rect(p+Vector3.UP*(height*.50+.025),t,n,.27,height+.16,.32,wall.darkened(.08),tag)
	z.phys.append_array(_phys)
	_solid=false;_stats.yard_borders+=1
	_stats.yard_border_m+=length
	# A few near-only rusted brackets on street-facing concrete caps.
	if key%3==0:
		_slot=1
		var p=_point(a,ys+height*.82)+n*.19
		_face(p,t,n,.146,.058,Color("716d5e"))

func _mesh(b:Dictionary)->ArrayMesh:
	var ar=[];ar.resize(Mesh.ARRAY_MAX)
	ar[Mesh.ARRAY_VERTEX]=PackedVector3Array(b.v)
	ar[Mesh.ARRAY_NORMAL]=PackedVector3Array(b.n)
	ar[Mesh.ARRAY_COLOR]=PackedColorArray(b.c)
	ar[Mesh.ARRAY_TEX_UV]=PackedVector2Array(b.u)
	ar[Mesh.ARRAY_TEX_UV2]=PackedVector2Array(b.t)
	var m=ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,ar)
	m.surface_set_material(0,_mat)
	return m

func build(records:Array,elevation:Callable=Callable(),excluded_ids:Array=[],yard_options:Dictionary={})->Dictionary:
	# Reentrant API: only clear children owned by this module; no effects on surrounding OROM map.
	for ch in get_children():
		if ch.has_meta("yoz_exterior_zone"): remove_child(ch);ch.free()
	_cells.clear()
	_yard_options=yard_options
	_stats={"buildings":0,"storeys_1":0,"storeys_2":0,"outbuildings":0,"dwellings":0,"skipped_excluded":0,"skipped_invalid":0,"duplicates":0,"cells":0,"base_triangles":0,"detail_triangles":0,"collision_triangles":0,"surfaces":0,"detail_distance_m":NEAR_DISTANCE,"yard_borders":0,"yard_aprons":0,"yard_border_m":0.}
	var excluded={};var seen={}
	for e in excluded_ids: excluded[str(e)]=true
	_mat.shader=SHADER
	var bins={}
	for row in records:
		if typeof(row)!=TYPE_DICTIONARY or not row.has("id"): _stats.skipped_invalid+=1;continue
		var id=str(row.id)
		if excluded.has(id): _stats.skipped_excluded+=1;continue
		var ring=row.get("footprint",[])
		if typeof(ring)!=TYPE_ARRAY and typeof(ring)!=TYPE_PACKED_VECTOR2_ARRAY: _stats.skipped_invalid+=1;continue
		if ring.size()<3: _stats.skipped_invalid+=1;continue
		var xz=Vector2.ZERO
		var nv=0
		for p in ring:
			if typeof(p)==TYPE_VECTOR2 and p.is_finite(): xz+=p;nv+=1
			elif typeof(p)==TYPE_ARRAY and p.size()==2 and _valid_number(p[0]) and _valid_number(p[1]): xz+=Vector2(p[0],p[1]);nv+=1
		if nv<3: _stats.skipped_invalid+=1;continue
		var k=Vector2i(floori(xz.x/(nv*CELL)),floori(xz.y/(nv*CELL)))
		if not bins.has(k):bins[k]=[]
		bins[k].append(row)
	var ys:={}
	for prop in ["borders","gate_aprons"]:
		var apron=(prop=="gate_aprons")
		for item in _yard_options.get(prop,[]):
			var c=(_xz_for(item.points[0])+_xz_for(item.points[1]))*.5
			var k=Vector2i(floori(c.x/CELL),floori(c.y/CELL))
			if not bins.has(k):bins[k]=[]
			if not ys.has(k):ys[k]=[]
			ys[k].append([item,apron])
	for k in bins:
		for row in bins[k]:
			var id=str(row.id)
			if seen.has(id):_stats.duplicates+=1; continue
			if not _one(row,elevation,k):_stats.skipped_invalid+=1;continue
			seen[id]=true
		for entry in ys.get(k,[]): _yard_add(entry[0],k,elevation,entry[1])
		if not _cells.has(k):continue
		var zone=_cells[k]
		if not zone.bags[0].v.size():continue
		var group=Node3D.new();group.name="ShellCell_%d_%d"%[k.x,k.y]
		group.set_meta("yoz_exterior_zone",true);group.position=Vector3(k.x*CELL,0,k.y*CELL)
		add_child(group);_stats.cells+=1
		for i in 2:
			var bag=zone.bags[i]
			if bag.v.is_empty(): continue
			var vis=MeshInstance3D.new();vis.name="Envelopes" if i==0 else "FacadeNear"
			vis.mesh=_mesh(bag)
			if i==1: vis.visibility_range_end=NEAR_DISTANCE+CELL*.7072;vis.visibility_range_end_margin=8.;vis.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			group.add_child(vis)
			_stats["base_triangles" if i==0 else "detail_triangles"]+=bag.v.size()/3
			_stats.surfaces+=1
		if not zone.phys.is_empty():
			var body=StaticBody3D.new();body.name="ClosedShell"
			var shape=ConcavePolygonShape3D.new();shape.backface_collision=true;shape.set_faces(PackedVector3Array(zone.phys))
			var hit=CollisionShape3D.new();hit.shape=shape
			body.add_child(hit);group.add_child(body)
			_stats.collision_triangles+=zone.phys.size()/3
		_cells.erase(k); _surfs=[]; _phys=PackedVector3Array()
	_cells.clear(); _surfs=[]; _phys=PackedVector3Array()
	return _stats.duplicate()

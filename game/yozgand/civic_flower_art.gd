extends RefCounted
## Small real three-dimensional cultivated flowers and leaves. All stems
## and petals stay inside existing flower box/bed footprints, no contacts.
const LEAVES:=[Color("#46703c"),Color("#6c8c43"),Color("#81964a")]
const BLOSSOMS:=[Color("#d97853"),Color("#e5be53"),Color("#b07d9f"),Color("#e5d6aa"),Color("#dc9151")]

static func blade(art:RefCounted,root:Vector3,tip:Vector3,width:float,tone:Color)->void:
 var d:=tip-root;var across:=Vector3(d.z,0.,-d.x).normalized()
 if across.length_squared()<.01:across=Vector3.RIGHT
 var core:=root.lerp(tip,.54)+Vector3.UP*.018
 var l:=core-across*width;var r:=core+across*width
 # Central vein and folded leaf lamina catch actual daylight from different
 # directions. Both sides are visible, as the existing mesh material is not.
 for sign_:float in [-1.,1.]:
  if sign_<0.:
   art.triangle(root,l,core,tone.darkened(.09));art.triangle(l,tip,core,tone)
   art.triangle(root,core,r,tone.lightened(.06));art.triangle(r,core,tip,tone)
  else:
   art.triangle(core,l,root,tone.darkened(.13));art.triangle(core,tip,l,tone.darkened(.08))
   art.triangle(r,core,root,tone.darkened(.13));art.triangle(tip,core,r,tone.darkened(.08))

static func head(art:RefCounted,center:Vector3,axis:Vector3,rad:float,color:Color,petals:int,phase:float)->void:
 var tx:=axis.cross(Vector3.FORWARD).normalized()
 if tx.length_squared()<.01:tx=Vector3.RIGHT
 var tz:=tx.cross(axis).normalized()
 for p in petals:
  var th:=phase+float(p)*TAU/petals
  var ortho:=tx*cos(th)+tz*sin(th);var tangent:=tx*-sin(th)+tz*cos(th)
  # Individual concave petal, folded in two lobes, not a colored tube.
  var stem:=center+ortho*rad*.14
  var inner:=center+ortho*rad*.46+axis*rad*.07
  var tip:=center+ortho*rad+axis*rad*.25+tangent*rad*.09
  var left:=inner+tangent*rad*.36-axis*rad*.11
  var right:=inner-tangent*rad*.36-axis*rad*.11
  var tone:=color.lerp(Color("#b95f49"),.06*(p%3))
  art.triangle(stem,left,inner,tone.darkened(.12));art.triangle(stem,inner,right,tone.darkened(.09))
  art.triangle(inner,left,tip,tone);art.triangle(inner,tip,right,tone.lightened(.09))
  art.triangle(inner,tip,left,tone.darkened(.20));art.triangle(inner,right,tip,tone.darkened(.18))
 art.rod(center-axis*.015,center+axis*.019,rad*.27,Color("#b29a51"),"matte",7,rad*.19)

static func plant(art:RefCounted,p:Vector3,seed:int,scale:float,flower:int)->void:
 var rng:=RandomNumberGenerator.new();rng.seed=seed
 var height:=rng.randf_range(.23,.39)*scale
 var slant:=Vector3(rng.randf_range(-.045,.045),0.,rng.randf_range(-.045,.045))*scale
 var top:=p+Vector3.UP*height+slant
 var stem:=Color("#66804a")
 art.rod(p,top,.009*scale,stem,"matte",5,.005*scale)
 for k in 7:
  var angle:=float(k)*2.39996+rng.randf_range(-.22,.22)
  var dir:=Vector3(cos(angle),0.,sin(angle))
  var anchor:=p+Vector3.UP*(height*(.1+float(k%4)*.15))
  var tip:=anchor+dir*rng.randf_range(.09,.165)*scale+Vector3.UP*rng.randf_range(.055,.127)*scale
  blade(art,anchor,tip,rng.randf_range(.021,.041)*scale,LEAVES[k%3])
 if flower>=0:
  var axis:=Vector3.UP+slant*2.
  head(art,top,axis.normalized(),rng.randf_range(.045,.067)*scale,BLOSSOMS[flower%BLOSSOMS.size()],rng.randi_range(5,8),rng.randf()*TAU)
  if seed%3==0:
   var bud:=top-Vector3.UP*.07+Vector3(.063,.026,-.014)*scale
   art.rod(p.lerp(top,.62),bud,.006*scale,stem,"matte",4,.004*scale)
   head(art,bud,Vector3(.28,.95,-.10).normalized(),.037*scale,BLOSSOMS[(flower+1)%BLOSSOMS.size()],5,.6)

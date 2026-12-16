extends RefCounted
## The original producer supplies the shell, BoneAttachment3D sockets and named metric bone tree.
const Body = preload("../producer/rig.gd")
const SILL_HOLD_START := 0.26
const SILL_HOLD_END := 0.34
## Conservative authored outsole footprint plus a fixed synthetic sill patch.
const SILL_PLUS_BOOT := Vector2(0.121,0.205)
const TOL := 0.002

func calc_basis(up_axis: Vector3) -> Basis:
    var y := up_axis.normalized()
    var x := Vector3.RIGHT - y * y.x
    if x.length_squared() < 0.00001:
        x = Vector3.FORWARD - y * Vector3.FORWARD.dot(y)
    x = x.normalized()
    return Basis(x,y,x.cross(y).normalized())

func links(begin: Vector3, end: Vector3, a: float, b: float, to_bend: Vector3) -> PackedVector3Array:
    var difference := end - begin
    var d := clampf(difference.length(), absf(a-b) + 0.0001, a+b - 0.0001)
    var axis := difference.normalized() if difference.length_squared() > 0.00001 else Vector3.DOWN
    var bend := (to_bend - axis * to_bend.dot(axis)).normalized()
    if bend.length_squared() < 0.5:
        bend = (Vector3.RIGHT - axis * axis.x).normalized()
    var along := (a*a - b*b + d*d) / (2*d)
    return PackedVector3Array([begin + along*axis + sqrt(maxf(a*a-along*along,0))*bend, begin+d*axis])

func leg(body: Body, i: int, hip: Vector3, ankle: Vector3, bend: Vector3, boot: Basis) -> void:
    var j := 11 + i*4
    var p := links(hip, ankle, Body.L_THIGH, Body.L_SHIN, bend)
    body.bone_world(j,hip,calc_basis(hip-p[0]))
    body.bone_world(j+1,p[0],calc_basis(p[0]-p[1]))
    body.bone_world(j+2,p[1],boot)
    body.bone_world(j+3,p[1]+boot*Body.REST[j+3],boot)

func arm(body: Body, i: int, shoulder: Vector3, hand: Vector3, bend: Vector3, palm: Basis) -> void:
    var j := 5+i*3
    var p := links(shoulder,hand,Body.L_ARM,Body.L_FOREARM,bend)
    body.bone_world(j,shoulder,calc_basis(shoulder-p[0]))
    body.bone_world(j+1,p[0],calc_basis(p[0]-p[1]))
    body.bone_world(j+2,p[1],palm)

func top(body: Body, hips: Vector3, torso: Basis, chest_basis: Basis, head_basis: Basis) -> Vector3:
    body.bone_world(0,hips)
    body.bone_world(1,hips+torso*Vector3(0,0.13,0),torso)
    var chest := hips+torso*Vector3(0,0.36,0)
    body.bone_world(2,chest,chest_basis)
    var neck := chest+chest_basis*Vector3(0,0.188,0)
    body.bone_world(3,neck,torso)
    body.bone_world(4,neck+torso*Vector3(0,0.068,0),head_basis)
    return chest

func swim(body: Body, rest: Array[Transform3D], y: float, phase: float, weight_in: float, effort: float) -> void:
    var w := smoothstep(0,1,weight_in)
    var beat := sin(phase*TAU)
    var hips := rest[0].origin.lerp(Vector3(0,y-0.103+beat*0.013,0.215),w)
    var torso := Basis(Vector3.RIGHT, -1.404*w)
    var chest_basis := torso*Basis(Vector3.UP, beat*0.165*w)
    var chest := top(body,hips,torso,chest_basis,
        Basis(Vector3.RIGHT,-0.27*w)*Basis(Vector3.UP,0.14*w*beat))
    for i in 2:
        var side := -1.0 if i == 0 else 1.0
        var q := fposmod(phase+0.5*i,1.0)
        var hip := hips+Vector3(side*0.101,0,0)
        var boot := Basis(Vector3.RIGHT,1.12*w)
        var a := rest[13+4*i].origin.lerp(hip+Vector3(side*0.036,-0.173+
            (0.070+0.027*effort)*sin(TAU*2.0*phase)*side,0.791),w)
        leg(body,i,hip,a,Vector3.FORWARD.lerp(Vector3.DOWN,w),boot)
        var shoulder := chest+chest_basis*Vector3(side*0.204,0.125,0)
        var front := -0.474
        var back := 0.365
        var power := clampf(q/0.55,0,1)
        var recover := clampf((q-0.55)/0.45,0,1)
        var z := lerpf(front,back,smoothstep(0,1,power))+lerpf(0,front-back,smoothstep(0,1,recover))
        var yy := -0.196*sin(PI*power)+0.254*sin(PI*recover)
        var spread := 0.059+0.105*sin(PI*recover)
        var wrist := rest[7+3*i].origin.lerp(shoulder+Vector3(side*spread,yy,z),w)
        var angle := 1.20*w*cos(TAU*(q-0.06))
        arm(body,i,shoulder,wrist,Vector3(side*0.42,-0.55,-0.59),Basis(Vector3.RIGHT,angle))
    body.apply()

func arc(a: Vector3, b: Vector3, t: float, rise: float) -> Vector3:
    var s := smoothstep(0,1,t)
    return a.lerp(b,s)+Vector3.UP*(rise*4.0*s*(1.0-s))

func over(a: Vector3, middle: Vector3, b: Vector3, t: float, lift_before: float, lift_after: float) -> Vector3:
    if t < SILL_HOLD_START:
        return arc(a,middle,t/SILL_HOLD_START,lift_before)
    if t <= SILL_HOLD_END:
        return middle
    return arc(middle,b,(t-SILL_HOLD_END)/(1-SILL_HOLD_END),lift_after)

func seat(body: Body, rest: Array[Transform3D], coords: PackedVector3Array, p: float) -> void:
    var surface := coords[1]
    var brace := coords[3]
    var side := signf(surface.x)
    var hips := seat_hips(rest,coords,p)
    var angle := -0.18*pow(sin(PI*p),2)-0.07*smoothstep(0.52,1.0,p)
    var lean := Basis(Vector3.RIGHT,angle)*Basis(Vector3.FORWARD,side*0.075*sin(PI*p))
    var chest := top(body,hips,lean,lean,Basis(Vector3.UP,side*0.24*sin(PI*p)))
    for i in 2:
        var leg_side := -1.0 if i == 0 else 1.0
        var lead := leg_side == side
        var hip := hips+Vector3(leg_side*0.101,0,0)
        var ankle := seat_ankle(rest,coords,p,i)
        leg(body,i,hip,ankle,Vector3.FORWARD,Basis.IDENTITY)
        var shoulder := chest+lean*Vector3(leg_side*0.204,0.125,0)
        var thigh := body.pose_globals[11+4*i]
        var lap := thigh*Vector3(0,-0.28,-0.068)-Body.GRIP_OFFSET
        var wrist := rest[7+3*i].origin.lerp(lap,smoothstep(0.59,1.0,p))
        if lead:
            var grip := smoothstep(0.02,0.20,p)*(1.0-smoothstep(0.49,0.69,p))
            wrist = wrist.lerp(brace-Body.GRIP_OFFSET,grip)
        arm(body,i,shoulder,wrist,Vector3(leg_side*0.42,0,1),Basis.IDENTITY)
    body.apply()


func seat_hips(rest: Array[Transform3D], coords: PackedVector3Array, p: float) -> Vector3:
    var target := coords[1]-Body.SEAT_OFFSET
    var hips := rest[0].origin.lerp(target,smoothstep(0.03,0.94,p))
    hips.y = maxf(target.y, hips.y-0.033*pow(sin(PI*p),2))
    return hips

func seat_ankle(rest: Array[Transform3D], coords: PackedVector3Array, p: float, i: int) -> Vector3:
    var side := -1.0 if i == 0 else 1.0
    var lead := side == signf(coords[1].x)
    var outer := rest[13+4*i].origin
    var sill := coords[0]-Body.SOLE_OFFSET
    var well := coords[2]+Vector3(side*0.116,0,0)-Body.SOLE_OFFSET
    # Lead foot reaches the well before the trailing foot lifts from outside.
    var travel := clampf((p-(0.0 if lead else 0.60))/(0.58 if lead else 0.40),0.0,1.0)
    return over(outer,sill,well,travel,0.150 if lead else 0.165,0.141)

func sampled_seat_clearance(rest: Array[Transform3D], coords: PackedVector3Array,
        has_blocker: bool, blocker: AABB) -> bool:
    var sill := coords[0]
    for sample in 181:
        var p := float(sample)/180.0
        var hips := seat_hips(rest,coords,p)
        if has_blocker and AABB(hips-Vector3(0.185,0.115,0.125),Vector3(0.37,0.23,0.25)).intersects(blocker):
            return false
        for i in 2:
            var side := -1.0 if i == 0 else 1.0
            var hip := hips+Vector3(side*0.101,0,0)
            var k := links(hip,seat_ankle(rest,coords,p,i),Body.L_THIGH,Body.L_SHIN,Vector3.FORWARD)
            var sole := k[1]+Body.SOLE_OFFSET
            if has_blocker and AABB(sole-Vector3(0.066,0,0.129),Vector3(0.132,0.114,0.258)).intersects(blocker):
                return false
            if sole.y < -TOL or (absf(sole.x-sill.x) <= SILL_PLUS_BOOT.x
                and absf(sole.z-sill.z) <= SILL_PLUS_BOOT.y and sole.y < sill.y-TOL):
                return false
    return true

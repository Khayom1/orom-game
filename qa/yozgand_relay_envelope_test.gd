extends SceneTree
const Box=preload("res://game/yozgand/district_relay_box.gd")
const Protocol=preload("res://game/yozgand/district_room_protocol.gd")
const ROUTE:="aabbccddeeff001122334455"
var checks:=0
var bad:=0

func _initialize()->void:
	var invite:=Protocol.new_invite()
	verify(Protocol.valid_invite(invite) and invite.length()==101,"new full private invite parses")
	verify(Protocol.valid_code(invite.left(36)) and not Protocol.valid_invite(invite.left(36)),"admission token is not a full private invite")
	verify(Protocol.canonical_invite(" "+invite.to_lower()+" ")==invite,"pasted value normalized")
	verify(not Protocol.valid_invite(invite.left(100)+"G"),"nonhex secret fails closed")
	var key:=Crypto.new().generate_random_bytes(32)
	var host:=Box.new();var guest:=Box.new();var another:=Box.new();var wrong_key:=Box.new()
	verify(host.setup(key,ROUTE,1,2) and guest.setup(key,ROUTE,2,1),"derive direction-specific per reservation keys")
	verify(another.setup(key,"112233445566778899aabbcc",2,1),"fresh reservation has independent context")
	verify(wrong_key.setup(Crypto.new().generate_random_bytes(32),ROUTE,2,1),"wrong invite can initialize but cannot read")
	var plain:="fixture microphone body should not be delivered plaintext".to_utf8_buffer()
	var one:=host.seal(plain,5,0)
	var two:=host.seal(plain,5,0)
	verify(one!=two and one.size()>=Box.MIN_FRAME and one.size()<=Box.MAX_FRAME,"unique same-payload frames and bounds")
	verify(one[0]==0x4f and one[1]==1 and one[2]==2 and one[3]==5 and one[4]==0 and one.slice(5,17)==ROUTE.hex_decode(),"broker header only explicit metadata")
	verify(not "fixture microphone body" in one.get_string_from_ascii(),"broker message carries ciphertext, not the body")
	verify(another.open(one).is_empty(),"other reservation rejected")
	verify(wrong_key.open(one).is_empty(),"wrong recipient key rejected")
	for i in one.size():
		var tampered:=one.duplicate()
		tampered[i]^=1
		verify(guest.open(tampered).is_empty(),"tampered bounded frame rejected byte "+str(i))
	verify(guest.open(one)==plain,"valid frame still accepted after tamper including bogus sequence")
	verify(guest.open(one).is_empty(),"same frame replay discarded")
	verify(guest.open(two)==plain,"next frame accepted")
	var reverse:=guest.seal(plain,0,2)
	verify(host.open(reverse)==plain and guest.open(reverse).is_empty(),"reverse direction only decrypts at intended endpoint")
	var full:=PackedByteArray()
	full.resize(1200);full.fill(245)
	var limit:=host.seal(full,7,1)
	verify(limit.size()<=Box.MAX_FRAME and guest.open(limit)==full,"maximum Godot packet survives encrypted transport")
	full.resize(1201)
	verify(host.seal(full,7,1).is_empty(),"oversize packet denied before encryption")
	verify(host.seal(plain,8,1).is_empty() and host.seal(plain,0,3).is_empty(),"unsupported channel and transfer mode denied")
	verify(guest.open(one.slice(0,50)).is_empty(),"short envelope rejected")
	print("OROM_RELAY_ENVELOPE ",checks-bad,"/",checks)
	quit(1 if bad else 0)

func verify(ok:bool,label:String)->void:
	checks+=1
	if not ok:bad+=1;printerr("FAIL ",label)

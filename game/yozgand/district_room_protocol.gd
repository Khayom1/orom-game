extends RefCounted
## Versioned room signaling only. Game/voice runs on WebRTC data channels.
const ONLINE_ENDPOINT_SETTING := "orom/private_rooms/signaling_endpoint"
const ONLINE_STUN_SETTING := "orom/private_rooms/enable_free_stun"
const PUBLIC_STUN := "stun:stun.cloudflare.com:3478"
const PREFIX := "OR2-"
const LIMIT := 14000
const MAX_SDP := 12000
const MAX_CANDIDATE := 680
const MAX_GUESTS := 2

static func room_code()->String:
	var random:=Crypto.new().generate_random_bytes(16)
	return PREFIX+random.hex_encode().to_upper() if random.size()==16 else ""

static func valid_code(code:String)->bool:
	if code.length()!=36 or not code.begins_with(PREFIX):return false
	var hex:=code.trim_prefix(PREFIX)
	return hex.is_valid_hex_number(false) and hex.hex_decode().size()==16 and hex.hex_decode().hex_encode().to_upper()==hex

static func canonical(raw:String)->String:
	if raw.length()>44:return ""
	var code:=raw.strip_edges().to_upper()
	return code if valid_code(code) else ""

const INVITE_LENGTH:=101

static func new_invite()->String:
	var admission:=room_code()
	var secret:=Crypto.new().generate_random_bytes(32)
	return admission+"-"+secret.hex_encode().to_upper() if valid_code(admission) and secret.size()==32 else ""

static func valid_invite(value:String)->bool:
	if value.length()!=INVITE_LENGTH or value.substr(36,1)!="-" or not valid_code(value.left(36)):return false
	var hex:=value.substr(37)
	return hex.is_valid_hex_number(false) and hex.hex_decode().size()==32 and hex.hex_decode().hex_encode().to_upper()==hex

static func canonical_invite(raw:String)->String:
	if raw.length()>114:return ""
	var token:=raw.strip_edges().to_upper()
	return token if valid_invite(token) else ""

# Trusted, release-time configuration only. No URL input, redirects, port
# override, query/fragment, or IP literals. Invalid explicit config fails closed.
static func valid_wss_endpoint(url:String)->bool:
	if url.length()>265 or not url.begins_with("wss://") or not url.ends_with("/v1/room"):return false
	var host:=url.trim_prefix("wss://").trim_suffix("/v1/room")
	if host.length()>253 or host.is_valid_ip_address() or host.begins_with("localhost."):return false
	var labels:=host.split(".",true)
	if labels.size()<2 or labels[-1] in ["local","localhost","test","invalid","internal"]:return false
	for label:String in labels:
		if label.length()<1 or label.length()>63 or label.begins_with("-") or label.ends_with("-"):return false
		for i in label.length():
			var ch:=label.unicode_at(i)
			if not (ch>=97 and ch<=122 or ch>=48 and ch<=57 or ch==45):return false
	return labels[-1].unicode_at(0)>=97 and labels[-1].unicode_at(0)<=122

static func signaling_endpoint()->String:
	var configured:Variant=ProjectSettings.get_setting(ONLINE_ENDPOINT_SETTING,"")
	if not configured is String:return ""
	if not configured.is_empty():return configured if valid_wss_endpoint(configured) else ""
	return ""

static func public_address(ip:String)->bool:
	if not ip.is_valid_ip_address() or "%" in ip:return false
	if ":" in ip:
		var v6:=ip.split(":")
		var first:=v6[0].hex_to_int()
		if first<0x2000 or first>0x3fff:return false
		var second:=v6[1].hex_to_int()
		# Documentation, transition/tunnelling and IPv6 special assignments.
		if first==0x2001 and (second<=0x01ff or second==0x0db8):return false
		return first!=0x2002 and first!=0x3fff
	var v4:=ip.split(".")
	if v4.size()!=4:return false
	for item:String in v4:
		if str(item.to_int())!=item:return false
	var a:=v4[0].to_int()
	var b:=v4[1].to_int()
	var c:=v4[2].to_int()
	if a==0 or a==10 or a==127 or a>=224 or a==100 and b>=64 and b<=127:return false
	if a==169 and b==254 or a==172 and b>=16 and b<=31 or a==192 and b==168:return false
	if a==192 and (b==0 and c in [0,2] or b==88 and c==99):return false
	if a==198 and (b in [18,19] or b==51 and c==100) or a==203 and b==0 and c==113:return false
	return true

static func _safe_candidate(candidate:String,public_path:bool,allow_srflx:bool)->bool:
	if candidate.length()>MAX_CANDIDATE or not candidate.begins_with("candidate:") or "\r" in candidate or "\n" in candidate:return false
	var p:=candidate.split(" ",false)
	if p.size()<8 or p[1]!="1" or p[2].to_lower()!="udp" or p[6]!="typ":return false
	if p[7]!="host" and not (public_path and allow_srflx and p[7]=="srflx"):return false
	if not p[5].is_valid_int() or p[5].to_int()<1 or p[5].to_int()>65535:return false
	if public_path:return p[5].to_int()>=1024 and public_address(p[4])
	return p[4].is_valid_ip_address()

# RFC 8839 §5.1: related address/port are diagnostic. Mask them so the
# approved Internet broker and friend do not get a private RFC1918 base.
static func redact_candidate(candidate:String)->String:
	var fields:=candidate.split(" ",false)
	if fields.size()<8 or fields[7]!="srflx":return candidate
	var clean:=PackedStringArray(fields.slice(0,8))
	clean.append_array(PackedStringArray(["raddr","::" if ":" in fields[4] else "0.0.0.0","rport","9"]))
	for i in range(8,fields.size()-1,2):
		if fields[i] not in ["raddr","rport"]:clean.append(fields[i]);clean.append(fields[i+1])
	return " ".join(clean)

static func redact_sdp(sdp:String)->String:
	var lines:=sdp.split("\n",true)
	for i in lines.size():
		var line:=lines[i]
		if line.begins_with("a=candidate:"):
			var suffix:="\r" if line.ends_with("\r") else ""
			lines[i]="a="+redact_candidate(line.trim_prefix("a=").trim_suffix("\r"))+suffix
	return "\n".join(lines)

static func safe_signal(data:Dictionary,public_path:bool=false,allow_srflx:bool=false)->bool:
	match str(data.get("op","")):
		"sdp":
			if data.size()!=3 or str(data.get("kind","")) not in ["offer","answer"] or not data.get("sdp") is String:return false
			var sdp:String=data.sdp
			if sdp.length()>MAX_SDP or not sdp.begins_with("v=0") or not "m=application " in sdp or "m=video" in sdp or "m=audio" in sdp:return false
			for line:String in sdp.replace("\r","").split("\n",false):
				if line.begins_with("m=") and not line.begins_with("m=application "):return false
				if line.begins_with("a=candidate:") and not _safe_candidate(line.trim_prefix("a="),public_path,allow_srflx):return false
				if line.begins_with("a=remote-candidates:"):return false
			return true
		"ice":
			return data.size()==4 and data.get("mid") is String and data.mid.length()<=32 and typeof(data.get("index")) in [TYPE_INT,TYPE_FLOAT] and float(data.index)==0.0 and data.get("candidate") is String and _safe_candidate(data.candidate,public_path,allow_srflx)
	return false

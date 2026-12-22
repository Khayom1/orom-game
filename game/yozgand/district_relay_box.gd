extends RefCounted
## Per-reservation and per-direction, authenticated encrypted packet framing.
## Broker can check the clear transport header but never receives this key.
const MAGIC:=0x4f
const HEADER:=17
const TAG:=32
const IV_PLUS_SEQUENCE:=24
const MIN_FRAME:=HEADER+IV_PLUS_SEQUENCE+16+TAG
const MAX_PAYLOAD:=1200
const MAX_FRAME:=1536
var _crypto:=Crypto.new()
var _tx_enc:=PackedByteArray()
var _tx_mac:=PackedByteArray()
var _rx_enc:=PackedByteArray()
var _rx_mac:=PackedByteArray()
var _route:=PackedByteArray()
var _local:=0
var _remote:=0
var _tx:=0
var _rx:=0

func setup(secret:PackedByteArray,route:String,local:int,remote:int)->bool:
	if secret.size()!=32 or route.length()!=24 or not route.is_valid_hex_number(false) or local<1 or local>3 or remote<1 or remote>3 or local==remote:return false
	var binary:=route.hex_decode()
	if binary.size()!=12 or binary.hex_encode()!=route:return false
	_route=binary;_local=local;_remote=remote;_tx=0;_rx=0
	_tx_enc=_derive(secret,"enc",local,remote)
	_tx_mac=_derive(secret,"mac",local,remote)
	_rx_enc=_derive(secret,"enc",remote,local)
	_rx_mac=_derive(secret,"mac",remote,local)
	return _tx_enc.size()==32 and _tx_mac.size()==32 and _rx_enc.size()==32 and _rx_mac.size()==32

func _derive(secret:PackedByteArray,purpose:String,src:int,dst:int)->PackedByteArray:
	var info:=("OROM-relay-etm-v1/"+purpose+"/").to_utf8_buffer()
	info.append_array(_route)
	info.append(src);info.append(dst)
	return _crypto.hmac_digest(HashingContext.HASH_SHA256,secret,info)

func seal(payload:PackedByteArray,channel:int,transfer:int)->PackedByteArray:
	if payload.is_empty() or payload.size()>MAX_PAYLOAD or _tx_mac.size()!=32 or channel<0 or channel>7 or transfer<0 or transfer>2 or _tx>=9223372036854775807:return PackedByteArray()
	var iv:=_crypto.generate_random_bytes(16)
	if iv.size()!=16:return PackedByteArray()
	var aes:=AESContext.new()
	if aes.start(AESContext.MODE_CBC_ENCRYPT,_tx_enc,iv)!=OK:return PackedByteArray()
	var padded:=payload.duplicate()
	var n:=16-padded.size()%16
	for i in n:padded.append(n)
	var ciphertext:=aes.update(padded)
	aes.finish()
	if ciphertext.size()!=padded.size():return PackedByteArray()
	_tx+=1
	var frame:=PackedByteArray([MAGIC,_local,_remote,channel,transfer])
	frame.append_array(_route)
	frame.resize(HEADER+8)
	frame.encode_s64(HEADER,_tx)
	frame.append_array(iv)
	frame.append_array(ciphertext)
	var tag:=_crypto.hmac_digest(HashingContext.HASH_SHA256,_tx_mac,frame)
	if tag.size()!=TAG:return PackedByteArray()
	frame.append_array(tag)
	return frame if frame.size()<=MAX_FRAME else PackedByteArray()

func open(frame:PackedByteArray)->PackedByteArray:
	var size:=frame.size()
	if size<MIN_FRAME or size>MAX_FRAME or _rx_mac.size()!=32 or frame[0]!=MAGIC or frame[1]!=_remote or frame[2]!=_local or frame[3]>7 or frame[4]>2 or frame.slice(5,HEADER)!=_route:return PackedByteArray()
	var seq:=frame.decode_s64(HEADER)
	if seq<=_rx:return PackedByteArray()
	var tag_at:=size-TAG
	var incoming_tag:=frame.slice(tag_at)
	var verify:=_crypto.hmac_digest(HashingContext.HASH_SHA256,_rx_mac,frame.slice(0,tag_at))
	if verify.size()!=TAG or not _crypto.constant_time_compare(verify,incoming_tag):return PackedByteArray()
	# Authenticate the complete clear header, sequence, IV and ciphertext
	# before decryption; malformed padding is never a network-visible oracle.
	var begin:=HEADER+IV_PLUS_SEQUENCE
	if (tag_at-begin)%16!=0:return PackedByteArray()
	var aes:=AESContext.new()
	if aes.start(AESContext.MODE_CBC_DECRYPT,_rx_enc,frame.slice(HEADER+8,begin))!=OK:return PackedByteArray()
	var data:=aes.update(frame.slice(begin,tag_at))
	aes.finish()
	if data.is_empty():return PackedByteArray()
	var n:=int(data[-1])
	if n<1 or n>16 or data.size()<=n or data.size()-n>MAX_PAYLOAD:return PackedByteArray()
	for i in n:
		if data[data.size()-1-i]!=n:return PackedByteArray()
	_rx=seq
	data.resize(data.size()-n)
	return data

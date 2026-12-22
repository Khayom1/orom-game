"""Exercise only a local real Workerd broker; E2E crypto is tested in client QA."""
from contextlib import ExitStack
import json, secrets
from websockets.sync.client import connect

WS="ws://127.0.0.1:27912/v1/room"
checks=0
def check(v,label):
    global checks
    assert v,label
    checks+=1;print("PASS",label)
def ws(role,code):
    return connect(WS,additional_headers={"X-OROM-Room":code,"X-OROM-Role":role,
                  "CF-Connecting-IP":"192.0.2.31"},open_timeout=5,close_timeout=1)
def put(sock,**doc):sock.send(json.dumps(doc))
def get(sock):return json.loads(sock.recv(timeout=4))
def nothing(sock,label):
    try:sock.recv(timeout=.25)
    except TimeoutError:check(True,label)
    else:raise AssertionError(label)
def setup(stack):
    code="OR2-"+secrets.token_hex(16).upper()
    h=stack.enter_context(ws("host",code))
    put(h,op="create")
    check(get(h)["capacity"]==2,"two guest slots")
    return h,code
def join(stack,h,code,slot):
    g=stack.enter_context(ws("guest",code));put(g,op="join",code=code)
    ack=get(g); route=ack["route"]
    check(ack["slot"]==slot and get(h)=={"op":"arrived","slot":slot,"route":route},"reservation and generation")
    return g,route
def enable(h,g,slot,route):
    put(h,op="relay",peer=slot,route=route)
    return get(h),get(g)
def binary(frm,to,route,mode=0):
    return bytes([0x4f,frm,to,5,mode])+bytes.fromhex(route)+secrets.token_bytes(80)
with ExitStack() as s:
    h,c=setup(s);g,r=join(s,h,c,2);g3,r3=join(s,h,c,3)
    g.send(binary(2,1,r));nothing(h,"relay unavailable until host authorizes current reservation")
    put(g,op="relay_request",peer=1,route=r)
    check(get(h)=={"op":"relay_request","from":2,"route":r},"guest may request only through its own host route")
    check(enable(h,g,2,r)==({"op":"relay","from":2,"route":r},{"op":"relay","from":1,"route":r}),"host authorizes fallback")
    check(enable(h,g3,3,r3)==({"op":"relay","from":3,"route":r3},{"op":"relay","from":1,"route":r3}),"second guest shares room lease")
    a=binary(2,1,r);g.send(a);check(h.recv(timeout=4)==a,"guest encrypted envelope carried byte-identically")
    a=binary(1,3,r3);h.send(a);check(g3.recv(timeout=4)==a,"host encrypted envelope reaches only intended peer")
    nothing(g,"somebody else's envelope is not readable here")
    # Flood only the bounded lossy lane, then check a reliable marker follows.
    for _ in range(280):h.send(binary(1,2,r))
    marker=binary(1,2,r,2);h.send(marker)
    seen=False
    for _ in range(281):
        if g.recv(timeout=4)==marker:seen=True;break
    check(seen,"reliable marker survives lossy lane pressure")

    g.send(binary(2,3,r));g.send(binary(1,3,r3));nothing(g3,"wrong route and forged source rejected")
    put(g,op="leave");check(get(h)["route"]==r,"drop releases only that generation")
    new,nr=join(s,h,c,2);check(nr!=r,"slot recycles with fresh route")
    h.send(binary(1,2,r));nothing(new,"stale generation envelope rejected")
    check(enable(h,new,2,nr)[1]["route"]==nr,"rejoin uses same allowed room window")
    put(h,op="leave");check(get(new)["op"]=="closed" and get(g3)["op"]=="closed","host end closes both slots")
for i in range(3):
    with ExitStack() as s:
        h,c=setup(s);g,r=join(s,h,c,2)
        check(enable(h,g,2,r)[0]["op"]=="relay","new room has bounded daily allocation")
with ExitStack() as s:
    h,c=setup(s);g,r=join(s,h,c,2)
    put(h,op="relay",peer=2,route=r)
    check(get(g)=={"op":"error","reason":"relay_limit"},"daily fallback exhaustion fails closed")
    check(get(h)["op"]=="departed","host unaffected when budget is exhausted")
print(f"OROM_RELAY_WORKER {checks}/{checks}")

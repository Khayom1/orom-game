"""Controlled one- or two-guest smoke check against the local Wrangler version."""
from contextlib import ExitStack
import hashlib
import json
import secrets
import sys
from websockets.sync.client import connect
from websockets.exceptions import InvalidStatus

url=sys.argv[1] if len(sys.argv)>1 else "ws://127.0.0.1:27896/v1/room"
assert url.startswith("ws://127.0.0.1:"), "Test only a controlled local instance"
code="OR2-"+secrets.token_hex(16).upper()
checks=0

def check(condition,label):
    global checks
    assert condition,label
    checks+=1
    print("PASS",label)

def ws(role,token=code):
    return connect(url,additional_headers={"X-OROM-Room":token,"X-OROM-Role":role,
                   "CF-Connecting-IP":"192.0.2.7"},open_timeout=5,close_timeout=1)

def put(socket,**value):socket.send(json.dumps(value))
def get(socket):return json.loads(socket.recv(timeout=4))

def nonexistent(role,token,label):
    try:
        socket=ws(role,token)
    except InvalidStatus as error:
        check(error.response.status_code==410,label)
    else:
        socket.close()
        raise AssertionError(label)

def join(socket,host,slot):
    put(socket,op="join",code=code)
    admitted=get(socket)
    check(admitted["op"]=="joined" and admitted["slot"]==slot,"guest receives distinct reservation")
    route=admitted["route"]
    check(len(route)==24 and get(host)=={"op":"arrived","slot":slot,"route":route},"host receives current slot generation")
    return route

nonexistent("guest",code,"room unavailable before host creates")
with ExitStack() as sessions:
    host=sessions.enter_context(ws("host"))
    put(host,op="create")
    created=get(host)
    cap=created["capacity"]
    check(cap in (1,2) and created=={"op":"created","room_hash":hashlib.sha256(code.encode()).hexdigest(),
          "slot":1,"capacity":cap},"durable host admits and returns only the invite hash")
    nonexistent("guest",code[:-1]+("F" if code[-1]!="F" else "0"),"wrong invite has no active room")
    guests={}
    for slot in range(2,2+cap):
        socket=sessions.enter_context(ws("guest"))
        guests[slot]=(socket,join(socket,host,slot))
    with ws("guest") as extra:
        put(extra,op="join",code=code)
        check(get(extra)=={"op":"error","reason":"full"},"one more guest than the configured limit is refused")
    socket,old_route=guests[2]
    host_ice=dict(op="ice",index=0,mid="0",candidate="candidate:1 1 UDP 2113937151 44.45.46.47 61234 typ srflx")
    put(socket,op="pcm",peer=1,data="samples")
    put(socket,**{**host_ice,"candidate":host_ice["candidate"].replace("srflx","relay")},peer=1,route=old_route)
    if cap==2:
        put(socket,**host_ice,peer=3,route=old_route)
    put(socket,**host_ice,peer=1,route=old_route)
    received=get(host)
    check(received["op"]=="ice" and received["candidate"]==host_ice["candidate"] and received["from"]==2,
          "host receives only valid signaling, not PCM or relay")
    if cap==2:
        second,second_route=guests[3]
        put(host,**host_ice,peer=3,route=second_route)
        check(get(second)["from"]==1,"second guest receives host, not guest-to-guest packet")
    put(socket,op="leave")
    check(get(host)=={"op":"departed","slot":2,"route":old_route},"only exiting reservation disappears")
    newest=sessions.enter_context(ws("guest"))
    new_route=join(newest,host,2)
    check(new_route!=old_route,"same slot gets fresh route on rejoin")
    put(host,op="discard",peer=2,route=old_route)
    put(host,**host_ice,peer=2,route=new_route)
    check(get(newest)["route"]==new_route,"stale discard cannot evict rejoined player")
    put(host,op="leave")
    check(get(newest)=={"op":"closed"},"host close revokes latest reservation")
    if cap==2:
        check(get(guests[3][0])=={"op":"closed"},"still connected third player also receives room close")
nonexistent("host",code,"closed room code cannot be recycled")
print(f"ONLINE_WORKER_LIVE {checks}/{checks}")

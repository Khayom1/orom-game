// Room signaling and optional E2E-encrypted WSS fallback. No TURN or plaintext relay.
// Staged disabled. No code, SDP, ICE, raw IP or messages logged or saved.
const CODE = /^OR2-[0-9A-F]{32}$/;
const ROUTE = /^[0-9a-f]{24}$/;
export const configuredGuests = env => env?.MAX_GUESTS==="2" ? 2 : 1;
const PENDING = 18000, ROOM_LIFE = 7200000;
const DAILY = 1000, NEW_PER_IP = 12, ACCESS_PER_IP = 36;
const encoder = new TextEncoder();
const h = (request, name) => request.headers.get(name) ?? "";
const only = (o, fields) => Object.keys(o).length === fields.length
  && fields.every(k => Object.hasOwn(o, k));
const plain = (o) => typeof o === "object" && o !== null && !Array.isArray(o);
const safeReply = (status) => new Response(null, {status, headers: {"Cache-Control":"no-store"}});
const hex = (bytes) => Array.from(bytes, b => b.toString(16).padStart(2, "0")).join("");
const hash = async (s) => hex(new Uint8Array(await crypto.subtle.digest("SHA-256", encoder.encode(s))));

const RELAY_LIFE=900000, RELAY_DAILY=4, ROOM_RATE=420;
export function relayFrame(data,me,active,now){
  if (!(data instanceof ArrayBuffer)||data.byteLength<65||data.byteLength>1536||!me.slot)return null;
  const b=new Uint8Array(data);
  if(b[0]!==0x4f||b[1]!==me.slot||b[3]>7||b[4]>2)return null;
  const target=active.get(b[2]);
  if(!target||(me.slot===1?b[2]<=1:b[2]!==1))return null;
  const guest=me.slot===1?target.me:me;
  return guest.relayUntil>now&&hex(b.slice(5,17))===guest.route?target.socket:null;
}
export function relayControl(data,me,active){
  if(!plain(data)||!only(data,["op","peer","route"])||!ROUTE.test(data.route))return null;
  const target=active.get(data.peer);
  if(!target)return null;
  if(data.op==="relay"&&me.slot===1&&data.peer>1&&target.me.route===data.route)return {target,guest:target.me};
  if(data.op==="relay_request"&&me.slot>=2&&data.peer===1&&me.route===data.route)return {target,guest:me,request:true};
  return null;
}

export function requestRole(request) {
  const url = new URL(request.url), role = h(request, "X-OROM-Role"), code = h(request,"X-OROM-Room");
  if (request.method!=="GET" || url.pathname!=="/v1/room" || url.search
      || h(request,"Upgrade").toLowerCase()!=="websocket"
      || !CODE.test(code) || !["host","guest"].includes(role)) return null;
  return {role, code};
}

export function candidateOK(value) {
  if (typeof value!=="string" || value.length>680
      || !/^candidate:[^\r\n]+$/u.test(value)) return false;
  const parts=value.trim().split(/\s+/u);
  return parts.length>=8 && parts[6]==="typ" && ["host","srflx"].includes(parts[7]);
}

// Slot 1 is the host. Slots 2..3 are signaling wire identifiers, independent
// of the game's car/avatar slots. The route ID is unique to one reservation,
// not to that reusable wire slot. Only the DO stamps or selects it.
export function signalPayload(data, from, expectedPeer, route) {
  if (!plain(data) || !ROUTE.test(route) || data.peer!==expectedPeer || data.route!==route) return null;
  if (data.op==="sdp" && only(data,["op","kind","sdp","peer","route"])
       && data.kind===(from===1?"offer":"answer")
       && typeof data.sdp==="string" && data.sdp.length<=12000 && data.sdp.startsWith("v=0")) {
    const lines=data.sdp.replaceAll("\r","").split("\n");
    const media=lines.filter(line=>line.startsWith("m="));
    if (media.length!==1 || !media[0].startsWith("m=application ")) return null;
    if (lines.some(line=>line.startsWith("a=remote-candidates:") ||
        line.startsWith("a=candidate:") && !candidateOK(line.slice(2)))) return null;
    return {op:"sdp",kind:data.kind,sdp:data.sdp,from,route};
  }
  if (data.op==="ice" && only(data,["op","mid","index","candidate","peer","route"])
       && typeof data.mid==="string" && /^[\w.-]{1,32}$/u.test(data.mid)
       && data.index===0 && candidateOK(data.candidate)) {
    return {op:"ice",mid:data.mid,index:0,candidate:data.candidate,from,route};
  }
  return null;
}

export function interact(data,me,active,capacity,joinApproved,nextRoute) {
  if (!plain(data)) return {drop:true};
  if (!me.slot) {
    if (me.role==="host" && data.op==="create" && only(data,["op"])) {
      return {slot:1,reply:{op:"created",room_hash:me.codeHash,slot:1,capacity}};
    }
    if (me.role==="guest" && joinApproved && data.op==="join" && only(data,["op","code"])) {
      const host=active.get(1);
      if (!host) return {reply:{op:"error",reason:"missing"},drop:true};
      let slot=0;
      for (let i=2;i<=capacity+1;i++) if (!active.has(i)) {slot=i;break;}
      if (!slot) return {reply:{op:"error",reason:"full"},drop:true};
      const route=nextRoute();
      if (!ROUTE.test(route)) return {reply:{op:"error",reason:"unavailable"},drop:true};
      return {slot,route,reply:{op:"joined",slot,route,capacity},forward:{op:"arrived",slot,route},to:host.socket};
    }
    return {reply:{op:"error",reason:"format"},drop:true};
  }
  if (data.op==="leave" && only(data,["op"])) return {drop:true};
  const target=active.get(data.peer);
  if (me.slot===1 && data.op==="discard" && only(data,["op","peer","route"])) {
    if (!target || data.peer===1 || target.me.route!==data.route) return {};
    return {forward:{op:"error",reason:"route"},to:target.socket,targetDrop:true};
  }
  // Hub/spoke signaling only. A guest cannot route SDP/ICE to another guest.
  if (!target || (me.slot===1 ? data.peer<=1 : data.peer!==1)) return {};
  const route=me.slot===1 ? target.me.route : me.route;
  const value=signalPayload(data,me.slot,data.peer,route);
  return value ? {forward:value,to:target.socket} : {};
}

export default {
  async fetch(request, env) {
    if (env.ENABLE_SIGNALING!=="1") return safeReply(503);
    const who=requestRole(request);
    if (!who) return safeReply(404);
    const ip=h(request,"CF-Connecting-IP");
    if (!ip || ip.length>64) return safeReply(403);
    try {
      const day=Math.floor(Date.now()/86400000);
      const budget=env.BUDGET.getByName("admission");
      // Salted IP hash (not raw address), generated inside trusted budget object.
      const allowed=await budget.fetch("https://orom-budget.invalid/internal/admit",{
        method:"POST",body:JSON.stringify({day,ip,role:who.role})
      });
      if (!allowed.ok) return safeReply(429);
      return await env.ROOM.getByName(await hash(who.code)).fetch(request);
    } catch {
      return safeReply(503);
    }
  }
};

export class Budget {
  constructor(ctx) {
    this.ctx=ctx;
    const sql=ctx.storage.sql;
    sql.exec("CREATE TABLE IF NOT EXISTS total (day INTEGER PRIMARY KEY, count INTEGER NOT NULL, salt TEXT NOT NULL)");
    sql.exec("CREATE TABLE IF NOT EXISTS relay_leases (day INTEGER NOT NULL, room TEXT NOT NULL, until_ms INTEGER NOT NULL, PRIMARY KEY(day,room))");
    sql.exec("CREATE TABLE IF NOT EXISTS clients (day INTEGER NOT NULL, id TEXT NOT NULL, count INTEGER NOT NULL, hosts INTEGER NOT NULL, PRIMARY KEY(day,id))");
  }

  async fetch(request) {
    const path=new URL(request.url).pathname;
    if(request.method!=="POST"||!["/internal/admit","/internal/relay"].includes(path))return safeReply(404);
    const body=await request.text();
    if (body.length>180) return safeReply(400);
    let input;
    try {input=JSON.parse(body);} catch {return safeReply(400);}
    if(path==="/internal/relay"){
      if(!plain(input)||!only(input,["room"])||!/^[a-f0-9]{64}$/.test(input.room))return safeReply(400);
      const now=Date.now(), day=Math.floor(now/86400000), sql=this.ctx.storage.sql;
      const until=this.ctx.storage.transactionSync(()=>{
        sql.exec("DELETE FROM relay_leases WHERE day < ?", day-1);
        const previous=[...sql.exec("SELECT until_ms FROM relay_leases WHERE room=? AND day>=? ORDER BY day DESC LIMIT 1",input.room,day-1)][0];
        if(previous)return previous.until_ms>now?previous.until_ms:0;
        if([...sql.exec("SELECT count(*) AS n FROM relay_leases WHERE day=?",day)][0].n>=RELAY_DAILY)return 0;
        const until=now+RELAY_LIFE;sql.exec("INSERT INTO relay_leases VALUES (?,?,?)",day,input.room,until);
        return until;
      });
      return until?Response.json({until},{headers:{"Cache-Control":"no-store"}}):safeReply(429);
    }
    if (!plain(input) || !only(input,["day","ip","role"])) return safeReply(400);
    return safeReply(await this.consume(input.day,input.ip,input.role) ? 204 : 429);
  }

  async consume(day,ip,role) {
    if (!Number.isInteger(day) || day!==Math.floor(Date.now()/86400000) || !["host","guest"].includes(role)
        || typeof ip!=="string" || ip.length>64) return false;
    const storage=this.ctx.storage, sql=storage.sql;
    const salt=storage.transactionSync(()=>{
      sql.exec("DELETE FROM total WHERE day < ?", day);
      sql.exec("DELETE FROM clients WHERE day < ?", day);
      const row=[...sql.exec("SELECT count,salt FROM total WHERE day=?",day)][0];
      if (row?.count>=DAILY) return "";
      if (row) return row.salt;
      const fresh=hex(crypto.getRandomValues(new Uint8Array(16)));
      sql.exec("INSERT INTO total VALUES (?,0,?)",day,fresh);
      return fresh;
    });
    if (!salt) return false;
    const id=await hash(salt+ip);
    return storage.transactionSync(()=>{
      const count=[...sql.exec("SELECT count FROM total WHERE day=?",day)][0]?.count ?? DAILY;
      const row=[...sql.exec("SELECT count,hosts FROM clients WHERE day=? AND id=?",day,id)][0];
      const isHost=Number(role==="host");
      if (count>=DAILY || (row?.count??0)>=ACCESS_PER_IP
          || (isHost && (row?.hosts??0)>=NEW_PER_IP)) return false;
      sql.exec("UPDATE total SET count=count+1 WHERE day=?",day);
      sql.exec("INSERT INTO clients VALUES (?,?,1,?) ON CONFLICT(day,id) DO UPDATE SET count=count+1,hosts=hosts+excluded.hosts",day,id,isHost);
      return true;
    });
  }
}

export class Room {
  constructor(ctx,env) {
    this.ctx=ctx;
    this.capacity=configuredGuests(env);
    this.env=env;this.relayRate={start:0,count:0};this.reliableRate={start:0,count:0};this.relayReservation=null;
    this.reserved=null;
    ctx.blockConcurrencyWhile(async()=>{ this.reserved=await ctx.storage.get("created")??null; });
  }

  live(slot) {
    return this.ctx.getWebSockets().find(s=>s.readyState===1 && s.deserializeAttachment()?.slot===slot
      && Date.now()<s.deserializeAttachment().until);
  }

  seats() {
    const active=new Map();
    for (const socket of this.ctx.getWebSockets()) {
      const me=socket.deserializeAttachment();
      if (socket.readyState===1 && me?.slot>0 && Date.now()<me.until) active.set(me.slot,{me,socket});
    }
    return active;
  }

  async fetch(request) {
    const who=requestRole(request);
    if (!who) return safeReply(404);
    if (who.role==="host") {
      // Claim the random code only once, even after expiry. Tombstone stores
      // one timestamp per hash-named room (never the invite code).
      const admitted=await this.ctx.storage.transaction(async tx=>{
        if (await tx.get("created")) return false;
        await tx.put("created",Date.now());return true;
      });
      if (!admitted) return safeReply(410);
      this.reserved=Date.now();
    } else if (!this.live(1) || Date.now()>=this.reserved+ROOM_LIFE) {
      return safeReply(410);
    }
    const codeHash=await hash(who.code);
    if (this.ctx.getWebSockets().filter(s=>s.readyState===1).length>=this.capacity+2) return safeReply(429);
    const [client,server]=Object.values(new WebSocketPair());
    this.ctx.acceptWebSocket(server);
    server.serializeAttachment({role:who.role, codeHash, slot:0, route:"", until:Date.now()+PENDING, window:0, count:0, total:0});
    await this.arm();
    return new Response(null,{status:101,webSocket:client,headers:{"Cache-Control":"no-store"}});
  }

  send(socket, value) {
    if (socket?.readyState===1) {
      try { socket.send(JSON.stringify(value)); } catch { this.drop(socket); }
    }
  }

  async arm() {
    const deadlines=this.ctx.getWebSockets().filter(s=>s.readyState===1)
      .flatMap(s=>{const a=s.deserializeAttachment();return [a?.until,a?.relayUntil];}).filter(n=>Number.isFinite(n)&&n>0);
    if (deadlines.length) await this.ctx.storage.setAlarm(Math.min(...deadlines));
    else await this.ctx.storage.deleteAlarm();
  }
  
  drop(socket) {
    const me=socket.deserializeAttachment();
    if (!me) return;
    socket.serializeAttachment(null);
    if (socket.readyState===1) { try { socket.close(1000, "room closed"); } catch {} }
    if (me.slot===1) {
      for (const other of this.ctx.getWebSockets()) {
        if (other!==socket && other.deserializeAttachment()) {
          this.send(other,{op:"closed"});
          this.drop(other);
        }
      }
    } else if (me.slot>=2) this.send(this.live(1),{op:"departed",slot:me.slot,route:me.route});
  }

  async activateRelay(socket,me,selected,now){
    if(this.env?.ENABLE_RELAY!=="1"){
      const denied=selected.request?socket:selected.target.socket;
      this.send(denied,{op:"error",reason:"relay_limit"});this.drop(denied);await this.arm();return;
    }
    if(selected.request){
      this.send(selected.target.socket,{op:"relay_request",from:me.slot,route:me.route});return;
    }
    if(!this.relayReservation)this.relayReservation=(async()=>{
      const w=await this.env.BUDGET.getByName("admission").fetch("https://orom-budget.invalid/internal/relay",{
        method:"POST",body:JSON.stringify({room:me.codeHash})});
      if(!w.ok)return 0;
      const lease=await w.json();return Number.isSafeInteger(lease?.until)?lease.until:0;
    })().catch(()=>0);
    const until=await this.relayReservation, guest=selected.target.socket.deserializeAttachment();
    if(socket.readyState!==1||selected.target.socket.readyState!==1||
       socket.deserializeAttachment()?.slot!==1||guest?.route!==selected.guest.route)return;
    if(until<=Date.now()){
      this.send(selected.target.socket,{op:"error",reason:"relay_limit"});
      this.drop(selected.target.socket);await this.arm();return;
    }
    if(guest.relayUntil>now)return;
    guest.relayUntil=until;selected.target.socket.serializeAttachment(guest);
    this.send(socket,{op:"relay",from:guest.slot,route:guest.route});
    this.send(selected.target.socket,{op:"relay",from:1,route:guest.route});
    await this.arm();
  }

  async webSocketMessage(socket, raw) {
    const me=socket.deserializeAttachment(), now=Date.now();
    if(me&&me.until>now&&now<this.reserved+ROOM_LIFE&&raw instanceof ArrayBuffer){
      if(this.env?.ENABLE_RELAY!=="1"){this.drop(socket);await this.arm();return;}
      const target=relayFrame(raw,me,this.seats(),now);
      if(!target){
        if(now-(me.badStart??0)>=1000){me.badStart=now;me.badCount=0;}
        me.badCount=(me.badCount??0)+1;socket.serializeAttachment(me);
        if(me.badCount>24){this.drop(socket);await this.arm();}
        return;
      }
      const reliable=new Uint8Array(raw)[4]===2;
      if(reliable){
        if(now-this.reliableRate.start>=1000)this.reliableRate={start:now,count:0};
        if(now-(me.controlStart??0)>=1000){me.controlStart=now;me.controlCount=0;}
        this.reliableRate.count++;me.controlCount=(me.controlCount??0)+1;
        socket.serializeAttachment(me);
        // Never silently drop an ordered membership/checkpoint message
        // merely because nearby audio/poses filled the lossy data budget.
        if(this.reliableRate.count>60||me.controlCount>30){
          this.drop(socket);await this.arm();return;
        }
      }else{
        if(now-this.relayRate.start>=1000)this.relayRate={start:now,count:0};
        if(now-(me.dataStart??0)>=1000){me.dataStart=now;me.dataCount=0;}
        this.relayRate.count++;me.dataCount=(me.dataCount??0)+1;socket.serializeAttachment(me);
        if(me.dataCount>(me.slot===1?335:145)){this.drop(socket);await this.arm();return;}
        if(this.relayRate.count>ROOM_RATE||me.dataCount>(me.slot===1?270:105))return;
      }
      try{target.send(raw);}catch{this.drop(target);await this.arm();}
      return;
    }
    if (!me || me.until<=now || now>=this.reserved+ROOM_LIFE
        || typeof raw!=="string" || raw.length>14000 || encoder.encode(raw).length>14000) {
      this.drop(socket);await this.arm();return;
    }
    if (now-me.window>=1000) {me.window=now;me.count=0;}
    me.count++;me.total++;
    if (me.count>60 || me.total>(me.slot===1 ? 512 : 144)) {this.drop(socket);await this.arm();return;}
    let parsed=null;
    try {parsed=JSON.parse(raw);} catch {}
    let joinApproved=false;
    if (!me.slot && me.role==="guest" && parsed?.op==="join" && typeof parsed.code==="string" && CODE.test(parsed.code)) {
      joinApproved=await hash(parsed.code)===me.codeHash;
      if (socket.deserializeAttachment()?.slot!==0 || socket.readyState!==1) return;
    }
    const relay=relayControl(parsed,me,this.seats());
    if(relay){socket.serializeAttachment(me);await this.activateRelay(socket,me,relay,now);return;}
    const verdict=interact(parsed,me,this.seats(),this.capacity,joinApproved,()=>hex(crypto.getRandomValues(new Uint8Array(12))));
    if (verdict.slot) {
      me.slot=verdict.slot;me.route=verdict.route??"";me.until=this.reserved+ROOM_LIFE;
    }
    socket.serializeAttachment(me);
    if (verdict.reply) this.send(socket,verdict.reply);
    if (verdict.forward) this.send(verdict.to,verdict.forward);
    if (verdict.targetDrop) this.drop(verdict.to);
    if (verdict.drop) this.drop(socket);
    if (verdict.slot || verdict.targetDrop || verdict.drop) await this.arm();
  }
  async webSocketClose(socket) {this.drop(socket);await this.arm();}
  async webSocketError(socket) {this.drop(socket);await this.arm();}
  async alarm() {
    const now=Date.now();
    for (const socket of this.ctx.getWebSockets()) {
      const me=socket.deserializeAttachment();
      if(me?.relayUntil&&me.relayUntil<=now){
        this.send(socket,{op:"error",reason:"relay_limit"});this.drop(socket);
      }else if(me&&me.until<=now)this.drop(socket);
    }
    await this.arm();
  }
}

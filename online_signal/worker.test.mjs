import test from 'node:test';
import assert from 'node:assert/strict';
import worker,{candidateOK,configuredGuests,interact,requestRole,signalPayload} from './worker.mjs';
const inv='OR2-'+'A'.repeat(32), digest='a'.repeat(64);
const r1='1'.repeat(24), r2='2'.repeat(24), r3='3'.repeat(24);
const h0={role:'host',slot:0,route:'',codeHash:digest};
const g0={role:'guest',slot:0,route:'',codeHash:digest};
const h={...h0,slot:1}, g1={...g0,slot:2,route:r1}, g2={...g0,slot:3,route:r2};
const hub=new Map([[1,{me:h,socket:'host'}]]);
const trio=new Map([...hub,[2,{me:g1,socket:'g1'}],[3,{me:g2,socket:'g2'}]]);
const join={op:'join',code:inv};
const req=(url='https://orom.example.com/v1/room',role='host',code=inv,method='GET')=>new Request(url,{method,headers:{Upgrade:'websocket','X-OROM-Role':role,'X-OROM-Room':code}});
const sdp='v=0\r\nm=application 9 UDP/DTLS/SCTP webrtc-datachannel\r\n';
const offer=(peer,route)=>({op:'sdp',kind:'offer',sdp,peer,route});
const candidate='candidate:1 1 UDP 2113937151 8.8.8.8 45200 typ srflx';
const ice=(peer,route)=>({op:'ice',mid:'0',index:0,candidate,peer,route});

test('explicit bounded deployment; disabled mirror denies before accessing bindings',async()=>{
  assert.equal(configuredGuests(),1);
  assert.equal(configuredGuests({MAX_GUESTS:"1"}),1);
  assert.equal(configuredGuests({MAX_GUESTS:"2"}),2);
  assert.equal(configuredGuests({MAX_GUESTS:"3"}),1);
  assert.equal((await worker.fetch(req(),{})).status,503);
});
test('exact WSS invite header and path: no query, plain HTTP method, or guessed credentials',()=>{
  assert.deepEqual(requestRole(req()),{role:'host',code:inv});
  assert.equal(requestRole(req('https://orom.example.com/v1/room?code='+inv)),null);
  assert.equal(requestRole(req(undefined,'host',inv,'POST')),null);
  assert.equal(requestRole(req(undefined,'guest','OR2-1234')),null);
});
test('host ack exposes public hash only; default one guest and opt-in two',()=>{
  assert.deepEqual(interact({op:'create'},h0,new Map(),1,false,()=>r1).reply,
                   {op:'created',room_hash:digest,slot:1,capacity:1});
  assert.deepEqual(interact(join,g0,hub,1,true,()=>r1).reply,{op:'joined',slot:2,route:r1,capacity:1});
  assert.equal(interact(join,g0,new Map([...hub,[2,{me:g1,socket:'g1'}]]),1,true,()=>r2).reply.reason,'full');
  assert.deepEqual(interact(join,g0,new Map([...hub,[2,{me:g1,socket:'g1'}]]),2,true,()=>r2).reply,{op:'joined',slot:3,route:r2,capacity:2});
  assert.equal(interact(join,g0,trio,2,true,()=>r3).reply.reason,'full');
  assert.equal(interact(join,g0,hub,2,false,()=>r1).reply.reason,'format');
  assert.equal(interact(join,g0,new Map(),2,true,()=>r1).reply.reason,'missing');
});
test('independent routes, stale route rejection, no guest-to-guest path',()=>{
  assert.equal(interact(offer(2,r1),h,trio,2,false,()=>r3).to,'g1');
  assert.equal(interact(offer(3,r2),h,trio,2,false,()=>r3).to,'g2');
  assert.deepEqual(interact(ice(1,r2),g2,trio,2,false,()=>r3).forward,{...Object.fromEntries(Object.entries(ice(1,r2)).filter(([k])=>k!=='peer')),from:3});
  assert.deepEqual(interact(offer(2,r2),h,trio,2,false,()=>r3),{});
  assert.deepEqual(interact(ice(3,r2),g1,trio,2,false,()=>r3),{});
  assert.deepEqual(interact(ice(1,r2),g1,trio,2,false,()=>r3),{});
  const replacement=new Map(trio);
  replacement.set(2,{me:{...g1,route:r3},socket:'new-g1'});
  assert.deepEqual(interact(offer(2,r1),h,replacement,2,false,()=>r3),{});
  assert.equal(interact(offer(2,r3),h,replacement,2,false,()=>r3).to,'new-g1');
});
test('targeted discard only active host route; stale and guest discard ignored',()=>{
  assert.equal(interact({op:'discard',peer:2,route:r1},h,trio,2,false,()=>r3).to,'g1');
  assert.deepEqual(interact({op:'discard',peer:2,route:r2},h,trio,2,false,()=>r3),{});
  assert.deepEqual(interact({op:'discard',peer:1,route:r2},g2,trio,2,false,()=>r3),{});
});
test('broker allows bounded SDP and ICE only; no microphone or game-state relay',()=>{
  assert.equal(candidateOK(candidate),true);
  assert.equal(candidateOK(candidate.replace('srflx','relay')),false);
  assert.equal(candidateOK(candidate+'\nwhatever'),false);
  assert.equal(signalPayload({...offer(2,r1),sdp:sdp+'m=audio 9 UDP/TLS/RTP/SAVPF 111'},1,2,r1),null);
  assert.equal(signalPayload({...offer(2,r1),sdp:sdp+'a=remote-candidates:1 127.0.0.1 1'},1,2,r1),null);
  assert.equal(signalPayload({op:'pcm',peer:2,route:r1,data:'opaque'},1,2,r1),null);
});

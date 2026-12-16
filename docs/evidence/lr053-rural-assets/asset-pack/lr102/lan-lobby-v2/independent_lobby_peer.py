#!/usr/bin/env python3
"""Independent LR102 source review. No Godot, ENet, network traffic, or save writes."""
import argparse
import hashlib
import ipaddress
import itertools
import json
import os
import re
import subprocess
from pathlib import Path

PUBLIC="b4b69a392ca76e466fcdce5cdce02d6bed38a5a1"
TREE="c22088d6472efbd1a9651ac522fd330dc6aa524b"
PARENT="1b0cf1f72ecc85d584c7ae139f794431363768fb"
ADAPTER="game/lr099/lan_group_session.gd"
POLICY="game/lr099/lan_lobby_policy.gd"
BEACON="game/lr099/lan_beacon.gd"
LOCK="baseline.lock.json"
REPORT="replay.json"
FILES={ADAPTER,POLICY,BEACON,LOCK,REPORT,"README.md","qa/lobby_native_replay.gd",
       "qa/prepare_native_replay.py","qa/test_lobby_contract.py"}
DOCS={
    "connection_api":"https://docs.godotengine.org/en/4.6/classes/class_enetmultiplayerpeer.html",
    "independent_channel_streams":"https://docs.godotengine.org/en/4.6/tutorials/networking/high_level_multiplayer.html#channels",
    "signal_connection_semantics":"https://docs.godotengine.org/en/4.6/classes/class_object.html#enum-object-connectflags",
    "packet_bind_and_android_permissions":"https://docs.godotengine.org/en/4.6/classes/class_packetpeerudp.html",
}


def need(condition,message):
    if not condition:
        raise ValueError(message)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def oid(typ,data):
    return hashlib.sha1((typ+" "+str(len(data))).encode()+b"\x00"+data).hexdigest()


def git(repo,*args):
    env={"PATH":os.defpath,"LC_ALL":"C","GIT_CONFIG_GLOBAL":os.devnull,"GIT_CONFIG_NOSYSTEM":"1",
         "GIT_NO_LAZY_FETCH":"1","GIT_NO_REPLACE_OBJECTS":"1","GIT_ALLOW_PROTOCOL":""}
    return subprocess.check_output(["git","--no-replace-objects","--git-dir="+str(repo),
                                    "-c","protocol.allow=never",*args],env=env,timeout=15)


def read_sources(repo,lock):
    need((lock["commit"],lock["tree"],lock["parent"])==(PUBLIC,TREE,PARENT),"pinned anchor changed")
    commit=git(repo,"cat-file","commit",PUBLIC)
    need(oid("commit",commit)==PUBLIC and commit.startswith(("tree "+TREE+"\nparent "+PARENT+"\n").encode()),
         "actual commit, tree or parent differs")
    sources={}
    for path,record in lock["files"].items():
        mode,kind,identity,canonical=git(repo,"ls-tree",PUBLIC,"--",path).decode().split()
        raw=git(repo,"cat-file","blob",PUBLIC+":"+path)
        need(canonical==path and kind=="blob" and mode==record["mode"]=="100644" and
             identity==oid("blob",raw)==record["git_blob"] and len(raw)==record["bytes"] and
             sha(raw)==record["sha256"],"stock source bytes changed: "+path)
        sources[path]=raw.decode()
    need(len(sources)==15,"scope of locked public baseline changed")
    for path in (ADAPTER,POLICY,BEACON):
        need(not git(repo,"ls-tree",PUBLIC,"--",path),"candidate path already existed in public #90")
    return sources


def method(text,name):
    m=re.search(r"(?m)^(?:static )?func "+re.escape(name)+r"\(.*\n((?:[\t ].*\n|\n)*)",text)
    need(m is not None,"expected method absent: "+name)
    return m[1]


def includes(text, items, label):
    need(all(s in text for s in items),label)


def policy_source_and_reference(policy,adapter,beacon,stock,protocol):
    # These are source assertions plus a separate reference truth table,
    # not execution of the GDScript translator or the native engine.
    def route(src,n,*items):
        includes(method(src,n),items,"source control differs: "+n)
    need("const MAX_PLAYERS := 4" in policy and "const MAX_PLAYERS := 4" in stock and
         "const MIN_PLAYERS := 2" in policy and f"const PROTOCOL := {protocol}" in policy and
         "const PROTOCOL_VERSION := 10" in stock,"capacity or protocol differs")
    route(adapter,"group_host","owned_address(interface_ip)","session.set_bind_ip(interface_ip)",
          "MAX_PLAYERS - 1, TRANSPORT_CHANNELS","_set_status(\"lobby_host\"")
    route(adapter,"_peer_connected","_lobby.can_admit(id)","peers.size() + _pending.size() >= MAX_PLAYERS",
          "_pending[id] = Time.get_ticks_msec()")
    route(adapter,"_register","multiplayer.get_remote_sender_id()","_pending.has(sender)","POLICY.PROTOCOL",
          "POLICY.profile_valid(profile)","nocasecmp_to(profile)","_lobby.admit(sender, label)")
    route(adapter,"_group_ready_rpc","multiplayer.get_remote_sender_id()","peers.has(sender)",
          "_lobby.ready(sender, value, token, epoch)")
    route(adapter,"group_start","not _lobby_owner","not _pending.is_empty()","before_lobby_play.is_valid()",
          "before_lobby_play.call","_lobby.start(OWNER_ID",'\"revision\"')
    route(policy,"can_admit",'phase == "lobby"',"members.size() < MAX_PLAYERS")
    route(policy,"ready","token != room_id","membership_epoch != epoch","not members.has(actor)")
    route(policy,"roster_changed","epoch + 1","revision + 1",'members[id]["ready"] = false')
    route(policy,"start","actor != HOST_PEER_ID","sequence != revision","not ready_to_start()")
    route(policy,"accept_snapshot","authority != HOST_PEER_ID","value[\"epoch\"]",
          "value[\"revision\"] <= snapshot_current[\"revision\"]","snapshot_current[\"peers\"]",
          'value["phase"] != "lobby"')
    route(adapter,"_group_join","BEACON.literal_lan(address)","is_lan_address(address)","expected_room",
          "_discovery.cancel()", "_group_generation += 1")
    route(adapter,"_group_snapshot_rpc","multiplayer.get_remote_sender_id() != OWNER_ID",
          "snap[\"room_id\"] != _expected_room","_lobby.accept_snapshot")
    route(adapter,"group_join_discovered","_discovery.select", 'row["room_id"]')
    route(adapter,"group_reconnect","_last_manual_room","_group_join")
    route(adapter,"leave","_discovery.close()","_lobby.clear()",
          "_group_peer_acks.clear()" if protocol==11 else "_start_context.clear()", "super.leave()")
    route(stock,"leave","OfflineMultiplayerPeer.new()","player_states.clear()","world_state.clear()","_calls.clear()",
          "seat_owners.clear()","_store_due" if "_store_due" in method(stock,"leave") else "_set_status(\"offline\"")
    route(beacon,"select","now_ms > int(_listing[key][\"deadline\"])","RULES.MAX_PLAYERS")
    route(beacon,"tick_scan","MAX_DRAIN","MAX_RECORDS","_scan_until","get_packet_ip()")
    route(beacon,"start_scan","owned_address(interface_ip)","DISCOVERY_PORT","SCAN_MS")
    need(not any(s in method(beacon,"tick_scan") for s in ("put_packet", "create_client", "_group_join")),
         "browsing is no longer passive")
    need("FileAccess" not in adapter and "FileAccess" not in policy and "user://" not in adapter,
         "candidate writes direct save/storage paths")
    route(adapter,"lobby_view",'snapshot["generation"]','snapshot["route_token"]')
    policy_ready_cases=[]
    for count in (1,2,3,4):
        for flags in itertools.product((False,True),repeat=count):
            for caller,room,revision,hook,pending in itertools.product(
                    (1,2),("current","other"),("fresh","stale"),("wired","missing"),(0,1)):
                result=count >= 2 and all(flags) and caller==1 and room=="current" and revision=="fresh" and hook=="wired" and pending==0
                policy_ready_cases.append(result)
    need(len(policy_ready_cases)==960 and sum(policy_ready_cases)==3,"independent readiness enumeration")
    addresses={
        "10.0.0.8":True,"172.16.2.9":True,"172.31.2.9":True,"192.168.1.20":True,
        "169.254.5.6":True,"127.0.0.1":True,"172.15.1.3":False,"172.32.2.9":False,
        "192.169.1.20":False,"8.8.8.8":False,"localhost":False,"010.1.1.1":False,
        "::ffff:192.168.1.20":False,"0.0.0.0":False,"255.255.255.255":False,
    }
    for item,allowed in addresses.items():
        try:
            addr=ipaddress.IPv4Address(item)
            ans=any(addr in ipaddress.IPv4Network(x) for x in (
                "10.0.0.0/8","172.16.0.0/12","192.168.0.0/16","169.254.0.0/16","127.0.0.0/8"))
        except ipaddress.AddressValueError:
            ans=False
        need(ans is allowed,"reference private/link-local IPv4 categorization")
    return {
        "independent_reference_ready_party_control_cases":len(policy_ready_cases),
        "reference_explicit_host_start_passes":sum(policy_ready_cases),
        "literal_address_reference_cases":len(addresses),
        "max_remote_transport_slots":3,"max_registered_including_host":4,
        "source_only_same_room_manual_and_discovery_selection":True,
        "route_token_is_ui_correlation_not_a_wire_gate":True,
        "regular_save_identity_and_existing_phone_profile_are_public_baseline":True,
        "actual_gdscript_execution":False,"actual_player_persistence":False,
    }


def independent_ack_model():
    """Reference safety table only; no messages, sockets, or engine methods."""
    by_size={}
    negatives=0
    for total in (2,3,4):
        guests=tuple(range(2,total+1))
        requested=(6, "room", 8, 20)
        for order in itertools.permutations(guests):
            acknowledged=set()
            receipts=0
            retired=False
            reports=[(1,requested),(-1,requested),(9,requested)]
            reports += [(guests[0],(requested[0]+1,requested[1],requested[2],requested[3])),
                        (guests[0],(requested[0],"other",requested[2],requested[3])),
                        (guests[0],(requested[0],requested[1],requested[2]-1,requested[3])),
                        (guests[0],(requested[0],requested[1],requested[2],requested[3]+1))]
            def receive(peer,pin):
                nonlocal receipts
                if retired or peer not in guests or pin!=requested or peer in acknowledged:
                    return False
                acknowledged.add(peer)
                if len(acknowledged)==len(guests):
                    receipts += 1
                return True
            for peer,pin in reports:
                need(not receive(peer,pin),"bad reference acknowledgement")
                negatives+=1
            for step,peer in enumerate(order):
                need(receive(peer,requested),"lost current member acknowledgement")
                need(receipts==int(step==len(guests)-1),"confirmation before every guest positively acknowledged")
                need(not receive(peer,requested),"duplicate acknowledgement")
                negatives+=1
            retired=True
            need(not receive(guests[0],requested) and receipts==1,"repeat confirmation after departure")
            negatives+=1
        by_size[str(total)]=len(list(itertools.permutations(guests)))
    need(sum(by_size.values())==9,"wrong number of independent bounded party orders")
    return {"ready_member_ack_orderings":by_size,"synthetic_negative_reference_checks":negatives,
            "acknowledges_no_actors_saves_or_actual_gameplay":True}


def v1_defects(adapter,stock):
    # Only local source flow: no packet creation or sending.
    before=method(adapter,"group_start")
    guest=method(adapter,"_group_snapshot_rpc")
    ack=method(adapter,"_group_start_ack")
    relay=method(stock,"_transmit_world")
    inherited_world=method(stock,"publish_world_state")
    inherited_player=method(stock,"_submit_player")
    inherited_accept_player=method(stock,"_accept_player")
    stock_status=method(stock,"_set_status")
    need('status_changed.emit(state, detail)' in stock_status,"stock signal boundary changed")
    need('_receive_world_reliable.rpc(_world_wire' in relay and '_receive_world.rpc(_world_wire' in relay and
         '_transmit_world()' in inherited_world and 'is_host()' in inherited_world and
         'peers.has(sender)' in inherited_player and '_accept_player(sender, value)' in inherited_player and
         '_receive_player.rpc(id, safe)' in inherited_accept_player and
         '_group_peer_acks[sender] = true' in ack,"parent path witness changed")
    broadcast_all=("_group_peer_acks" not in inherited_world+relay
                   and not re.search(r"(?m)^func _transmit_world\(",adapter))
    no_input_gate=not re.search(r"(?m)^func _submit_player\(",adapter)
    host_tail=before.split('_set_status("hosting"',1)[-1]
    guest_tail=guest.split('_set_status("connected"',1)[-1]
    # On v1 the only code between the synchronous public callback and success
    # publication consists of more emits/roster sends (with no new guard).
    host_reentrant= "lobby_started.emit" in host_tail and "return ERR_BUSY" not in host_tail
    guest_reentrant= "lobby_started.emit" in guest_tail and (
        "return" not in guest_tail.split("lobby_started.emit")[0])
    holds=[]
    if broadcast_all or no_input_gate:
        holds.append("initial_ack_controls_explicit_init_only_not_live_world_or_player_paths")
    if host_reentrant or guest_reentrant:
        holds.append("normal_synchronous_leave_can_precede_stale_start_success_signal")
    return {
        "host_normal_world_publication_inherited_without_per_peer_ack":broadcast_all,
        "host_normal_player_activity_inherited_without_ack":no_input_gate,
        "host_lobby_started_can_follow_synchronous_leave_without_new_check":host_reentrant,
        "client_lobby_started_can_follow_synchronous_leave_without_new_check":guest_reentrant,
        "blocking_findings":holds,
    }



def v2_consent_and_safety(adapter,policy,stock):
    def matches(src,n,*items):
        body=method(src,n)
        includes(body,items,"expected v2 control missing: "+n)
        return body

    def ordering(body,arts,n):
        cursor=0
        for token in arts:
            hit=body.find(token,cursor)
            need(hit>=0,"source event order changed: "+n+", missing "+token)
            cursor=hit+len(token)

    need('signal lobby_start_held(view: Dictionary)' in adapter and
         "lobby_started" not in adapter and not re.search(r'_set_status\("(?:hosting|connected)"',adapter),
         "v2 still exposes success or the stock gameplay states")
    for n in ("is_host","is_connected_session"):
        matches(adapter,n,"not _group_mode and not _closing_group and super."+n+"()")
    matches(adapter,"_game_data_allowed","return not _group_mode and not _closing_group")
    for n in ("_transmit_world","_accept_player","_accept_world","_receive_player","_receive_seats",
              "_receive_seat_result","_receive_chat","_receive_call","_receive_voice"):
        matches(adapter,n,"if _game_data_allowed():","super."+n+"(")
    lines=stock.splitlines()
    incoming=[decl.split("(",1)[0].split()[1] for ann,decl in zip(lines,lines[1:])
              if ann.startswith('@rpc("any_peer"') and decl.startswith("func ")]
    checked_rpc=[]
    for n in incoming:
        if n=="_register":
            continue
        matches(stock,n,"is_host()")
        checked_rpc.append(n)
    need(len(checked_rpc)>=8,"audit unexpectedly omitted inherited state-mutating RPC checks")
    for n in ("group_host","_group_join"):
        matches(adapter,n,"_group_open_allowed(generation, route)","_group_context()","_group_live(mark)")
    matches(adapter,"lobby_view",'"start_pending"','"start_held"','snapshot["gameplay_permitted"] = false')
    matches(adapter,"_group_context","_enet.get_instance_id()","multiplayer.multiplayer_peer == _enet",
            '"room": _session_id','"generation": _group_generation','"owner": _lobby_owner',
            '"route": _ui_route_token','"route_revision": _route_revision')
    matches(adapter,"set_lobby_route_token","next != _ui_route_token","_route_revision += 1")
    matches(policy,"emission_live","not expected.is_empty()",'current.get("active") == true',"expected == current")
    matches(policy,"source_start_matches",'snap.get("phase") == "started"','snap.get("room_id") == token',
            'snap.get("epoch") == party','snap.get("revision") == sequence')
    matches(policy,"ack_start","actor <= HOST_PEER_ID","not members.has(actor)","start_votes.has(actor)",
            "source_start_matches(snapshot(), token, party, sequence)")
    matches(policy,"all_start_acked",'phase != "started"',"start_votes.size() != members.size() - 1",
            "id != HOST_PEER_ID and not start_votes.has(id)")
    matches(policy,"roster_changed","start_votes.clear()",'members[id]["ready"] = false')
    host=matches(adapter,"group_start","_start_hook_running","_pending.is_empty()",
                 "before_lobby_play.call(snap.duplicate(true))")
    ordering(host,("before_lobby_play.call","if not _group_live(mark)",
                   "_lobby.start(OWNER_ID","_start_context = mark",
                   '_emit_group("waiting_for_source_start_votes")',"if not _group_live(mark)",
                   "POLICY.source_start_matches","_group_snapshot_rpc.rpc_id("),"host pending intent")
    matches(adapter,"_peer_disconnected",'_lobby.phase == "started" and _lobby.members.has(id)',
            "source_start_party_lost","_group_close_as_error(")
    matches(adapter,"_process","START_VOTE_TIMEOUT_MS","not _start_held","source_start_vote_timeout")
    guest=matches(adapter,"_group_snapshot_rpc","multiplayer.get_remote_sender_id() != OWNER_ID",
                  "_lobby.accept_snapshot(OWNER_ID","_start_context = mark")
    ordering(guest,('_emit_group("waiting_for_source_start_votes")',"if not _group_live(mark)",
                    "POLICY.source_start_matches","_group_start_ack.rpc_id("),
             "guest ACK suppressed after synchronous Leave/re-route")
    ack=matches(adapter,"_group_start_ack","multiplayer.get_remote_sender_id()",
                "_lobby.ack_start(sender, token, epoch, revision)", "not _lobby.all_start_acked()")
    emission='_emit_group("source_start_validated_gameplay_held")'
    ordering(ack,(emission,"if not _group_live(mark)","POLICY.source_start_matches(",
                  "_group_start_commit.rpc_id(","lobby_start_held.emit("),
             "host confirmation suppressed after synchronous Leave/re-route")
    client=matches(adapter,"_group_start_commit","not _client_ack_sent",
                   "multiplayer.get_remote_sender_id() != OWNER_ID","not _group_live(_start_context)",
                   "not POLICY.source_start_matches(_lobby.snapshot_current")
    ordering(client,(emission,"if _group_live(mark)","lobby_start_held.emit("),
             "guest receipt suppressed after synchronous Leave/re-route")
    return {"reviewed_source_consent_only":True,"gameplay_entry_in_group_mode":False,
            "all_member_ack_to_exact_room_epoch_revision":True,"can_reopen_active_world":False,
            "source_confirmation_aborts_on_departure_or_timeout":True,
            "stock_auth_handlers_blocked_by_closed_group_gameplay_gate":sorted(checked_rpc),
            "same_group_transport_route_and_generation_rechecked_after_signals":True,
            "confirmation_is_not_atomic_network_delivery_or_ready_to_play":True}

def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("candidate",type=Path)
    parser.add_argument("git_db",type=Path)
    a=parser.parse_args()
    by_path={str(x.relative_to(a.candidate)) for x in a.candidate.rglob("*") if x.is_file()}
    need(by_path==FILES,"candidate allowlist changed")
    buffers={path:(a.candidate/path).read_bytes() for path in FILES}
    replay=json.loads(buffers[REPORT]); lock=json.loads(buffers[LOCK])
    sources=read_sources(a.git_db,lock)
    need(all(sha(buffers[path])==replay["candidate_sources_sha256"][path] for path in (POLICY,BEACON,ADAPTER))
         and not replay["native_runtime_verified"] and not replay["physical_android_verified"]
         and not replay["gameplay_integration_verified"] and not replay["apk_authorized"],"receipt inflation")
    adapter=buffers[ADAPTER].decode(); stock=sources["game/lan_session.gd"]
    policy=buffers[POLICY].decode()
    protocol=int(re.search(r"(?m)^const PROTOCOL := (11|12)$",policy)[1])
    source_proof=policy_source_and_reference(policy,adapter,buffers[BEACON].decode(),stock,protocol)
    issues=v1_defects(adapter,stock) if protocol==11 else v2_consent_and_safety(adapter,policy,stock)
    result={"schema":"orom.lr102.lan-independent-source-peer/1",
            "verdict":"HOLD_SOURCE_HANDOFF" if protocol==11 else "ACCEPT_STRICT_SOURCE_CONSENT_ONLY",
            "group_protocol":protocol,
            "reviewed_base_commit":PUBLIC,"reviewed_base_tree":TREE,"original_lan_control_bytes_verified":15,
            "candidate_files_sha256":{p:sha(b) for p,b in buffers.items()},
            "source_and_independent_reference":source_proof,"source_flow_review":issues,
            "independent_ack_reference_not_execution":independent_ack_model(),
            "official_godot_references":DOCS,
            "native_enet_checked":False,"actual_wifi_hotspot_or_android_checked":False,
            "current_godot_lease_claimed":False,"remote_mutations":False}
    print(json.dumps(result,indent=2,sort_keys=True))


if __name__=="__main__":
    main()

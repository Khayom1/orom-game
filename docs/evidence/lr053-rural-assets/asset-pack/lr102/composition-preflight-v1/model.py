"""Render-free LR-102 cross-component rehearsal. No Godot, network, or real saves."""
from dataclasses import dataclass, field
import re

class Refused(ValueError):
    pass

def need(condition, code):
    if not condition:
        raise Refused(code)

HEX = re.compile(r"[0-9a-f]{64}\Z")
ROOM = re.compile(r"[0-9a-f]{16}\Z")
SLOT = re.compile(r"OROM-world-v2-slot-0[1-8]\.save\Z")
DEFAULT = "OROM-world-v2.save"
CLOCK = ("orom-life.cfg", "orom-life.cfg.tmp", "OROM-village.json", "OROM-village.json.tmp")
FALSE_PREIMAGE = "0"*64
READY_REQUEST_FIELDS = {"generation","room_id","epoch","local_peer_id","revision","ready"}
START_VETO = ("requires_two_to_four_and_all_ready","source_start_precheck_not_wired",
              "source_start_deferred","party_changed_during_start")
TERMINAL = ("closed","source_start_prepare_failed","source_start_receipt_failed",
            "source_start_party_lost","source_start_vote_timeout",
            "host_left","disconnected")

@dataclass
class Rehearsal:
    """Abstract calls between owning adapters; individual classifiers are not reimplemented."""
    evidence: list = field(default_factory=list)
    save_lease: tuple | None = None
    phase: str = "menu"
    local_route: int = 0
    generation: int = -1
    room: tuple | None = None
    slot_receipt: tuple | None = None
    sidecars_locked: tuple = ()
    enabled: set = field(default_factory=set)
    offer: tuple | None = None
    pending_ready: tuple | None = None
    start_ticket: int = 0
    start_high_water: int = 0
    ready_high_water: int = 0
    caption_high_water: int = 0
    boot_high_water: int = 0
    terminal: str = ""

    def event(self, name, **data):
        self.evidence.append({"event":name,**data})
        return name

    def solo_prepare(self, ticket, intent, slot, receipt):
        need(self.phase=="menu" and self.local_route==0 and type(ticket) is int and ticket>self.boot_high_water,
             "no current offline ticket")
        needed={"exclusive","verified","baseline_only","snapshot","legacy_residents","kind","reservation"}
        need(type(receipt) is dict and set(receipt)==needed, "unrecognized save attestation")
        for k in ("exclusive","verified","baseline_only"):
            need(receipt[k] is True, "stock save proof or isolated purpose missing")
        need(type(receipt["legacy_residents"]) is bool and type(slot) is str
             and type(receipt["snapshot"]) is str and HEX.fullmatch(receipt["snapshot"]) and
             type(receipt["reservation"]) is str and HEX.fullmatch(receipt["reservation"]) and receipt["reservation"]!=FALSE_PREIMAGE,
             "invalid metadata-only save snapshot or unique reservation")
        if intent=="new_game":
            need(SLOT.fullmatch(slot) and receipt["kind"]=="verified_empty" and receipt["snapshot"]==FALSE_PREIMAGE,
                 "New requires verified empty numbered slot; never write default")
        elif intent=="continue_game":
            need((slot==DEFAULT or SLOT.fullmatch(slot)) and receipt["kind"]=="stock_valid"
                 and receipt["snapshot"]!=FALSE_PREIMAGE and not (slot==DEFAULT and receipt["legacy_residents"]),
                 "Continue requires stock validation; sidecar-only default is protected")
        else:
            raise Refused("transport cannot solicit solo checkpoint")
        self.boot_high_water=ticket
        self.slot_receipt=(ticket,intent,slot,receipt["snapshot"],dict(receipt))
        self.phase="solo_prepared"
        return self.event("seat_prepared_no_scene",intent=intent,slot=slot)

    def solo_admit(self, ticket, current_slot, current_receipt, **locks):
        need(self.phase=="solo_prepared" and self.slot_receipt and type(ticket) is int and
             ticket==self.slot_receipt[0],"stale local boot ticket")
        need(type(current_slot) is str and current_slot==self.slot_receipt[2],
             "different canonical slot even with identical data")
        need(type(current_receipt) is dict and current_receipt.keys()==self.slot_receipt[4].keys() and
             all(type(current_receipt[key]) is type(val) and current_receipt[key]==val
                 for key,val in self.slot_receipt[4].items()),
             "selected checkpoint, reservation or resident/lease preimage changed")
        expected={"player_held","touch_held","checkpoint_held","stock_setup_bypassed","living_before_attach","village_before_attach"}
        need(set(locks)==expected and all(locks[k] is True for k in expected),
             "all hold-aware hooks must exist before attach and stock setup")
        self.sidecars_locked=("living_world","village_residents")
        self.enabled.clear()
        self.save_lease=self.slot_receipt
        self.slot_receipt=None
        self.phase="held_new" if self.save_lease[1]=="new_game" else "held_continue"
        return self.event("synthetic_main_held",slot=self.save_lease[2],intent=self.save_lease[1],
                          storage_owner="verified_numbered_New" if self.phase=="held_new" else "stock_selected_Continue",
                          holds_before_attach=sorted(locks))

    def finish_new(self, ticket, result):
        need(self.phase=="held_new" and self.save_lease and type(ticket) is int and
             ticket==self.save_lease[0],"new placement is a one-shot exact ticket")
        if result in ("wait_physics","wait_ground"):
            return self.event("fixture_still_held",code=result)
        if result!="place_once":
            return self.shutdown("placement_failed")
        need(self.sidecars_locked==("living_world","village_residents") and not self.enabled,
             "pre-setup actor/save gates lost during placement")
        self.phase="offline_fixture_ready"
        self.enabled={"fixture_input"}  # never a disk writer or an engine command
        return self.event("synthetic_placement_once",managed_save="held_relationship_state")

    def finish_continue(self, ticket, result, verified_snapshot):
        need(self.phase=="held_continue" and self.save_lease and type(ticket) is int
             and ticket==self.save_lease[0],"Continue authorizes only its own stock restore")
        if result!="stock_restored" or verified_snapshot!=self.save_lease[3]:
            return self.shutdown("continue_not_restored")
        self.phase="offline_fixture_ready"
        self.enabled={"fixture_input"}
        return self.event("synthetic_continue_stock_only",spawn_adapter_called=False,managed_save="held_relationship_state")

    def open_lan(self, route):
        need(self.phase=="menu" and self.local_route==0 and type(route) is int and route>0,"wrong or stale view request")
        self.phase="lan_view"
        self.local_route=route
        return self.event("route_open_no_transport",route=route)

    def lobby(self, route, native):
        need(self.phase=="lan_view" and type(route) is int and route==self.local_route and type(native) is dict
             and type(native.get("route_token")) is int and native["route_token"]==route,
             "LAN event from wrong route")
        need(native.get("gameplay_permitted") is False,"LAN gameplay claim prohibited")
        gen=native.get("generation")
        need(type(gen) is int and gen>=0 and gen>=self.generation,"old or invalid LAN generation")
        stage, reason = native.get("phase"), native.get("reason")
        if stage in ("offline","error"):
            need(reason in TERMINAL,"untyped terminal LAN result")
            if self.terminal and self.terminal!="closed" and reason=="closed" and gen==self.generation:
                raise Refused("late close cannot erase same-generation diagnostic")
            self.generation=gen
            self.terminal=reason
            self.room=self.pending_ready=None
            self.start_ticket=0
            return self.event("room_terminal",generation=gen,reason=reason)
        need(stage in ("lobby","start_pending","start_held") and not (self.terminal and gen==self.generation),
             "unretired v2 lobby required; old started cannot launch")
        room,epoch,rev,rows,local,host=[native.get(k) for k in ("room_id","epoch","revision","peers","local_peer_id","is_host")]
        need(type(room) is str and ROOM.fullmatch(room) and all(type(n) is int for n in (epoch,rev,local))
             and 1<=epoch<=rev<=2147483647 and type(rows) is list and 1<=len(rows)<=4
             and type(host) is bool and (local==1)==host and native.get("host_peer_id")==1 and
             type(native.get("host_peer_id")) is int and type(native.get("max_players")) is int and native["max_players"]==4,
             "not an exact v2 view snapshot")
        roster=[]
        prev=0
        for row in rows:
            need(type(row) is dict and set(row)=={"peer_id","name","ready"} and
                 type(row["peer_id"]) is int and row["peer_id"]>prev and type(row["name"]) is str and
                 1<=len(row["name"])<=24 and type(row["ready"]) is bool,"invalid exact ordered v2 roster")
            prev=row["peer_id"]
            roster.append((prev,row["name"],row["ready"]))
        need(roster[0][0]==1 and any(row[0]==local for row in roster),"v2 missing actual host/receiver")
        state=(gen,room,epoch,rev,tuple(roster),local,host,stage)
        before=self.room
        if stage=="lobby":
            if reason in START_VETO:
                need(before and before[0:2]==state[0:2] and before[-1]=="lobby" and host and
                     type(native.get("start_ticket")) is int and native["start_ticket"]==self.start_ticket!=0 and
                     epoch>=before[2] and rev>=before[3] and before[5:7]==state[5:7] and
                     (epoch!=before[2] or [x[:2] for x in roster]==[x[:2] for x in before[4]]) and
                     (rev!=before[3] or state[2:5]==before[2:5]),"not the exact dispatched start veto")
                self.room=state
                self.start_ticket=0
                return self.event("host_vote_refused_retryable",reason=reason)
            if before and gen==before[0]:
                need(before[-1]=="lobby" and before[1]==room and epoch>=before[2] and rev>=before[3]
                     and before[5:7]==state[5:7],"invalid room identity, local role or monotonic epoch")
                if epoch==before[2]:
                    need([x[:2] for x in roster]==[x[:2] for x in before[4]],"same epoch cannot substitute cohort")
                    if rev==before[3]:
                        need(before[4]==state[4],"same revision cannot mutate readiness")
            if before is None or (gen,room,epoch)!=(before[0],before[1],before[2]):
                self.pending_ready=None
                self.start_ticket=0
            else:
                if self.start_ticket and before[4]!=state[4]:
                    self.start_ticket=0
                if self.pending_ready:
                    ready = next(row[2] for row in roster if row[0]==local)
                    if rev>self.pending_ready[1][3] and ready is self.pending_ready[2]:
                        self.pending_ready=None
            self.generation=gen
            self.terminal=""
            self.room=state
            return self.event("source_lobby_view",generation=gen,epoch=epoch,revision=rev)
        need(before and before[:3]==state[:3] and before[4:7]==state[4:7] and
             len(roster)>=2 and all(row[2] for row in roster),"pending/held changed room cohort")
        if host:
            need(type(native.get("start_ticket")) is int and native["start_ticket"]==self.start_ticket!=0,
                 "missing exact bridge start attempt")
        if stage=="start_pending":
            need(before[-1]=="lobby" and rev==before[3]+1 and reason=="waiting_for_source_start_votes",
                 "pending must advance exactly one prepared revision")
        else:
            need(before[-1]=="start_pending" and rev==before[3] and reason=="source_start_validated_gameplay_held",
                 "held requires the previous exact preparation, never direct/duplicate held")
        self.room=state
        return self.event("vote_pending" if stage=="start_pending" else "vote_held_display_only",revision=rev)

    def ready_intent(self, route, request, serial):
        need(self.phase=="lan_view" and type(route) is int and route==self.local_route and self.room and
             self.room[-1]=="lobby" and not self.pending_ready and type(request) is dict and set(request)==READY_REQUEST_FIELDS
             and type(serial) is int and serial>self.ready_high_water,"Ready unavailable or stale local dispatch serial")
        target=(request["generation"],request["room_id"],request["epoch"],request["revision"],request["local_peer_id"])
        actual=self.room[:4]+(self.room[5],)
        need(all(type(target[i]) is int for i in (0,2,3,4)) and target==actual and type(request["ready"]) is bool,
             "Ready dispatch references stale cohort")
        self.ready_high_water=serial
        self.pending_ready=(serial,target,request["ready"])
        return self.event("ready_proposed_no_ack",epoch=target[2],revision=target[3],local_serial=serial)

    def ready_failed(self, route, request, serial, reason):
        need(self.phase=="lan_view" and type(route) is int and route==self.local_route and self.room
             and self.room[-1]=="lobby" and self.pending_ready and type(request) is dict
             and set(request)==READY_REQUEST_FIELDS and reason in ("adapter_dispatch_failed","exact_attempt_timed_out"),
             "unbound local Ready failure")
        target=(request["generation"],request["room_id"],request["epoch"],request["revision"],request["local_peer_id"])
        need(all(type(target[i]) is int for i in (0,2,3,4)) and type(request["ready"]) is bool and
             type(serial) is int and (serial,target,request["ready"])==self.pending_ready and target[:3]==self.room[:3],
             "stale local Ready failure may not reset current attempt")
        self.pending_ready=None
        return self.event("local_ready_failure_without_ACK",reason=reason,epoch=target[2],local_serial=serial)

    def start_intent(self, route, ticket):
        need(self.phase=="lan_view" and type(route) is int and route==self.local_route and self.room and
             self.room[-1]=="lobby" and self.room[6] and len(self.room[4])>=2 and all(x[2] for x in self.room[4])
             and type(ticket) is int and ticket>self.start_high_water and self.start_ticket==0 and self.pending_ready is None,
             "only current local host requests vote")
        self.start_high_water=ticket
        self.start_ticket=ticket
        return self.event("host_vote_requested_no_gameplay",ticket=ticket)

    def caption_prepare(self, ticket, host, audience, local_anchor):
        need(self.phase=="offline_fixture_ready" and host is True and self.offer is None
             and type(ticket) is int and ticket>self.caption_high_water and type(audience) is str and audience=="p0" and local_anchor is True,
             "caption candidate needs locally attested current host/site/LOS/audience")
        self.caption_high_water=ticket
        self.offer=(ticket,audience,self.save_lease[0])
        return self.event("private_caption_offer_no_output")

    def caption_commit(self, ticket, host, audience, renewed, presenter_reserved):
        need(self.offer and self.phase=="offline_fixture_ready" and self.save_lease and
             (ticket,audience,self.save_lease[0])==self.offer and type(ticket) is int
             and host is True and renewed is True and presenter_reserved is True,
             "caption requires renewed exact local host evidence and reservation")
        self.offer=None
        return self.event("synthetic_subtitle_only",output="caption",playback=False,lip_sync=False)

    def shutdown(self, reason):
        cancel={"slot":self.slot_receipt is not None,"caption":self.offer is not None,"route":self.local_route,
                "ready":self.pending_ready is not None,"start":self.start_ticket}
        self.enabled.clear()
        self.sidecars_locked=()
        self.phase="closed"
        self.local_route=self.start_ticket=0
        self.generation=-1
        self.room=self.offer=self.pending_ready=self.slot_receipt=self.save_lease=None
        return self.event("shutdown_cancel_before_release",reason=reason,retired=cancel)


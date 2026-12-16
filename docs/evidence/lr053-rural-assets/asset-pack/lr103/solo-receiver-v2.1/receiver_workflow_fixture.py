#!/usr/bin/env python3
"""Inert subsystem shims for the externally owned sale-free solo boot.
Scalar decisions are executed from the exact receiver Policy in the verifier.
There is no Godot scene, actual stock decoder, or real account save here.
"""
from __future__ import annotations

from dataclasses import dataclass, replace


@dataclass(frozen=True)
class Scope:
    intent: str
    mode: str
    role: str
    slot: str
    path: str
    ui_ticket: int
    ticket: str
    root: str
    profile: str
    lease: str
    epoch: int
    preserve: bool=True


@dataclass(frozen=True)
class Storage:
    classification: str
    checkpoint: str=""
    sha: str=""
    relationship: str="none_proven"
    artifact_sha: str=""
    households_retained: bool=True
    native_validated: bool=False
    continuity_bound: bool=False
    read_only: bool=True


@dataclass(frozen=True)
class Grant:
    scope: Scope
    witness: str
    id: str="a"*32
    held_input_only: bool=True


class StockCheckpoint:
    """WorldCheckpoint gate is an inert mock, not recovered native execution."""
    def __init__(self):
        self.arm=False
        self.enabled=False
        self.phase="cold"
        self.backup=False
        self.setup_loads=0
        self.reads=0
        self.write_attempts=0
        self.saved=[]
        self.cancelled=0
        self.trace=[]

    def prepare(self,scope):
        self.trace.append("checkpoint_detached_armed")
        self.arm=True;self.phase="armed"
        return True

    def setup(self):
        if self.arm:
            self.phase="held";return
        self.setup_loads+=1

    def load(self, path, status):
        self.trace.append("explicit_continue_load")
        self.reads+=1
        if self.phase=="held" and status=="checkpoint":
            self.phase="applying";return True
        return False

    def admit(self,witness,read_only):
        self.trace.append("checkpoint_admit")
        if (self.phase,witness) not in {("held","place_once"),("restored","checkpoint_restored")}:
            return False
        self.phase="admitted";self.enabled=not read_only
        return True

    def block(self):
        self.phase="blocked";self.enabled=False;self.cancelled+=1

    def save(self, reason):
        self.write_attempts+=1
        if self.enabled and self.phase=="admitted":
            self.saved.append(reason)


class World:
    def __init__(self):
        self.player=False
        self.controls=False
        self.sidecars=set()
        self.sidecar_reads=0
        self.sidecar_writes=0
        self.role="offline"
        self.scene_attached=False
        self.spawn_outcome="place_once"
        self.relationship_result=True
        self.attested_restore=True
        self.placement_calls=0
        self.relation_calls=0
        self.position="bootstrap-shore"
        self.mount_id="one"
        self.tree_id="managed-tree"
        self.arbiter_phase="held"
        self.scene_departed=False
        self.pose_at_continue="existing-pose-normal-v2-lift"
        self.sources=["living_world","village_residents"]
        self.trace=[]

    def place(self):
        self.placement_calls+=1
        if self.spawn_outcome=="place_once": self.position=(-8.75,6.56,154.0)
        return self.spawn_outcome

    def attach(self):
        self.scene_attached=True
        self.sidecar_reads+=len(set(self.sources)-self.sidecars)

    def notifications(self):
        self.sidecar_writes+=len(set(self.sources)-self.sidecars)


class Broker:
    def __init__(self,scope,storage):
        self.scope=scope;self.storage=storage;self.fresh=True;self.accept_pair=True;self.commit_pair=True
        self.role="offline";self.release_count=0;self.consumed=set();self.changed_during_commit=False
        self.sink=True;self.menu_approve=True;self.menu_wrong_ticket=False;self.menu_events=[];self.menu_mutation=None;self.time_over=False;self.consume_runs_long=False;self.menu_runs_long=False

    def inspect(self, scope, storage):
        return self.fresh and self.role=="offline" and self.scope==scope and self.storage==storage

    def consume(self,scope,grant,witness):
        if not self.accept_pair or grant.id in self.consumed or grant.scope!=scope or grant.witness!=witness:
            return False
        self.consumed.add(grant.id)
        if self.consume_runs_long:self.time_over=True
        return True

    def release(self,scope,grant,witness,world):
        if not self.commit_pair or grant.id not in self.consumed or not self.fresh:
            return False
        self.release_count+=1
        world.player=True;world.controls=True;world.arbiter_phase="admitted"
        if self.changed_during_commit:
            self.fresh=False  # held callback race/revocation fixture
        return True


    def approve_menu(self,scope,grant,witness,world,checkpoint):
        if not self.menu_approve or not self.sink:
            return None
        event=("world_entry_approved", scope.ui_ticket+int(self.menu_wrong_ticket), grant.id, witness)
        self.menu_events.append(event)
        if self.menu_mutation is not None:self.menu_mutation(world,checkpoint)
        if self.menu_runs_long:self.time_over=True
        return event


class Model:
    def __init__(self,policy,scope,storage,broker: Broker,world: World,cp: StockCheckpoint):
        self.policy=policy;self.scope=scope;self.storage=storage;self.broker=broker;self.world=world;self.cp=cp
        self.phase="cold";self.witness="";self.used=False;self.relation=False
        self.trace=[]
        self.mounted=None
    def fail(self):
        self.trace.append("revoke_checkpoint_and_input")
        self.cp.block();self.world.player=False;self.world.controls=False
        self.phase="blocked"
        return "blocked"
    def start(self):
        s=self.scope;d=self.storage
        if not self.policy["intent_allows"](s.intent,s.mode,s.role,s.slot,s.preserve) or s.path!=self.policy["slot_path"](s.slot):
            return self.fail()
        if d.continuity_bound or not d.read_only or not self.policy["matching_storage"](s.intent,d.classification,d.relationship,d.households_retained,d.native_validated):
            return self.fail()
        if not self.broker.inspect(s,d):
            return self.fail()
        self.phase="reserved"
        return self.phase
    def attach(self):
        if self.phase!="reserved" or not self.broker.inspect(self.scope,self.storage):
            return self.fail()
        self.cp.prepare(self.scope)
        self.world.sidecars.update(self.world.sources)  # only before attach
        self.trace.extend(["sidecars_pre_attach","checkpoint_pre_attach"])
        self.world.attach();self.cp.setup()
        self.mounted=(self.world.mount_id,self.world.tree_id)
        self.phase="held";return self.phase
    def mounted_exact(self):
        return self.world.scene_attached and not self.world.scene_departed and self.mounted==(self.world.mount_id,self.world.tree_id)
    def held(self,writer=True):
        return self.mounted_exact() and self.world.arbiter_phase=="held" and self.world.role=="offline" and not self.world.player and not self.world.controls \
          and set(self.world.sources)==self.world.sidecars and (not writer or not self.cp.enabled)
    def step(self):
        if not self.held() or not self.broker.inspect(self.scope,self.storage):
            return self.fail()
        signal=""
        if self.phase=="held" and self.scope.intent=="new":
            signal=self.world.place()
        elif self.phase=="held" and self.scope.intent=="continue":
            if self.cp.load(self.scope.path,"checkpoint") and self.cp.backup==self.storage.checkpoint.endswith(".bak"):
                signal=self.cp.phase
        elif self.phase=="applying":
            signal=self.cp.phase
            if signal=="restored":
                if not self.world.attested_restore:
                    signal="hold_unproved_checkpoint"
                elif self.storage.relationship=="committed":
                    self.world.relation_calls+=1
                    self.relation=self.world.relationship_result
                    if not self.relation:
                        signal="hold_missing_relationships"
        result=self.policy["next_step"](self.phase,self.scope.intent,signal,self.broker.inspect(self.scope,self.storage),
                                       self.held(False),self.held())
        if result=="wait":return "wait"
        if result=="restore_queued": self.phase="applying";return self.phase
        if result in ("new_ready","restore_ready"):
            self.phase="ready";self.witness="place_once" if result=="new_ready" else "checkpoint_restored"
            return self.phase
        return self.fail()
    def commit(self,grant):
        if self.phase in ("admitted","blocked"):
            return "closed_no_change"
        if self.phase!="ready" or self.used or self.broker.time_over or not self.held() or not self.broker.inspect(self.scope,self.storage):
            return self.fail()
        if grant.scope!=self.scope or grant.witness!=self.witness or grant.held_input_only is not True:
            return self.fail()
        self.used=True
        pair=self.broker.consume(self.scope,grant,self.witness)
        self.trace.append("consume_held_pair")
        if not self.policy["release_allowed"](self.phase,self.scope.intent,self.witness,self.broker.inspect(self.scope,self.storage) and self.broker.sink and not self.broker.time_over,
              self.held(False),self.held(),pair,grant.scope==self.scope,self.storage.continuity_bound,self.storage.read_only):
            return self.fail()
        required_phase="held" if self.scope.intent=="new" else "restored"
        if self.cp.phase!=required_phase:
            return self.fail()
        self.trace.append("release_input_only_checkpoint_still_held")
        if not self.broker.release(self.scope,grant,self.witness,self.world) or not self.broker.inspect(self.scope,self.storage) \
           or not self.world.player or not self.world.controls or self.cp.enabled or self.cp.phase!=required_phase:
            return self.fail()
        witnessed=self.broker.approve_menu(self.scope,grant,self.witness,self.world,self.cp)
        if witnessed!=("world_entry_approved",self.scope.ui_ticket,grant.id,self.witness) or not self.broker.sink or not self._exact_read_only_started() or self.broker.time_over:
            return self.fail()
        self.phase="admitted";return self.phase

    def _exact_read_only_started(self):
        expected="held" if self.scope.intent=="new" else "restored"
        return (self.mounted_exact() and self.world.arbiter_phase=="admitted" and self.world.role=="offline" and
                not self.cp.enabled and self.cp.phase==expected and self.broker.inspect(self.scope,self.storage))

    def active_input(self):
        if self.phase!="admitted":
            return False
        if not self._exact_read_only_started():
            self.fail();return False
        return True

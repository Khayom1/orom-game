"""Detached LR-113-A interface proof. Not a runtime/producers adapter."""
from dataclasses import dataclass, field
from math import isfinite
import re

J2_SCHEMA = "orom.lr113.inert-swim-ownership/2"
MAX_J2 = 2147483646
MAX_J3 = (1 << 63) - 1
TOKEN_NONE = 0
CMD_NONE = 0
STAGE_SWIMMING = 2
RESULT_NONE = 0
WATER_CONTACT_MASK = 512 | 1024 | 2048
# These are exact source envelope property names, not a common identity set.
J2_STATE_KEYS = frozenset(("schema","receiver","world","epoch","tick","role","wet","active","entries","exits"))
J2_ALWAYS_FALSE = frozenset(("native_observed","may_apply_motion","may_emit_contact",
                             "may_write_position_or_save","may_claim_live_authority"))
J2_ADVICE_KEYS = J2_ALWAYS_FALSE | frozenset(("schema","status","reason","state","mode",
                                            "foot_contact_reference","dry_footing_reference","sole_used",
                                            "authored_bed_reference","decision_bed_reference","depth","immersion"))
J3_INPUT_KEYS = frozenset(("sequence","delta_us","command","token","geometry_sequence","fixture_id","revision",
                          "water_safe","shore_clear","water_y","stroke_effort","stationary","door_clear",
                          "trajectory_clear","occupancy","sill_top","seat_surface","footwell","brace_grip",
                          "has_blocker","blocker","reset_clear"))
J3_READBACK_KEYS = frozenset(("stage","result","fault","sequence","seen_token","fixture_id","phase_us",
                             "stage_fraction","contacts","hand_l","hand_r","sole_l","sole_r","pelvis_seat","head_look"))


@dataclass(frozen=True, slots=True)
class Verdict:
    disposition: str
    cue: str | None = None
    may_change_water_state: bool = field(default=False, init=False)
    may_change_player_state: bool = field(default=False, init=False)
    may_change_seat_state: bool = field(default=False, init=False)
    may_move_or_mount: bool = field(default=False, init=False)
    may_take_camera_or_input: bool = field(default=False, init=False)
    may_command_visual: bool = field(default=False, init=False)
    may_emit_effects: bool = field(default=False, init=False)
    may_write_or_save: bool = field(default=False, init=False)
    native_or_integration_admitted: bool = field(default=False, init=False)


@dataclass(frozen=True, slots=True, eq=False)
class DetachedFixture:
    """Only a harness-owned value; does not originate in either real packet."""
    game_receiver: str
    game_world: str
    game_epoch: int
    game_role: str
    visual_fixture_id: int
    visual_revision: int


@dataclass(frozen=True, slots=True, eq=False)
class DetachedSample:
    """A deliberately shared *object* from one toy observation."""
    fixture: DetachedFixture
    game_tick: int
    visual_seq: int


@dataclass(frozen=True, slots=True)
class Observed:
    """Caller-supplied prior toy observation, not a signed/serialized history."""
    sample: DetachedSample
    visual_seen_token: int


def _exact_fields(x, keys):
    return type(x) is dict and all(type(k) is str for k in x) and frozenset(x)==keys


def _int(x, low=0, high=MAX_J3):
    return type(x) is int and low <= x <= high


def _key(s):
    return type(s) is str and re.fullmatch(r"[a-z][a-z0-9_]{0,47}",s) is not None


def _finite(x, low, high):
    return type(x) in (int,float) and low <= x <= high and isfinite(x)


def _scope(s):
    if type(s) is not DetachedSample or type(s.fixture) is not DetachedFixture:
        return False
    f=s.fixture
    return (_key(f.game_receiver) and _key(f.game_world) and _int(f.game_epoch,1,MAX_J2)
            and type(f.game_role) is str and f.game_role in ("local_player","local_npc")
            and _int(f.visual_fixture_id,1) and _int(f.visual_revision,1)
            and _int(s.game_tick,0,MAX_J2) and _int(s.visual_seq,1))


def raw_producers_are_not_joinable(_game_reply, _visual_input, _visual_readback):
    """Never promote raw current envelopes, even if they contain equal numbers."""
    return Verdict("hold_no_common_producer_scope")


def _pure_game_steady_swim(sample,reply):
    if not _exact_fields(reply,J2_ADVICE_KEYS) or any(reply[k] is not False for k in J2_ALWAYS_FALSE):
        return False
    f=sample.fixture
    state=reply["state"]
    return (_exact_fields(state,J2_STATE_KEYS)
            and all(type(reply[k]) is str for k in ("schema","status","reason","mode"))
            and reply["schema"]==J2_SCHEMA and reply["status"]=="advice"
            and reply["reason"]=="fixture_source_classification_only" and reply["mode"]=="swim"
            and reply["foot_contact_reference"] is False and reply["dry_footing_reference"] is False
            and type(reply["sole_used"]) is bool
            and all(_finite(reply[k],-4096.,4096.) for k in ("authored_bed_reference","decision_bed_reference"))
            and _finite(reply["depth"],0.,8192.) and reply["depth"]>1.03
            and _finite(reply["immersion"],0.,8192.) and reply["immersion"]>.66
            and all(type(state[k]) is str for k in ("schema","receiver","world","role"))
            and state["schema"]==J2_SCHEMA and state["receiver"]==f.game_receiver and state["world"]==f.game_world
            and _int(state["epoch"],1,MAX_J2) and state["epoch"]==f.game_epoch
            and _int(state["tick"],0,MAX_J2) and state["tick"]==sample.game_tick
            and state["role"]==f.game_role and state["wet"] is True and state["active"] is True
            and _int(state["entries"],1,MAX_J2) and _int(state["exits"],0,MAX_J2)
            and state["entries"]-state["exits"]==1)


def _quiet_visual_swim(sample,inp,out,prior_token):
    if not _exact_fields(inp,J3_INPUT_KEYS) or not _exact_fields(out,J3_READBACK_KEYS):
        return False
    f=sample.fixture
    sid=sample.visual_seq
    return (all(_int(inp[k],1) and inp[k]==sid for k in ("sequence","geometry_sequence"))
            and _int(out["sequence"],1) and out["sequence"]==sid
            and _int(inp["fixture_id"],1) and inp["fixture_id"]==f.visual_fixture_id
            and _int(out["fixture_id"],1) and out["fixture_id"]==f.visual_fixture_id
            and _int(inp["revision"],1) and inp["revision"]==f.visual_revision
            and _int(inp["delta_us"],1,50000) and _int(inp["command"],CMD_NONE,CMD_NONE)
            and _int(inp["token"],TOKEN_NONE,TOKEN_NONE) and inp["water_safe"] is True
            and _finite(inp["water_y"],.52,1.03) and _finite(inp["stroke_effort"],0.,1.)
            and _int(out["stage"],STAGE_SWIMMING,STAGE_SWIMMING)
            and _int(out["result"],RESULT_NONE,RESULT_NONE) and _int(out["fault"],RESULT_NONE,RESULT_NONE)
            and _int(out["seen_token"],max(1,prior_token))
            and _int(out["phase_us"],0,999999) and type(out["stage_fraction"]) is float and out["stage_fraction"]==1.
            and _int(out["contacts"],0,WATER_CONTACT_MASK) and (out["contacts"] & ~WATER_CONTACT_MASK)==0)


def detached_toy_only(previous, gameplay_sample, visual_sample, game_reply, visual_input, visual_readback):
    """Read-only proof, not callable from a game/HUD. No cursor is persisted."""
    if not _scope(gameplay_sample) or not _scope(visual_sample) or gameplay_sample is not visual_sample:
        return Verdict("hold_not_same_harness_sample")
    now=gameplay_sample
    if (type(previous) is not Observed or not _scope(previous.sample)
            or previous.sample.fixture is not now.fixture or not _int(previous.visual_seen_token)
            or now.game_tick!=previous.sample.game_tick+1 or now.visual_seq<=previous.sample.visual_seq):
        return Verdict("hold_duplicate_out_of_order_or_unknown_toy_history")
    if not _pure_game_steady_swim(now,game_reply):
        return Verdict("hold_no_current_j2_swim_advice")
    if not _quiet_visual_swim(now,visual_input,visual_readback,previous.visual_seen_token):
        return Verdict("hold_no_current_quiet_j3_swim")
    return Verdict("information_only","toy_swim_pose_agrees")

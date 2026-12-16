#!/usr/bin/env python3
"""Offline LR-102 Tajik dialogue selector. No audio loading, networking or save writes."""
from __future__ import annotations
from argparse import ArgumentParser
from collections import OrderedDict
from copy import deepcopy
from dataclasses import dataclass
from hashlib import sha256
import json
from pathlib import Path
import re
import sys

HERE = Path(__file__).resolve().parent
SCHEMA = "orom.lr102.dialogue-sidecar/1"
LIMIT = 96
RECENT = 8
MAX_TIME = 9_000_000_000
MAX_EVENTS = 32
OFFER_MS = 350
REPEAT_MS = 35_000
MAX_TURN_MS = 9_000
AMBIENT_MS = 20_000
PLAYER_MS = 1_750
PRIORITY = {
    "warning":100,"help":55,"greet":40,"ask_weather":40,"ask_family":40,"ask_work":40,
    "farewell":38,"accept_shelter":42,"talk":35,"family_answer":18,"family_open":12,
}
AMBIENT = {"family_open","family_answer"}
FOLLOW = {"family_answer","accept_shelter"}
PARTICIPANTS = {"p0","p1","p2","p3"}
MOVE = {"ready","seated","walking","working","phone","driving","fleeing","sleeping","unavailable"}
AVAILABLE = {"ready","seated","walking","working"}
CANCEL = {"range_lost","speaker_unloaded","listener_unloaded","paused","world_change","presenter_refused"}
CONDITIONS = {
    "site":{"lake","village","bogiston","chashmasor"},
    "place":{"home","porch","lane","shore","work","tea","garden"},
    "time":{"morning","day","evening","night"},
    "weather":{"dry","light_rain","rain","fog","wind","approaching"},
    "mood":{"calm","friendly","tired","alarmed","wary"},
    "activity":{"walk","rest","home_rest","view","shore","work","shop","garden","meal",
                "family_time","shelter","conversation","tea","fish","unknown"},
    "job":{"","baker","shopkeeper","garden","household","mechanic","tea_host"},
    "relative":{"known","unknown"},
    "hazard":{"none","stone","vehicle","water","crowd","storm"},
    "known":{"new","seen","returning"},
    "shelter":{"open","not_confirmed"},
    "prior":{"","rain","morning","day","evening","shelter"},
}
BASE_KEYS = {"intent","actor","to","audience","site","place","minute","rain","wind","fog","approaching",
             "mood","activity","actor_state","to_state","distance_mm","audience_mm","same_space","observer_clear",
             "line_clear","shelter_open","hazard","event_id","event_age_ms","turn"}
TOKEN = re.compile(r"[a-z][a-z0-9_]{0,47}\Z")
INTERP = re.compile(r"\{([a-z]+)\}")


def check(ok,why):
    if not ok:
        raise ValueError(why)


def digest(s):
    return sha256(s).hexdigest()


def readjson(raw):
    return json.loads(raw,parse_constant=lambda x: (_ for _ in ()).throw(ValueError("nonfinite JSON")))


def integer(value,lo,hi):
    return type(value) is int and lo<=value<=hi


def lower_word(value,vals):
    return type(value) is str and value in vals


def denial(reason):
    return {"ok":False,"reason":reason,"action":"silence"}


@dataclass(frozen=True)
class Corpus:
    actors:dict
    by_intent:dict
    by_id:dict
    legacy:dict

    @classmethod
    def load(cls,data):
        check(type(data) is dict and data.get("schema")=="orom.lr102.dialogue-corpus/1"
              and data.get("language")=="tg-TJ","corpus schema")
        actors=data["actors"]
        check(len(actors)==24,"exact baseline roster size")
        for i,a in actors.items():
            check(TOKEN.fullmatch(i) and "player" not in actors and
                  set(a)=={"name","site","job","job_tg","relative","family","profile"} and
                  all(type(x) is str and len(x)<90 for x in a.values()) and a["name"] and
                  a["site"] in CONDITIONS["site"] and a["job"] in CONDITIONS["job"],"actor metadata")
            if a["relative"]:
                partner=actors[a["relative"]]
                check(partner["relative"]==i and a["site"]==partner["site"] and
                      a["family"]==partner["family"] and bool(a["family"]),"asymmetric authored household")
        match={}
        byid={}
        legacy=data["legacy_references"]["exact_clip_identifiers"]
        check(0<len(data["rules"])<=96,"limited corpus")
        for line in data["rules"]:
            need_keys={"id","intent","rank","group","text","when"}
            check(need_keys<=set(line)<=need_keys|{"next","turn_tag","legacy"} and
                  TOKEN.fullmatch(line["id"]) and TOKEN.fullmatch(line["group"]) and line["intent"] in PRIORITY
                  and integer(line["rank"],0,100) and 5<=len(line["text"])<=220
                  and line["id"] not in byid,"rule shape")
            checks=line["when"]
            check(type(checks) is dict and all(k in CONDITIONS and type(v) is list and
                  0<len(v)<=7 and len(v)==len(set(v)) and all(x in CONDITIONS[k] for x in v)
                  for k,v in checks.items()),"unknown predicate")
            fields=INTERP.findall(line["text"])
            check(all(f in {"job","relative"} for f in fields) and
                  "{" not in INTERP.sub("",line["text"]) and "}" not in INTERP.sub("",line["text"]),"unknown template field")
            if "job" in fields:
                check("job" in checks and "" not in checks["job"],"unguarded job")
            if "relative" in fields:
                check(checks.get("relative")==["known"],"unguarded relation")
            if "next" in line:
                check(line["next"] in FOLLOW and line.get("turn_tag","shelter") in CONDITIONS["prior"] and
                      ((line["intent"]=="family_open")==(line["next"]=="family_answer")),"invalid follow-up graph")
            if "legacy" in line:
                item=legacy[line["legacy"]]
                h=digest(line["text"].encode())
                check(not fields and set(item)=={"low","high"} and all(q["text_sha256"]==h for q in item.values()),
                      "nonexact legacy caption")
            byid[line["id"]]=line
            match.setdefault(line["intent"],[]).append(line)
        return cls(deepcopy(actors),deepcopy(match),deepcopy(byid),deepcopy(legacy))


def snapshot(raw,c):
    check(type(raw) is dict and set(raw)==BASE_KEYS,"context shape")
    z=raw.copy()
    for k,values in (("intent",PRIORITY),("actor",c.actors),("to",set(c.actors)|{"player"}),
                     ("audience",PARTICIPANTS),("site",CONDITIONS["site"]),("place",CONDITIONS["place"]),
                     ("mood",CONDITIONS["mood"]),("activity",CONDITIONS["activity"]),
                     ("hazard",CONDITIONS["hazard"]),("actor_state",MOVE),("to_state",MOVE)):
        check(lower_word(z[k],values),"unrecognized "+k)
    for k,lo,hi in (("minute",0,1439),("rain",0,1000),("wind",0,1000),("fog",0,1000),
                    ("distance_mm",0,100_000),("audience_mm",0,100_000),
                    ("event_id",0,MAX_TIME),("event_age_ms",0,300_000),("turn",0,MAX_TIME)):
        check(integer(z[k],lo,hi),"invalid "+k)
    for k in ("approaching","same_space","line_clear","observer_clear","shelter_open"):
        check(type(z[k]) is bool,"invalid "+k)
    check((z["intent"] in AMBIENT)==(z["to"]!="player") and z["actor"]!=z["to"],"misdirected audience")
    check((z["intent"] in FOLLOW)==bool(z["turn"]),"inapplicable turn")
    check((z["intent"]=="warning")==bool(z["event_id"] and z["hazard"]!="none") and
          (z["intent"]=="warning" or (not z["event_id"] and z["hazard"]=="none" and not z["event_age_ms"])),
          "inapplicable or missing incident")
    return z


def summarize(x,who,encounters,prior):
    time=x["minute"]
    band="morning" if 300<=time<660 else "day" if 660<=time<1020 else "evening" if 1020<=time<1260 else "night"
    weather=("rain" if x["rain"]>=400 else "fog" if x["fog"]>=550 else "wind" if x["wind"]>=730 else
             "approaching" if x["approaching"] else "light_rain" if x["rain"]>0 else "dry")
    return {"site":x["site"],"place":x["place"],"time":band,"weather":weather,"mood":x["mood"],
            "activity":x["activity"],"job":who["job"],"relative":"known" if who["relative"] else "unknown",
            "hazard":x["hazard"],"known":"returning" if encounters>=2 else "seen" if encounters else "new",
            "shelter":"open" if x["shelter_open"] else "not_confirmed","prior":prior}


def render(c,line,actor):
    who=c.actors[actor]
    values={"job":who["job_tg"],"relative":c.actors[who["relative"]]["name"] if who["relative"] else ""}
    phrase=INTERP.sub(lambda q:values[q[1]],line["text"])
    return {"id":line["id"],"text":phrase,"speaker":who["name"],"speaker_id":actor,
            "duration_ms":min(7700,max(2450,1150+len(phrase)*56)),
            "voice_available":False,"voice_path":"","voice_seconds":0.0,"pitch":1.0,
            "legacy_id":line.get("legacy","")}


class Dialogue:
    """One host-side arbitration scope; never creates or plays a sound on its own."""

    def __init__(self,corpus):
        self.c=corpus
        self.history=OrderedDict()
        self.events=OrderedDict()
        self.clock=-1
        self.seq=0
        self.offer=None
        self.active=None
        self.turn=None
        self.ambient_at=-AMBIENT_MS
        self.warning_at={}

    def _tick(self,now):
        check(integer(now,0,MAX_TIME) and now>=self.clock,"invalid monotonic time")
        self.clock=now
        if self.offer and now>self.offer["deadline"]:
            self.offer=None
        if self.active and now>=self.active["end"]:
            self.active=None
        if self.turn and now>self.turn["expires"]:
            self.turn=None
        while self.events and now-next(iter(self.events.values()))>45000:
            self.events.popitem(last=False)

    def _key(self,x):
        peers=tuple(sorted((x["actor"],x["to"]))) if x["intent"] in AMBIENT else (x["actor"],"player")
        return (x["audience"],*peers)

    def _base(self,x,now):
        quiet=denial
        K=x["intent"]
        who=self.c.actors[x["actor"]]
        if not (x["same_space"] and x["line_clear"] and x["actor_state"] in AVAILABLE and
                x["to_state"] in AVAILABLE and x["distance_mm"]<=2600 and x["audience_mm"]<=4800):
            return quiet("not_near_clear_and_available")
        if K in AMBIENT:
            if not x["observer_clear"]:
                return quiet("ambient_outside_listener_space")
            partner=self.c.actors[x["to"]]
            if (who["relative"]!=x["to"] or partner["relative"]!=x["actor"] or who["site"]!=x["site"] or
                x["activity"] not in {"family_time","conversation","home_rest","shelter","rest"}):
                return quiet("household_or_activity_mismatch")
            if K=="family_open" and (x["mood"] not in {"calm","friendly"} or now-self.ambient_at<AMBIENT_MS):
                return quiet("ambient_quiet")
        wait=self.turn
        prior=""
        if K in FOLLOW:
            if not wait or x["turn"]!=wait["token"] or K!=wait["expected"] or now<wait["earliest"]:
                return quiet("no_live_turn")
            if (x["actor"],x["to"],x["audience"],x["site"])!=wait["reply_identity"]:
                return quiet("wrong_turn_partner")
            if x["mood"] not in {"calm","friendly"}:
                return quiet("reply_inappropriate_now")
            prior=wait["tag"]
        if K=="warning":
            event=(x["site"],x["hazard"],x["event_id"])
            if x["event_age_ms"]>2500 or x["event_id"]<=0:
                return quiet("stale_incident")
            if event in self.events:
                return quiet("incident_already_spoken")
            if now-self.warning_at.get(event[:2],-AMBIENT_MS)<6500:
                return quiet("incident_channel_cooldown")
        else:
            event=None
        row=self.history.get(self._key(x),{"encounters":0,"at":-AMBIENT_MS,"recent":[]})
        if K not in FOLLOW and K not in {"family_open","warning"} and now-row["at"]<PLAYER_MS:
            return quiet("pair_cooldown")
        if K not in {"warning","help","farewell"} and x["mood"]=="alarmed":
            return quiet("alarm_requires_event_or_help")
        if self.active and (self.active["audience"]!=x["audience"] or K!="warning" or
                            self.active["priority"]>=PRIORITY[K]):
            return quiet("speech_busy")
        facts=summarize(x,who,row["encounters"],prior)
        options=[r for r in self.c.by_intent.get(K,()) if all(facts[k] in v for k,v in r["when"].items())]
        if not options:
            return quiet("no_relevant_rule")
        hot={g for g,_,ms in row["recent"] if now-ms<REPEAT_MS}
        if K!="warning":
            options=[r for r in options if r["group"] not in hot]
        if not options:
            return quiet("repeat_suppressed")
        options.sort(key=lambda r:(-(r["rank"]+len(r["when"])),r["id"]))
        top=options[0]["rank"]+len(options[0]["when"])
        equal=[r for r in options if r["rank"]+len(r["when"])==top]
        chosen=equal[row["encounters"]%len(equal)]
        return {"ok":True,"rule":chosen,"event":event,"priority":PRIORITY[K]}

    def propose(self,frame,now,*,authority=False):
        if authority is not True:
            return denial("host_authority")
        try:
            x=snapshot(frame,self.c)
            self._tick(now)
        except ValueError:
            return denial("invalid_context")
        if self.offer:
            return denial("offer_reserved")
        base=self._base(x,now)
        if not base["ok"]:
            return base
        if self.seq>=MAX_TIME-1:
            return denial("session_exhausted")
        self.seq+=1
        self.offer={"token":self.seq,"deadline":now+OFFER_MS,"frame":x,"id":base["rule"]["id"]}
        # Reserved text is not a command to present; only a committed offer is.
        return {"ok":True,"action":"offer","token":self.seq,"audience":x["audience"],"deadline_ms":now+OFFER_MS}

    def commit(self,token,fresh,now,*,ready,authority=False):
        if authority is not True:
            return denial("host_authority")
        try:
            x=snapshot(fresh,self.c)
            check(integer(token,1,MAX_TIME) and type(ready) is bool,"commit shape")
            self._tick(now)
        except ValueError:
            return denial("invalid_context")
        o=self.offer
        if not o or o["token"]!=token:
            return denial("stale_offer")
        if x["audience"]!=o["frame"]["audience"]:
            return denial("wrong_audience")
        self.offer=None
        if not ready:
            return denial("presenter_declined")
        fields=("intent","actor","to","audience","site","place","turn","event_id","hazard")
        if any(x[k]!=o["frame"][k] for k in fields):
            return denial("context_changed")
        base=self._base(x,now)
        if not base["ok"] or base["rule"]["id"]!=o["id"]:
            return denial("context_changed")
        r=base["rule"]
        out=render(self.c,r,x["actor"])
        stop=self.active["token"] if self.active else 0
        stop_audience=self.active["audience"] if self.active else ""
        self.turn=None
        if x["intent"]=="family_open":
            self.ambient_at=now
        key=self._key(x)
        row=self.history.pop(key,{"encounters":0,"at":-AMBIENT_MS,"recent":[]})
        row["recent"]=(row["recent"]+[(r["group"],r["id"],now)])[-RECENT:]
        if x["intent"]!="warning":
            row["encounters"]=min(99999,row["encounters"]+1)
        row["at"]=now
        self.history[key]=row
        while len(self.history)>LIMIT:
            self.history.popitem(last=False)
        if base["event"]:
            self.events[base["event"]]=now
            self.warning_at[base["event"][:2]]=now
            while len(self.events)>MAX_EVENTS:
                self.events.popitem(last=False)
        end=now+out["duration_ms"]
        self.active={"token":token,"end":end,"priority":base["priority"],"audience":x["audience"]}
        if "next" in r:
            a,b=(x["to"],x["actor"]) if r["next"]=="family_answer" else (x["actor"],x["to"])
            self.turn={"token":token,"audience":x["audience"],"expected":r["next"],"earliest":end+250,"expires":end+MAX_TURN_MS,
                       "reply_identity":(a,b,x["audience"],x["site"]),"tag":r.get("turn_tag","shelter")}
        return {"ok":True,"action":"subtitle","token":token,"audience":x["audience"],
                "replace_token":stop,"replace_audience":stop_audience,
                "expires_ms":end,"next_intent":r.get("next",""),**out}

    def cancel(self,token,why,now,*,audience,authority=False):
        if authority is not True:
            return denial("host_authority")
        try:
            check(integer(token,1,MAX_TIME) and lower_word(why,CANCEL) and lower_word(audience,PARTICIPANTS),
                  "cancellation shape")
            self._tick(now)
        except ValueError:
            return denial("invalid_context")
        cleared=False
        if self.offer and self.offer["token"]==token and self.offer["frame"]["audience"]==audience:
            self.offer=None
            cleared=True
        if self.active and self.active["token"]==token and self.active["audience"]==audience:
            self.active=None
            cleared=True
        if self.turn and self.turn["token"]==token and self.turn["audience"]==audience:
            self.turn=None
            cleared=True
        if not cleared:
            return denial("stale_cancellation")
        return {"ok":True,"action":"cancel","token":token,"audience":audience,"reason":why}

    def export_state(self):
        # No gameplay save writes, active channel, current incident, raw voice,
        # locations, or external profile identifiers in this optional sidecar.
        return {"schema":SCHEMA,"records":[{"audience":aud,"pair":[a,b],"encounters":v["encounters"],
                 "recent":[i for _,i,_ in v["recent"]]} for (aud,a,b),v in self.history.items()]}

    def load_state(self,state,now,*,authority=False):
        if authority is not True:
            return False
        try:
            check(integer(now,0,MAX_TIME) and now>=self.clock and
                  (not self.active or now>=self.active["end"]) and
                  (not self.offer or now>self.offer["deadline"]) and
                  type(state) is dict and set(state)=={"schema","records"}
                  and state["schema"]==SCHEMA and type(state["records"]) is list
                  and len(state["records"])<=LIMIT,"unsupported save schema")
            new=OrderedDict()
            for row in state["records"]:
                check(type(row) is dict and set(row)=={"audience","pair","encounters","recent"}
                      and lower_word(row["audience"],PARTICIPANTS) and type(row["pair"]) is list
                      and len(row["pair"])==2 and integer(row["encounters"],0,99999),"invalid save entry")
                a,b=row["pair"]
                check(lower_word(a,self.c.actors) and lower_word(b,set(self.c.actors)|{"player"})
                      and (b=="player" or (a<b and self.c.actors[a]["relative"]==b)),"invalid save pair")
                key=(row["audience"],a,b)
                recent=row["recent"]
                check(key not in new and type(recent) is list and len(recent)<=RECENT
                      and all(lower_word(i,self.c.by_id) for i in recent),"invalid save memory")
                new[key]={"encounters":row["encounters"],"at":now-PLAYER_MS,
                          "recent":[(self.c.by_id[i]["group"],i,now-REPEAT_MS+5000) for i in recent]}
        except ValueError:
            return False
        # World/history restoration may replace durable encounter counts, but
        # it may not roll back live host anti-spam gates for this instance.
        for key,live in self.history.items():
            recent=[(g,i,t) for g,i,t in live["recent"] if now-t<REPEAT_MS]
            if not recent and now-live["at"]>=PLAYER_MS:
                continue
            row=new.pop(key,{"encounters":0,"at":now-PLAYER_MS,"recent":[]})
            record={}
            for g,i,t in row["recent"]+recent:
                if g not in record or t>=record[g][2]:
                    record[g]=(g,i,t)
            row["recent"]=sorted(record.values(),key=lambda item:item[2])[-RECENT:]
            row["at"]=max(row["at"],live["at"])
            new[key]=row
        while len(new)>LIMIT:
            new.popitem(last=False)
        self._tick(now)
        self.history=new
        self.active=self.offer=self.turn=None
        # Keep tickets monotonically unique on the same instance after reload.
        return True

    def import_legacy(self,durable,now,*,audience,authority=False):
        if authority is not True or not lower_word(audience,PARTICIPANTS) or type(durable) is not dict:
            return 0
        try:
            self._tick(now)
        except ValueError:
            return 0
        aliases={q.get("legacy"):i for i,q in self.c.by_id.items() if q.get("legacy")}
        count=0
        for a in self.c.actors:  # Don't enumerate arbitrary save/client data.
            v=durable.get(a)
            if type(v) is not dict or not integer(v.get("encounters"),0,99999):
                continue
            ids=v.get("recent",[])
            ids=ids[-RECENT:] if type(ids) is list else []
            prior=[aliases[i] for i in ids if lower_word(i,aliases)]
            key=(audience,a,"player")
            if key in self.history:
                continue
            self.history[key]={"encounters":v["encounters"],"at":now-PLAYER_MS,
                "recent":[(self.c.by_id[i]["group"],i,now-REPEAT_MS+5000) for i in prior]}
            count+=1
            while len(self.history)>LIMIT:
                self.history.popitem(last=False)
        return count


def default_corpus():
    raw=(HERE/"corpus.tg.json").read_bytes()
    return Corpus.load(readjson(raw))


def cli():
    p=ArgumentParser(description=__doc__)
    p.add_argument("--trace",type=Path,required=True,
                   help="offline local JSON action sequence; no actual network or game effects")
    opt=p.parse_args()
    cb=default_corpus()
    raw=opt.trace.read_bytes()
    check(len(raw)<=256_000,"trace bound")
    steps=readjson(raw)
    check(type(steps) is list and len(steps)<=256,"trace actions")
    d=Dialogue(cb)
    result=[]
    for q in steps:
        call=q.get("call")
        if call=="propose":
            value=d.propose(q["frame"],q["now"],authority=q.get("authority",False))
        elif call=="commit":
            value=d.commit(q["token"],q["frame"],q["now"],ready=q["ready"],authority=q.get("authority",False))
        elif call=="cancel":
            value=d.cancel(q["token"],q["reason"],q["now"],audience=q["audience"],authority=q.get("authority",False))
        elif call=="legacy":
            value=d.import_legacy(q["state"],q["now"],audience=q["audience"],authority=q.get("authority",False))
        elif call=="restore":
            value=d.load_state(q["state"],q["now"],authority=q.get("authority",False))
        elif call=="state":
            value=d.export_state()
        else:
            raise ValueError("unknown trace operation")
        result.append(value)
    print(json.dumps(result,ensure_ascii=False,sort_keys=True,indent=2))


if __name__=="__main__":
    cli()

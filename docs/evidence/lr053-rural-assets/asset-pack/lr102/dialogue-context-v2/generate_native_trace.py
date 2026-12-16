#!/usr/bin/env python3
"""Generate offline reference I/O for the isolated native-policy compatibility harness."""
from pathlib import Path
import json
import sys

HERE=Path(__file__).resolve().parent
sys.path.insert(0,str(HERE))
from contextual_dialogue import Dialogue,default_corpus
from test_contextual_dialogue import frame

def run():
    d=Dialogue(default_corpus())
    actions=[]
    def record(call,fields,result):
        actions.append({"call":call,**fields,"expected":result})
        return result
    def stage(ctx,t,auth=True):
        return record("propose",{"frame":ctx,"now":t,"authority":auth},d.propose(ctx,t,authority=auth))
    def commit(ctx,token,t,ready=True,auth=True):
        return record("commit",{"frame":ctx,"token":token,"now":t,"ready":ready,"authority":auth},
                      d.commit(token,ctx,t,ready=ready,authority=auth))
    def view(ctx,t):
        o=stage(ctx,t)
        assert o.get("ok")
        return commit(ctx,o["token"],t+10)
    def cancel(token,reason,t,audience="p0",auth=True):
        return record("cancel",{"token":token,"reason":reason,"now":t,"audience":audience,"authority":auth},
                      d.cancel(token,reason,t,audience=audience,authority=auth))
    def state():
        return record("state",{},d.export_state())
    def load(blob,t,auth=True):
        return record("restore",{"state":blob,"now":t,"authority":auth},
                      d.load_state(blob,t,authority=auth))
    def old(blob,t,aud,auth=True):
        return record("legacy",{"state":blob,"now":t,"audience":aud,"authority":auth},
                      d.import_legacy(blob,t,audience=aud,authority=auth))
    weather=frame(intent="ask_weather",rain=90)
    stage(weather,0,False)
    x=view(weather,1)
    stage(frame(intent="unknown"),20)
    stage(frame(intent="talk",actor="daler"),30)
    stage(frame(intent="talk",line_clear=False),40)
    r=frame(intent="warning",hazard="crowd",event_id=10,event_age_ms=200)
    assert stage({**r,"audience":"p1"},60)["reason"]=="speech_busy"
    p=view(r,100)
    assert p["replace_token"]==x["token"]
    stage(r,150)
    assert cancel(p["token"],"range_lost",180,audience="p1")["reason"]=="stale_cancellation"
    cancel(p["token"],"range_lost",200)
    f=frame(intent="family_open",actor="bog_rustam",to="bog_mavluda",site="bogiston",
            place="home",minute=430,activity="family_time",rain=800)
    question=view(f,1000)
    resp={**f,"intent":"family_answer","actor":"bog_mavluda","to":"bog_rustam","turn":question["token"]}
    stage(resp,question["expires_ms"]+150)
    stage({**resp,"actor":"bog_said","to":"bog_zebo"},question["expires_ms"]+251)
    stage({**resp,"rain":0},question["expires_ms"]+252)
    view(resp,question["expires_ms"]+253)
    stage({**f,"actor":"bog_said","to":"bog_zebo"},12000)
    urgent=frame(intent="warning",hazard="stone",event_id=88,event_age_ms=2600)
    stage(urgent,13000)
    offer=stage(frame(intent="greet"),20000)
    commit(frame(intent="greet"),offer["token"],20025,False)
    stale=stage(frame(intent="greet"),21000)
    commit(frame(intent="greet"),stale["token"],21400)
    g=view(frame(intent="greet"),21500)
    cancel(g["token"],"presenter_refused",22000)
    cross=frame(actor="farzona",audience="p1")
    reserved=stage(cross,23100)
    assert commit({**cross,"audience":"p2"},reserved["token"],23110)["reason"]=="wrong_audience"
    normal=commit(cross,reserved["token"],23111)
    assert normal["audience"]=="p1"
    assert not load(state(),23112)
    assert cancel(normal["token"],"paused",23200,audience="p1")["ok"]
    old({"firuz":{"encounters":9,"recent":["greet_03","unknown"]}},25000,"p3")
    who=view(frame(intent="greet",actor="firuz",audience="p3"),25001)
    assert who["id"]=="d102_hello_again"
    saved=state()
    assert not load(saved,100)
    assert load(saved,40000)
    stage(resp,40100)
    state()
    stage(frame(intent="ask_work",actor="shirin",site="village"),40500)
    view(frame(intent="ask_work",actor="cha_somon",site="chashmasor",place="work",activity="work"),40600)
    state()
    return {"schema":"orom.lr102.dialogue-native-trace/2","cases":actions,
            "provenance":"Executed Python reference; Godot port must replay these exact cases before any native activation."}


if __name__=="__main__":
    print(json.dumps(run(),indent=2,sort_keys=True,ensure_ascii=False))

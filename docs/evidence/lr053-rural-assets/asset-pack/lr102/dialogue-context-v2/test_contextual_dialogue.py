#!/usr/bin/env python3
"""Offline route, subtitle, authority, turn, restore, and source-conformance tests."""
from copy import deepcopy
import json
from pathlib import Path
import sys
import unittest

HERE=Path(__file__).resolve().parent
sys.path.insert(0,str(HERE))
from contextual_dialogue import BASE_KEYS,CANCEL,LIMIT,MAX_EVENTS,RECENT,Dialogue,default_corpus,readjson


def frame(**extra):
    row={"intent":"talk","actor":"farzona","to":"player","audience":"p0",
         "site":"lake","place":"shore","minute":620,"rain":0,"wind":250,"fog":0,
         "approaching":False,"mood":"calm","activity":"view","actor_state":"ready","to_state":"ready",
         "distance_mm":1600,"audience_mm":1900,"same_space":True,"observer_clear":True,"line_clear":True,
         "shelter_open":False,"hazard":"none","event_id":0,"event_age_ms":0,"turn":0}
    row.update(extra)
    return row


class TestDialogue(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.c=default_corpus()

    def setUp(self):
        self.d=Dialogue(self.c)

    def give(self,ctx,at,*,expected=None,d=None):
        d=d or self.d
        offer=d.propose(ctx,at,authority=True)
        self.assertEqual(offer.get("action"),"offer",offer)
        out=d.commit(offer["token"],ctx,at+5,authority=True,ready=True)
        self.assertEqual(out.get("action"),"subtitle",out)
        self.assertFalse(out["voice_available"])
        self.assertEqual(out["voice_path"],"")
        if expected:
            self.assertEqual(out["id"],"d102_"+expected)
        return out

    def silent(self,ctx,at,why,d=None):
        d=d or self.d
        old=d.export_state()
        result=d.propose(ctx,at,authority=True)
        self.assertEqual(result,{"ok":False,"action":"silence","reason":why})
        self.assertEqual(d.export_state(),old)
        return result

    def family(self,**x):
        fields={"intent":"family_open","actor":"bog_rustam","to":"bog_mavluda","site":"bogiston",
                "place":"home","activity":"family_time","minute":450}
        fields.update(x)
        return frame(**fields)

    def warning(self,**x):
        fields={"intent":"warning","hazard":"stone","event_id":4,"event_age_ms":320}
        fields.update(x)
        return frame(**fields)

    def test_01_schema_and_legacy_silent(self):
        self.assertEqual(len(self.c.actors),24)
        self.assertEqual(len(self.c.by_id),58)
        self.assertEqual(set(self.c.legacy),{"greet_03","space_01","farewell_01"})
        x=self.give(frame(intent="greet",minute=850),1000,expected="hello_lake")
        self.assertEqual(x["legacy_id"],"greet_03")
        self.assertEqual(x["voice_available"],False)

    def test_02_dry_night_never_uses_rain(self):
        x=self.give(frame(intent="ask_weather",minute=1390,place="home"),0,expected="weather_dry")
        self.assertEqual(x["text"],"Ҳоло борон намеборад.")

    def test_03_fog_grounded(self):
        x=self.give(frame(intent="talk",fog=850),1000,expected="talk_fog")
        self.assertIn("туман",x["text"])

    def test_04_wind_grounded(self):
        self.give(frame(intent="ask_weather",wind=900),1000,expected="weather_wind")

    def test_05_rain_shelter_real(self):
        self.give(frame(intent="talk",rain=780,shelter_open=True),0,expected="talk_rain_open")

    def test_06_rain_without_shelter(self):
        x=self.give(frame(intent="talk",rain=780),0,expected="talk_rain_out")
        self.assertEqual(x["next_intent"],"")

    def test_07_actual_rain_inside(self):
        self.give(frame(intent="talk",rain=780,place="home"),0,expected="talk_rain_inside")

    def test_08_approaching_is_not_rain(self):
        self.give(frame(intent="ask_weather",approaching=True),0,expected="weather_approach")

    def test_09_actor_specific_job(self):
        x=self.give(frame(intent="ask_work",actor="bog_rustam",site="bogiston",place="work",
                          activity="work"),0,expected="work_baker")
        self.assertEqual(x["speaker"],"Рустам")
        self.assertIn("нонпаз",x["text"])

    def test_10_actor_unknown_job(self):
        self.silent(frame(intent="ask_work",actor="navruz",site="village"),0,"no_relevant_rule")

    def test_11_family_names_from_authoritative_roster(self):
        x=self.give(frame(intent="ask_family",actor="navruz",site="village"),0,expected="family_name")
        self.assertIn("Меҳрона",x["text"])
        self.silent(frame(intent="ask_family",actor="daler"),x["expires_ms"]+450,"no_relevant_rule")

    def test_12_family_prompt_response_switches_speaker(self):
        x=self.give(self.family(rain=780),0,expected="family_rain_open")
        s=self.family(intent="family_answer",actor="bog_mavluda",to="bog_rustam",rain=780,turn=x["token"])
        self.silent(s,x["expires_ms"]+150,"no_live_turn")
        y=self.give(s,x["expires_ms"]+251,expected="family_rain_answer")
        self.assertEqual(y["speaker"],"Мавлуда")
        self.silent(s,y["expires_ms"]+400,"no_live_turn")

    def test_13_family_wrong_partner(self):
        x=self.give(self.family(),0,expected="family_morning_open")
        s=self.family(intent="family_answer",actor="bog_zebo",to="bog_said",turn=x["token"])
        self.silent(s,x["expires_ms"]+300,"wrong_turn_partner")

    def test_14_family_wrong_weather_turn(self):
        x=self.give(self.family(rain=700),0,expected="family_rain_open")
        s=self.family(intent="family_answer",actor="bog_mavluda",to="bog_rustam",turn=x["token"])
        self.silent(s,x["expires_ms"]+300,"no_relevant_rule")

    def test_15_family_wrong_site_and_unobserved(self):
        self.silent(self.family(site="chashmasor"),0,"household_or_activity_mismatch")
        self.silent(self.family(observer_clear=False),1,"ambient_outside_listener_space")
        self.silent(self.family(activity="work"),2,"household_or_activity_mismatch")
        self.silent(self.family(to="bog_zebo"),3,"household_or_activity_mismatch")

    def test_16_crowd_priority_gate(self):
        self.silent(frame(intent="talk",actor_state="phone"),0,"not_near_clear_and_available")
        self.silent(frame(intent="talk",line_clear=False),1,"not_near_clear_and_available")
        self.silent(frame(intent="talk",distance_mm=2601),2,"not_near_clear_and_available")
        self.silent(frame(intent="talk",audience_mm=4801),3,"not_near_clear_and_available")
        self.give(frame(intent="talk",distance_mm=2600),4)

    def test_17_host_only(self):
        ctx=frame()
        self.assertEqual(self.d.propose(ctx,0,authority=False)["reason"],"host_authority")
        self.assertEqual(self.d.propose(ctx,0,authority=1)["reason"],"host_authority")
        self.assertEqual(self.d.export_state()["records"],[])

    def test_18_explicit_override_shares_caption_channel(self):
        x=self.give(frame(intent="greet",actor="daler",minute=500),0)
        self.silent(frame(intent="talk"),150,"speech_busy")
        y=self.give(self.warning(),300,expected="warning_stone")
        self.assertEqual(y["replace_token"],x["token"])
        self.silent(self.warning(),350,"incident_already_spoken")

    def test_19_stale_or_spam_warning(self):
        self.silent(self.warning(event_age_ms=2501),0,"stale_incident")
        x=self.give(self.warning(),10)
        end=x["expires_ms"]+1
        self.silent(self.warning(event_id=5),end,"incident_channel_cooldown")
        self.give(self.warning(event_id=6),end+6500,expected="warning_stone")

    def test_20_urgent_breaks_family_pending(self):
        x=self.give(self.family(),0)
        self.give(self.warning(),200)
        y=self.family(intent="family_answer",actor="bog_mavluda",to="bog_rustam",turn=x["token"])
        self.silent(y,12_000,"no_live_turn")

    def test_21_valid_shelter_answer_and_late_refusal(self):
        w=frame(rain=800,shelter_open=True)
        x=self.give(w,0,expected="talk_rain_open")
        r={**w,"intent":"accept_shelter","turn":x["token"]}
        self.silent({**r,"audience":"p1"},x["expires_ms"]+300,"wrong_turn_partner")
        self.give(r,x["expires_ms"]+301,expected="player_shelter_accept")
        self.silent(r,x["expires_ms"]+10_000,"no_live_turn")

    def test_22_decline_reservation_no_ghost(self):
        ctx=frame()
        offer=self.d.propose(ctx,0,authority=True)
        out=self.d.commit(offer["token"],ctx,60,ready=False,authority=True)
        self.assertEqual(out["reason"],"presenter_declined")
        self.assertEqual(self.d.export_state()["records"],[])
        self.give(ctx,61)

    def test_23_stale_ticket_and_snapshot_drift(self):
        r=frame(rain=790,shelter_open=True)
        x=self.d.propose(r,0,authority=True)
        z=self.d.commit(x["token"],{**r,"rain":0},12,ready=True,authority=True)
        self.assertEqual(z["reason"],"context_changed")
        self.assertEqual(self.d.export_state()["records"],[])
        o=self.d.propose(r,16,authority=True)
        z=self.d.commit(o["token"],r,400,ready=True,authority=True)
        self.assertEqual(z["reason"],"stale_offer")
        x=self.give(r,405)
        z=self.d.commit(x["token"],r,420,ready=True,authority=True)
        self.assertEqual(z["reason"],"stale_offer")

    def test_24_range_loss_cancellation_clears_turn(self):
        x=self.give(self.family(),0)
        z=self.d.cancel(x["token"],"range_lost",1000,audience="p0",authority=True)
        self.assertEqual(z["action"],"cancel")
        ctx=self.family(intent="family_answer",actor="bog_mavluda",to="bog_rustam",turn=x["token"])
        self.silent(ctx,5000,"no_live_turn")

    def test_25_ambient_cooldown(self):
        x=self.give(self.family(),0)
        here=self.family(actor="bog_zebo",to="bog_said")
        self.silent(here,x["expires_ms"]+500,"ambient_quiet")
        self.give(here,20_006,expected="family_morning_open")

    def test_26_repeat_stops_instead_of_random_caption(self):
        ctx=frame(intent="ask_work",actor="cha_nigina",site="chashmasor",activity="unknown")
        x=self.give(ctx,0,expected="work_generic")
        self.silent(ctx,x["expires_ms"]+900,"repeat_suppressed")
        self.give(ctx,35_250,expected="work_generic")

    def test_27_unknowns_and_untrusted_words(self):
        for x in [frame(intent="breathe"),frame(actor="fake"),frame(observer_clear="true"),
                  frame(rain=float("nan")),frame(distance_mm=0.2),frame(to="farzona"),frame(voice_path="fake"),
                  frame(event_id=2),frame(minute=-1)]:
            self.silent(x,0,"invalid_context")

    def test_28_no_dialogue_when_alarmed_without_signal(self):
        self.silent(frame(mood="alarmed"),0,"alarm_requires_event_or_help")
        y=self.give(frame(mood="alarmed",intent="help"),10,expected="help_anxious")
        self.assertNotIn("Ҳоло ҳама чиз ором",y["text"])

    def test_29_sidecar_persists_context_not_voice_or_turn(self):
        x=self.give(self.family(),0)
        saved=self.d.export_state()
        replica=Dialogue(self.c)
        self.assertTrue(replica.load_state(readjson(json.dumps(saved)),100,authority=True))
        self.assertEqual(saved,replica.export_state())
        self.assertIsNone(replica.turn)
        self.assertIsNone(replica.active)
        self.assertIsNone(replica.offer)
        ctx=self.family(intent="family_answer",actor="bog_mavluda",to="bog_rustam",turn=x["token"])
        self.silent(ctx,1000,"no_live_turn",replica)

    def test_30_legacy_save_never_transfers_other_audience(self):
        fixture={"farzona":{"encounters":8,"recent":["greet_03","user://recording.ogg"]},"fake":{"encounters":77}}
        self.assertEqual(self.d.import_legacy(fixture,5,audience="p1",authority=True),1)
        a=self.give(frame(intent="greet",audience="p1"),10,expected="hello_again")
        b=self.give(frame(intent="greet",audience="p2",minute=500),a["expires_ms"]+700,expected="hello_morning")
        self.assertTrue(b["ok"])
        self.assertNotIn("user://",json.dumps(self.d.export_state()))

    def test_31_invalid_version_keeps_prior(self):
        self.give(frame(),0)
        out=self.d.export_state()
        clash=deepcopy(out);clash["records"].append(clash["records"][0])
        self.assertFalse(self.d.load_state(clash,0,authority=True))
        self.assertFalse(self.d.load_state({"schema":"other","records":[]},0,authority=True))
        self.assertEqual(out,self.d.export_state())

    def test_32_monotonic_tick_held(self):
        x=self.give(frame(),500)
        self.silent(frame(intent="ask_work"),499,"invalid_context")
        self.assertEqual(self.d.active["token"],x["token"])

    def test_33_state_bounds_and_repeatability(self):
        def work():
            d=Dialogue(self.c)
            now=0
            for audience in ("p0","p1","p2","p3"):
                for id,who in self.c.actors.items():
                    self.give(frame(actor=id,site=who["site"],intent="greet",audience=audience),now,d=d)
                    now+=10_000
            self.give(self.family(),now,d=d)
            self.assertEqual(len(d.history),LIMIT)
            self.assertTrue(all(len(v["recent"])<=RECENT for v in d.history.values()))
            return d.export_state()
        self.assertEqual(work(),work())

    def test_34_incident_cache_does_not_expand(self):
        t=1
        for id in range(1,86):
            area=list(self.c.actors.values())[id%24]["site"]
            event=["water","stone","crowd","vehicle"][id%4]
            r=self.warning(event_id=id,site=area,hazard=event)
            self.give(r,t)
            t+=10_000
        self.assertLessEqual(len(self.d.events),MAX_EVENTS)
        self.assertLessEqual(len(self.d.warning_at),20)

    def test_35_case_confusable_rejected(self):
        self.silent(frame(actor="fаrzona"),0,"invalid_context")  # Cyrillic a
        self.assertEqual(set(frame()),BASE_KEYS)

    def test_36_complete_deliberate_farewell_only(self):
        x=self.give(frame(intent="farewell",activity="walk"),0,expected="farewell_a")
        self.assertEqual(x["next_intent"],"")

    def test_37_fleeing_listener_then_present(self):
        self.silent(frame(to_state="fleeing"),0,"not_near_clear_and_available")
        self.give(frame(to_state="seated"),1)
 
    def test_38_light_precipitation_not_reported_as_dry(self):
        self.give(frame(intent="ask_weather",rain=90),0,expected="weather_light")

    def test_39_cross_audience_warning_cannot_cancel_or_receive_original_token(self):
        a=self.give(frame(actor="daler",audience="p0"),0)
        self.silent(self.warning(actor="farzona",audience="p1"),250,"speech_busy")
        self.assertEqual(self.d.active["token"],a["token"])
        b=self.give(self.warning(actor="farzona",audience="p0"),251)
        self.assertEqual((b["replace_token"],b["replace_audience"],b["audience"]),
                         (a["token"],"p0","p0"))

    def test_40_wrong_audience_cancellation_refused(self):
        a=self.give(frame(actor="manizha",audience="p2"),0)
        c=self.d.cancel(a["token"],"range_lost",350,audience="p1",authority=True)
        self.assertEqual(c["reason"],"stale_cancellation")
        self.assertEqual(self.d.active["audience"],"p2")
        c=self.d.cancel(a["token"],"range_lost",351,audience="p2",authority=True)
        self.assertEqual(c["audience"],"p2")
        self.assertIsNone(self.d.active)

    def test_41_cross_slot_offer_commit_refused_without_output(self):
        q=frame(actor="daler",audience="p0")
        a=self.d.propose(q,0,authority=True)
        self.assertEqual(a["audience"],"p0")
        c=self.d.commit(a["token"],{**q,"audience":"p3"},100,ready=True,authority=True)
        self.assertEqual(c["reason"],"wrong_audience")
        self.assertIsNone(self.d.active)
        self.assertEqual(self.d.export_state()["records"],[])
        self.assertEqual(self.d.offer["token"],a["token"])
        correct=self.d.commit(a["token"],q,101,ready=True,authority=True)
        self.assertEqual(correct["audience"],"p0")

    def test_42_rewind_and_restore_during_active_offer_refused(self):
        empty=self.d.export_state()
        q=frame(actor="daler")
        a=self.d.propose(q,500,authority=True)
        self.assertFalse(self.d.load_state(empty,100,authority=True))
        self.assertFalse(self.d.load_state(empty,550,authority=True))
        self.assertEqual(self.d.offer["token"],a["token"])
        b=self.d.commit(a["token"],q,560,ready=True,authority=True)
        self.assertFalse(self.d.load_state(empty,b["expires_ms"]-1,authority=True))
        self.assertEqual(self.d.active["token"],b["token"])
        self.assertTrue(self.d.load_state(empty,b["expires_ms"],authority=True))
        self.silent(q,300,"invalid_context")

    def test_43_monotonic_restore_does_not_forget_incident_or_recent_line(self):
        empty=self.d.export_state()
        q=self.warning()
        a=self.give(q,1000)
        t=a["expires_ms"]
        self.assertTrue(self.d.load_state(empty,t,authority=True))
        self.silent(q,t+1,"incident_already_spoken")
        self.silent(self.warning(event_id=50),t+2,"incident_channel_cooldown")
        q2=frame(intent="ask_work",actor="cha_nigina",site="chashmasor",activity="unknown")
        a2=self.give(q2,t+9000,expected="work_generic")
        t2=a2["expires_ms"]+1
        self.assertTrue(self.d.load_state(empty,t2,authority=True))
        self.silent(q2,t2+1,"repeat_suppressed")

    def test_44_monotonic_restore_preserves_ambient_cooldown(self):
        empty=self.d.export_state()
        a=self.give(self.family(),0)
        after=a["expires_ms"]
        self.assertTrue(self.d.load_state(empty,after,authority=True))
        self.silent(self.family(actor="bog_said",to="bog_zebo"),after+5,"ambient_quiet")

    def test_45_cancel_matching_offer_only_and_fresh_sidecar(self):
        q=frame(audience="p1")
        a=self.d.propose(q,50,authority=True)
        bad=self.d.cancel(a["token"],"paused",90,audience="p2",authority=True)
        self.assertEqual(bad["reason"],"stale_cancellation")
        good=self.d.cancel(a["token"],"paused",91,audience="p1",authority=True)
        self.assertEqual(good["audience"],"p1")
        new=Dialogue(self.c)
        self.assertTrue(new.load_state(self.d.export_state(),0,authority=True))
        self.assertEqual(new.clock,0)
        self.assertIsNone(new.active)


if __name__=="__main__":
    unittest.main(verbosity=2)

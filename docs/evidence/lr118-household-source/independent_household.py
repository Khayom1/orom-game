"""Detached LR-118 independent pair/bed/time boundary replay."""
import json
from dataclasses import replace
from pathlib import Path
from collections import Counter
import sys

# Resolve the exact neighboring copies only. Stock inputs are pinned by the author reader.
sys.path.insert(0, str(Path(__file__).resolve().parent))
import household_scope as policy
import verify_household_scope as source

def run():
    catalog, _ = source.compile_frozen()
    counts = Counter()
    def check(kind, condition):
        if not condition:
            raise RuntimeError(kind)
        counts[kind] += 1
    def inert(answer):
        check("all_effect_flags_false", set(answer.as_record()["effects"].values()) == {False})
        return answer
    for actor, stock in sorted(catalog.stock_homes.items()):
        home = catalog.residents[actor].roster_home
        moment = policy.Moment("fixture_peer_boundary", 8, 1801, stock.site)
        access = policy.OwnAccess(moment, actor, home, True, True, stock.bed, stock.room_index, "self", True)
        frame = policy.Frame(moment, access=access)
        own = policy.Request("rest", actor, place=stock.bed)
        check("exact_bed", inert(policy.decide(catalog, own, frame)).status == "advice")
        for other, other_stock in sorted(catalog.stock_homes.items()):
            if other == actor:
                continue
            spoof = replace(access, bed=other_stock.bed, room_index=other_stock.room_index)
            req = replace(own, place=other_stock.bed)
            check("other_private_bed", inert(policy.decide(catalog, req, replace(frame, access=spoof))).status == "hold")
        for ident, site in sorted(catalog.public_places.items()):
            old = policy.SeenPlace(replace(moment, site=site, second=2), actor, ident, True)
            req = policy.Request("familiar_place", actor, place=ident)
            for delta, same_epoch in ((0, True), (1, True), (2, True), (0, False)):
                now = replace(moment, second=moment.second+delta, epoch=moment.epoch if same_epoch else moment.epoch+1)
                f = policy.Frame(now, policy.Memory(places=(old,)))
                expected = stock.site == site and same_epoch and delta == 0
                check("memory_half_open_plus_epoch_and_site", (inert(policy.decide(catalog, req, f)).status == "advice") == expected)
        foreign = next(b for b in catalog.stock_homes if catalog.residents[b].roster_home != home)
        for shelter, tired in ((False, True),(True,False),(True,True)):
            fake = policy.Contact(moment, actor, foreign, "outside_place", 1, True, True, True, True)
            f = policy.Frame(moment, contact=fake)
            answer = inert(policy.choose(catalog, policy.Needs(actor,tired,shelter,True), f))
            check("unproven_own_destination_no_social_fallback", answer.status == "hold")
    return {"total": sum(counts.values()), "checks": dict(sorted(counts.items())), "runtime_accepted": False,
            "observations": "Fixture memory is an input, not an authoritative live event log. No world, route, save, or effect capability.",
            "source_receipt": "bf8598ed7a0d1af026569971ebf9cfc2ce4deb7c50a0620400080dca5030f4ab"}

if __name__ == "__main__":
    print(json.dumps(run(), indent=2, sort_keys=True))

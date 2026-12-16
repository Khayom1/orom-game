#!/usr/bin/env python3
"""Independent synthetic-only filesystem cases for the LR-103 reservation fixture."""
import importlib.util
from pathlib import Path
import os
import sys
import tempfile


def check(ok, message):
    if not ok:
        raise ValueError(message)


def inspect(payload, path):
    # Caller only passes a frozen local author fixture after exact SHA verification.
    # Do not add application code or run this outside the fresh test scratch below.
    import types
    module=types.ModuleType("orom_peer_frozen_solo_authority")
    sys.modules[module.__name__]=module
    try:
        exec(compile(payload,str(path),"exec"), vars(module), vars(module))
        return _test(module)
    finally:
        del sys.modules[module.__name__]


def _test(m):
    nonce="0123456789abcdef"*2
    counts={"positive":0,"refused":0}
    values={}
    def create(base, stem):
        p=base/("orom-lr103-fixture-"+stem)
        p.mkdir(mode=0o700)
        (p/m.MARKER).write_text(nonce)
        return p
    def expect_block(call, label):
        try:
            call()
        except (OSError,m.Hold):
            counts["refused"]+=1
            return
        raise ValueError("unexpectedly accepted: "+label)
    with tempfile.TemporaryDirectory(prefix="orom-lr103-independent-solo-") as x:
        base=Path(x).resolve()
        root=create(base,"control")
        other=m.SLOTS["04"]
        untouched=b"synthetic Other (never a real OROM save)"
        (root/other).write_bytes(untouched)
        a=m.FixtureAuthority(root,nonce)
        b=m.FixtureAuthority(root,nonce)
        try:
            l=a.reserve("02","new","offline")
            check(a.same(l),"positive fixture reservation failed")
            check(a.probe(l)["classification"]=="empty","clean numbered slot unexpectedly refused")
            counts["positive"]+=2
            expect_block(lambda:b.reserve("02","new","offline"),"second current fixture owner")
            expect_block(lambda:a.create_playtest_only(l,b"SYNTHETIC",authorized_pair=False),"unauthorized create")
            expect_block(lambda:a.create_playtest_only(l,b"SYNTHETIC",authorized_pair=1),"integer-as-boolean authorization")
            (root/m.SLOTS["02"]).write_bytes(b"OCCUPIED-SYNTHETIC")
            expect_block(lambda:a.probe(l),"new on now occupied numbered slot")
            expect_block(lambda:a.create_playtest_only(l,b"SYNTHETIC",authorized_pair=True),"existing numbered path")
            check((root/m.SLOTS["02"]).read_bytes()==b"OCCUPIED-SYNTHETIC" and (root/other).read_bytes()==untouched,
                  "occupied or independent path was rewritten")
            a.release(l)
            check(not a.same(l), "released old lease still current")
            counts["positive"]+=2
            l2=b.reserve("02","continue","offline")
            import hashlib
            selected=m.SLOTS["02"]
            sha=hashlib.sha256((root/selected).read_bytes()).hexdigest()
            check(b.probe(l2,primary=selected,expected_digest=sha)["selected"]==selected,"exact Continue fixture denied")
            counts["positive"]+=1
            expect_block(lambda:b.probe(l2,primary=other,expected_digest=sha),"nonselected numbered slot")
            expect_block(lambda:b.probe(l2,primary=selected,expected_digest="0"*64),"wrong selected content digest")
            expect_block(lambda:b.probe(l2,primary=selected+".tmp",expected_digest=sha),"temp treated as checkpoint")
            b.release(l2)
        finally:
            a.close(); b.close()
        for case in ("root_replaced", "root_missing", "marker_changed", "marker_replaced"):
            root=create(base,case)
            a=m.FixtureAuthority(root,nonce)
            try:
                l=a.reserve("02","new","offline")
                if case in ("root_replaced","root_missing"):
                    root.rename(base/("detached-"+case))
                    if case.endswith("replaced"):
                        # Matching marker text by itself must not bless another root.
                        replacement=create(base,case)
                        (replacement/m.SLOTS["02"]).write_bytes(b"SYNTHETIC-OTHER-ROOT")
                else:
                    marker=root/m.MARKER
                    if case=="marker_replaced":
                        marker.rename(root/"retired-marker")
                        # Same text on a different inode is a generation change.
                        marker.write_text(nonce)
                    else:
                        marker.write_text("f"*32)
                values[case]={"same_old_lease":a.same(l)}
                try:
                    values[case]["probe"]=a.probe(l).get("classification","unexpected")
                except (OSError,m.Hold):
                    values[case]["probe"]="held"
            finally:
                a.close() # No stale cleanup. The fixture's private lexical parent is removed only by tempfile.
    return {"independent_controls":counts,"namespace_refusals":values,"scope":"labeled disposable POSIX only"}

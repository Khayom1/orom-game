#!/usr/bin/env python3
"""Disposable SQLite workshop custody fixture. Does not use real save storage."""
from __future__ import annotations

import argparse
from contextlib import contextmanager
import hashlib
import json
from pathlib import Path
import re
import sqlite3
import subprocess
import sys
import tempfile
import types

PIN = "f66511f0df7e6617e4b2ff59b06ca69c30667ddb"
BASE = "b4b69a392ca76e466fcdce5cdce02d6bed38a5a1"
SOURCE = "prototypes/jarvis3/j3-119-vehicle-workshop/workshop.py"
SOURCE_SHA256 = "b892ea565fdcbe1f988049109e25a7532a374185c7c4014f9c2910f220a6c48f"
SCHEMA = "orom.j3.lr122.disposable-workshop-cas.v1"
TOKEN = re.compile(r"[A-Za-z0-9][A-Za-z0-9_.:-]{0,79}")
DIGEST = re.compile("[0-9a-f]{64}")
MAX = 9_007_199_254_740_991
CAR = re.compile(r"lr122:fixture-[a-z0-9][a-z0-9-]{0,39}")
SHOP = re.compile(r"LR122-Fixture-[A-Za-z0-9][A-Za-z0-9-]{0,39}")
FAULTS = {"after_vehicle", "after_stock", "after_receipt"}


class Rejected(ValueError):
    pass


class InjectedFailure(RuntimeError):
    pass


def need(ok, error):
    if not ok:
        raise Rejected(error)


def as_json(value):
    return json.dumps(value,sort_keys=True,separators=(",",":"),allow_nan=False).encode()


def read_json(blob):
    return json.loads(blob)


def mark(domain, value):
    return hashlib.sha256(domain.encode()+b"\0"+as_json(value)).hexdigest()


def matches(pattern, value):
    return type(value) is str and pattern.fullmatch(value) is not None


def bounded(n):
    return type(n) is int and 0<=n<=MAX


def load_workshop(repo):
    """Load only the exact reviewed workshop object, never a candidate or fixture script."""
    def git(*args):
        return subprocess.run(("git","--no-replace-objects","--git-dir",str(repo),*args),
                              stdout=subprocess.PIPE,stderr=subprocess.PIPE,check=True,timeout=10).stdout
    parent=git("cat-file","commit",PIN).partition(b"\n\n")[0]
    need([x[7:].decode() for x in parent.splitlines() if x.startswith(b"parent ")]==[BASE],"PIN_PARENT")
    raw=git("cat-file","blob",f"{PIN}:{SOURCE}")
    tree=git("ls-tree","-z",PIN,"--",SOURCE)
    oid=hashlib.sha1(b"blob "+str(len(raw)).encode()+b"\0"+raw).hexdigest()
    need(tree==f"100644 blob {oid}\t{SOURCE}\0".encode() and
         hashlib.sha256(raw).hexdigest()==SOURCE_SHA256,"PIN_SOURCE")
    ns=types.ModuleType("orom_lr122_pinned_workshop")
    sys.modules[ns.__name__]=ns
    exec(compile(raw,"<pinned-workshop-"+PIN+">","exec"),ns.__dict__)
    return ns


DDL = """
CREATE TABLE vehicles(id TEXT PRIMARY KEY, generation INTEGER NOT NULL CHECK(generation>0), payload BLOB NOT NULL);
CREATE TABLE workshops(id TEXT PRIMARY KEY, generation INTEGER NOT NULL CHECK(generation>0), payload BLOB NOT NULL);
CREATE TABLE custody(id TEXT PRIMARY KEY, packet BLOB NOT NULL, evidence TEXT NOT NULL);
CREATE TABLE complete(token TEXT PRIMARY KEY, reuse_guard TEXT NOT NULL, order_id TEXT UNIQUE NOT NULL
  REFERENCES custody(id), receipt BLOB NOT NULL);
"""


class FixtureStore:
    """One temp-file database per explicit fixture; no caller-provided storage path."""
    def __init__(self, git_dir, vehicles, shops):
        engine=load_workshop(Path(git_dir).resolve())
        self._engine=engine
        self._temp=tempfile.TemporaryDirectory(prefix="orom-lr122-workshop-")
        self._db=Path(self._temp.name)/"synthetic.sqlite3"
        self._closed=False
        try:
            need(type(vehicles) is list and 0<len(vehicles)<=8 and
                 type(shops) is list and 0<len(shops)<=3, "FIXTURE_SIZE")
            with self._connect() as conn:
                conn.executescript(DDL)
            with self._txn(write=True) as conn:
                for item in vehicles:
                    v=engine.vehicle_view(item)
                    need(matches(CAR,v["vehicle_id"]),"NOT_SYNTHETIC_VEHICLE_ID")
                    conn.execute("INSERT INTO vehicles VALUES(?,1,?)",(v["vehicle_id"],as_json(item)))
                for item in shops:
                    w=engine.shop_view(item)
                    need(matches(SHOP,w["workshop_id"]),"NOT_SYNTHETIC_WORKSHOP_ID")
                    conn.execute("INSERT INTO workshops VALUES(?,1,?)",(w["workshop_id"],as_json(item)))
        except BaseException:
            self.close()
            raise

    def __enter__(self):
        return self

    def __exit__(self,*exc):
        self.close()

    def close(self):
        if not self._closed:
            self._closed=True
            self._temp.cleanup()

    @contextmanager
    def _connect(self):
        need(not self._closed,"FIXTURE_CLOSED")
        c=sqlite3.connect(self._db,isolation_level=None,timeout=8.0)
        try:
            c.execute("PRAGMA foreign_keys=ON")
            yield c
        finally:
            c.close()

    @contextmanager
    def _txn(self,*,write=False):
        with self._connect() as c:
            try:
                c.execute("BEGIN IMMEDIATE" if write else "BEGIN")
                yield c
                c.commit()
            except BaseException:
                if c.in_transaction:
                    c.rollback()
                raise

    @staticmethod
    def _rows(c, vehicle_id, workshop_id):
        need(matches(CAR,vehicle_id) and matches(SHOP,workshop_id),"INVALID_FIXTURE_ID")
        a=c.execute("SELECT generation,payload FROM vehicles WHERE id=?",(vehicle_id,)).fetchone()
        b=c.execute("SELECT generation,payload FROM workshops WHERE id=?",(workshop_id,)).fetchone()
        need(a is not None and b is not None,"FIXTURE_ID_UNKNOWN")
        return a,b

    def snapshot(self, vehicle_id, workshop_id):
        with self._txn() as c:
            a,b=self._rows(c,vehicle_id,workshop_id)
            n_orders=c.execute("SELECT count(*) FROM custody").fetchone()[0]
            n_commits=c.execute("SELECT count(*) FROM complete").fetchone()[0]
            return {"vehicle":read_json(a[1]),"vehicle_generation":a[0],
                    "workshop":read_json(b[1]),"workshop_generation":b[0],
                    "fixture_custodies":n_orders,"fixture_commits":n_commits}

    def _call(self, func, *args):
        try:
            return func(*args)
        except self._engine.WorkshopError as exc:
            raise Rejected(exc.code) from exc

    def admit_fixture_order(self,vehicle_id,workshop_id,service_ids,quoted_minute,start_minute):
        """Admit an explicit order from this synthetic caller; no NPC/user authority."""
        with self._txn(write=True) as c:
            va,wa=self._rows(c,vehicle_id,workshop_id)
            v,w=read_json(va[1]),read_json(wa[1])
            q=self._call(self._engine.quote_service,v,w,service_ids,quoted_minute)
            order=self._call(self._engine.start_service,v,w,q,start_minute)
            packet={"schema":SCHEMA,"upstream_pin":PIN,"upstream_sha256":SOURCE_SHA256,
                    "vehicle_id":vehicle_id,"workshop_id":workshop_id,"vehicle_generation":va[0],
                    "workshop_generation":wa[0],"workshop_revision":w["revision"],
                    "vehicle_snapshot_sha256":hashlib.sha256(va[1]).hexdigest(),
                    "workshop_snapshot_sha256":hashlib.sha256(wa[1]).hexdigest(),"order":order}
            order_id=mark("lr122-custody-id",packet)
            evidence=mark("lr122-custody-evidence",packet)
            canonical=as_json(packet)
            c.execute("INSERT OR IGNORE INTO custody VALUES(?,?,?)",(order_id,canonical,evidence))
            need(c.execute("SELECT packet,evidence FROM custody WHERE id=?",(order_id,)).fetchone()
                 ==(canonical,evidence),"CUSTODY_ID_CONFLICT")
            return {"order_id":order_id,"evidence_sha256":evidence,
                    "upstream_order_id":order["work_order_id"],"ready_minute":order["ready_minute"]}

    def apply_fixture_gate(self,workshop_id,expected_generation,*,opened,staffed,reason=None):
        """Synthetic external gate mutation, separate from repair authority."""
        need(matches(SHOP,workshop_id) and bounded(expected_generation),"INVALID_FIXTURE_GATE_UPDATE")
        with self._txn(write=True) as c:
            row=c.execute("SELECT generation,payload FROM workshops WHERE id=?",(workshop_id,)).fetchone()
            need(row is not None and row[0]==expected_generation and row[0]<MAX,"STALE_WORKSHOP_GENERATION")
            old=read_json(row[1])
            need(old["revision"]<MAX,"REVISION_EXHAUSTED")
            next_=old | {"open":opened,"staffed":staffed,"closure_reason":reason,"revision":old["revision"]+1}
            self._call(self._engine.shop_view,next_)
            changed=c.execute("UPDATE workshops SET generation=generation+1,payload=? "
                              "WHERE id=? AND generation=? AND payload=?",
                              (as_json(next_),workshop_id,row[0],row[1])).rowcount
            need(changed==1,"STALE_WORKSHOP_GENERATION")

    def apply_fixture_vehicle(self,vehicle_id,expected_generation,state):
        """Replace an authorized synthetic vehicle snapshot in a second writer."""
        need(matches(CAR,vehicle_id) and bounded(expected_generation),"INVALID_FIXTURE_VEHICLE_UPDATE")
        v=self._call(self._engine.vehicle_view,state)
        need(v["vehicle_id"]==vehicle_id,"VEHICLE_ID_MISMATCH")
        with self._txn(write=True) as c:
            need(expected_generation<MAX and c.execute(
                "UPDATE vehicles SET generation=generation+1,payload=? WHERE id=? AND generation=?",
                (as_json(state),vehicle_id,expected_generation)).rowcount==1,"STALE_VEHICLE_GENERATION")

    @staticmethod
    def _fault(selected,label):
        if selected==label:
            raise InjectedFailure(label)

    def submit(self,token,order_id,evidence_sha256,at_minute,*,_fault_at=None):
        """Atomic simulated settlement; retries return exact stored immutable receipt."""
        need(matches(TOKEN,token) and matches(DIGEST,order_id) and matches(DIGEST,evidence_sha256),
             "INVALID_SUBMISSION")
        need(bounded(at_minute) and at_minute<=MAX-1000,"INVALID_TIME")
        need(_fault_at is None or _fault_at in FAULTS,"UNEXPECTED_FAULT_INJECTION")
        reuse=mark("lr122-submit-intent",{"order_id":order_id,"evidence_sha256":evidence_sha256})
        with self._txn(write=True) as c:
            prior=c.execute("SELECT reuse_guard,receipt FROM complete WHERE token=?",(token,)).fetchone()
            if prior is not None:
                need(reuse==prior[0],"TOKEN_INTENT_MISMATCH")
                return read_json(prior[1])

            row=c.execute("SELECT packet,evidence FROM custody WHERE id=?",(order_id,)).fetchone()
            need(row is not None,"UNKNOWN_CUSTODY")
            packet=read_json(row[0])
            need(row[1]==evidence_sha256==mark("lr122-custody-evidence",packet) and
                 order_id==mark("lr122-custody-id",packet) and packet["upstream_pin"]==PIN and
                 packet["upstream_sha256"]==SOURCE_SHA256,"CUSTODY_EVIDENCE_MISMATCH")
            need(c.execute("SELECT 1 FROM complete WHERE order_id=?",(order_id,)).fetchone() is None,
                 "ORDER_ALREADY_COMMITTED")
            va,wa=self._rows(c,packet["vehicle_id"],packet["workshop_id"])
            v,w=read_json(va[1]),read_json(wa[1])
            if not w["open"]:
                raise Rejected("CLOSED")
            if not w["staffed"]:
                raise Rejected("UNSTAFFED")
            need(va[0]==packet["vehicle_generation"] and
                 hashlib.sha256(va[1]).hexdigest()==packet["vehicle_snapshot_sha256"],
                 "STALE_VEHICLE_GENERATION")
            need(wa[0]==packet["workshop_generation"] and w["revision"]==packet["workshop_revision"] and
                 hashlib.sha256(wa[1]).hexdigest()==packet["workshop_snapshot_sha256"],
                 "STALE_WORKSHOP_GENERATION")
            need(va[0]<MAX and wa[0]<MAX,"GENERATION_EXHAUSTED")
            candidate=self._call(self._engine.complete_service,v,w,packet["order"],at_minute)
            trace=candidate["receipt"]
            expected_parts=w["stock"].copy()
            expected_components=v["components"].copy()
            for sku,n in trace["parts_used"].items():
                expected_parts[sku]-=n
            for change in trace["changes"]:
                expected_components[change["component"]]=change["after"]
            next_v=v | {"components":expected_components}
            next_w=w | {"revision":w["revision"]+1,"stock":expected_parts}
            need(candidate["vehicle"]==next_v and candidate["workshop"]==next_w and
                 trace["vehicle_id"]==packet["vehicle_id"] and trace["workshop_id"]==packet["workshop_id"] and
                 trace["work_order_id"]==packet["order"]["work_order_id"],"CANDIDATE_CHANGED_UNRELATED_STATE")
            n=c.execute("UPDATE vehicles SET generation=generation+1,payload=? "
                        "WHERE id=? AND generation=? AND payload=?",
                        (as_json(next_v),packet["vehicle_id"],va[0],va[1])).rowcount
            need(n==1,"STALE_VEHICLE_GENERATION")
            self._fault(_fault_at,"after_vehicle")
            n=c.execute("UPDATE workshops SET generation=generation+1,payload=? "
                        "WHERE id=? AND generation=? AND payload=?",
                        (as_json(next_w),packet["workshop_id"],wa[0],wa[1])).rowcount
            need(n==1,"STALE_WORKSHOP_GENERATION")
            self._fault(_fault_at,"after_stock")
            receipt={"schema":SCHEMA,"token":token,"order_id":order_id,"evidence_sha256":evidence_sha256,
                     "previous_vehicle_generation":va[0],"vehicle_generation":va[0]+1,
                     "previous_workshop_generation":wa[0],"workshop_generation":wa[0]+1,
                     "part_stock_after":{k:expected_parts[k] for k in trace["parts_used"]},
                     "source_receipt":trace}
            c.execute("INSERT INTO complete VALUES(?,?,?,?)",(token,reuse,order_id,as_json(receipt)))
            self._fault(_fault_at,"after_receipt")
            # The context manager commits before this result reaches its caller.
            return receipt


def fixtures():
    condition=dict.fromkeys(("tires","brakes","suspension","steering","engine","cooling",
                             "transmission","battery","body"),8500)
    cars=[{"schema_version":1,"vehicle_id":"lr122:fixture-"+x,
           "components":condition | {"battery":1600},"fuel_ml":33001,"odometer_m":10013,
           "unrelated":{"fixture":"opaque fields survive"}} for x in ("alpha","beta")]
    shops=[{"schema_version":1,"workshop_id":"LR122-Fixture-Bay","revision":30,"open":True,"staffed":True,
            "stock":{"battery":1,"oil":3},"unrelated":{"operator":"fixture, not mechanic authority"}}]
    return cars,shops


def demo(repo):
    cars,shops=fixtures()
    v=cars[0]["vehicle_id"]
    s=shops[0]["workshop_id"]
    with FixtureStore(repo,cars,shops) as db:
        work=db.admit_fixture_order(v,s,["replace_battery"],1000,1002)
        args=("receipt-demo",work["order_id"],work["evidence_sha256"],work["ready_minute"])
        before=db.snapshot(v,s)
        try:
            db.submit(*args,_fault_at="after_stock")
        except InjectedFailure:
            need(db.snapshot(v,s)==before,"FIXTURE_ROLLBACK_FAILED")
        else:
            raise Rejected("EXPECTED_SYNTHETIC_FAULT")
        receipt=db.submit(*args)
        need(receipt==db.submit(*args),"FIXTURE_REPLAY_MISMATCH")
        after=db.snapshot(v,s)
        return {"schema":SCHEMA,"upstream":PIN,"upstream_sha256":SOURCE_SHA256,
                "order":work,"receipt":receipt,"latest":after,"rollback_probe":"after_stock",
                "idempotent_token_replay":True,
                "scope":"disposable synthetic SQLite only; no real saves, game economy or network"}


def main(argv=None):
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--git-dir",type=Path,required=True)
    args=p.parse_args(argv)
    try:
        output=demo(args.git_dir)
        print(json.dumps(output,sort_keys=True,indent=2,allow_nan=False))
    except (Rejected,OSError,sqlite3.Error,subprocess.SubprocessError) as e:
        print(f"workshop CAS fixture rejected: {e}",file=sys.stderr)
        return 2
    return 0


if __name__=="__main__":
    raise SystemExit(main())

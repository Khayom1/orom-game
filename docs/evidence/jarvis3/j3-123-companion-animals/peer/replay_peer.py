#!/usr/bin/env python3
"""Independent official-engine skinned-contact and unsafe-startup controls."""
from __future__ import annotations
import argparse
import hashlib
import json
import os
from pathlib import Path
import subprocess
import tempfile

PEER=Path(__file__).resolve().parent
SHA="f64d4ed19fc9df9440321653fcc80df8c6e365ba7b6de0a29e2cfa9fa71bfeb3"
ENGINE="4.6.3.stable.official.7d41c59c4"
SOURCES=("companion.gd","mesh_builder.gd","preview.gd","project.godot","companions.tscn")
BEFORE=b"ellipsoid(ankle+Vector3(0,0,-.021"
AFTER=b"ellipsoid(ankle+Vector3(0,-.024,-.021"


def need(ok,why):
    if not ok:
        raise ValueError(why)


def sha(data):
    return hashlib.sha256(data).hexdigest()


def dig(path):
    with path.open("rb") as f:
        return hashlib.file_digest(f,"sha256").hexdigest()


def measure(engine,root,probe,marker,status):
    env=dict(os.environ,HOME=str(root),LC_ALL="C",XDG_CACHE_HOME=str(root/"cache"),
             XDG_CONFIG_HOME=str(root/"config"),XDG_DATA_HOME=str(root/"data"))
    p=subprocess.run((str(engine),"--headless","--path",str(root),"--script","res://"+probe),
                     capture_output=True,timeout=16,env=env,cwd=root)
    rows=[x[len(marker):] for x in p.stdout.splitlines() if x.startswith(marker)]
    need(p.returncode==status and len(rows)==1 and not p.stderr.strip() and
         ENGINE.encode() in p.stdout,f"{probe} failed: {(p.stdout+p.stderr)[-1500:]!r}")
    return json.loads(rows[0])


def replay(engine,src,author_test):
    need(dig(engine)==SHA,"wrong target engine")
    sources={name:(src/name).read_bytes() for name in SOURCES}
    need(sources["companion.gd"].count(BEFORE)==1,"mutation anchor changed")
    author_raw=author_test.read_bytes()
    probes={name:(PEER/name).read_bytes() for name in ("paw_probe.gd","boundary.gd")}
    with tempfile.TemporaryDirectory(prefix="orom-companion-peer-") as tmp:
        root=Path(tmp)
        positive=[]
        for i in range(3):
            project=root/f"isolated-{i}"
            project.mkdir()
            data=sources.copy()
            if i==2:
                data["companion.gd"]=data["companion.gd"].replace(BEFORE,AFTER)
            for name,raw in (data | probes | {"author_fixture.gd":author_raw}).items():
                (project/name).write_bytes(raw)
            if i<2:
                positive.append({
                    "paw":measure(engine,project,"paw_probe.gd",b"PEER_PAW ",0),
                    "boundary":measure(engine,project,"boundary.gd",b"PEER_BOUNDARY ",0)})
            else:
                mutation=measure(engine,project,"paw_probe.gd",b"PEER_PAW ",2)
                author=measure(engine,project,"author_fixture.gd",b"COMPANION_RESULT ",0)
    need(positive[0]==positive[1],"fresh peer runs differed")
    need(not positive[0]["paw"]["failures"] and not positive[0]["boundary"]["failures"],
         "unmutated peer preconditions did not pass")
    need(set(mutation["failures"])=={"actual skinned paw penetrates floor",
         "skinned paw differs from its contact tag","planted skinned paw is not on flat plane"}
         and all(row["floor_min_m"]<-.023 for row in mutation["species"].values()),"mutation did not detect skinned offset")
    need(not author["failures"],"pivot control already covers this mutation")
    need(sources=={name:(src/name).read_bytes() for name in SOURCES} and dig(author_test)==sha(author_raw),
         "reviewed implementation changed while running")
    return {"schema":"orom.j3.lr123.companion-peer/1","engine":ENGINE,"engine_sha256":SHA,
            "source_sha256":{k:sha(v) for k,v in sorted(sources.items())},"author_test_sha256":sha(author_raw),
            "probe_sha256":{k:sha(v) for k,v in sorted(probes.items())},"fresh_process_repetitions":2,
            "positive":positive[0],"isolated_mutant":{"lowered_rendered_paw_only_m":.024,"peer":mutation,
                "author_nominal_probe_passed":True,"author_control_count":author["controls"]},
            "scope":"CPU reconstruction of native one-weight skin transforms, not device or GPU skinning evidence."}


if __name__=="__main__":
    cli=argparse.ArgumentParser(description=__doc__)
    cli.add_argument("--godot",required=True,type=Path)
    cli.add_argument("--producer-dir",required=True,type=Path)
    cli.add_argument("--author-test",required=True,type=Path)
    a=cli.parse_args()
    print(json.dumps(replay(a.godot.resolve(),a.producer_dir.resolve(),a.author_test.resolve()),
                     indent=2,sort_keys=True,allow_nan=False))

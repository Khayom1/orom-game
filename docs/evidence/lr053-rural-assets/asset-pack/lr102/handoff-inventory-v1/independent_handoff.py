#!/usr/bin/env python3
"""Independent LR-102 source/provenance and refusal review; no release authorizations."""
import argparse
import copy
import hashlib
import json
import os
import subprocess
import sys
import tempfile
from pathlib import Path

CUT="d8eed3e95dd37abbb869b0a371568a380a96ec4b"
PARENT="4e08e24e674eb8bfde69f2753be0da63ae8abcda"
TREE="f4a78dd2d7b6736cd810e532b028c90f7ea59b84"
CUT_BLOB="41c53a9d724cb32490072e435cedb631511f5f6e"
SHA="51009885e9e618b7e23f48914f417008a2b51ecdcb6b7511cf0889de366e2986"
COVER={"LR-092","LR-094","LR-095","LR-098","LR-099"}
FILES={"README.md","check_handoff.py","handoff.json","receipt.json","test_handoff.py"}
BLOCKED=("claim_existing_scope","engine_runtime","run_native","integrate","start_apk","start_ci","open_pr","release")
GIT_ENV={"PATH":os.defpath,"LC_ALL":"C","GIT_CONFIG_NOSYSTEM":"1","GIT_CONFIG_GLOBAL":os.devnull,
         "GIT_NO_REPLACE_OBJECTS":"1","GIT_NO_LAZY_FETCH":"1","GIT_ALLOW_PROTOCOL":"",
         "GIT_OPTIONAL_LOCKS":"0","GIT_TERMINAL_PROMPT":"0"}


def req(ok,note):
    if not ok:
        raise ValueError(note)


def sha(raw):
    return hashlib.sha256(raw).hexdigest()


def oid(typ, raw):
    return hashlib.sha1((typ+" "+str(len(raw))).encode()+b"\0"+raw).hexdigest()


def git(repo, *parts):
    return subprocess.check_output(["git","--no-replace-objects","--git-dir="+str(repo),
                                    "-c","protocol.allow=never",*parts],env=GIT_ENV,timeout=15)


def head(repo, commit):
    raw=git(repo,"cat-file","commit",commit)
    req(oid("commit",raw)==commit,"wrong origin identity for "+commit)
    h=raw.split(b"\n\n",1)[0].decode().splitlines()
    return h[0][5:], [v[7:] for v in h[1:] if v.startswith("parent ")], h


def public_check(data, repo, supplied):
    cut=data["cut"]
    a,parent,headers=head(repo,CUT)
    req((a,parent,cut["tree"],cut["parent"],cut["author_id"])==(TREE,[PARENT],TREE,PARENT,142344499)
        and any(h.startswith("author ") and "142344499+Khayom1@users.noreply.github.com" in h for h in headers),
        "owner identity, parent or tree discrepancy")
    only=git(repo,"diff-tree","-r","--no-commit-id","--name-only",PARENT,CUT).decode().splitlines()
    req(only==["LIVE_REQUESTS.md"],"owner cut changed more than exact ledger")
    actual=git(repo,"cat-file","blob",CUT+":LIVE_REQUESTS.md")
    req(supplied==actual and oid("blob",actual)==cut["git_blob"]==CUT_BLOB and
        len(actual)==cut["bytes"] and sha(actual)==cut["sha256"],"private supplied capture not exact owner Git blob")
    body=actual.decode().splitlines()
    section=body[cut["header_line"]-1:body.index("## New request format")]
    phrase=" ".join(section)
    for s in ("### LR-102","only after safe handoff","Do not assume J1 background workers stopped",
              "prior writers are confirmed quiescent","LR-085 remains mandatory"):
        req(s in phrase,"owner restriction missing")
    states=data["ownership"]; current=data["required_handoff"]
    req(states["current_writers"]=="unknown" and states["lease"]["current"]=="unknown"
        and states["snapshot"]["historical_active"]==6 and states["lease"]["last_recorded"]=="#96 sheep"
        and states["private_core"]["public_lookup"]=="404 (inaccessible here, not disproved)"
        and len(current)>=4 and data["readiness"]=="HOLD","inflated evidence or transfer readiness")
    if body[states["lease"]["line"]-1].find("Sole Godot lease remains #96")<0:
        raise ValueError("historical lease observation not present at exact line")
    req({r["id"] for r in data["requests"]}==COVER and all(r["current_writer"]=="unknown" for r in data["requests"]),
        "lost J1 worker scope")
    pub=data["public"]; by={}
    req(len(pub["branches"])==185 and len(pub["open_pr_index"])==97,"incorrect captured counts")
    for p in pub["inspected"]:
        n=p["number"]
        tree, parents, _=head(repo,p["head"])
        requirements=pub["open_pr_index"][str(n)]
        req(n not in by and parents and (tree,parents[0])==(p["tree"],p["first_parent"])
            and type(requirements[2]) is bool and requirements[2] and
            requirements[:2]==[p["ref"],p["head"]] and pub["branches"][p["ref"]]==p["head"],
            "commit, first parent or tree discrepancy on audited #"+str(n))
        by[n]=p
    req(len(by)==27,"wrong number of audited commits")
    data_blobs={}
    for key, paths in data["cross_runtime_git_blobs"].items():
        data_blobs[key]={}
        for file, meta in paths.items():
            raw=git(repo,"cat-file","blob",by[int(key)]["head"]+":"+file)
            identity=oid("blob",raw)
            req(identity==meta["blob"] and len(raw)==meta["bytes"],"runtime source witness differs")
            data_blobs[key][file]=identity
    seams={}
    for file,*group in data["conflicts"]:
        identities=[data_blobs[str(n)][file] for n in group]
        req(len(identities)==len(set(identities))==3, "there is no exact three-way conflict witness")
        seams[file]={str(n):o for n,o in zip(group,identities)}
    old=data["signed_context"]
    req(old["historical_push"]["id"]==49544759209 and old["historical_push"]["conclusion"]=="success"
        and old["historical_push"]["sha"]==old["matching_pr_skip"]["sha"]==by[2]["head"]
        and old["matching_pr_skip"]["id"]==49544771248 and old["matching_pr_skip"]["conclusion"]=="skipped"
        and old["cattle_failed_existing"]["id"]==49739808527 and old["cattle_failed_existing"]["conclusion"]=="failure"
        and old["cattle_failed_existing"]["sha"]==by[83]["head"] and not old["cattle_failed_existing"]["arm64_archive"]
        and by[90]["head"]!=by[2]["head"],"historical workflow elevated or detached from exact head")
    verification={"cut":CUT,"owner_raw_ledger_sha256":sha(actual),"tracked_owner_changed_paths":only,
                  "audited_commit_tree_first_parent_triples":len(by),
                  "cross_runtime_file_byte_identities":sum(len(v) for v in data_blobs.values()),
                  "three_preimage_overlaps":seams,
                  "current_owner_writers":"unknown","current_godot_lease":"unknown",
                  "recorded_public_branch_pr_counts":{"branches":185,"drafts":97},
                  "recorded_counts_are_not_live":True,"private_core_bytes_read":False,
                  "historical_archive_not_downloaded_or_tested":True,"apk_authorized":False}
    return by,verification


def runtime_controls(package, ledger, repo, scratch, data, by):
    negatives,positives={},{}
    check=package/"check_handoff.py"
    with tempfile.TemporaryDirectory(dir=scratch,prefix="lr102-peer-") as td:
        where=Path(td)
        pristine=ledger.read_bytes()
        r=by[90]
        p={"request":"LR-092","kind":"inspect_read_only","base_pr":90,"head":r["head"],
           "tree":r["tree"],"paths":["game/main.gd","game/world_save.gd","assets/rural/x.glb"]}
        refs={k:data["public"][k] for k in ("branches","open_pr_index")}

        def run(*args):
            return subprocess.run([sys.executable,"-I","-B",str(check),"--ledger",str(ledger),*map(str,args)],
                                  check=False,capture_output=True,timeout=30)
        def store(item,name="proposal",raw=False):
            dest=where/(name+".json")
            dest.write_bytes(item if raw else json.dumps(item,ensure_ascii=True).encode())
            return dest
        def verdict(name,ret,want,reason=None,log=negatives):
            req(ret.returncode==want,name+": expected "+str(want)+", actual "+str(ret.returncode))
            out=json.loads(ret.stdout) if ret.stdout else None
            if reason is not None:
                req(reason in ret.stderr.decode() or reason in ret.stdout.decode(),
                    name+": wrong refusal reason")
            if want==1:
                req(not ret.stdout and ret.stderr.startswith(b"HANDOFF_REFUSED:"),name+": invalid input success output")
            elif out is not None:
                req(not out.get("can_claim_exclusive") and not out["apk_authorized"] and
                    out["current_j1_writers"]==out["current_godot_lease"]=="unknown",
                    name+": any source state elevated to writer, APK or native authority")
            log[name]=want
            return out
        def propose(name,changes,want,reason=None,log=negatives):
            return verdict(name,run("--proposal",store({**p,**changes})),want,reason,log)
        def fresh(name,fn,want,reason=None):
            ref=copy.deepcopy(refs);fn(ref)
            return verdict(name,run("--current-refs",store(ref,"ref")),want,reason)
        raw=run()
        req(raw.stdout==(package/"receipt.json").read_bytes(),"published receipt not exact replay")
        verdict("plain_dated_snapshot",raw,0,log=positives)
        rr=verdict("complete_preloaded_public_snapshot",run("--local-git",repo),0,log=positives)
        req(rr["local_readback"]=={"preloaded_public_commits":27,"preloaded_runtime_path_witnesses":40},
            "preloaded exact objects not independently replayed")
        x=propose("read_only_source_even_over_held_footprints",{},0,"READ_ONLY_ON_EXACT_PUBLIC_ANCHOR",positives)
        req(len(x["preflight"]["overlaps_are_not_owned"])==5,"protected ownership overlap not surfaced")
        ok="docs/evidence/lr102-isolated/lr-092/independent.json"
        propose("scoped_isolated_evidence_proposal_not_write_approval",{"kind":"prepare_isolated_evidence","paths":[ok]},
                0,"ISOLATED_EVIDENCE_PROPOSAL_ONLY",positives)
        fresh_sha=store(refs,"fresh")
        # Known public refs, even byte identical, do not attest current quiescence or a native lease.
        verdict("exact_refs_and_ledger_still_no_transfer",run("--current-refs",fresh_sha,"--current-ledger",ledger,
                                                            "--require-transfer"),2,"lease have not been verified")
        for kind in BLOCKED:
            out=propose(kind+"_held",{"kind":kind},2,"NO_EXCLUSIVE_OR_RELEASE_HANDOFF")
            req(out["preflight"]["current_prior_writers"]==out["preflight"]["current_godot_lease"]=="unknown",
                "blocked kind did not preserve unknowns")
        for label,change in [
            ("different_exact_tree",{"tree":"3b"*20}),
            ("short_head",{"head":r["head"][:10]}),
            ("wrong_equally_plausible_pr_base",{"base_pr":2}),
            ("foreign_lane",{"request":"LR-101"}),
            ("repeated_requested_path",{"paths":["game/main.gd","game/main.gd"]}),
            ("fake_release_authority_field",{"previous_j1_writer_quiescent":True}),
            ("unknown_action",{"kind":"hold_as_activated"}),
        ]:
            propose(label,change,1)
        for suffix in (".git/config",".GIT/objects","nested/.godot/import",
                       "a\tb.txt","a\x1bb.txt","a\x7f.txt","a /b.txt","a./b.txt","../escape.json"):
            propose("reject_path:"+repr(suffix),{"kind":"prepare_isolated_evidence","paths":[
                f"docs/evidence/lr102-isolated/lr-092/{suffix}"]},1)
        propose("other_request_isolated_prefix",{"kind":"prepare_isolated_evidence",
                                                 "paths":["docs/evidence/lr102-isolated/lr-095/ours.md"]},1)
        propose("real_runtime_path_cannot_be_proposed_as_evidence",{"kind":"prepare_isolated_evidence",
                                                                  "paths":["game/main.gd"]},1)
        fresh("real_draft_flag_false_means_stale",lambda v:v["open_pr_index"]["90"].__setitem__(2,False),3,"stale")
        fresh("integer_flag_not_boolean",lambda v:v["open_pr_index"]["90"].__setitem__(2,1),1)
        fresh("string_flag_not_boolean",lambda v:v["open_pr_index"]["90"].__setitem__(2,"true"),1)
        fresh("malformed_root_branch_collection",lambda v:v.__setitem__("branches",[]),1)
        fresh("missing_audited_PR_is_stale",lambda v:v["open_pr_index"].pop("90"),3,"stale")
        fresh("legitimate_new_main_hash_is_stale",lambda v:v["branches"].__setitem__("main","4a"*20),3,"stale")
        fresh("omitted_live_branch_is_stale",lambda v:v["branches"].pop("live-requests"),3,"stale")
        verdict("stale_new_owner_data",run("--current-ledger",store(pristine+b"\n","new-cut",True)),3,"latest owner ledger changed")
        verdict("unrelated_ledger_cannot_be_used_as_original",
                run("--ledger",store(pristine+b"\n","wrong-cut",True)),1,"wrong immutable owner ledger")
        verdict("duplicate_json_authority_flag",run("--proposal",store(b'{"request":"LR-092","request":"LR-098"}',
                                                                     "duplicate",True)),1,"duplicate record")
    return negatives,positives


def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--package",type=Path,required=True);p.add_argument("--ledger",type=Path,required=True)
    p.add_argument("--git-dir",type=Path,required=True);p.add_argument("--scratch",type=Path,required=True)
    a=p.parse_args()
    try:
        file_hashes={f:sha((a.package/f).read_bytes()) for f in sorted(FILES)}
        req(file_hashes["handoff.json"]==SHA,"unreviewed handoff inventory")
        data=json.loads((a.package/"handoff.json").read_bytes())
        by,observations=public_check(data,a.git_dir,a.ledger.read_bytes())
        negatives,positives=runtime_controls(a.package,a.ledger,a.git_dir,a.scratch,data,by)
        output={"schema":"orom.lr102.independent-handoff-inventory-peer/1","verdict":"ACCEPT_DATED_READ_ONLY_INVENTORY",
                "candidate_files_sha256":file_hashes,"independent":observations,
                "negative_refusal_or_staleness_controls":negatives,"positive_read_only_controls":positives,
                "excluded_from_publication":[".owner-cut.md","work/"],"runtime_pr_ci_apk_or_lease_acquired":False}
        print(json.dumps(output,ensure_ascii=True,sort_keys=True,indent=2))
    except (ValueError,OSError,KeyError,subprocess.SubprocessError) as exc:
        print("PEER_HOLD:",exc,file=sys.stderr)
        return 2
    return 0


if __name__=="__main__":
    raise SystemExit(main())

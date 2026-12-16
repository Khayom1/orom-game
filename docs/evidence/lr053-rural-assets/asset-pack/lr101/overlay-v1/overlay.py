#!/usr/bin/env python3
"""Read-only exact overlay planning for J2. No staging, execution or activation."""
import argparse
import hashlib
import json
import os
from io import BytesIO
import zipfile
from pathlib import Path, PurePosixPath
import re
import stat
import sys

HERE = Path(__file__).resolve().parent
LOCK_SHA = "f4d2f3cdf57539071611ebedfccbb7d8e8fed97427fc0348edacfd90c0d61008"
PACK = "docs/evidence/lr053-rural-assets/asset-pack/"
KIT = PACK + "lr087/"
BASE = "87ceda1d0357d6167d7c74414710edcebabc0fbc"
LEDGER = "ab4adf8eda62fb51d43d907b801464003f9a930b"
OWNER = "b402a920d00f62de5029602d6838eff4b93b6097"
CATALOG_SHA = "88d1c004665140eb3b83123af35b7f825b796edd6463a7bbf7c1ff97919b6f45"
HEADS = {
    "clinic_porch": ("04ad5381a6babcd1660f4a0ce921ead7d085ff93", 6, KIT + "clinic-porch-v2/"),
    "school_lod": ("2cc0f4639cb2e38fb409dfc33747c1585887bdb1", 6, KIT + "school-lod-v1/"),
    "shop_edges": ("73964ecaa1b61e0b455eb97cdecd1f9ba12c5100", 7, KIT + "shop-edges-v1/"),
    "civic_visual": ("9cf0e32eb8248aca0c8b9787cc40c34b514e4511", 9, KIT + "civic-visual-v1/"),
    "house_transport": ("b5a09666331acedc5c156273c289c3320ab1b239", 11, KIT + "house-transport-v1/"),
    "materializer": ("b07e2056efbec859b2d14ca28d576ab3c528f9bf", 7, PACK + "lr097/consumer-v1/"),
    "catalog": (BASE, 7, PACK + "lr092-catalog-v2/"),
    "du_mat": ("d67bc39369146c246ac293c4ca9152c96cf86fb7", 9, KIT + "houses-entry-mat-v3/"),
}
SELECTION = {
    "clinic-porch-v2": "clinic_porch",
    "school-lod-v1": "school_lod",
    "shop-edges-v1": "shop_edges",
    "civic-visual-v1": "civic_visual",
    "house-transport-entry-v2": "house_transport",
    "house-transport-stock-v1": "house_transport",
    "materializer-v1": "materializer",
    "du-mat-v3": "du_mat",
}
TIERS = ("near", "far")
HOUSES = ("du_hujra", "gil_i_safed", "havlii_bogh")
CIVIC = ("clinic", "school", "visitor-office")
TOOL = HEADS["materializer"][2]


class Refusal(ValueError):
    pass


def need(ok, msg):
    if not ok:
        raise Refusal(msg)


def sha(raw):
    return hashlib.sha256(raw).hexdigest()


def blob(raw):
    return hashlib.sha1(b"blob " + str(len(raw)).encode() + b"\0" + raw).hexdigest()


def encode(o):
    return json.dumps(o, sort_keys=True, ensure_ascii=False, indent=2, allow_nan=False).encode() + b"\n"


def decode(raw):
    def pairs(items):
        d = dict(items)
        need(len(d) == len(items), "duplicate JSON key")
        return d
    def bad(token):
        raise Refusal("nonfinite JSON: " + token)
    return json.loads(raw.decode("utf-8"), object_pairs_hook=pairs, parse_constant=bad)


def at(root, pointer):
    if pointer:
        need(pointer.startswith("/"), "invalid JSON pointer")
        for part in pointer.split("/")[1:]:
            root = root[part.replace("~1", "/").replace("~0", "~")]
    return root


def safe(path):
    p = PurePosixPath(path)
    return (p.parts and not p.is_absolute() and p.as_posix() == path
            and not set(p.parts).intersection({"..", ".", ".git", ".github", ".godot"})
            and re.fullmatch(r"[A-Za-z0-9_./-]+", path) is not None)


def read_regular(path, spec=None):
    s = path.lstat()
    need(stat.S_ISREG(s.st_mode) and s.st_mode & 0o111 == 0 and s.st_size < 4_000_000,
         "nonregular or executable input: " + path.name)
    if spec:
        need(spec["mode"] == "100644" and s.st_size == spec["bytes"], "wrong source mode/length: " + path.name)
    data = path.read_bytes()
    if spec:
        need(sha(data) == spec["sha256"] and blob(data) == spec["git_blob"], "wrong source identity: " + path.name)
    return data


class Inputs:
    def __init__(self, root):
        root = Path(os.path.abspath(root))
        need(root.is_dir() and root.resolve(strict=True) == root, "require stationary no-link input root")
        raw = read_regular(HERE / "overlay.lock.json")
        need(sha(raw) == LOCK_SHA, "overlay lock not reviewed")
        l = self.lock = decode(raw)
        need(l["schema"] == "orom.j2.overlay-lock/1" and l["repo"] == "Khayom1/orom-game"
             and set(l["releases"]) == set(HEADS)
             and set(l["anchors"]) == {"catalog", "owner", "receipt", "materializer_default", "materializer_du_mat"},
             "wrong lock structure")
        self.files = {}
        self.specs = {}
        self.release = l["releases"]
        specs = {r["bundle_path"]: r for r in l["anchors"].values()}
        paths = set()
        for k, (commit, count, prefix) in HEADS.items():
            release = self.release[k]
            need(release["commit"] == commit and len(release["files"]) == count, "missing paired publication: " + k)
            for p, f in release["files"].items():
                need(p.startswith(prefix) and p == f["repo_path"] and p not in paths
                     and f["commit"] == commit and f["tree"] == release["tree"], "bad release slot: " + p)
                self.specs[p] = f
                paths.add(p)
        for p, f in l["dependency_files"].items():
            need(p not in self.specs and p.startswith((KIT, "references/")), "wrong dependency scope")
            self.specs[p] = f
        for p, f in self.specs.items():
            specs["sources/" + p] = f
        need(all(safe(p) for p in specs) and len(specs) == 109, "fixed input count/path mismatch")
        found = {p.relative_to(root).as_posix() for p in root.rglob("*")}
        dirs = {q.as_posix() for p in specs for q in PurePosixPath(p).parents if q != PurePosixPath(".")}
        need(found == set(specs) | dirs, "missing or unexpected input path")
        for p in dirs:
            need((root / p).is_dir() and not (root / p).is_symlink(), "linked or special input directory")
        for p, f in specs.items():
            self.files[p] = read_regular(root / p, f)
        self.catalog = self.anchor("catalog")
        self.buildings = self.catalog["buildings"]
        self.check_anchors()

    def anchor(self, key):
        name = self.lock["anchors"][key]["bundle_path"]
        return decode(self.files[name])

    def source(self, p):
        return self.files["sources/" + p]

    def load(self, p):
        return decode(self.source(p))

    def artifact(self, key, name):
        p = HEADS[key][2] + name
        need(p in self.release[key]["files"], "unpublished artifact role")
        return self.load(p)

    def role(self, path, pointer=""):
        f = self.specs[path]
        if pointer or path.endswith(".json"):
            at(self.load(path), pointer)
        need(path.endswith((".json", ".glb", ".png", ".zip", ".txt"))
             and path.startswith((KIT, TOOL)), "non-data or unexpected selected role")
        return {k: f[k] for k in ("repo_path", "sha256", "git_blob", "bytes", "commit")} | {"json_pointer": pointer}

    def released_role(self, key, name, pointer=""):
        return self.role(HEADS[key][2] + name, pointer)

    def base_role(self, building, role, pointer=""):
        spec = self.buildings[building][role]
        record = self.role(spec["path"], pointer)
        need(all(spec[key] == record[key] for key in ("sha256", "bytes", "commit")), "base role no longer matches")
        return record

    def check_anchors(self):
        a = self.lock["anchors"]
        for key, commit in (("owner", OWNER), ("receipt", LEDGER)):
            need(a[key]["commit"] == commit and a[key]["repo_path"] == "LIVE_REQUESTS.md", "wrong ledger cut")
        owner_file = self.files[a["owner"]["bundle_path"]].decode("utf-8")
        owner_text = owner_file.split("### LR-101 — ", 1)[1].split("\n## New request format", 1)[0]
        need("JARVIS 2 exclusively." in owner_text and "exact post-LR097 opt-in catalog overlay" in owner_text
             and "preserving frozen v2" in owner_text and "No J1 audio, menu, spawn" in owner_text,
             "owner scope mismatch")
        ledger = self.files[a["receipt"]["bundle_path"]].decode("utf-8")
        six_head_note = ledger.split("SOURCE HANDOFF COMPLETE for six dispatched lanes", 1)[1].split(
            "All six exact heads read back", 1)[0]
        need(all(HEADS[k][0] in six_head_note for k in HEADS if k not in {"catalog", "du_mat"})
             and "native/device/integration remain open" in six_head_note,
             "receipt does not cover all six heads")
        c = self.catalog
        holds = set(c["remaining_acceptance_holds"])
        need(a["catalog"]["sha256"] == CATALOG_SHA and c["schema"] == "orom.j2.integration-catalog.v2"
             and c["verified_files"] == 497 and not c["blocking_source_holds"] and
             set(self.buildings) == set(HOUSES) | set(CIVIC) | {"general", "grocery"}
             and c["apk_authorized"] is c["placement_authorized"] is False
             and c["native_acceptance"] == c["device_acceptance"] == "UNVERIFIED"
             and holds == {"legacy_siting", "mobile", "native", "packaging", "release", "school_forecourt"},
             "wrong frozen compiled catalog")
        delta = self.artifact("catalog", "delta.json")
        need(delta["compiled_catalog_sha256"] == CATALOG_SHA
             and delta["device_acceptance"] == delta["native_acceptance"] == "UNVERIFIED",
             "wrong published catalog binding")
        replays = self.artifact("materializer", "replay.json")["branches"]
        self.receipts = {}
        for profile, key in (("default", "materializer_default"), ("du-mat", "materializer_du_mat")):
            r = self.receipts[profile] = self.anchor(key)
            expected = replays[profile]
            need(expected["full_receipt_sha256"] == a[key]["sha256"]
                 and r["catalog_commit"] == BASE and r["compiled_catalog_sha256"] == CATALOG_SHA
                 and r["game_integration"] == "HOLD" and set(r["remaining_acceptance_holds"]) == holds
                 and r["placement_authorized"] is r["release_authorized"] is r["apk_authorized"] is False
                 and r["device_acceptance"] == r["native_acceptance"] == "UNVERIFIED"
                 and r["optional_du_mat"]["selected"] is (profile == "du-mat")
                 and r["optional_du_mat"]["commit"] == (HEADS["du_mat"][0] if profile == "du-mat" else None)
                 and r["payload_file_count"] == expected["payload_files"] and r["payload_bytes"] == expected["payload_bytes"],
                 "wrong materializer profile")
        pk = c["package_pins"]
        parent_refs = {"clinic_porch":pk["clinic"]["commit"],"school_lod":pk["school_route"]["commit"],
                       "shop_edges":BASE,"civic_visual":pk["visit"]["commit"],"house_transport":pk["entry_index"]["commit"],
                       "materializer":BASE,"du_mat":pk["entry_index"]["commit"],"catalog":c["base_catalog"]["commit"]}
        for k, value in parent_refs.items():
            need(self.release[k]["parent"] == value, "upstream parent differs: " + k)

    def motion(self, key):
        p = self.catalog["historical_evidence_profiles"][key]
        for path, pin in p["files"].items():
            alias = pin["verified_bytes_at"]
            need(blob(self.source(alias)) == pin["git_blob"] and alias.endswith("/" + path),
                 "historical blob mismatch")
        return p


    def clinic(self):
        key = "clinic_porch"
        proof = self.artifact(key, "clinic-route-evidence.json")
        peer = self.artifact(key, "independent-clinic-result.json")
        new = self.released_role(key, "clinic-proxies-v2.json")
        cfg = self.load(new["repo_path"])
        b = {f"clinic.{k}": self.base_role("clinic", k) for k in (*TIERS, "proxy_contract")}
        old = self.load(b["clinic.proxy_contract"]["repo_path"])
        old_boxes = old["proxies"]
        boxes = cfg["proxies"]
        original = b["clinic.proxy_contract"]["commit"]
        changed = [p["tag"] for p in boxes if p not in old_boxes]
        native = self.motion("school")["files"]
        inputs = {Path(v["repo_path"]).name:v["git_blob"] for v in b.values()}
        need(cfg["revision"]["base_commit"] == proof["source_commit"] == peer["stock_commit"] == original
             and cfg["revision"]["source_git_blobs"] == proof["input_git_blobs"] ==
             (inputs | {name:p["git_blob"] for name,p in native.items()})
             and proof["contract_sha256"] == peer["author_contract_sha256"] == new["sha256"]
             and [p for p in old_boxes if p not in boxes] == [p for p in old_boxes if p["tag"]=="porch roof"]
             and len(old_boxes)==19 and len(boxes)==21 and len(changed)==3
             and sorted(changed)==sorted(peer["shared_closed_cuboids"])
             and [p for p in boxes if p in old_boxes] == [p for p in old_boxes if p["tag"]!="porch roof"]
             and cfg["walkable"]==old["walkable"] and cfg["entrance"]==old["entrance"]
             and peer["native_forecourt_or_collision_verified"] is peer["a35_or_runtime_budget_verified"] is False
             and peer["apk_authorized"] is False
             and peer["modeled_jump"]["porch_center"]["first_new_contact_tick"] is None,
             "clinic replacement/proof mismatch")
        for lod in TIERS:
            need(cfg[lod]["sha256"]==b["clinic."+lod]["sha256"] and proof["routes"][lod]["segments"]==14,
                 "clinic swept route based on wrong mesh")
        return operation(key,"REPLACE_ONE_FIXED_SET_SOURCE_PROPOSAL",{
            "clinic.fixed_proxy_contract":new,
        },b,evidence={
            "clinic.route":self.released_role(key,"clinic-route-evidence.json"),
            "clinic.peer":self.released_role(key,"independent-clinic-result.json"),
        }, rule="Use 21 once, not 19+21; only broad porch proxy replaced. Preserve walkable planes and ramp. Defer exterior site.")

    def school(self):
        key = "school_lod"
        policy = self.artifact(key,"school-lod-contract.json")
        proof = self.artifact(key,"school-lod-evidence.json")
        peer = self.artifact(key,"independent-evidence.json")
        r = self.released_role(key,"school-lod-contract.json","/policy")
        b = {f"school.{k}":self.base_role("school",k) for k in (*TIERS,"proxy_contract","route_evidence")}
        required = policy["required_fixed_route_contract"]
        need(proof["contract_sha256"]==peer["candidate_sha256"]["school-lod-contract.json"]==r["sha256"]
             and peer["fixed_proxy_git_blob"]==b["school.proxy_contract"]["git_blob"]
             and policy["native_holds"]["native_lod_camera_occupancy_or_site_verified"] is False
             and policy["native_holds"]["a35_or_fps_verified"] is False
             and proof["native_lod_placement_verified"] is proof["approved_to_build_apk"] is False
             and required["path"] == "../school-route-v1/school-proxies-v2.json"
             and required["exactly_one_fixed_proxy_set"] is True
             and required["proxy_count"]==len(self.load(b["school.proxy_contract"]["repo_path"])["proxies"])==23
             and all(required[k]==b["school.proxy_contract"][k] for k in ("commit","git_blob","sha256"))
             and policy["policy"]["candidate_trial_requires_native_approval"] is True
             and policy["policy"]["quiet_exclusion_required_even_when_already_far"] is True,
             "school policy bypasses held safety or wrong route")
        for tier in TIERS:
            q=b["school."+tier]
            name=Path(q["repo_path"]).name
            need(policy["stock_visuals"]["commit"]==q["commit"]
                 and policy["stock_visuals"]["git_blobs"][name]==q["git_blob"]
                 and policy["stock_visuals"]["sha256"][name]==q["sha256"],"wrong school mesh source")
        return operation(key,"REPLACE_POLICY_KEEP_FIXED_SET_SOURCE_PROPOSAL",{"school.lod_policy":r},b,
                         evidence={"school.source_witness":self.released_role(key,"school-lod-evidence.json"),
                                   "school.peer":self.released_role(key,"independent-evidence.json")},
                         rule="Do not replace 23 proxies, desks, parked leaves or scene state. Lost quiet/exclusion forces near or defer; no native permission.")

    def shops(self):
        key="shop_edges"
        d=self.artifact(key,"shop-edge-contract.json")
        p=self.artifact(key,"independent-shop-edges-result.json")
        cfg=self.released_role(key,"shop-edge-contract.json")
        need(d["apk_authorized"] is d["native_ready"] is d["siting_authorized"] is False
             and d["physical_A35"]=="unverified"
             and p["native_ready"] is p["placement_authorized"] is p["device_verified"] is False
             and p["frozen_artifact_sha256"]["shop-edge-contract.json"]==cfg["sha256"]
             and d["historical_capsule_input"]["oid"] ==
             self.motion("general_grocery")["files"]["game/player.gd"]["git_blob"],"wrong shop posture or native boundary")
        old={}
        new={}
        for shop,count in (("general",23),("grocery",22)):
            role_map={"near":"near","far":"far","leaf":"leaf","door":"proxy_contract","canopy":"overhead"}
            for edge,core in role_map.items():
                a=self.base_role(shop,core)
                b=d["inputs"][shop][edge]
                need(b["commit"]==a["commit"] and b["sha256"]==a["sha256"]
                     and b["oid"]==a["git_blob"] and a["repo_path"]==KIT+b["file"],"shop source swap")
                old[shop+"."+core]=a
            record=d["shops"][shop]["paired_proposal"]
            support=record["support_additions"]
            need([x["shape"] for x in support]==["box","convex_hull"] and len(support[1]["points_m"])==8
                 and [support[0][k][1] for k in ("minimum_m","maximum_m")]==[.116,.12]
                 and record["moving_shape_count"]==6
                 and record["static_shape_count_after_including_canopy_and_support"]==count
                 and record["one_static_set_across_visual_lods"] is True
                 and p["shops"][shop]["source_support"]["legacy_start_offset_m"]==.09,
                 "shop cap/wedge combination not reviewed")
            new[shop+".support_additions"]=self.released_role(key,"shop-edge-contract.json",
                    "/shops/"+shop+"/paired_proposal/support_additions")
        return operation(key,"ATOMIC_APPEND_TWO_SUPPORTS_EACH_SHOP_SOURCE_PROPOSAL",new,old,
                         evidence={"shops.peer":self.released_role(key,"independent-shop-edges-result.json")},
                         rule="Append cap and wedge once per paired shop; keep existing canopy, fixed and six moving shapes. No duplicate generated support, closed/mid-swing entry or exterior site claim.")

    def civic(self):
        key="civic_visual"
        f=self.artifact(key,"reference.json")
        peer=self.artifact(key,"peer-visual.json")
        bounds=self.artifact(key,"controls.json")
        png=self.released_role(key,"contact-sheet.png")
        need(f["contact_sheet_sha256"]==png["sha256"] and peer["invalid_bounds_rejected"] == 6
             and bounds["controls"]["false_position_accessor_extent"] == "rejected",
             "civic visual lacks verified accessor bounds")
        old={}
        for building in CIVIC:
            for lod in TIERS:
                slot=("visitor" if building=="visitor-office" else building)+"."+lod
                q=f["source_pairs"][slot]
                b=self.base_role(building,lod)
                a=peer["source_pairs"][slot]
                need(q["path"]==b["repo_path"] and all(q[t]==b[t] for t in ("sha256","git_blob","commit"))
                     and a["source_git_blob"]==b["git_blob"] and len(q["views"])==4,
                     "civic comparison not based on selected source mesh")
                old[building+"."+lod]=b
        return operation(key,"FIXED_CAMERA_HISTORICAL_EVIDENCE_ONLY",{
            "civic.reference":self.released_role(key,"reference.json"),"civic.contact_sheet":png,
            "civic.peer":self.released_role(key,"peer-visual.json"),
        },old,rule="24 CPU tiles compare six exact unchanged inputs. No runtime, GPU or replacement claim.")

    def transport(self, variant):
        key="house_transport"
        e=self.artifact(key,"evidence.json")["variants"][variant]
        p=self.artifact(key,"independent-transport-result.json")["verified_variants"][variant]
        archive=self.released_role(key,variant+".zip")
        need(e["archive_bytes"]==p["archive_bytes"]==archive["bytes"]
             and e["archive_sha256"]==p["archive_sha256"]==archive["sha256"], "wrong transport export")
        prior={}
        if variant=="entry-index-v2":
            for name in HOUSES:
                for part in ("near","far","ramp"):
                    prior[name+"."+part]=self.base_role(name,part)
        else:
            homes=self.catalog["house_variants"]["stock_index"]
            need(homes["selected"] is False and homes["state"]=="STOCK_ONLY_REFERENCE_HOLD","stock adoption")
            for name in HOUSES:
                for lod in TIERS:
                    old=homes["compounds"][name][lod]
                    q=self.role(old["path"])
                    need(old["sha256"]==q["sha256"] and old["commit"]==q["commit"],"wrong stock-only input")
                    prior[name+"."+lod]=q
        # The bounded manifest may be read in memory. Never read/decode streams.bin or extract files.
        with zipfile.ZipFile(BytesIO(self.source(archive["repo_path"]))) as z:
            need(z.namelist()==["transport.json","streams.bin"] and z.getinfo("transport.json").file_size<12000,
                 "not the published container shape")
            manifest=decode(z.read("transport.json"))
        expected={q["repo_path"].removeprefix(KIT):{k:q[k] for k in ("bytes","git_blob","sha256")}
                  for q in prior.values()}
        rows=manifest["restore"]
        need(manifest["variant"]==variant and len(rows)==len(prior)==p["decoded_stats"]["files"]
             and {r["path"]:{k:r[k] for k in ("bytes","git_blob","sha256")} for r in rows}==expected,
             "transport member list differs from the selected variant")
        stock=variant=="stock-index-v1"
        siblings=["house-transport-entry-v2" if stock else "house-transport-stock-v1","du-mat-v3"]
        return operation(key,"STOCK_ARCHIVAL_COMPARISON_ONLY" if stock else "ENTRY_V2_OFFLINE_TRANSPORT_ONLY",{
            "transport.archive":archive,"transport.peer":self.released_role(key,"independent-transport-result.json"),
        },prior,conflicts=siblings,rule="Transport artifact only; no extraction or installation by this planner. No raw mesh, runtime, APK or A35 savings.")

    def materializer(self):
        key="materializer"
        r=self.released_role(key,"replay.json")
        peer=self.released_role(key,"independent-materializer-result.json")
        return operation(key,"RUNBOOK_AND_REPLAY_ONLY",{"materializer.replay":r,"materializer.peer":peer},{},
                         rule="Published materializer replays frozen v2/default or exact Du opt-in only. It does not install the new clinic, school or shop overlay roles; never invoke or rebuild it here.")

    def mat(self):
        key="du_mat"
        d=self.artifact(key,"mat-contract-v3.json")
        p=self.artifact(key,"independent-entry-mat-result.json")
        original={f"du_hujra.{role}":self.base_role("du_hujra",role) for role in
                (*TIERS,"ramp","proxy_contract","threshold_contract","selected_recipe","overhead")}
        new={
            "du_hujra.near":self.released_role(key,"du_hujra_mat_near_indexed.glb"),
            "du_hujra.matched_selector":self.released_role(key,"mat-contract-v3.json"),
            "du_hujra.overhead_contract":self.released_role(key,"mat-contract-v3.json","/overhead"),
        }
        overlay=new["du_hujra.near"]
        old=self.load(original["du_hujra.overhead"]["repo_path"])["compounds"]["du_hujra"]
        default=self.receipts["default"]["buildings"]["du_hujra"]["roles"]
        alt=self.receipts["du-mat"]["buildings"]["du_hujra"]["roles"]
        need(d["v2_commit"]==p["v2_commit"]==original["du_hujra.near"]["commit"]
             and d["original_far"]["immutable_git_blob"]==original["du_hujra.far"]["git_blob"]
             and d["original_far"]["sha256"]==original["du_hujra.far"]["sha256"]
             and d["threshold_ramps"]["sha256"]==original["du_hujra.ramp"]["sha256"]
             and d["near"]["sha256"]==p["frozen_variant_sha256"]==overlay["sha256"]
             and d["overhead"]==old|{"indexed_source_sha256":overlay["sha256"]}
             and p["only_changed_ordered_corners"]==108 and p["shared_threshold_hulls"]==2
             and set(alt)-set(default)=={"local_visual_evidence"}
             and {k for k in default if default[k]!=alt[k]}=={"near","matched_selector","overhead_contract"}
             and default["near"]["file"]=="payload/"+original["du_hujra.near"]["repo_path"]
             and alt["near"]["file"]=="payload/"+overlay["repo_path"],"optional mat profile mismatch")
        return operation(key,"ATOMIC_DU_MAT_ART_OPT_IN_SOURCE_PROPOSAL",new,original,
                         conflicts=["house-transport-entry-v2","house-transport-stock-v1"],
                         evidence={"du_hujra.mat_peer":self.released_role(key,"independent-entry-mat-result.json")},
                         rule="Du-only revised near and hash-bound selectors; original far, ramp, hulls and proxies remain. No native claim.",requires_selection=["materializer-v1"])


def operation(key, mode, roles, requires, *, conflicts=(), requires_selection=(), evidence=None, rule):
    return {
        "publication": key, "commit": HEADS[key][0], "mode": mode, "native_authority": False,
        "roles": roles, "requires": requires, "requires_selection": list(requires_selection),
        "conflicts": list(conflicts), "evidence_roles": {} if evidence is None else evidence, "rule": rule,
    }


BINDING = {"clinic-porch-v2","school-lod-v1","shop-edges-v1","du-mat-v3"}
LEVEL = {"clinic_porch":"SOURCE_CONTRACT","school_lod":"SOURCE_CONTRACT","shop_edges":"SOURCE_CONTRACT",
         "civic_visual":"HISTORICAL_EVIDENCE","house_transport":"OFFLINE_TRANSPORT",
         "materializer":"OFFLINE_MATERIALIZATION","du_mat":"OPTIONAL_SOURCE_CONTRACT"}


def make_plan(input_, requested):
    need(len(set(requested))==len(requested) and set(requested) <= set(SELECTION), "unknown or duplicate selection")
    selected=set(requested)
    all_ops={
        "clinic-porch-v2":input_.clinic(),"school-lod-v1":input_.school(),"shop-edges-v1":input_.shops(),
        "civic-visual-v1":input_.civic(),"house-transport-entry-v2":input_.transport("entry-index-v2"),
        "house-transport-stock-v1":input_.transport("stock-index-v1"),"materializer-v1":input_.materializer(),
        "du-mat-v3":input_.mat(),
    }
    binding,evidence,roles={},{},set()
    for n in SELECTION:
        if n not in selected:
            continue
        recipe=all_ops[n]
        need(set(recipe["requires_selection"])<=selected, "missing required opt-in: " + n)
        need(not set(recipe["conflicts"]).intersection(selected), "incompatible variant selection: " + n)
        need(not roles.intersection(recipe["roles"]), "duplicate binding or evidence slot")
        roles.update(recipe["roles"])
        (binding if n in BINDING else evidence)[n]=recipe
    records={}
    for key,level in LEVEL.items():
        ids=[n for n in SELECTION if SELECTION[n]==key]
        sources=input_.release[key]
        records[key]={k:sources[k] for k in ("commit","tree","parent","files")} | {
            "level":level, "selection_ids":ids,
            "dependencies":{n:{name:all_ops[n][name] for name in ("requires","requires_selection","conflicts")}
                            for n in ids},
            "approved_scope":"source or evidence data only; never active by default",
        }
    optional={"du_mat":records.pop("du_mat")}
    c=input_.catalog
    hold_states={k:{"status":"HOLD","owner":"OWNER" if k=="release" else "J1","reason":v}
                 for k,v in c["remaining_acceptance_holds"].items()}
    hold_states.update({
        "clinic_site_join":{"status":"HOLD","owner":"J1","reason":"The support witness begins inside the visual ramp; link actual terrain and replay contact."},
        "shop_site_joins":{"status":"HOLD","owner":"J1","reason":"Original start centres are beyond the source toes. Prove real support, friction and open-door timing."},
        "source_view_native":{"status":"HOLD","owner":"J1","reason":"Prove all-view, occupancy, quiet loss, near preload, collision, far swaps and real import together."},
    })
    return {
        "schema":"orom.j2.post-lr097-opt-in-plan/1","owner_cut":OWNER,"ledger_cut":LEDGER,
        "repository":"Khayom1/orom-game","base_catalog_commit":BASE,
        "base_catalog_compiled_sha256":CATALOG_SHA,"overlay_lock_sha256":LOCK_SHA,
        "verified_input_files":len(input_.files),"verified_input_bytes":sum(map(len,input_.files.values())),
        "overlay_input_inventory_sha256":sha(encode({
            p:{"sha256":sha(b),"bytes":len(b)} for p,b in input_.files.items()})),
        "records":records,"optional_records":optional,
        "anchor_receipts": (input_.lock["anchors"] | {
            "baseline_profile_for_separate_rehearsal":"du-mat" if "du-mat-v3" in selected else "default",
        }),
        "selection_state":"OPT_IN_SOURCE_PLAN_NOT_ACTIVATED" if selected else "BASELINE_ONLY_NO_OVERLAY",
        "selected_ids":[n for n in SELECTION if n in selected],
        "binding_operations":binding,"evidence_operations":evidence,
        "hold_states":hold_states, "activation_permitted":False,
        "native_acceptance":"UNVERIFIED","device_acceptance":"UNVERIFIED",
        "placement_authorized":False,"apk_authorized":False,"release_authorized":False,
        "historical_motion": {
            "mode":"EVIDENCE_ONLY_NOT_A_COMMON_NATIVE_SHA",
            "profiles": {name:input_.motion(name) for name in ("general_grocery","school","visitor_office")},
            "instruction":"Never load the historical player/project as a real combination. Re-run every selected route, view, jump and device test on one J1 candidate.",
        },
        "mandatory_fallback":"Leave frozen default and all holds intact or defer the affected site. Never fall back to known stale art or unsupported bindings.",
        "tool_boundary":"Read-only planning. Does not materialize, patch, extract, execute scripts, change catalog, touch runtime, make a workflow/PR/merge, or authorize a release.",
    }


def verify_proposal(actual, data):
    need(encode(actual)==encode(decode(data)), "proposed plan differs from exact explicit selection")


def cli(argv=None):
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--bundle",type=Path,required=True,help="exact 109-file stationary source fixture")
    p.add_argument("--select",action="append",default=[],metavar="ID",
                   help="explicit repeatable choices: " + ", ".join(SELECTION))
    p.add_argument("--compare",type=Path,help="require an exact full proposed plan through a separate local file")
    p.add_argument("--integration",action="store_true",help="return 2 for held downstream integration")
    args=p.parse_args(argv)
    try:
        plan=make_plan(Inputs(args.bundle),args.select)
        if args.compare is not None:
            verify_proposal(plan,read_regular(args.compare))
        sys.stdout.buffer.write(encode(plan))
        return 2 if args.integration else 0
    except (ValueError,OSError,KeyError,TypeError,IndexError,zipfile.BadZipFile) as exc:
        print("OVERLAY_REFUSED:",exc,file=sys.stderr)
        return 1


if __name__=="__main__":
    sys.exit(cli())

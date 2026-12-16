"""J2 world-only source gate, not a game, asset opener, launcher or J4 UI gate."""
from dataclasses import dataclass
import hashlib
import json
import re
from types import MappingProxyType

C="b4b69a392ca76e466fcdce5cdce02d6bed38a5a1"
TREE="c22088d6472efbd1a9651ac522fd330dc6aa524b"
GAME="f66963469c0001044ba62f13a336ecc10c0910bc"
ASSETS_TREE="b8546609b8b0ca318b455ad614692a464dd51639"
VISUAL_TREE="d564d0bc3dd917926892c55e3706cc116d5b165e"
SCENE="res://game/main.tscn"
TARGET="orom_stock_main_world_startup"
SCHEMA="orom.lr113.j2-world-only-preflight/1"
SEAT_SCHEMA="orom.lr113.exact-world-seat-evidence-shape/1"
EMPTY=hashlib.sha256(b"").hexdigest()
SOURCES=MappingProxyType({
   "project.godot":("c90ac9d53b1f0496f0be56d97e7eeec7ee993338","6f8f99ac1eefe74376b7a4028d3c80fa36153d45e609c417357b8970bed64549",826),
   "game/main.tscn":("4676d2643b5b667f8dfc82d6882ecb3563c3f86c","13f463450f5408db93899835898418533a2cd17bf8df976a8098c4fce02fed21",163),
   "game/main.gd":("19cb08a8cc8efce90be8ea46e725f059da5745bc","214dbdb57b1ee9d20f75eaf98da8b532790ecbe9179381c11b075fcf7f7dac28",46651),
   ".gitignore":("67bc3b52cd46a27099a6a2818fe38e445d0c4be2","3c81dd4a6657e4316fce6c47e083b1ec01b77efc90182b78610d1179905b3cf4",703),
   "assets/visual/.gitkeep":("e69de29bb2d1d6434b8b29ae775ad8c2e48c5391",EMPTY,0),
})
SOURCE_GROUPS=MappingProxyType({
   "school_shape_and_continue":"24e8d79a49f5cec8d5fde2e818096d54e4fc641b",
   "debland_staffing":"4372390aeeaf60e518c177fb1a784d3e3915adea",
   "chikal_road":"e93f419c54a03641babc381066d509ec5e6a2942",
})
EVIDENCE=MappingProxyType({
   "school_shape_manifest":"30980fa08475d5065875dead0832bc5e77afefa4950c504177f910c2d7e0e470",
   "school_shape_peer":"2f160b2c69abcda6c9ba2591f58f83e68ea6e85cd7b86850da96ef4ddb731663",
   "continue_source_version":"d146bcad6c748753bd1365f458282a1fb17e49ce8b54716f135c23b4ab127ced",
   "continue_receipt":"3c1cf7c2da17bfa05a776c1d74303c2969e72a4b64ec0197b1b8fc35bdd5de89",
   "debland_staffing_manifest":"91013e529da8fc6b70530231bc0e507076f240490d6cacf27d01a4d808743547",
   "debland_staffing_peer":"91b46ea49f1e0002688ce2f3de465b0d143c0e134df56c858852ac11ba02a5e1",
   "road_manifest":"fe0bdfee30094e360b85f09235e7248a839dcd21124afbbe05e80daed753135e",
   "road_handoff":"a17b308a2172cfe72c2af34069b855f79468e74e530302c41fc114dc01a63d3f",
   "road_peer":"13354243838c4556e1fe3320c77b07b171370a322d99af883514dd234d04a3cb",
})
VISUALS=MappingProxyType({
    "assets/visual/lighting.hdr":"lighting_texture",
    "assets/visual/ground_diff.jpg":"ground_albedo_texture",
    "assets/visual/ground_normal.jpg":"ground_normal_texture",
    "assets/visual/ground_rough.jpg":"ground_roughness_texture",
    "assets/visual/rock/rock.glb":"rock_scene",
})
_GIT_SEAL=object()
_FROZEN_SOURCE=object()
_SHA=re.compile("[0-9a-f]{64}",re.ASCII)
_ID=re.compile("[a-z][a-z0-9_-]{5,39}",re.ASCII)


class Rejected(ValueError):
    pass


def sha(b):
    return hashlib.sha256(b).hexdigest()


def oid(kind,b):
    return hashlib.sha1((kind+" "+str(len(b))+"\0").encode()+b).hexdigest()


def _must(x,s):
    if not x:
        raise Rejected(s)


def _record(b):
    return json.dumps(b,sort_keys=True,separators=(",",":"),ensure_ascii=True,allow_nan=False).encode()


def _exact(a,b):
    return type(a) is type(b) and a==b


def _exact_map(x,k):
    return type(x) is dict and len(x)==len(k) and all(type(n) is str for n in x) and set(x)==set(k)


def _complete(x,c):
    return type(x) is c and all(hasattr(x,k) for k in c.__slots__)


def _hex(s):
    return type(s) is str and _SHA.fullmatch(s) is not None and s not in (EMPTY,"0"*64)


def _identity(s):
    return type(s) is str and _ID.fullmatch(s) is not None


def _tree(expected,b):
    _must(type(b) is bytes and 0<len(b)<=180000 and oid("tree",b)==expected,"raw Git tree SHA")
    out={};idx=0
    while idx<len(b):
        end=b.find(b"\0",idx)
        _must(end>idx and end+21<=len(b),"raw Git tree structure")
        parts=b[idx:end].split(b" ",1)
        _must(len(parts)==2,"Git tree entry shape")
        mode,name=parts
        _must(mode in (b"40000",b"100644",b"100755",b"120000",b"160000") and name not in out and
              name not in (b".",b"..",b"") and b"/" not in name,"canonical Git tree entry")
        out[name]=(mode,b[end+1:end+21].hex())
        idx=end+21
    return out


@dataclass(frozen=True,slots=True)
class StockProof:
    identity:object
    topology_digest:str
    exact_digests:tuple[tuple[str,str],...]


@dataclass(frozen=True,slots=True)
class DetachedProof:
    identity:object
    evidence_digest:str


def _topology_key():
    return sha(_record({"commit":C,"tree":TREE,"reached_subtrees":[GAME,ASSETS_TREE,VISUAL_TREE],
                      "blobs":tuple((p,v[1]) for p,v in SOURCES.items()),"world_entry":SCENE,
                      "world_gate_asset_paths":list(VISUALS)}))


def _evidence_key():
    return sha(_record({"refs":dict(SOURCE_GROUPS),"documents":dict(EVIDENCE)}))


def prove_stock(objects,files):
    """Exact local public Git object closure with path-linked stock source bytes."""
    _must(_exact_map(objects,("commit","tree","game","assets","visual")) and _exact_map(files,SOURCES),
          "stock object and source matrix")
    body=objects["commit"]
    _must(type(body) is bytes and len(body)<3000 and oid("commit",body)==C and body.split(b"\n",1)[0]==b"tree "+TREE.encode(),
          "exact #90 commit and root reference")
    root=_tree(TREE,objects["tree"]);game=_tree(GAME,objects["game"])
    assets=_tree(ASSETS_TREE,objects["assets"]);visual=_tree(VISUAL_TREE,objects["visual"])
    _must(root.get(b"game")== (b"40000",GAME) and root.get(b"assets")==(b"40000",ASSETS_TREE) and
          assets.get(b"visual")==(b"40000",VISUAL_TREE),"exact public stock topology chain")
    _must(visual=={b".gitkeep":(b"100644",SOURCES["assets/visual/.gitkeep"][0])},
          "tracked stock visual tree is placeholder only")
    for p,(blob,dig,n) in SOURCES.items():
        b=files[p]
        group=root if "/" not in p else game if p.startswith("game/") else visual
        k=p.split("/")[-1].encode()
        _must(type(b) is bytes and len(b)==n and sha(b)==dig and oid("blob",b)==blob and group.get(k)==(b"100644",blob),
             "typed path, exact stock blob and SHA-256: "+p)
    config=files["project.godot"].decode();scene=files["game/main.tscn"].decode();main=files["game/main.gd"].decode()
    _must('run/main_scene="'+SCENE+'"' in config and 'config/features=PackedStringArray("4.6", "Mobile")' in config and
         'renderer/rendering_method="mobile"' in config and '3d/physics_engine="GodotPhysics3D"' in config and
         "common/physics_ticks_per_second=60" in config and
         '[ext_resource type="Script" path="res://game/main.gd" id="1"]' in scene and
         '[node name="StillWaters" type="Node3D"]\nscript = ExtResource("1")' in scene,"world bootstrap entrypoint and source config")
    ready=main.split("func _ready() -> void:\n",1)[1].split("\nfunc ",1)[0]
    gate=re.search(r'(?m)^\tfor name in (\[[^\n]+\]):\n\t\tif not ResourceLoader\.exists\(VISUAL\+name\):\n'
                   r'\t\t\tpush_error\("Missing licensed world asset: "\+name\)\n\t\t\tget_tree\(\)\.quit\(2\)\n\t\t\treturn$',ready)
    _must(gate is not None and 'const VISUAL := "res://assets/visual/"' in main and
          tuple("assets/visual/"+name for name in json.loads(gate.group(1)))==tuple(VISUALS) and
          ready.index(gate.group())<ready.index("rock_scene = load")<ready.index("_create_environment()"),"exact five checked before world construction")
    terrain=(("soil_albedo","ground_diff.jpg"),("soil_normal","ground_normal.jpg"),("soil_roughness","ground_rough.jpg"))
    _must('rock_scene = load(VISUAL+"rock/rock.glb")' in ready and
          'var rock_scene: PackedScene' in main and
          'sky_material.set_shader_parameter("light_probe", load(VISUAL + "lighting.hdr"))' in main and
          all(f'terrain_material.set_shader_parameter("{label}", load(VISUAL+"{item}"))' in main for label,item in terrain),
          "exact world resource use sites")
    ignore=files[".gitignore"].decode().splitlines()
    _must("assets/visual/*" in ignore and "!assets/visual/.gitkeep" in ignore,"asset tree explicitly excluded")
    out=tuple((p,v[1]) for p,v in SOURCES.items())
    return StockProof(_GIT_SEAL,_topology_key(),out)


def prove_detached(refs,files):
    """Prove the three independently reviewed publications are not live authority."""
    _must(_exact_map(refs,SOURCE_GROUPS) and all(_exact(refs[k],v) for k,v in SOURCE_GROUPS.items()) and
          _exact_map(files,EVIDENCE),"detached ref and object set")
    states={}
    for k,h in EVIDENCE.items():
        b=files[k]
        _must(type(b) is bytes and len(b)<=50000 and sha(b)==h,"exact detached document "+k)
        states[k]=json.loads(b)
    s,b=states["school_shape_manifest"],states["school_shape_peer"]
    v,e=states["continue_source_version"],states["continue_receipt"]
    d,j=states["debland_staffing_manifest"],states["debland_staffing_peer"]
    r,h,i=states["road_manifest"],states["road_handoff"],states["road_peer"]
    _must(s["native_engine_started"] is False and b["native_authority"] is False and
          (v["base_commit"],v["base_tree"],v["main_scene"])==(C,TREE,SCENE) and v["native_proof_present"] is False and
          v["writer_or_live_scene_authority"] is False and e["native_approval"] is False and e["runtime_tested"] is False and
          d["actual_scene_and_school_held"] is True and d["native_engine_started"] is False and
          j["live"] is False and j["manifest"]==EVIDENCE["debland_staffing_manifest"] and
          (r["exact_stock_commit"],r["exact_stock_tree"],r["source_gate_rows_with_inherited_thresholds"])==(C,TREE,31) and
          r["engine_started"] is False and r["native_authority"] is False and h["native_activation"]=="HOLD" and
          h["native_runtime_authorized"] is False and i["actual_physics_or_device"] is False and
          i["candidate_manifest"]==EVIDENCE["road_manifest"],"exact authority and detached holds")
    return DetachedProof(_FROZEN_SOURCE,_evidence_key())


@dataclass(frozen=True,slots=True)
class AssetClaim:
    """Opaque rows asserted by a future separate seat owner, never opened here."""
    relative_path:str
    role:str
    observed_byte_count:int
    claimed_asset_sha256:str
    claimed_import_receipt_sha256:str


@dataclass(frozen=True,slots=True)
class SeatClaim:
    schema:str
    target:str
    entry_scene:str
    stock_commit:str
    stock_tree:str
    topology_sha256:str
    detached_refs_sha256:str
    world_composition_sha256:str
    observation_mode:str
    lane:str
    seat_owner:str
    witness:str
    witness_lane:str
    stage:str
    rows:tuple[AssetClaim,...]
    payload_sha256:str
    signature_scheme:str
    signature:bytes


def _seat_payload(s):
    """No signature verification, generated data, path read or execution."""
    return _record({
       "schema":s.schema,"target":s.target,"entry_scene":s.entry_scene,"stock_commit":s.stock_commit,
       "stock_tree":s.stock_tree,"topology_sha256":s.topology_sha256,"detached_refs_sha256":s.detached_refs_sha256,
       "world_composition_sha256":s.world_composition_sha256,"observation_mode":s.observation_mode,
       "lane":s.lane,"seat_owner":s.seat_owner,"witness":s.witness,"witness_lane":s.witness_lane,
       "stage":s.stage,"rows":[[a.relative_path,a.role,a.observed_byte_count,a.claimed_asset_sha256,a.claimed_import_receipt_sha256]
                                for a in s.rows],"signature_scheme":s.signature_scheme})


def _seat_reason(stock,bundle,s):
    if s is None:
        return "hold_no_separate_owner_seat_evidence"
    if not _complete(s,SeatClaim) or not _exact(s.schema,SEAT_SCHEMA):
        return "hold_wrong_seat_evidence_schema"
    if not all(_exact(x,b) for x,b in ((s.target,TARGET),(s.entry_scene,SCENE),(s.stock_commit,C),(s.stock_tree,TREE),
        (s.topology_sha256,stock.topology_digest),(s.detached_refs_sha256,bundle.evidence_digest),
        (s.observation_mode,"declared_world_asset_receipt_only"),(s.stage,"separate_owner_existing_world_build_stage"))):
        return "hold_wrong_world_target_or_topology"
    if not (_exact(s.lane,"J1") and _exact(s.witness_lane,"independent-seat-attestation") and
            _identity(s.seat_owner) and _identity(s.witness) and s.seat_owner!=s.witness):
        return "hold_wrong_or_nonseparate_seat_custody"
    if not _hex(s.world_composition_sha256) or s.world_composition_sha256 in (
        stock.topology_digest,bundle.evidence_digest,*(v[1] for v in SOURCES.values()),*EVIDENCE.values()):
        return "hold_missing_or_reused_composition_digest"
    if type(s.rows) is not tuple or len(s.rows)!=len(VISUALS):
        return "hold_partial_or_untyped_asset_receipts"
    seen=set();digests=set()
    for a in s.rows:
        if (not _complete(a,AssetClaim) or not _identity_scope_path(a.relative_path) or
            not _exact(a.role,VISUALS[a.relative_path]) or a.relative_path in seen or
            type(a.observed_byte_count) is not int or not 0<a.observed_byte_count<=2**32 or
            not _hex(a.claimed_asset_sha256) or not _hex(a.claimed_import_receipt_sha256) or
            a.claimed_asset_sha256 in digests or a.claimed_import_receipt_sha256 in digests or
            a.claimed_asset_sha256==a.claimed_import_receipt_sha256 or
            any(x in (*EVIDENCE.values(),*(v[1] for v in SOURCES.values()),stock.topology_digest,bundle.evidence_digest)
                for x in (a.claimed_asset_sha256,a.claimed_import_receipt_sha256))):
            return "hold_missing_aliased_or_synthetic_asset_proof"
        seen.add(a.relative_path);digests.update((a.claimed_asset_sha256,a.claimed_import_receipt_sha256))
    if tuple(a.relative_path for a in s.rows)!=tuple(VISUALS):
        return "hold_noncanonical_world_asset_receipt_order"
    if not (_exact(s.signature_scheme,"ed25519-detached") and type(s.signature) is bytes and len(s.signature)==64
        and any(s.signature) and _hex(s.payload_sha256) and sha(_seat_payload(s))==s.payload_sha256):
        return "hold_unbound_or_missing_attestation_input"
    # There is no trusted build-owner key or identity anchor in any of the
    # cited public cuts. A self-contained signature, schema, hash, file name
    # or JSON is not authentication; no branch in this packet grants native use.
    return "hold_no_pinned_separate_owner_attestation_trust_root"


def _identity_scope_path(p):
    return type(p) is str and p in VISUALS


def preflight(stock,bundle,seat=None):
    if (not _complete(stock,StockProof) or stock.identity is not _GIT_SEAL or
        not _exact(stock.topology_digest,_topology_key()) or type(stock.exact_digests) is not tuple or
        not all(type(row) is tuple and len(row)==2 and all(type(x) is str for x in row) for row in stock.exact_digests) or
        stock.exact_digests!=tuple((p,v[1]) for p,v in SOURCES.items()) or
        not _complete(bundle,DetachedProof) or bundle.identity is not _FROZEN_SOURCE or
        not _exact(bundle.evidence_digest,_evidence_key())):
        return {"schema":SCHEMA,"status":"hold_unproven_stock_or_detached_topology",
                "native_startup_ready":False,"runtime_or_asset_bytes_observed":False,"native_authority":None}
    return {"schema":SCHEMA,"status":_seat_reason(stock,bundle,seat),
            "world_target":TARGET,"stock_commit":C,"stock_tree":TREE,"entry_scene":SCENE,
            "stock_source_topology_consistent":True,"stock_source_topology_sha256":stock.topology_digest,
            "stock_source_sha256":dict(stock.exact_digests),"detached_evidence_sha256":bundle.evidence_digest,
            "detached_publications_only":dict(SOURCE_GROUPS),"required_stock_world_asset_paths":list(VISUALS),
            "required_assets_present_in_exact_public_stock_tree":0,"any_separate_owner_build_seat_contents":None,
            "verified_actual_asset_digests":None,"verified_importer_loads":None,"verified_seat_signature":None,
            "asset_and_startup_authority":None,"native_startup_ready":False,"native_authority":None,
            "runtime_or_asset_bytes_observed":False,"only_world_source_preflight_not_j4_ui":True}

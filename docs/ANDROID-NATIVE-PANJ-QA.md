# Native Panj unload/reload check (development QA, not phone certification)

**Scope.** Test the existing Godot 4.6.3 district, not a newly generated facade or a handset. Two independent clean examples do not prove the intermittent issue can never recur. The game target is Android; the native runtime observations below are Linux, and the alternate display is Mesa/X11. No resolution, geometry, client network rate, or collider was reduced.

| Native test | Observed |
|---|---|
| Frozen `80ef1df`, first 3 populated Solo/market/return cycles | All 24 gameplay assertions passed, but one unimplemented render-instance base at lower-homes instantiation and one unreleased DummyMesh RID at exit. **Fail.** |
| Same unmodified base, new profile | 3 cycles, 24/24. A later four-cycle run also returned all 12 genuine nearby facade pages and passed. |
| Separate `37d9b1f` village-campus control | 78/78 functional checks, but the initial native log independently reported the same error class at the shared facade instantiation. An unmodified repeat passed. This does not establish a common cause for every previously observed error or room interruption. |
| Historical `179fb80` two-file port, exact Android-source `c9ed20c`: native test A / B | 4 fresh returns (44/44), then 5 in an independent profile (55/55). In every session: genuine title→Solo, original four parked cars, original facade envelope and 12 local pages loaded, seller appeared; pause→title retired all 10 watched game objects. At the menu: 31 live nodes and 466 resources. Neither process logged a renderer error or leak. |
| Same package, physical-route change fixture | 16 cold switchovers, 8 loads/8 unloads, up to 13 local detail pages; every requested shell/fixture loaded. Region change was triggered, not walked, so these are not pedestrian timing results. |
| Same package, compact real graphical window (Mesa X11 GL) | Both map loaders selected the original asynchronous route; an in-flight page was directly seen, the authored page appeared and retired on exit. One driver VSync capability warning; no native allocation diagnostic. |
| Compact native diagnostic, separate from stock sessions | 100 cold in/out cycles per matched serial/concurrent profile, 200 original nodes and 4,177 native mesh inspections; both verbose controls were clean. Prior compact asynchronous run had a generic shutdown ObjectDB warning only. The miniature is not a reliable reproduction. |

**Change and provenance.** On the detached direct child `c9ed20c453017d7eccc70c890b2d42ca397a1031`, only the two original geometry loader scripts from [179fb80](https://github.com/Khayom1/orom-game/commit/179fb804a353e8a98eb2c733e44a02e592f559d1) change runtime. Existing source blobs before that change match the 80ef parent. Headless selects synchronous reads one staged page at a time; graphical devices still use the existing asynchronous load/retire logic. This is consistent with [Godot 4.6.3 dummy mesh storage](https://github.com/godotengine/godot/blob/4.6.3-stable/servers/rendering/dummy/storage/mesh_storage.h) using a [RID owner whose thread-safety option defaults to false](https://github.com/godotengine/godot/blob/4.6.3-stable/core/templates/rid_owner.h). It is not proof that any separate Android, ENet, or telephony failure has that cause.

Stock PCK SHA256 `feb6a760aad99c070cd64982427b11477840264940c82aa710fc6b96543479f6`, 106,914,400 bytes. All 591 Android selections and 1,260 actual native records retained. Against 80ef, exactly 1,256 records byte-identical; two compiled GDScripts, UID index and the embedded source stamp changed. 444 source-bound literal preload/extends references and 489 physical remap targets resolved.

**Developer replay.** From a fresh isolated data directory, use a correctly source-stamped Android pack. The script accepts `--repeats=4` or `5`, verifies two loaders really selected serial mode under `--expect-serial-pages`, and runs the unmodified stock buttons. Read the whole process log after exit, not just its GDScript result counter.

```sh
GODOT=/path/to/Godot_v4.6.3-stable_linux.x86_64
TEST=/path/to/c9ed-checkout/qa/android_sprint/repeat_panj_return.gd
XDG_DATA_HOME=$(mktemp -d) "$GODOT" --headless --fixed-fps 60 \
  --main-pack "$STOCK_ANDROID_PCK" --script "$TEST" -- \
  --android-safe-profile --expect-serial-pages --repeats=4 > native.log 2>&1
python tools/android/validate_native_lifetime_log.py native.log --cycles 4
```

Run the original `qa/geography_cold_stream.gd` from a nonshipping QA replay containing the complete, byte-identical stock assets and the external test scripts. The regular Android product excludes test scripts. Nothing above proves carrier Internet, two actual phones, or a Galaxy A35's frame rate or temperature.

# Exact-source delivery verification

`tools/inspect_delivery.py` performs read-only technical inspection.
`tools/assemble_delivery.py` uses the same checks before writing a new bundle.
Neither command downloads artifacts, declares a workflow successful, creates a
signing key, or uploads anything. The final workflow must have completed
successfully and its actual raw results must already have been reviewed.

## Inputs and invocation

Supply the complete 40-character commit, numeric Actions run, a Git object
database containing that commit and the original 0.4 commit, and one downloaded
CI directory. It contains the five original artifact ZIPs, their unchanged
extracted directories, provider-bound `*-receipt.json` files, raw
`workflow-job.log`, and `verified-run.json` identifying the exact successful run.
The artifact names are `orom-android-arm64`, `orom-build-evidence`,
`orom-android-evidence`, `orom-native-product-evidence`, and `orom-offline-soak`.
Both the Android job and the independent ordinary-day job must succeed at the
same source. A previous single-job run cannot stand in for this acceptance.

```bash
python tools/inspect_delivery.py \
  --ci /absolute/path/to/exact-ci-run \
  --repo /absolute/path/to/orom-game \
  --commit FULL_COMMIT_SHA \
  --run ACTIONS_RUN_ID \
  --apksig-jar /absolute/path/to/apksig-8.6.1.jar \
  --expected-certificate-sha256 EXPECTED_DEVELOPMENT_CERTIFICATE_SHA256 \
  --baseline-dir /absolute/path/to/baseline04-profile
```

The default apksig JAR is SHA-256 pinned. Obtain the expected certificate from a
previously independently verified development build; do not take a new signer
from the candidate and then call it continuity proof. Old receipts without a
`workflow_run` need `--artifact-index` with the matching provider artifact ID,
digest, run ID and head SHA. A source field added locally to an old receipt is
insufficient.

After inspection, use the same arguments with `tools/assemble_delivery.py` and
`--output /absolute/new/output-directory`. The output must not already exist or
be inside any input. `--check-only` is also available on the assembler; it cannot
be combined with `--output`. The inspector rejects every output form, including
`--output=...`.

## Mandatory technical proof

- ZIP CRC, member/path safety, provider SHA-256, byte counts and every extracted
  file must agree. Signing secrets and altered or additional extracted files
  cause refusal.
- The APK is checked by the validators from the **selected Git commit**, not a
  dirty worktree. ABI, embedded build information, source commit, notices,
  manifest report, package and version are checked. Notice count follows that
  commit's requirements; it is not a fixed historical number.
- Java `com.android.apksig.ApkVerifier` independently verifies the actual APK's
  v2/v3 signature and exact expected signer. No key is generated or bundled.
- Every recognized positive native/render gate in the exact committed workflow
  must have its own raw log and actual anchored success marker. A printed
  `grep` command is not a result. Required final gates include held poses,
  imported hand contacts, continuous swimming, held-object swimming, NPC
  swimming, phone mixer, spatial/context mixer, coast material comparison and
  NPC obstacle recovery. Their reports must contain passed individual checks.
  Missing reports, failed checks or changed-source reports cause refusal.
- Wrapper-driven cold-settings and actual normal-mode performance gates retain
  their real Python invocation and GDScript source identity. Three cold process
  reports/logs must agree; the partial and completed owner-style recordings
  must contain actual intervals, separately retained Settings time, normal
  sound/AI/autosave observations and the embedded CI source. Average/tail/stutter
  statistics are recomputed from raw intervals. Actual Android touch snapshots
  separately establish ON/OFF and30/60/120cap selection. A selected cap never
  substitutes for measured rendering or physical panel presentation timing.
- The complete ordinary-day artifact must contain all25 minute observations,
 1440real seconds, unchanged tracked source/engine, normal time/audio/saving
  modes, and same-process OS/socket samples spanning the day. The five-second
  observer permits at most15seconds of scheduling gap; missing or truncated
  observations fail. The actual last autosave must survive as the main file or
  its ordinary backup, match the reported SHA/length, and have a valid payload
  checksum. Headless Dummy playback does not establish rendered FPS or acoustic
  quality. A70-second prefix or an interrupted20-minute run cannot pass.
- Captured code hashes are compared with actual Git blob bytes. Ignored prepared
  asset hashes remain explicitly identified as CI-recorded asset provenance;
  they are not falsely called tracked source. Grip/swim views, coast images and
  referenced mixer WAVs must exist. Media hashes and PCM sample counts/RMS/peak
  are checked independently, allowing only the documented one-LSB PCM16
  conversion tolerance.
- Raw Godot errors, leaks, fatal signals and game ANRs fail validation. Android
  external-process messages may be attributed only when game PIDs are known;
  their original text remains in the proof. A runtime error that mentions
  `grep` or `re.search` is not exempted.
- The actual Android phone capture must match its image hash and dimensions.
  Native voice proof requires two independently restarted permitted capture
  cycles, positive native input buffers, at least ten new callee PCM packets per
  call, consistent per-call/total byte counts, and quiescent hangups/offline
  restart. Emulator PCM is not a claim about physical microphone acoustics.
- The gameplay MP4 must contain its original non-silent, unclipped engine mix,
  actual video frames and the new jump/wade/swim/tread/first-person/return route.
  The phone's actual JPEGs and silent MJPEG AVI remain separate media.

`--local-profile-dir` optionally adds an exact-final-source local profile with
its source proof. `--baseline-dir` accepts the preserved original
`200f89d7a3a46e84c674d93ce3d2e8aedd45a401` packet. All tracked baseline blobs,
HDR/import, engine, raw log and capture hashes are checked. Historical proof is
placed under `historical-0.4`; it cannot satisfy any new APK or gameplay gate.
Software-rendered measurements never become a Galaxy A35 FPS or thermal claim.

## Separate visual review

Technical inspection reports visual review as `pending` if no receipt exists.
It does not invent artistic approval or subjective listening. After opening
actual final artifact images, the reviewer may add `visual-inspection.json` to
the CI directory (outside the unchanged extracted ZIP directories):

```json
{
  "source_commit": "FULL_COMMIT_SHA",
  "run_id": 123,
  "reviews": [
    {
      "source_sha": "FULL_COMMIT_SHA",
      "artifact_relative_path": "orom-build-evidence/grip-after-phone-held.png",
      "file_sha256": "ACTUAL_IMAGE_SHA256",
      "reviewer": "root model visual inspection",
      "observed_notes": "Describe only what was actually visible.",
      "accepted_scope": "State which view or correction this image supports.",
      "limitations": "State what this still cannot establish."
    }
  ]
}
```

Every review is bound to its exact image bytes and source. This schema does not
certify audio quality; if subjective playback cannot be reviewed, that remains
an explicit limitation.

## Storage and outputs

The generated evidence ZIP contains QA/media/provenance, a fresh Tajik guide and
exact-commit source links. It excludes copied Git-backed code/documentation and
the separate source ZIP. Required license notices are extracted from the actual
APK with verified hashes. The exact `git archive` source ZIP is delivered
separately and marked `do_not_upload_to_library` because the repository is
already externally synchronized. The helper does not perform Library uploads.

`DELIVERY_MANIFEST.json`, `EVIDENCE_MANIFEST.json` and `SHA256SUMS.txt` describe the
written bytes. The output directory is published atomically after validation.
Tests run with `python -m unittest discover -s tests -p 'test_delivery.py'` and
are also included in the existing full Python discovery gate.

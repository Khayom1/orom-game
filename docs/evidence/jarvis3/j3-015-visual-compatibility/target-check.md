## Independent headless desktop check

Engine: Godot 4.6.3.stable.official.7d41c59c4 Linux x86_64, downloaded from the [official release](https://github.com/godotengine/godot-builds/releases/tag/4.6.3-stable) and compared with its [SHA-512 archive sums](https://github.com/godotengine/godot-builds/releases/download/4.6.3-stable/SHA512-SUMS.txt) and GitHub-published SHA-256 digest. The [Godot archive](https://godotengine.org/download/archive/4.6.3-stable/) returned an identical standalone Linux zip. Archive and executable digests are recorded in the receipt. No export templates or APK.

For each of the seven **independent** payload directories, set GODOT to the absolute path of the verified binary, PAYLOAD to the directory containing manifest.json, and PROBE to the absolute path of target_check.gd. From a shell:

```sh
set -eu
tmp=$(mktemp -d)
mkdir "$tmp/project"
export XDG_CACHE_HOME="$tmp/cache" XDG_CONFIG_HOME="$tmp/config" XDG_DATA_HOME="$tmp/data"
cp "$PAYLOAD"/* "$tmp/project/"
cp "$PROBE" "$tmp/project/target_check.gd"
printf '[application]\nconfig/name="target-check"\n[rendering]\nrenderer/rendering_method="gl_compatibility"\n[threading]\nworker_pool/max_threads=2\n' > "$tmp/project/project.godot"
"$GODOT" --headless --path "$tmp/project" --editor --import
"$GODOT" --headless --path "$tmp/project" --script res://target_check.gd
```

Require clean logs, zero exit codes, and TARGET_RECEIPT with no errors for the exact expected package and manifest digest. Each scene is loaded and instantiated without mounting the game. Counts are for source meshes, not every repeated scene instance. Checks cover glTF positions, normals, colors, bounds, surfaces/triangles, material opacity, vegetation weight endpoints, ground sample roughness, lighting and rigid-part inventory. The independent semantic controls mutate copies only; material and scene edits are rehashed so the intended failures cannot be masked by an integrity mismatch.

This checks **isolated resource compatibility**, not visible Godot pixels, actual wind, animation cycles, integrated gameplay, device performance, or a release.

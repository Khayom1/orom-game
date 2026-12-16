"""Check code-to-PNG identity, seam discontinuities and fixed-block budgets offline."""
from pathlib import Path
import hashlib
import json
import tempfile
from PIL import Image
import numpy as np
import surfaces

BASE = Path(__file__).resolve().parents[5]
REL = Path("assets/rural/reference_pack_lr053/lr074")
SETS = {"orchard_loam", "cracked_clay", "bar_gravel", "split_stone",
        "canal_mud", "straw_verge", "cart_path", "ripple_sand"}


def require(ok, msg):
    if not ok:
        raise ValueError(msg)


def ratio(data, axis):
    # Sample centers lie half a texel either side of a repeat boundary.
    # Matching first/last columns exactly would duplicate one sample.
    rows = np.moveaxis(data.astype(np.float64), axis, 0)
    cross = np.abs(rows[0] - rows[-1]).mean()
    inside = np.abs(np.diff(rows, axis=0)).mean()
    require(inside > .25, "flat map")
    require(cross <= 1.5*inside, "edge discontinuity")
    return float(cross/inside)


def unit_normals(a):
    u = a.astype(float)/127.5-1
    error = float(np.max(np.abs(np.linalg.norm(u, axis=-1) - 1)))
    require(np.all(u[..., 2] > 0) and error <= .007, "bad tangent normal")
    return error


def check():
    folder = BASE/REL
    info = json.loads((folder/"inventory.json").read_text())
    require(info["base"] == "bdf0be4a95eb6a95c1fbb5e8e80c29f03cfdd58c", "unexpected base")
    require(info["pixels"] == [256, 256], "map dimensions")
    require(len(info["materials"]) == 8 and {v["id"] for v in info["materials"]} == SETS, "set inventory")
    actual = {p.name for p in folder.iterdir()}
    expected = {"inventory.json"}
    gradients = []
    errors = []
    total = 0
    hashes = set()
    for item in info["materials"]:
        cost = 0
        name = item["id"]
        ratios = []
        require(set(item["maps"]) == {"albedo", "normal", "roughness"}, "missing map")
        for k, ref in item["maps"].items():
            filename = f"{name}_{k}.png"
            require(ref["file"] == filename, "misnamed map")
            expected.add(filename)
            path = folder/filename
            require(not path.is_symlink() and path.is_file(), "expected local file")
            data = path.read_bytes()
            digest = hashlib.sha256(data).hexdigest()
            require(len(data) == ref["bytes"] and digest == ref["sha256"], "hash or size mismatch")
            require(digest not in hashes, "duplicate map")
            hashes.add(digest)
            cost += len(data)
            with Image.open(path) as image:
                require(image.format == "PNG" and image.size == (256, 256), "PNG size")
                require(image.mode == ("L" if k == "roughness" else "RGB"), "channel mismatch")
                require(not {"transparency", "icc_profile", "gamma"}.intersection(image.info), "extra metadata")
                pix = np.array(image)
            if k == "normal":
                errors.append(unit_normals(pix))
            elif k == "roughness":
                require(pix.min() >= 32 and pix.max() <= 250 and pix.std() > 5, "roughness")
            else:
                require(pix.mean(axis=2).std() > 5, "albedo contrast")
            ratios.extend(ratio(pix, axis) for axis in (0, 1))
        require(cost == item["png_bytes"] and cost <= 320*1024, "set PNG budget")
        gradients.extend(ratios)
        total += cost
        print(f"{name:16} {cost:>7,} B  max boundary/interior {max(ratios):.4f}")
    require(expected == actual and len(hashes) == 24, "unexpected files or duplicate hashes")
    require(total == info["total_png_bytes"] and total <= 2*1024**2, "all PNG budget")
    # Full 256..1 chain, independent 4x4 minimum per level, no container or driver padding.
    blocks = sum(((s+3)//4)**2 for s in [256,128,64,32,16,8,4,2,1])
    require(info["estimated_block_bytes_full_mips_per_set"] == {
        "ETC2 RGB8 + EAC RG11 + EAC R11": blocks*(8+16+8),
        "ETC2 RGB8 only (flat normal, scalar roughness)": blocks*8}, "mip budget")
    print(f"24 PNGs: {total:,} bytes; 48 boundary ratios: {min(gradients):.4f}..{max(gradients):.4f};"
          f" max normal length error: {max(errors):.6f}")
    print(f"Model only: 8 x full triplet = {8*blocks*32:,} B, albedo only = {8*blocks*8:,} B")
    # Negative controls use disposable arrays, not the committed maps.
    test = np.indices((256,256)).sum(0) % 13 + 104
    test[:, 0] = 255
    for func, args, reason in [(ratio, (test, 1), "edge discontinuity"),
                               (ratio, (np.zeros_like(test), 0), "flat map"),
                               (unit_normals, (np.zeros((2,2,3)),), "bad tangent normal")]:
        try:
            func(*args)
        except ValueError as exc:
            require(str(exc) == reason, "unexpected rejection")
        else:
            raise AssertionError("corrupted input accepted: "+reason)
    with tempfile.TemporaryDirectory() as tmp:
        surfaces.build(Path(tmp))
        for f in expected:
            require((Path(tmp)/REL/f).read_bytes() == (folder/f).read_bytes(), "rebuild mismatch: "+f)
    print("PASS: 3 negative controls rejected; all 24 PNGs and inventory rebuilt byte-for-byte.")


if __name__ == "__main__":
    check()

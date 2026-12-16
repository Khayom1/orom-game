"""Offline integrity and optional local Chromium tests. No network requests."""
import argparse
import hashlib
import json
from pathlib import Path
from PIL import Image

ROOT = Path(__file__).resolve().parent
MEDIA = ROOT/"media"


def require(value, name):
    if not value:
        raise ValueError(name)


def inspect():
    report = json.loads((MEDIA/"data.js").read_text().removeprefix("const STUDY = ").removesuffix(";\n"))
    require(report["pins"] == json.loads((ROOT/"sources.json").read_text()), "commit pins")
    require(len(report["files"])==192 and len(report["items"])==83 and len(report["terrain"])==8, "sources")
    require(set(report["proof_hashes"])=={p.name for p in MEDIA.glob("*.webp")}, "media list")
    for file, expected in report["proof_hashes"].items():
        require(hashlib.sha256((MEDIA/file).read_bytes()).hexdigest() == expected, "media digest")
        with Image.open(MEDIA/file) as image:
            image.load()
            require(image.size == {"tiles.webp":(1024,384), "pairs.webp":(1728,3486)}.get(file, (960,560)), file)
    shots = report["shots"]
    require(len({s["file"] for s in shots}) == 32 and
            set(report["proof_hashes"]) == {"pairs.webp","tiles.webp"} | {s["file"] for s in shots}, "shots")
    keys = {(s["study"], s["angle"], s["state"], s["tier"]) for s in shots}
    require(len(keys) == 32 and len({k[:3] for k in keys}) == 16, "matched pairs")
    for s in shots:
        ids = [row[0] for row in s["instances"]]
        def tally(names, field):
            return sum(report["items"][i][s["tier"]][field] for i in names)
        require(tally(ids,"triangles")==s["triangles"] and tally(set(ids),"bytes")==s["unique_glb_bytes"]
                and tally(set(ids),"embedded_bytes")==s["embedded_bytes"], "instance totals")
    require(all(len(v["overlap"]) == 6 and min(v["overlap"])==v["minimum"] and v["minimum"]>.7 for v in report["items"].values()),
            "silhouette guard")
    print("PASS: 32 views, two sprite sheets, 192 pins, 83 six-view mask sets, exact instance totals.")


def smoke(chromium, capture):
    from playwright.sync_api import sync_playwright
    with sync_playwright() as web:
        browser = web.chromium.launch(executable_path=chromium, headless=True)
        for width in (360, 1280):
            ctx = browser.new_context(viewport={"width":width, "height":900}, offline=True)
            page = ctx.new_page()
            errors = []
            page.on("pageerror", lambda exc: errors.append(str(exc)))
            page.on("request", lambda req: None if req.url.startswith("file:") else errors.append(req.url))
            page.on("console", lambda msg: errors.append(msg.text) if msg.type=="error" else None)
            page.goto((ROOT/"index.html").as_uri())
            page.set_default_timeout(3500)
            if capture:
                page.screenshot(path=str(capture/f"study-{width}.png"), full_page=True)
            def fits():
                require(page.evaluate("document.body.scrollWidth <= innerWidth"), "horizontal overflow")
            def sprite(selector, filename):
                active = page.locator(selector).first
                box = active.bounding_box()
                require(box["width"] > 0 and box["height"] > 0, "empty sprite frame")
                # CSS backgrounds start only once the hidden tab is displayed.
                url = active.evaluate("(x)=>getComputedStyle(x).backgroundImage")
                require(filename in url, "missing sprite")
                page.evaluate("""async src => {
                  const image = new Image();
                  image.src = src;
                  await image.decode();
                  await new Promise(frame => requestAnimationFrame(()=>requestAnimationFrame(frame)));
                }""", "media/"+filename)
            def press(selector, i=0):
                page.locator(selector).nth(i).click()
            seen=set()
            for i in range(3):
                press("#sites button", i)
                for j in range(page.locator("#states button").count()):
                    press("#states button", j)
                    for k in range(2):
                        press("#angle button", k)
                        page.evaluate("Promise.all([...document.images].map(i=>i.decode()))")
                        seen.update(page.eval_on_selector_all("#compare img", "a=>a.map(i=>i.getAttribute('src'))"))
                        fits()
            require(len(seen)==32, "view controls")
            press('[data-tab="models"]')
            fits()
            sprite(".models", "pairs.webp")
            require(page.locator("#cards article").count()==83, "index count")
            page.locator("#query").fill("apricot")
            page.locator("#group").select_option("72")
            require(page.locator("#cards article").count()==4, "group and query")
            page.locator("#query").fill("zzz")
            require(page.locator("#cards article").count()==0, "empty state")
            page.locator("#query").fill("")
            page.locator("#group").select_option("")
            page.locator("#order").select_option("overlap")
            require(page.locator("#cards article h3").first.inner_text()=="Honeysuckle", "sort")
            press("#cards summary")
            fits()
            if capture:
                page.screenshot(path=str(capture/f"pairs-{width}.png"))
            press('[data-tab="tiles"]')
            sprite(".tile", "tiles.webp")
            require(page.locator(".tile").count()==24, "all three channels")
            fits()
            if capture:
                page.screenshot(path=str(capture/f"tiles-{width}.png"))
            require(not errors, str(errors))
            print(f"PASS offline Chromium {browser.version}, {width} px: {len(seen)} scenes, catalog, search, groups, sort, maps.")
            ctx.close()
        browser.close()


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--chromium", help="browser executable for optional Playwright smoke")
    parser.add_argument("--capture", type=Path, help="existing temporary folder for screenshots")
    args = parser.parse_args()
    inspect()
    if args.chromium:
        smoke(args.chromium, args.capture)

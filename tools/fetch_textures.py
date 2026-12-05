#!/usr/bin/env python3
"""Fetch the CC0 PBR texture sets used by the game from ambientCG and re-encode them.

Every set lands in assets/textures/<name>/{color,normal,rough}.jpg. The game looks sets up
by <name> (see scripts/world/build.gd), so to swap a look, change the mapping below (or
just replace the three files) and run tools/import.sh.

All ambientCG assets are CC0 1.0 (https://ambientcg.com/). Usage:
    python3 tools/fetch_textures.py [--cache DIR]
"""
import io, os, sys, urllib.request, zipfile
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OUT = os.path.join(ROOT, "assets", "textures")

# name -> (ambientCG asset id, output size)
SETS = {
    "wood_floor": ("WoodFloor043", 1024), "plaster": ("PaintedPlaster017", 1024),
    "siding": ("WoodSiding009", 1024), "barn_wood": ("WoodSiding005", 1024),
    "planks": ("Planks037A", 1024), "grass": ("Grass004", 1024), "yard": ("Ground037", 1024),
    "gravel": ("Gravel041", 1024), "dirt": ("Ground048", 1024),
    "leaves": ("ScatteredLeaves009", 1024), "metal_roof": ("CorrugatedSteel009", 1024),
    "concrete": ("Concrete031", 1024), "brick": ("Bricks097", 1024),
    "stone": ("Bricks075A", 1024), "fabric": ("Fabric061", 512), "tiles": ("Tiles107", 512),
    "linoleum": ("Tiles074", 1024), "bark": ("Bark014", 1024),
    "shingles": ("RoofingTiles013A", 1024), "wood": ("Wood066", 1024),
    "wood_dark": ("Wood051", 512), "rust": ("Rust009", 512),
    "painted_metal": ("Metal041B", 1024), "carpet": ("Carpet012", 512),
    "hay": ("ThatchedRoof001A", 1024), "asphalt": ("Asphalt031", 1024),
    "leather": ("Leather037", 512), "metal": ("Metal032", 512),
}
MAPS = {"Color": ("color.jpg", 88), "NormalGL": ("normal.jpg", 90), "Roughness": ("rough.jpg", 85)}


def fetch(asset_id, cache):
    """Return {map_name: bytes} for one asset, from the cache dir or the network."""
    out = {}
    if cache:
        d = os.path.join(cache, asset_id)
        if os.path.isdir(d):
            for m in MAPS:
                p = os.path.join(d, m + ".jpg")
                if os.path.exists(p):
                    out[m] = open(p, "rb").read()
            if len(out) == len(MAPS):
                return out
    url = f"https://ambientcg.com/get?file={asset_id}_1K-JPG.zip"
    req = urllib.request.Request(url, headers={"User-Agent": "texture-fetch-script"})
    data = urllib.request.urlopen(req, timeout=180).read()
    z = zipfile.ZipFile(io.BytesIO(data))
    for n in z.namelist():
        for m in MAPS:
            if n.endswith(f"_{m}.jpg"):
                out[m] = z.read(n)
    return out


def main():
    cache = None
    if "--cache" in sys.argv:
        cache = sys.argv[sys.argv.index("--cache") + 1]
    total = 0
    for name, (asset_id, size) in SETS.items():
        maps = fetch(asset_id, cache)
        d = os.path.join(OUT, name)
        os.makedirs(d, exist_ok=True)
        for m, (fn, q) in MAPS.items():
            if m not in maps:
                print(f"  ! {name}: missing {m}")
                continue
            im = Image.open(io.BytesIO(maps[m]))
            im = im.convert("L" if m == "Roughness" else "RGB")
            if im.size[0] != size:
                im = im.resize((size, size), Image.LANCZOS)
            p = os.path.join(d, fn)
            im.save(p, "JPEG", quality=q, optimize=True)
            total += os.path.getsize(p)
        print(f"{name:14s} <- {asset_id}")
    print(f"total {total / 1e6:.1f} MB")


if __name__ == "__main__":
    main()

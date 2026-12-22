"""python3 design/site/art.py: makes the website's small versions of the app's art, icon and font. Needs Pillow, fonttools and brotli."""
import subprocess
import sys
from pathlib import Path
from PIL import Image

root = Path(__file__).resolve().parents[2]
app, docs = root / "ios/Matchhead", root / "docs"
out = docs / "art"
out.mkdir(exist_ok=True)
for old in out.glob("*.webp"):
    old.unlink()
for png in sorted((app / "Assets.xcassets/Theme").glob("*/*.png")):
    Image.open(png).save(out / f"{png.stem}.webp", quality=70 if png.stem == "paper" else 88, method=6)
Image.open(app / "Assets.xcassets/AppIcon.appiconset/icon.png").convert("RGB").resize((96, 96), Image.LANCZOS).save(docs / "mark.webp", quality=90, method=6)
Image.open(app / "Assets.xcassets/AppIcon.appiconset/icon.png").convert("RGB").resize((64, 64), Image.LANCZOS).save(docs / "favicon.png", optimize=True)

# Only the weights, roundness and characters the pages use.
[font] = (app / "Resources").rglob("*.ttf")
small = docs / "allo.ttf"
subprocess.run([sys.executable, "-m", "fontTools.varLib.instancer", str(font), "wght=460:700", "opsz=14:32", "ROND=50:100", "-q", "-o", str(small)], check=True)
subprocess.run([sys.executable, "-m", "fontTools.subset", str(small), "--unicodes=U+20-7E,U+A0-FF,U+2010-2027,U+20AC,U+2190-2193,U+2212",
                "--layout-features=kern,liga,calt,tnum,ccmp,locl,mark", "--flavor=woff2", f"--output-file={docs / 'allo.woff2'}"], check=True)
small.unlink()

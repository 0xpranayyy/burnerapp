"""python3 design/site/art.py — copies the themes' moving parts into docs/art as small web pictures. Needs Pillow."""
from pathlib import Path
from PIL import Image

root = Path(__file__).resolve().parents[2]
out = root / "docs/art"
out.mkdir(exist_ok=True)
for old in out.glob("*.webp"):
    old.unlink()
for png in sorted((root / "ios/Matchhead/Assets.xcassets/Theme").glob("*/*.png")):
    Image.open(png).save(out / f"{png.stem}.webp", quality=70 if png.stem == "paper" else 88, method=6)

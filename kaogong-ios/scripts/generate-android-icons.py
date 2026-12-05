#!/usr/bin/env python3
"""Generate Android launcher icons and splash screens for the 100-day sprint app.

The launcher icon PNGs are binary, so they are not stored in the repo (the
GitHub connector cannot push binary files). Instead, every build generates
them from the master icon hosted in the project's public Supabase bucket.

Source icon: teal (#0D9488) background with a white ring + check mark
(青底圆环对勾，v12 icon), 1024x1024 PNG.
Outputs (under android/app/src/main/res/):
  - mipmap-{mdpi,hdpi,xhdpi,xxhdpi,xxxhdpi}/ic_launcher.png
  - mipmap-{...}/ic_launcher_round.png  (circular mask)
  - mipmap-{...}/ic_launcher_foreground.png  (adaptive-icon foreground)
  - drawable[-land|-port]-{...}/splash.png + drawable/splash.png
    (teal background with the mark centred)
Also sets res/values/ic_launcher_background.xml to the icon teal.

Usage: python3 scripts/generate-android-icons.py
Run from the kaogong-ios directory (or pass --android-dir).
Exits non-zero if the source icon cannot be downloaded.
"""

import argparse
import sys
import urllib.request
from io import BytesIO

ICON_URL = (
    "https://gnvvqutyssoornkscpiu.supabase.co"
    "/storage/v1/object/public/kaogong-img/kaogong100-icon-180.png"
)
ICON_TEAL = (13, 148, 136)  # #0D9488 (teal, v12 icon: white ring + check on teal)

DENSITIES = {"mdpi": 48, "hdpi": 72, "xhdpi": 96, "xxhdpi": 144, "xxxhdpi": 192}
FG_SIZES = {"mdpi": 108, "hdpi": 162, "xhdpi": 216, "xxhdpi": 324, "xxxhdpi": 432}
SPLASH_LAND = {
    "mdpi": (480, 320),
    "hdpi": (800, 480),
    "xhdpi": (1280, 720),
    "xxhdpi": (1600, 960),
    "xxxhdpi": (1920, 1280),
}
SPLASH_PORT = {
    "mdpi": (320, 480),
    "hdpi": (480, 800),
    "xhdpi": (720, 1280),
    "xxhdpi": (960, 1600),
    "xxxhdpi": (1280, 1920),
}


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--android-dir", default="android")
    ap.add_argument("--icon-url", default=ICON_URL)
    args = ap.parse_args()

    try:
        from PIL import Image, ImageDraw
    except ImportError:
        print("Pillow is required: pip install pillow", file=sys.stderr)
        return 1

    print("downloading source icon:", args.icon_url)
    try:
        with urllib.request.urlopen(args.icon_url, timeout=60) as r:
            data = r.read()
    except Exception as e:  # noqa: BLE001 - report and fail the build loudly
        print("failed to download source icon:", e, file=sys.stderr)
        return 1
    try:
        src = Image.open(BytesIO(data)).convert("RGB")
    except Exception as e:  # noqa: BLE001
        print("downloaded file is not a valid image:", e, file=sys.stderr)
        return 1
    print("source icon size:", src.size)

    from pathlib import Path

    res = Path(args.android_dir) / "app" / "src" / "main" / "res"
    if not (res / "values").is_dir():
        print("android res directory not found:", res, file=sys.stderr)
        return 1

    # Launcher icons (standard, round, adaptive foreground).
    for d, px in DENSITIES.items():
        mipmap = res / f"mipmap-{d}"
        mipmap.mkdir(parents=True, exist_ok=True)
        src.resize((px, px), Image.LANCZOS).save(mipmap / "ic_launcher.png")
        im = src.resize((px, px), Image.LANCZOS).convert("RGBA")
        mask = Image.new("L", (px, px), 0)
        ImageDraw.Draw(mask).ellipse((0, 0, px, px), fill=255)
        im.putalpha(mask)
        im.save(mipmap / "ic_launcher_round.png")
        src.resize((FG_SIZES[d], FG_SIZES[d]), Image.LANCZOS).save(
            mipmap / "ic_launcher_foreground.png"
        )

    # Splash screens: teal background, mark centred (the icon's own teal
    # matches the background, so only the white mark shows).
    def splash(size):
        w, h = size
        img = Image.new("RGB", (w, h), ICON_TEAL)
        side = int(min(w, h) * 0.42)
        img.paste(src.resize((side, side), Image.LANCZOS), ((w - side) // 2, (h - side) // 2))
        return img

    for d, size in SPLASH_LAND.items():
        out = res / f"drawable-land-{d}"
        out.mkdir(parents=True, exist_ok=True)
        splash(size).save(out / "splash.png")
    for d, size in SPLASH_PORT.items():
        out = res / f"drawable-port-{d}"
        out.mkdir(parents=True, exist_ok=True)
        splash(size).save(out / "splash.png")
    splash((480, 320)).save(res / "drawable" / "splash.png")

    # Adaptive-icon background must match the icon teal.
    bg = res / "values" / "ic_launcher_background.xml"
    bg.write_text(
        '<?xml version="1.0" encoding="utf-8"?>\n'
        "<resources>\n"
        '    <color name="ic_launcher_background">#0D9488</color>\n'
        "</resources>\n",
        encoding="utf-8",
    )
    print("icons and splash screens generated")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

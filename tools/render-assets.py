#!/usr/bin/env python3
"""Regenerate the original monochrome assets (Inkscape/Pillow needed only for PNG)."""
from pathlib import Path
import shutil
import subprocess

root = Path(__file__).resolve().parents[1] / "assets"
palette = root / "palette" / "BELIAL.colors"
groups = {
    "View": (18, 24), "Window": (20, 27), "Button": (32, 42),
    "Selection": (215, 187), "Tooltip": (29, 37),
    "Complementary": (22, 32), "Header": (22, 29),
}
gray = lambda n: ",".join([str(n)] * 3)
lines = ["[General]", "Name=BELIAL", "ColorScheme=BELIAL", "",
         "[KDE]", "contrast=4", "",
         "[WM]", "activeBackground=19,19,19", "activeForeground=238,238,238",
         "inactiveBackground=25,25,25", "inactiveForeground=167,167,167",
         "activeBlend=30,30,30", "inactiveBlend=32,32,32", ""]
for key, (base, alt) in groups.items():
    fgs = (19, 51, 35, 40, 35, 52, 35, 55) if key == "Selection" else (238, 164, 220, 184, 232, 199, 222, 214)
    values = {"BackgroundNormal": base, "BackgroundAlternate": alt, "DecorationFocus": 168, "DecorationHover": 139}
    values.update(zip(("ForegroundNormal", "ForegroundInactive", "ForegroundActive",
                       "ForegroundLink", "ForegroundVisited", "ForegroundNegative",
                       "ForegroundNeutral", "ForegroundPositive"), fgs))
    lines += [f"[Colors:{key}]"] + [f"{k}={gray(v)}" for k, v in values.items()] + [""]
palette.write_text("\n".join(lines))
(root / "theme" / "colors").write_bytes(palette.read_bytes())

ansi = (26,165,221,200,142,181,190,224,104,198,240,221,174,205,210,255)
lines = ["[General]", "Description=BELIAL", "Opacity=@OPACITY@", "Blur=@BLUR@", "",
         "[Background]", "Color=11,11,11", "", "[Foreground]", "Color=238,238,238", "",
         "[BackgroundIntense]", "Color=21,21,21", "", "[ForegroundIntense]", "Color=255,255,255", ""]
for i, n in enumerate(ansi):
    lines += [f"[Color{i%8}{'Intense' if i >= 8 else ''}]", f"Color={gray(n)}", ""]
(root / "konsole" / "BELIAL.colorscheme").write_text("\n".join(lines))

slices = {
    "topleft": "M0 10 Q0 0 10 0 V10Z",
    "top": "M10 0 H22 V10 H10Z",
    "topright": "M22 0 Q32 0 32 10 H22Z",
    "left": "M0 10 H10 V22 H0Z",
    "center": "M10 10 H22 V22 H10Z",
    "right": "M22 10 H32 V22 H22Z",
    "bottomleft": "M0 22 H10 V32 Q0 32 0 22Z",
    "bottom": "M10 22 H22 V32 H10Z",
    "bottomright": "M22 22 H32 Q32 32 22 32Z",
}
# Independent prefixes select normal frame or opaque blur-mask geometry.
for directory, opacity in {"": 0.62, "translucent": 0.62, "opaque": 1, "solid": 1}.items():
    target = root / "theme" / directory / "widgets" / "panel-background.svg"
    target.parent.mkdir(parents=True, exist_ok=True)
    elements = [f'<path id="{name}" d="{d}" fill="#151515" fill-opacity="{opacity}"/>' for name, d in slices.items()]
    elements += [f'<path id="mask-{name}" d="{d}" fill="#ffffff"/>' for name, d in slices.items()]
    elements += [
        f'<rect id="hint-{side}-margin" x="35" y="{i*11}" width="9" height="{4 if side in ("top", "bottom") else 9}" fill="#ff00ff"/>'
        for i, side in enumerate(("top", "bottom", "left", "right"))
    ]
    # A one-pixel highlight along the inside of the top and bottom edges.
    for i, element in enumerate(elements[:9]):
        name = list(slices)[i]
        highlights = {
            "topleft": "M0.7 10 Q0.7 0.7 10 0.7", "top": "M10 0.7H22", "topright": "M22 0.7Q31.3 0.7 31.3 10",
            "left": "M0.7 10V22", "right": "M31.3 10V22",
            "bottomleft": "M0.7 22Q0.7 31.3 10 31.3", "bottom": "M10 31.3H22", "bottomright": "M22 31.3Q31.3 31.3 31.3 22",
        }
        if name in highlights:
            elements[i] = (f'<g id="{name}">' + element.replace(f' id="{name}"', '') +
                           f'<path d="{highlights[name]}" fill="none" stroke="#c8c8c8" stroke-opacity=".23" stroke-width="1"/></g>')
    target.write_text('<svg xmlns="http://www.w3.org/2000/svg" width="48" height="48" viewBox="0 0 48 48">\n' +
                      "\n".join(elements) + "\n</svg>\n")

inkscape = shutil.which("inkscape")
if not inkscape:
    raise SystemExit("Install Inkscape to render the wallpaper PNG")
wall = root / "wallpaper"
subprocess.run([inkscape, str(wall / "night-concrete.svg"), "--export-type=png",
                "--export-background=#0b0b0b", "--export-background-opacity=1",
                "--export-filename=" + str(wall / "1920x1080.png")], check=True)

# Preserve neutral shades without shipping an RGBA wallpaper.
from PIL import Image
png = wall / "1920x1080.png"
with Image.open(png) as render:
    grayscale = render.convert("L").quantize(colors=80, dither=Image.Dither.NONE)
grayscale.save(png, optimize=True)

"""Render the sakura play logo (outputs/logo/sakura-play-icon.svg) to PNG/ICO.

Usage: python make_icons.py <flutter_application_1 dir>
"""
import math
import sys
from pathlib import Path

from PIL import Image, ImageDraw

RED = (0xC8, 0x10, 0x2E, 255)
PETAL = (0xFF, 0xE3, 0xEC, 255)
WHITE = (255, 255, 255, 255)
BIG = 4096  # supersampled canvas


def bezier(p0, p1, p2, p3, n=48):
    for i in range(1, n + 1):
        t = i / n
        a, b, c, d = (1 - t) ** 3, 3 * (1 - t) ** 2 * t, 3 * (1 - t) * t * t, t ** 3
        yield (a * p0[0] + b * p1[0] + c * p2[0] + d * p3[0],
               a * p0[1] + b * p1[1] + c * p2[1] + d * p3[1])


def petal_points():
    pts = [(0, -7)]
    pts += bezier((0, -7), (-15, -13), (-19, -34), (-8, -45))
    pts += [(0, -38), (8, -45)]
    pts += bezier((8, -45), (19, -34), (15, -13), (0, -7))
    return pts


def render(variant):
    """variant: rounded (rx 22), square (full bleed, opaque), mac (rounded, 10% margin)."""
    img = Image.new("RGBA", (BIG, BIG), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    margin = 0.1 if variant == "mac" else 0.0
    unit = BIG * (1 - 2 * margin) / 100  # px per SVG unit
    off = BIG * margin

    def p(x, y):
        return (off + x * unit, off + y * unit)

    if variant == "square":
        d.rectangle([0, 0, BIG, BIG], fill=RED)
    else:
        d.rounded_rectangle([p(0, 0), p(100, 100)], radius=22 * unit, fill=RED)

    k = 0.78  # translate(50 50) scale(0.78) translate(-50 -50)

    def q(x, y):
        return p(50 + (x - 50) * k, 50 + (y - 50) * k)

    for angle in (0, 72, 144, 216, 288):
        r = math.radians(angle)
        pts = []
        for x, y in petal_points():
            rx, ry = x * math.cos(r) - y * math.sin(r), x * math.sin(r) + y * math.cos(r)
            pts.append(q(50 + rx, 50 + ry))
        d.polygon(pts, fill=PETAL)
    cx, cy = q(50, 50)
    rr = 15 * k * unit
    d.ellipse([cx - rr, cy - rr, cx + rr, cy + rr], fill=RED)
    tri = [q(45, 41.5), q(59.5, 50), q(45, 58.5)]
    d.polygon(tri, fill=WHITE)
    w = 3 * k * unit
    d.line(tri + [tri[0]], fill=WHITE, width=round(w), joint="curve")
    for x, y in tri:
        d.ellipse([x - w / 2, y - w / 2, x + w / 2, y + w / 2], fill=WHITE)
    return img


def main(app):
    app = Path(app)
    art = {v: render(v) for v in ("rounded", "square", "mac")}

    def save(variant, size, path, opaque=False):
        im = art[variant].resize((size, size), Image.LANCZOS)
        if opaque:
            im = im.convert("RGB")
        path.parent.mkdir(parents=True, exist_ok=True)
        im.save(path, optimize=True)
        print(f"{path.relative_to(app)} {size}")

    web = app / "web"
    save("rounded", 32, web / "favicon.png")
    save("rounded", 192, web / "icons/Icon-192.png")
    save("rounded", 512, web / "icons/Icon-512.png")
    save("square", 192, web / "icons/Icon-maskable-192.png", opaque=True)
    save("square", 512, web / "icons/Icon-maskable-512.png", opaque=True)

    res = app / "android/app/src/main/res"
    for folder, size in {"mdpi": 48, "hdpi": 72, "xhdpi": 96, "xxhdpi": 144, "xxxhdpi": 192}.items():
        save("rounded", size, res / f"mipmap-{folder}/ic_launcher.png")

    ios = app / "ios/Runner/Assets.xcassets/AppIcon.appiconset"
    for name in sorted(p.name for p in ios.glob("Icon-App-*.png")):
        base, scale = name[len("Icon-App-"):-len(".png")].split("@")
        size = round(float(base.split("x")[0]) * int(scale.rstrip("x")))
        save("square", size, ios / name, opaque=True)  # iOS rounds corners itself; no alpha

    mac = app / "macos/Runner/Assets.xcassets/AppIcon.appiconset"
    for size in (16, 32, 64, 128, 256, 512, 1024):
        save("mac", size, mac / f"app_icon_{size}.png")

    ico = app / "windows/runner/resources/app_icon.ico"
    art["rounded"].resize((256, 256), Image.LANCZOS).save(
        ico, sizes=[(16, 16), (24, 24), (32, 32), (48, 48), (64, 64), (128, 128), (256, 256)])
    print(f"{ico.relative_to(app)} ico")


if __name__ == "__main__":
    main(sys.argv[1])

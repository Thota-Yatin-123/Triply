#!/usr/bin/env python3
"""Generates every Triply brand raster/vector asset from one geometry.

Run from the Flutter project root (the folder that contains pubspec.yaml):

    python3 -m pip install pillow
    python3 tool/brand/generate_brand_assets.py

The geometry below is mirrored by `lib/core/common/triply_logo.dart`
(100-unit grid). If you change one, change the other.

Outputs
  assets/branding/triply_logo.svg              mark on the launcher tile colour
  assets/branding/triply_logo_mark.svg         mark only, transparent
  assets/branding/triply_icon.png              1024 full-bleed legacy master
  assets/branding/triply_icon_foreground.png   1024 adaptive foreground
  assets/branding/triply_icon_monochrome.png   1024 themed-icon layer
  android/app/src/main/res/drawable-*/ic_launcher_foreground.png
  android/app/src/main/res/drawable-*/ic_launcher_monochrome.png
  android/app/src/main/res/mipmap-*/ic_launcher.png
  android/app/src/main/res/drawable-*/launch_logo.png     (pre-Android 12 splash)
  android/app/src/main/res/drawable-*/splash_icon.png     (Android 12+ splash)
"""
import math
import os
import sys

from PIL import Image, ImageChops, ImageDraw

# --- Palette: copied from lib/core/theme/triply_tokens.dart ------------------
NAVY = (0x18, 0x36, 0x4D)       # TriplyColors.navy
SKY_DEEP = (0x34, 0x60, 0x7F)   # TriplyColors.skyDeep
PLANE_BLUE = (0x9C, 0xC3, 0xE0) # TriplyColors.plane
SKY_TINT = (0xDD, 0xEF, 0xF8)   # TriplyColors.skyTint  (launcher tile)

TILE = SKY_TINT
TILE_HEX = "#DDEFF8"

# --- Geometry on a 100-unit grid ---------------------------------------------
BAR = (23, 24, 77, 40)          # crossbar: x0, y0, x1, y1 (pill ends)
STEM = (42, 24, 58, 82)         # stem: x0, y0, x1, y1 (round bottom)
CX, CY, RX, RY = 50.0, 53.0, 41.0, 13.0   # orbit ellipse
TILT = -20.0                    # degrees, rises to the right
PATH_W = 3.0                    # flight-path stroke
GAP = 1.7                       # over/under gap around the path and plane
REST_THETA = math.radians(38)   # plane pose used for static artwork

PLANE_HALF = [  # right half of the silhouette, nose -> tail (x forward)
    (12.0, 0.0), (10.2, 1.5), (5.0, 2.0), (-2.2, 11.5), (-5.6, 11.5),
    (-3.4, 2.3), (-8.4, 1.9), (-10.4, 5.3), (-13.0, 5.3), (-12.2, 1.2),
    (-13.4, 0.0),
]


def plane_poly():
    pts = PLANE_HALF + [(x, -y) for (x, y) in reversed(PLANE_HALF[1:-1])]
    return pts


def plane_scale(theta):
    # Slightly larger on the near side of the orbit: a cheap depth cue.
    return 0.82 + 0.12 * (0.5 * math.sin(theta) + 0.5)


def orbit_pt(theta):
    t = math.radians(TILT)
    x, y = RX * math.cos(theta), RY * math.sin(theta)
    return (CX + x * math.cos(t) - y * math.sin(t),
            CY + x * math.sin(t) + y * math.cos(t))


def heading(theta):
    # The plane flies counter-clockwise on screen (theta decreasing).
    t = math.radians(TILT)
    dx, dy = RX * math.sin(theta), -RY * math.cos(theta)
    return math.atan2(dx * math.sin(t) + dy * math.cos(t),
                      dx * math.cos(t) - dy * math.sin(t))


def plane_world(theta):
    c, a, s = orbit_pt(theta), heading(theta), plane_scale(theta)
    ca, sa = math.cos(a), math.sin(a)
    return [(c[0] + x * s * ca - y * s * sa, c[1] + x * s * sa + y * s * ca)
            for x, y in plane_poly()]


def arc(a0, a1, n=240):
    return [orbit_pt(a0 + (a1 - a0) * i / n) for i in range(n + 1)]


# --- Raster renderer ----------------------------------------------------------
def render(size, theta=REST_THETA, bg=None, scale=1.0, dy=0.0,
           ink=NAVY, path=PLANE_BLUE, plane=SKY_DEEP, mono=None, ss=3):
    """Renders the mark. `scale` shrinks it about the grid centre (50, 50);
    `dy` is an extra vertical shift in grid units (before `scale`)."""
    n = size * ss
    k = n / 100.0 * scale
    ox = (n - 100 * k) / 2
    oy = (n - 100 * k) / 2 + dy * n / 100.0 * scale

    def S(p):
        return (ox + p[0] * k, oy + p[1] * k)

    def layer():
        return Image.new("RGBA", (n, n), (0, 0, 0, 0))

    def col(c):
        return (mono or c) + (255,)

    def stroke(img, pts, w, c):
        d = ImageDraw.Draw(img)
        r = w * k / 2
        sp = [S(p) for p in pts]
        for a, b in zip(sp, sp[1:]):
            m = max(1, int(math.hypot(b[0] - a[0], b[1] - a[1]) / (r * 0.35)))
            for i in range(m + 1):
                x = a[0] + (b[0] - a[0]) * i / m
                y = a[1] + (b[1] - a[1]) * i / m
                d.ellipse([x - r, y - r, x + r, y + r], fill=c)

    def t_shape(img, c):
        d = ImageDraw.Draw(img)
        x0, y0, x1, y1 = BAR
        d.rounded_rectangle([S((x0, y0)), S((x1, y1))],
                            radius=(y1 - y0) / 2 * k, fill=c)
        x0, y0, x1, y1 = STEM
        r = (x1 - x0) / 2
        d.rectangle([S((x0, y0)), S((x1, y1 - r))], fill=c)
        cc = S(((x0 + x1) / 2, y1 - r))
        d.ellipse([cc[0] - r * k, cc[1] - r * k, cc[0] + r * k, cc[1] + r * k],
                  fill=c)

    front_now = math.sin(theta) > 0
    back_arc = arc(math.pi, 2 * math.pi)
    front_arc = arc(0, math.pi)
    pp = [S(p) for p in plane_world(theta)]

    base = layer()
    stroke(base, back_arc, PATH_W, col(path))
    if not front_now:
        ImageDraw.Draw(base).polygon(pp, fill=col(plane))

    t_layer = layer()
    t_shape(t_layer, col(ink))
    ko = layer()
    stroke(ko, front_arc, PATH_W + 2 * GAP, (0, 0, 0, 255))
    t_layer.putalpha(ImageChops.subtract(t_layer.getchannel("A"),
                                         ko.getchannel("A")))
    img = Image.alpha_composite(base, t_layer)

    front = layer()
    stroke(front, front_arc, PATH_W, col(path))
    img = Image.alpha_composite(img, front)

    if front_now:
        halo = layer()
        d = ImageDraw.Draw(halo)
        d.polygon(pp, fill=(0, 0, 0, 255))
        d.line(pp + [pp[0]], fill=(0, 0, 0, 255), width=int(2 * GAP * k),
               joint="curve")
        r = GAP * k
        for q in pp:
            d.ellipse([q[0] - r, q[1] - r, q[0] + r, q[1] + r],
                      fill=(0, 0, 0, 255))
        img.putalpha(ImageChops.subtract(img.getchannel("A"),
                                         halo.getchannel("A")))
        pl = layer()
        d = ImageDraw.Draw(pl)
        d.polygon(pp, fill=col(plane))
        d.line(pp + [pp[0]], fill=col(plane), width=max(1, int(0.8 * k)),
               joint="curve")
        img = Image.alpha_composite(img, pl)

    img = img.resize((size, size), Image.LANCZOS)
    if bg is not None:
        tile = Image.new("RGBA", (size, size), bg + (255,))
        tile.alpha_composite(img)
        return tile
    return img


# --- SVG writer ---------------------------------------------------------------
def hexc(c):
    return "#%02X%02X%02X" % c


def svg(with_tile):
    th = REST_THETA
    pts = " ".join("%.2f,%.2f" % p for p in plane_poly())
    c, a, s = orbit_pt(th), math.degrees(heading(th)), plane_scale(th)
    bx0, by0, bx1, by1 = BAR
    sx0, sy0, sx1, sy1 = STEM
    sr = (sx1 - sx0) / 2
    tile = ('<rect width="100" height="100" fill="%s"/>' % hexc(TILE)
            if with_tile else "")
    orbit_tf = 'transform="rotate(%.1f %.1f %.1f)"' % (TILT, CX, CY)
    back = "M%.1f %.1f A%.1f %.1f 0 0 1 %.1f %.1f" % (CX - RX, CY, RX, RY, CX + RX, CY)
    front = "M%.1f %.1f A%.1f %.1f 0 0 1 %.1f %.1f" % (CX + RX, CY, RX, RY, CX - RX, CY)
    return f'''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 100 100">
  <defs>
    <mask id="underPath" maskUnits="userSpaceOnUse" x="-10" y="-10" width="120" height="120">
      <rect x="-10" y="-10" width="120" height="120" fill="#fff"/>
      <g {orbit_tf}><path d="{front}" fill="none" stroke="#000" stroke-width="{PATH_W + 2 * GAP}" stroke-linecap="round"/></g>
    </mask>
    <mask id="underPlane" maskUnits="userSpaceOnUse" x="-10" y="-10" width="120" height="120">
      <rect x="-10" y="-10" width="120" height="120" fill="#fff"/>
      <g transform="translate({c[0]:.2f} {c[1]:.2f}) rotate({a:.2f}) scale({s:.3f})">
        <polygon points="{pts}" fill="#000" stroke="#000" stroke-width="{2 * GAP / s:.2f}" stroke-linejoin="round"/>
      </g>
    </mask>
  </defs>
  {tile}
  <g mask="url(#underPlane)">
    <g {orbit_tf}><path d="{back}" fill="none" stroke="{hexc(PLANE_BLUE)}" stroke-width="{PATH_W}" stroke-linecap="round"/></g>
    <g mask="url(#underPath)" fill="{hexc(NAVY)}">
      <rect x="{bx0}" y="{by0}" width="{bx1 - bx0}" height="{by1 - by0}" rx="{(by1 - by0) / 2}"/>
      <path d="M{sx0} {sy0} H{sx1} V{sy1 - sr} A{sr} {sr} 0 0 1 {sx0} {sy1 - sr} Z"/>
    </g>
    <g {orbit_tf}><path d="{front}" fill="none" stroke="{hexc(PLANE_BLUE)}" stroke-width="{PATH_W}" stroke-linecap="round"/></g>
  </g>
  <g transform="translate({c[0]:.2f} {c[1]:.2f}) rotate({a:.2f}) scale({s:.3f})">
    <polygon points="{pts}" fill="{hexc(SKY_DEEP)}" stroke="{hexc(SKY_DEEP)}" stroke-width="{0.8 / s:.2f}" stroke-linejoin="round"/>
  </g>
</svg>
'''


# --- Output ---------------------------------------------------------------------
DENSITIES = {"mdpi": 1.0, "hdpi": 1.5, "xhdpi": 2.0, "xxhdpi": 3.0, "xxxhdpi": 4.0}

# Adaptive icon: the OS masks the 108dp canvas; only the central 66dp circle is
# guaranteed visible. The farthest point of the mark from its centre is ~44
# units, so 0.66 keeps it inside the safe circle on every mask shape.
ADAPTIVE_SCALE = 0.68
ADAPTIVE_DY = -3.0   # re-centres the mark (its vertical centre is y=53)
LEGACY_SCALE = 0.84  # full-bleed legacy square: no mask, more generous


def save(img, path):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    img.save(path, optimize=True)
    print("wrote", path)


def main(root):
    res = os.path.join(root, "android/app/src/main/res")
    brand = os.path.join(root, "assets/branding")
    os.makedirs(brand, exist_ok=True)

    with open(os.path.join(brand, "triply_logo.svg"), "w") as f:
        f.write(svg(True))
    with open(os.path.join(brand, "triply_logo_mark.svg"), "w") as f:
        f.write(svg(False))

    # 1024 masters
    save(render(1024, bg=TILE, scale=LEGACY_SCALE, dy=-3.0).convert("RGB"),
         os.path.join(brand, "triply_icon.png"))
    save(render(1024, scale=ADAPTIVE_SCALE, dy=ADAPTIVE_DY),
         os.path.join(brand, "triply_icon_foreground.png"))
    save(render(1024, scale=ADAPTIVE_SCALE, dy=ADAPTIVE_DY, mono=(0, 0, 0)),
         os.path.join(brand, "triply_icon_monochrome.png"))

    for name, d in DENSITIES.items():
        fg = int(round(108 * d))
        save(render(fg, scale=ADAPTIVE_SCALE, dy=ADAPTIVE_DY, ss=4),
             os.path.join(res, f"drawable-{name}/ic_launcher_foreground.png"))
        save(render(fg, scale=ADAPTIVE_SCALE, dy=ADAPTIVE_DY, mono=(0, 0, 0), ss=4),
             os.path.join(res, f"drawable-{name}/ic_launcher_monochrome.png"))
        leg = int(round(48 * d))
        save(render(leg, bg=TILE, scale=LEGACY_SCALE, dy=-3.0, ss=4),
             os.path.join(res, f"mipmap-{name}/ic_launcher.png"))
        # Native launch logo: 128dp square, identical to the Flutter splash mark.
        logo = int(round(128 * d))
        save(render(logo, ss=4),
             os.path.join(res, f"drawable-{name}/launch_logo.png"))
        # Android 12+ splash icon: 288dp canvas, mark drawn at 128dp in the middle.
        canvas = int(round(288 * d))
        save(render(canvas, scale=128 / 288, ss=4),
             os.path.join(res, f"drawable-{name}/splash_icon.png"))


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else ".")

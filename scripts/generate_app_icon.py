#!/usr/bin/env python3
"""
Generates a sleek 1024x1024 skeuomorphic retro film camera AppIcon PNG
using pure Python 3 standard library (no Pillow/third-party deps required).
"""

import math
import os
import struct
import zlib

WIDTH = 1024
HEIGHT = 1024


def clamp(v, lo=0.0, hi=255.0):
    if v < lo:
        return lo
    if v > hi:
        return hi
    return v


def smoothstep(edge0, edge1, x):
    if edge1 == edge0:
        return 0.0
    t = (x - edge0) / (edge1 - edge0)
    if t <= 0.0:
        return 0.0
    if t >= 1.0:
        return 1.0
    return t * t * (3.0 - 2.0 * t)


def lerp(a, b, t):
    return a + (b - a) * t


def blend(dst_r, dst_g, dst_b, src_r, src_g, src_b, alpha):
    inv = 1.0 - alpha
    return (
        dst_r * inv + src_r * alpha,
        dst_g * inv + src_g * alpha,
        dst_b * inv + src_b * alpha,
    )


def sdf_rounded_rect(px, py, cx, cy, hw, hh, rad):
    qx = abs(px - cx) - (hw - rad)
    qy = abs(py - cy) - (hh - rad)
    ox = max(qx, 0.0)
    oy = max(qy, 0.0)
    return math.hypot(ox, oy) + min(max(qx, qy), 0.0) - rad


def generate_icon(output_path):
    cx, cy = 512.0, 560.0
    rows = bytearray()

    for y in range(HEIGHT):
        rows.append(0)  # PNG filter type 0 (None)
        yf = float(y)

        # Brushed aluminum top plate (y < 290) vs matte textured charcoal leatherette
        plate_split = smoothstep(284.0, 292.0, yf)

        # Top silver gradient
        silver_t = clamp(yf / 290.0, 0.0, 1.0)
        top_r = lerp(226.0, 168.0, silver_t)
        top_g = lerp(224.0, 167.0, silver_t)
        top_b = lerp(218.0, 162.0, silver_t)

        # Leatherette charcoal gradient
        body_t = clamp((yf - 290.0) / 734.0, 0.0, 1.0)
        bot_r = lerp(34.0, 18.0, body_t)
        bot_g = lerp(33.0, 18.0, body_t)
        bot_b = lerp(36.0, 21.0, body_t)

        # Subtle classic Kodak orange film stripe right under the silver top deck
        stripe_alpha = smoothstep(290.0, 294.0, yf) * (1.0 - smoothstep(322.0, 326.0, yf))

        for x in range(WIDTH):
            xf = float(x)

            # Fine horizontal brushed grain on top plate + leather pebble micro-grain below
            h = ((x * 374761393 + y * 668265263) ^ (x * 1274126177)) & 0xFFFF
            grain = (h / 65535.0 - 0.5)

            if plate_split < 0.99:
                brush = math.sin(yf * 0.85) * 2.2 + grain * 4.5
                tr = top_r + brush
                tg = top_g + brush
                tb = top_b + brush
            else:
                tr, tg, tb = top_r, top_g, top_b

            # Subtle leatherette dot texture on lower body
            pebble = (math.sin(xf * 0.42) * math.cos(yf * 0.42)) * 2.6 + grain * 6.0
            br = bot_r + pebble
            bg = bot_g + pebble
            bb = bot_b + pebble

            r = lerp(tr, br, plate_split)
            g = lerp(tg, bg, plate_split)
            b = lerp(tb, bb, plate_split)

            # Accent orange stripe
            if stripe_alpha > 0.001:
                r, g, b = blend(r, g, b, 255.0, 114.0, 42.0, stripe_alpha * 0.96)

            # Thin dark seam below silver plate
            seam = smoothstep(283.0, 287.0, yf) * (1.0 - smoothstep(289.0, 293.0, yf))
            if seam > 0.001:
                r, g, b = blend(r, g, b, 10.0, 10.0, 12.0, seam * 0.85)

            # Upper-left optical viewfinder window
            vf_d = sdf_rounded_rect(xf, yf, 195.0, 154.0, 88.0, 56.0, 20.0)
            if vf_d < 10.0:
                # Outer chrome rim
                rim_a = 1.0 - smoothstep(4.0, 8.0, vf_d)
                r, g, b = blend(r, g, b, 82.0, 84.0, 90.0, rim_a)
                if vf_d < 0.0:
                    glass_a = 1.0 - smoothstep(-2.0, 1.0, vf_d)
                    gx = (xf - 195.0) / 88.0
                    gy = (yf - 154.0) / 56.0
                    vr = 22.0 + max(0.0, -gx - gy) * 32.0
                    vg = 30.0 + max(0.0, -gx - gy) * 44.0
                    vb = 46.0 + max(0.0, -gx - gy) * 68.0
                    r, g, b = blend(r, g, b, vr, vg, vb, glass_a)

            # Upper-right glowing warm orange film-ready LED indicator
            led_dist = math.hypot(xf - 842.0, yf - 154.0)
            if led_dist < 85.0:
                if led_dist < 34.0:
                    core = 1.0 - smoothstep(28.0, 34.0, led_dist)
                    glow_t = clamp(led_dist / 34.0, 0.0, 1.0)
                    lr = lerp(255.0, 232.0, glow_t)
                    lg = lerp(188.0, 82.0, glow_t)
                    lb = lerp(110.0, 26.0, glow_t)
                    r, g, b = blend(r, g, b, lr, lg, lb, core)
                else:
                    halo = (1.0 - smoothstep(32.0, 85.0, led_dist)) * 0.42
                    r, g, b = blend(r, g, b, 255.0, 108.0, 36.0, halo)

            # Center precision multi-coated camera lens barrel
            dx = xf - cx
            dy = yf - cy
            dist = math.hypot(dx, dy)

            if dist < 345.0:
                # Drop shadow under lens barrel
                if dist > 292.0:
                    sh = (1.0 - smoothstep(292.0, 345.0, dist)) * 0.55
                    r, g, b = blend(r, g, b, 4.0, 4.0, 6.0, sh)

                if dist <= 302.0:
                    angle = math.atan2(dy, dx)
                    # Outer brushed metallic barrel ring (270..300)
                    barrel_a = 1.0 - smoothstep(297.0, 302.0, dist)
                    sheen = 0.5 + 0.5 * math.cos(angle + 0.85)
                    metal = lerp(52.0, 162.0, sheen)
                    # Subtle knurling grooves on outer ring
                    knurl = math.sin(angle * 72.0) * 6.0
                    r, g, b = blend(r, g, b, metal + knurl, metal + knurl, metal + knurl + 4.0, barrel_a)

                    # Deep anodized lens step (230..272)
                    if dist <= 274.0:
                        step_a = 1.0 - smoothstep(270.0, 274.0, dist)
                        ring_rib = math.sin(dist * 0.65) * 6.0
                        sr = 22.0 + sheen * 18.0 + ring_rib
                        sg = 23.0 + sheen * 18.0 + ring_rib
                        sb = 26.0 + sheen * 20.0 + ring_rib
                        r, g, b = blend(r, g, b, sr, sg, sb, step_a)

                    # Signature thin Kodak-orange precision anodized collar (220..231)
                    if 218.0 <= dist <= 233.0:
                        collar_a = smoothstep(218.0, 221.0, dist) * (1.0 - smoothstep(230.0, 233.0, dist))
                        r, g, b = blend(r, g, b, 255.0, 118.0, 44.0, collar_a)

                    # Inner matte baffle (175..220)
                    if dist <= 220.0:
                        baf_a = 1.0 - smoothstep(217.0, 220.0, dist)
                        r, g, b = blend(r, g, b, 13.0, 14.0, 17.0, baf_a)

                    # Multi-coated optical glass element (0..176)
                    if dist <= 178.0:
                        glass_a = 1.0 - smoothstep(174.0, 178.0, dist)
                        gt = clamp(dist / 176.0, 0.0, 1.0)

                        # Deep optical sapphire/emerald/amber lens coating gradient
                        gx = dx / 176.0
                        gy = dy / 176.0
                        coating = clamp(0.5 - 0.55 * gx - 0.45 * gy, 0.0, 1.0)
                        warm_coat = clamp(0.45 + 0.55 * gx + 0.5 * gy, 0.0, 1.0)

                        gr = 10.0 + warm_coat * 46.0 * (1.0 - gt * 0.3) + coating * 14.0
                        gg = 18.0 + coating * 58.0 * (1.0 - gt * 0.25) + warm_coat * 18.0
                        gb = 34.0 + coating * 96.0 * (1.0 - gt * 0.2) + warm_coat * 14.0

                        # Deep aperture pupil center (0..82)
                        if dist < 84.0:
                            pupil_a = 1.0 - smoothstep(78.0, 84.0, dist)
                            gr, gg, gb = blend(gr, gg, gb, 5.0, 7.0, 12.0, pupil_a * 0.88)

                        # Crisp curved specular lens reflection (top-left)
                        ref1 = math.hypot(dx + 68.0, dy + 68.0)
                        if ref1 < 44.0:
                            s1 = (1.0 - smoothstep(10.0, 44.0, ref1)) * 0.82
                            gr, gg, gb = blend(gr, gg, gb, 245.0, 250.0, 255.0, s1)

                        # Secondary warm amber internal lens flare dot (bottom-right)
                        ref2 = math.hypot(dx - 54.0, dy - 60.0)
                        if ref2 < 24.0:
                            s2 = (1.0 - smoothstep(4.0, 24.0, ref2)) * 0.65
                            gr, gg, gb = blend(gr, gg, gb, 255.0, 152.0, 76.0, s2)

                        # Tiny crisp pin highlight
                        ref3 = math.hypot(dx + 32.0, dy + 94.0)
                        if ref3 < 13.0:
                            s3 = (1.0 - smoothstep(4.0, 13.0, ref3)) * 0.90
                            gr, gg, gb = blend(gr, gg, gb, 255.0, 255.0, 255.0, s3)

                        r, g, b = blend(r, g, b, gr, gg, gb, glass_a)

            rows.append(int(clamp(r)))
            rows.append(int(clamp(g)))
            rows.append(int(clamp(b)))

    # Write standard 24-bit RGB PNG
    def make_chunk(chunk_type, data):
        crc = zlib.crc32(chunk_type + data) & 0xFFFFFFFF
        return struct.pack(">I", len(data)) + chunk_type + data + struct.pack(">I", crc)

    ihdr = struct.pack(">IIBBBBB", WIDTH, HEIGHT, 8, 2, 0, 0, 0)
    compressed = zlib.compress(bytes(rows), level=6)

    os.makedirs(os.path.dirname(output_path), exist_ok=True)
    with open(output_path, "wb") as f:
        f.write(b"\x89PNG\r\n\x1a\n")
        f.write(make_chunk(b"IHDR", ihdr))
        f.write(make_chunk(b"IDAT", compressed))
        f.write(make_chunk(b"IEND", b""))


if __name__ == "__main__":
    script_dir = os.path.dirname(os.path.abspath(__file__))
    project_root = os.path.dirname(script_dir)
    out = os.path.join(
        project_root,
        "LumaRoll",
        "Assets.xcassets",
        "AppIcon.appiconset",
        "AppIcon.png",
    )
    generate_icon(out)
    print(f"Generated AppIcon: {out}")

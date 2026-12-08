#!/usr/bin/env python3
"""Procedural DotBox app icon (1024x1024, no third-party dependencies).

Renders a matte graphite case with a 3x3 grid of concave wells and a glossy
four-ball L piece resting in them, then writes a plain RGB PNG with zlib.

Usage:
    python3 Scripts/generate_app_icon.py [output.png]
"""

import math
import os
import struct
import sys
import zlib
from array import array

SIZE = 1024

# ---------------------------------------------------------------- utilities


def clamp(value, low=0.0, high=1.0):
    return low if value < low else (high if value > high else value)


def smoothstep(edge0, edge1, x):
    if edge0 == edge1:
        return 0.0 if x < edge0 else 1.0
    t = clamp((x - edge0) / (edge1 - edge0))
    return t * t * (3.0 - 2.0 * t)


def mix(a, b, t):
    return a + (b - a) * t


def mix3(a, b, t):
    return (mix(a[0], b[0], t), mix(a[1], b[1], t), mix(a[2], b[2], t))


def hex_rgb(value):
    value = value.lstrip("#")
    return (
        int(value[0:2], 16) / 255.0,
        int(value[2:4], 16) / 255.0,
        int(value[4:6], 16) / 255.0,
    )


def normalize3(v):
    length = math.sqrt(v[0] * v[0] + v[1] * v[1] + v[2] * v[2]) or 1.0
    return (v[0] / length, v[1] / length, v[2] / length)


def rounded_box_sdf(px, py, cx, cy, half_w, half_h, radius):
    """Signed distance to a rounded rectangle (negative inside)."""
    dx = abs(px - cx) - (half_w - radius)
    dy = abs(py - cy) - (half_h - radius)
    ax = max(dx, 0.0)
    ay = max(dy, 0.0)
    outside = math.sqrt(ax * ax + ay * ay)
    inside = min(max(dx, dy), 0.0)
    return outside + inside - radius


# --------------------------------------------------------------- framebuffer


class Canvas:
    def __init__(self, size):
        self.size = size
        self.buf = array("f", [0.0]) * (size * size * 3)

    def index(self, x, y):
        return (y * self.size + x) * 3

    def get(self, x, y):
        i = self.index(x, y)
        return self.buf[i], self.buf[i + 1], self.buf[i + 2]

    def set(self, x, y, color):
        i = self.index(x, y)
        self.buf[i] = color[0]
        self.buf[i + 1] = color[1]
        self.buf[i + 2] = color[2]

    def blend(self, x, y, color, alpha):
        if alpha <= 0.0:
            return
        if alpha >= 1.0:
            self.set(x, y, color)
            return
        i = self.index(x, y)
        inv = 1.0 - alpha
        self.buf[i] = self.buf[i] * inv + color[0] * alpha
        self.buf[i + 1] = self.buf[i + 1] * inv + color[1] * alpha
        self.buf[i + 2] = self.buf[i + 2] * inv + color[2] * alpha

    def multiply(self, x, y, factor):
        i = self.index(x, y)
        self.buf[i] *= factor
        self.buf[i + 1] *= factor
        self.buf[i + 2] *= factor

    def to_png_bytes(self):
        size = self.size
        rows = []
        buf = self.buf
        for y in range(size):
            row = bytearray(size * 3 + 1)
            row[0] = 0  # filter: none
            base = y * size * 3
            for x in range(size * 3):
                value = buf[base + x]
                if value < 0.0:
                    value = 0.0
                elif value > 1.0:
                    value = 1.0
                # Mild filmic shoulder keeps highlights from clipping harshly.
                row[x + 1] = int(value * 255.0 + 0.5)
            rows.append(bytes(row))
        raw = b"".join(rows)

        def chunk(tag, data):
            body = tag + data
            return struct.pack(">I", len(data)) + body + struct.pack(">I", zlib.crc32(body) & 0xFFFFFFFF)

        header = struct.pack(">IIBBBBB", size, size, 8, 2, 0, 0, 0)
        return (
            b"\x89PNG\r\n\x1a\n"
            + chunk(b"IHDR", header)
            + chunk(b"IDAT", zlib.compress(raw, 9))
            + chunk(b"IEND", b"")
        )


# ------------------------------------------------------------------- scene

LIGHT = normalize3((-0.42, -0.70, 0.58))
LIGHT_FILL = normalize3((0.55, 0.35, 0.60))
VIEW = (0.0, 0.0, 1.0)
HALF = normalize3((LIGHT[0] + VIEW[0], LIGHT[1] + VIEW[1], LIGHT[2] + VIEW[2]))

BG_TOP = hex_rgb("#272B34")
BG_BOTTOM = hex_rgb("#0E1015")
CASE_TOP = hex_rgb("#242830")
CASE_BOTTOM = hex_rgb("#171A21")
WELL_COLOR = hex_rgb("#2B313B")

PIECE_COLORS = [
    hex_rgb("#FF8A2B"),
    hex_rgb("#FFD43B"),
    hex_rgb("#4CE0B3"),
    hex_rgb("#2979FF"),
]


def draw_background(canvas):
    size = canvas.size
    for y in range(size):
        t = y / (size - 1)
        base = mix3(BG_TOP, BG_BOTTOM, t ** 0.85)
        for x in range(size):
            # Soft studio glow from the upper left.
            dx = (x - size * 0.26) / (size * 0.78)
            dy = (y - size * 0.18) / (size * 0.78)
            glow = math.exp(-(dx * dx + dy * dy) * 2.1) * 0.10
            canvas.set(x, y, (base[0] + glow, base[1] + glow * 0.98, base[2] + glow * 0.94))


def draw_case(canvas, cx, cy, half, radius):
    size = canvas.size
    x0 = max(0, int(cx - half - 26))
    x1 = min(size - 1, int(cx + half + 26))
    y0 = max(0, int(cy - half - 26))
    y1 = min(size - 1, int(cy + half + 26))
    for y in range(y0, y1 + 1):
        vertical = clamp((y - (cy - half)) / (2 * half))
        base = mix3(CASE_TOP, CASE_BOTTOM, vertical ** 0.9)
        for x in range(x0, x1 + 1):
            d = rounded_box_sdf(x + 0.5, y + 0.5, cx, cy, half, half, radius)
            coverage = clamp(0.5 - d)
            if coverage <= 0.0:
                continue
            color = base
            # Outer bevel: a bright lip on the top edge, a darker one at the bottom.
            lip = smoothstep(-16.0, -1.0, d)
            lip_dir = -(y + 0.5 - cy) / half * 0.55 - (x + 0.5 - cx) / half * 0.35
            shade = lip * lip_dir
            color = (
                color[0] * (1.0 + 0.55 * shade),
                color[1] * (1.0 + 0.55 * shade),
                color[2] * (1.0 + 0.55 * shade),
            )
            # Broad matte sheen across the case surface.
            sheen = math.exp(-(((x - cx * 0.72) / (half * 1.25)) ** 2 + ((y - cy * 0.62) / (half * 1.25)) ** 2)) * 0.05
            color = (color[0] + sheen, color[1] + sheen, color[2] + sheen)
            # Contact shadow just outside the case.
            canvas.blend(x, y, color, coverage)

    # Drop shadow beneath the case.
    for y in range(max(0, int(cy - half - 40)), min(size - 1, int(cy + half + 54)) + 1):
        for x in range(max(0, int(cx - half - 40)), min(size - 1, int(cx + half + 40)) + 1):
            d = rounded_box_sdf(x + 0.5, y + 0.5 - 14.0, cx, cy, half, half, radius)
            if d <= 0.5:
                continue
            shadow = math.exp(-d / 26.0) * 0.45
            if shadow > 0.002:
                canvas.multiply(x, y, 1.0 - shadow)


def draw_well(canvas, cx, cy, radius):
    size = canvas.size
    x0 = max(0, int(cx - radius - 3))
    x1 = min(size - 1, int(cx + radius + 3))
    y0 = max(0, int(cy - radius - 3))
    y1 = min(size - 1, int(cy + radius + 3))
    inv_r = 1.0 / radius
    for y in range(y0, y1 + 1):
        dy = (y + 0.5) - cy
        for x in range(x0, x1 + 1):
            dx = (x + 0.5) - cx
            d = math.sqrt(dx * dx + dy * dy)
            coverage = clamp(radius - d + 0.5)
            if coverage <= 0.0:
                continue
            k = clamp(d * inv_r, 0.0, 1.0)
            z = math.sqrt(max(0.0, 1.0 - k * k))
            nx, ny, nz = -dx * inv_r, -dy * inv_r, z
            diffuse = max(0.0, nx * LIGHT[0] + ny * LIGHT[1] + nz * LIGHT[2])
            fill = max(0.0, nx * LIGHT_FILL[0] + ny * LIGHT_FILL[1] + nz * LIGHT_FILL[2])
            spec_dot = max(0.0, nx * HALF[0] + ny * HALF[1] + nz * HALF[2])
            spec = (spec_dot ** 60.0) * smoothstep(0.55, 0.98, k) * 0.9
            ao = 0.56 + 0.44 * (k ** 1.3)
            color = (
                (WELL_COLOR[0] * (0.42 + 0.80 * diffuse + 0.26 * fill)) * ao + spec,
                (WELL_COLOR[1] * (0.42 + 0.80 * diffuse + 0.26 * fill)) * ao + spec,
                (WELL_COLOR[2] * (0.42 + 0.80 * diffuse + 0.26 * fill)) * ao + spec,
            )
            # Crisp bevel highlight where the rim meets the case surface.
            rim = smoothstep(0.86, 1.0, k) * (1.0 - smoothstep(0.985, 1.02, k))
            rim_dir = clamp(-(dx * LIGHT[0] + dy * LIGHT[1]) * inv_r)
            lift = rim * rim_dir * 0.22
            color = (color[0] + lift, color[1] + lift, color[2] + lift)
            canvas.blend(x, y, color, coverage)


def shade_sphere_normal(nx, ny, nz, base):
    diffuse = max(0.0, nx * LIGHT[0] + ny * LIGHT[1] + nz * LIGHT[2])
    fill = max(0.0, nx * LIGHT_FILL[0] + ny * LIGHT_FILL[1] + nz * LIGHT_FILL[2])
    spec_dot = max(0.0, nx * HALF[0] + ny * HALF[1] + nz * HALF[2])
    spec = spec_dot ** 120.0
    sheen = spec_dot ** 14.0 * 0.12
    fresnel = (1.0 - clamp(nz)) ** 3.0
    shaded = [0.0, 0.0, 0.0]
    for i in range(3):
        value = base[i] * (0.16 + 0.92 * diffuse + 0.26 * fill)
        value += spec * 0.95 + sheen
        value += fresnel * (0.20 + 0.35 * base[i])
        shaded[i] = value
    return shaded


def draw_bridge(canvas, ax, ay, bx, by, radius, color_a, color_b):
    size = canvas.size
    x0 = max(0, int(min(ax, bx) - radius - 3))
    x1 = min(size - 1, int(max(ax, bx) + radius + 3))
    y0 = max(0, int(min(ay, by) - radius - 3))
    y1 = min(size - 1, int(max(ay, by) + radius + 3))
    ex, ey = bx - ax, by - ay
    seg_len_sq = ex * ex + ey * ey
    inv_r = 1.0 / radius
    for y in range(y0, y1 + 1):
        for x in range(x0, x1 + 1):
            px, py = (x + 0.5) - ax, (y + 0.5) - ay
            t = clamp((px * ex + py * ey) / seg_len_sq)
            qx, qy = px - ex * t, py - ey * t
            q = math.sqrt(qx * qx + qy * qy)
            coverage = clamp(radius - q + 0.5)
            if coverage <= 0.0:
                continue
            k = clamp(q * inv_r)
            z = math.sqrt(max(0.0, 1.0 - k * k))
            nx, ny, nz = qx * inv_r, qy * inv_r, z
            base = mix3(color_a, color_b, t)
            shaded = shade_sphere_normal(nx, ny, nz, base)
            canvas.blend(x, y, shaded, coverage)


def draw_ball(canvas, cx, cy, radius, base):
    size = canvas.size
    x0 = max(0, int(cx - radius - 3))
    x1 = min(size - 1, int(cx + radius + 3))
    y0 = max(0, int(cy - radius - 3))
    y1 = min(size - 1, int(cy + radius + 3))
    inv_r = 1.0 / radius
    for y in range(y0, y1 + 1):
        dy = (y + 0.5) - cy
        for x in range(x0, x1 + 1):
            dx = (x + 0.5) - cx
            d = math.sqrt(dx * dx + dy * dy)
            coverage = clamp(radius - d + 0.5)
            if coverage <= 0.0:
                continue
            k = clamp(d * inv_r)
            z = math.sqrt(max(0.0, 1.0 - k * k))
            shaded = shade_sphere_normal(dx * inv_r, dy * inv_r, z, base)
            canvas.blend(x, y, shaded, coverage)


def draw_contact_shadow(canvas, centers, radius):
    size = canvas.size
    for (cx, cy) in centers:
        x0 = max(0, int(cx - radius * 1.9))
        x1 = min(size - 1, int(cx + radius * 1.9))
        y0 = max(0, int(cy - radius * 1.4))
        y1 = min(size - 1, int(cy + radius * 2.1))
        for y in range(y0, y1 + 1):
            for x in range(x0, x1 + 1):
                dx = ((x + 0.5) - (cx + radius * 0.14)) / (radius * 1.22)
                dy = ((y + 0.5) - (cy + radius * 0.26)) / (radius * 1.22)
                d = math.sqrt(dx * dx + dy * dy)
                shadow = (1.0 - smoothstep(0.30, 1.0, d)) * 0.34
                if shadow > 0.002:
                    canvas.multiply(x, y, 1.0 - shadow)


def render():
    canvas = Canvas(SIZE)
    draw_background(canvas)

    center = SIZE / 2.0
    case_half = SIZE * 0.385
    draw_case(canvas, center, center, case_half, SIZE * 0.17)

    cell = (case_half * 2.0) / 3.35
    grid_origin_x = center - cell
    grid_origin_y = center - cell
    well_radius = cell * 0.355
    ball_radius = cell * 0.405
    bridge_radius = cell * 0.225

    well_centers = []
    for row in range(3):
        for col in range(3):
            wx = grid_origin_x + col * cell
            wy = grid_origin_y + row * cell
            well_centers.append((wx, wy))
            draw_well(canvas, wx, wy, well_radius)

    # L piece: left column plus one cell to the right at the bottom.
    piece_cells = [(0, 0), (0, 1), (0, 2), (1, 2)]
    piece_centers = [
        (grid_origin_x + col * cell, grid_origin_y + row * cell) for (col, row) in piece_cells
    ]

    draw_contact_shadow(canvas, piece_centers, ball_radius)

    for i in range(len(piece_centers) - 1):
        ax, ay = piece_centers[i]
        bx, by = piece_centers[i + 1]
        draw_bridge(canvas, ax, ay, bx, by, bridge_radius, PIECE_COLORS[i], PIECE_COLORS[i + 1])

    for (px, py), color in zip(piece_centers, PIECE_COLORS):
        draw_ball(canvas, px, py, ball_radius, color)

    return canvas


def main():
    out_path = sys.argv[1] if len(sys.argv) > 1 else os.path.join(
        "Sources", "Resources", "Assets.xcassets", "AppIcon.appiconset", "AppIcon-1024.png"
    )
    os.makedirs(os.path.dirname(out_path), exist_ok=True)
    canvas = render()
    with open(out_path, "wb") as handle:
        handle.write(canvas.to_png_bytes())
    print("Wrote {} ({} bytes)".format(out_path, os.path.getsize(out_path)))


if __name__ == "__main__":
    main()

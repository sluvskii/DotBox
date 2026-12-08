#!/usr/bin/env python3
"""Offline preview of the DotBox scene geometry.

Ray-traces the same maths the Swift renderer uses (BoardGeometry +
BoardMeshBuilder height field + piece balls and bridges) so geometry changes —
well depth, ball seating, camera framing — can be eyeballed without waiting for
a macOS CI run. It is a development aid, not part of the app.

Usage: preview_board.py out.png [--width 420] [--filled 40]
"""

from __future__ import annotations

import math
import struct
import sys
import zlib

import numpy as np

# ---------------------------------------------------------------- geometry ---
CELL = 0.03
COLUMNS, ROWS = 5, 11
WELL_R = 0.44 * CELL
WELL_D = 0.26 * CELL
BALL_R = 0.45 * CELL
BRIDGE_R = 0.26 * CELL
MARGIN = 0.80 * CELL
CASE_H = 0.70 * CELL
SEAT = 0.16 * CELL
RECESS = 0.05 * CELL

PLAY_HW = COLUMNS * CELL * 0.5
PLAY_HD = ROWS * CELL * 0.5
CASE_HW = PLAY_HW + MARGIN
CASE_HD = PLAY_HD + MARGIN

FOV = 32.0
TILT = 14.0

PIECES = {
    "V3": ("#F5F5F7", [(0, 0), (1, 0), (0, 1)]),
    "I4": ("#7C4DFF", [(0, 0), (1, 0), (2, 0), (3, 0)]),
    "O4": ("#4CE0B3", [(0, 0), (1, 0), (0, 1), (1, 1)]),
    "L4": ("#FF8A2B", [(0, 0), (1, 0), (2, 0), (0, 1)]),
    "L5": ("#2979FF", [(0, 0), (1, 0), (2, 0), (3, 0), (0, 1)]),
    "P5": ("#7ED957", [(0, 0), (1, 0), (2, 0), (0, 1), (1, 1)]),
    "N5": ("#FF4F9A", [(0, 0), (1, 0), (1, 1), (2, 1), (3, 1)]),
    "U5": ("#FFD43B", [(0, 0), (2, 0), (0, 1), (1, 1), (2, 1)]),
    "V5": ("#38C6FF", [(0, 0), (1, 0), (2, 0), (0, 1), (0, 2)]),
    "W5": ("#D938FF", [(0, 0), (1, 0), (1, 1), (2, 1), (2, 2)]),
    "Y5": ("#FF4757", [(0, 0), (1, 0), (2, 0), (3, 0), (1, 1)]),
    "X5": ("#B8C1CC", [(1, 0), (0, 1), (1, 1), (1, 2), (2, 1)]),
}


def cell_position(cx: float, cy: float, height: float = 0.0):
    return np.array([
        (cx - (COLUMNS - 1) * 0.5) * CELL,
        height,
        -(cy - (ROWS - 1) * 0.5) * CELL,
    ])


def smoothstep(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3 - 2 * t)


def rounded_rect_sdf(x, z, hw, hd, r):
    dx = np.abs(x) - (hw - r)
    dz = np.abs(z) - (hd - r)
    ox = np.maximum(dx, 0.0)
    oz = np.maximum(dz, 0.0)
    return np.sqrt(ox * ox + oz * oz) + np.minimum(np.maximum(dx, dz), 0.0) - r


def board_height(x, z):
    """Mirror of BoardMeshBuilder.height(x:z:)."""
    y = np.zeros_like(x)

    play = rounded_rect_sdf(x, z, PLAY_HW + 0.16 * CELL, PLAY_HD + 0.16 * CELL, 0.55 * CELL)
    inside = 1 - smoothstep(-0.26 * CELL, 0.04 * CELL, play)
    y = y - RECESS * inside

    bx = x / CELL + (COLUMNS - 1) * 0.5
    by = -z / CELL + (ROWS - 1) * 0.5
    col = np.rint(bx)
    row = np.rint(by)
    valid = (col >= 0) & (col < COLUMNS) & (row >= 0) & (row < ROWS)
    cxs = (np.clip(col, 0, COLUMNS - 1) - (COLUMNS - 1) * 0.5) * CELL
    czs = -(np.clip(row, 0, ROWS - 1) - (ROWS - 1) * 0.5) * CELL
    d = np.sqrt((x - cxs) ** 2 + (z - czs) ** 2)
    normalized = np.clip(d / WELL_R, 0.0, 1.0)
    hemi = np.sqrt(np.maximum(0.0, 1 - normalized ** 2))
    bevel = smoothstep(WELL_R * 1.12, WELL_R * 0.84, d)
    y = y - np.where(valid & (d < WELL_R * 1.14), WELL_D * hemi * bevel, 0.0)

    case = rounded_rect_sdf(x, z, CASE_HW, CASE_HD, 1.15 * CELL)
    roll = 0.42 * CELL
    drop = 0.26 * CELL
    t = np.clip((case + roll) / roll, 0.0, 1.0)
    y = y - np.where(case > -roll, drop * (1 - np.sqrt(np.maximum(0.0, 1 - t * t))), 0.0)
    return y


def board_sdf_above(x, y, z):
    """Signed vertical distance to the top surface (positive above)."""
    return y - board_height(x, z)


# ----------------------------------------------------------------- scene ----
def build_scene(filled: int):
    """Places pieces one after another into the grid, greedily, for a preview."""
    occupied = np.zeros((ROWS, COLUMNS), dtype=bool)
    balls, bridges = [], []
    placed_cells = 0
    for name, (hexcol, cells) in PIECES.items():
        colour = np.array([int(hexcol[i:i + 2], 16) / 255 for i in (1, 3, 5)])
        if placed_cells + len(cells) > filled:
            continue
        for oy in range(ROWS):
            for ox in range(COLUMNS):
                spots = [(ox + cx, oy + cy) for cx, cy in cells]
                if any(sx >= COLUMNS or sy >= ROWS or occupied[sy][sx] for sx, sy in spots):
                    continue
                for sx, sy in spots:
                    occupied[sy][sx] = True
                    balls.append((cell_position(sx, sy, SEAT), colour))
                spot_set = set(spots)
                for sx, sy in spots:
                    if (sx + 1, sy) in spot_set:
                        bridges.append((cell_position(sx + 0.5, sy, SEAT), True, colour))
                    if (sx, sy + 1) in spot_set:
                        bridges.append((cell_position(sx, sy + 0.5, SEAT), False, colour))
                placed_cells += len(cells)
                break
            else:
                continue
            break
    return balls, bridges


# ---------------------------------------------------------------- raytrace ---
def camera(width: int, height: int):
    aspect = width / height
    tilt = math.radians(TILT)
    half_fov = math.radians(FOV) * 0.5
    half_depth = CASE_HD * math.cos(tilt) + CASE_H * math.sin(tilt)
    vertical = half_depth / (math.tan(half_fov) * 0.74)
    half_h = math.atan(math.tan(half_fov) * aspect)
    horizontal = CASE_HW / (math.tan(half_h) * 0.86)
    distance = max(vertical, horizontal)
    offset = math.tan(half_fov) * distance * (1 - 2 * 0.455)
    target = np.array([0.0, 0.0, offset / max(0.2, math.cos(tilt))])
    position = target + np.array([0.0, math.cos(tilt), math.sin(tilt)]) * distance
    forward = target - position
    forward /= np.linalg.norm(forward)
    right = np.cross(forward, np.array([0.0, 1.0, 0.0]))
    right /= np.linalg.norm(right)
    up = np.cross(right, forward)
    return position, forward, right, up, distance


def render(width: int, filled: int) -> np.ndarray:
    height = int(width * 19.5 / 9)
    position, forward, right, up, _ = camera(width, height)

    px = (np.arange(width) + 0.5) / width * 2 - 1
    py = 1 - (np.arange(height) + 0.5) / height * 2
    gx, gy = np.meshgrid(px, py)
    tan_v = math.tan(math.radians(FOV) * 0.5)
    tan_h = tan_v * (width / height)
    dirs = (forward[None, None, :]
            + right[None, None, :] * (gx * tan_h)[:, :, None]
            + up[None, None, :] * (gy * tan_v)[:, :, None])
    dirs /= np.linalg.norm(dirs, axis=2, keepdims=True)

    origin = position[None, None, :]
    best_t = np.full((height, width), np.inf)
    normal = np.zeros((height, width, 3))
    albedo = np.zeros((height, width, 3))
    rough = np.ones((height, width))

    balls, bridges = build_scene(filled)

    # Spheres.
    for centre, colour in balls:
        oc = origin - centre[None, None, :]
        b = np.sum(oc * dirs, axis=2)
        c = np.sum(oc * oc, axis=2) - BALL_R ** 2
        disc = b * b - c
        hit = disc > 0
        t = np.where(hit, -b - np.sqrt(np.maximum(disc, 0)), np.inf)
        closer = hit & (t > 0) & (t < best_t)
        if not closer.any():
            continue
        best_t = np.where(closer, t, best_t)
        point = origin + dirs * t[:, :, None]
        n = (point - centre[None, None, :]) / BALL_R
        normal[closer] = n[closer]
        albedo[closer] = colour
        rough[closer] = 0.16

    # Bridges as finite cylinders.
    for centre, along_x, colour in bridges:
        axis = np.array([1.0, 0.0, 0.0]) if along_x else np.array([0.0, 0.0, 1.0])
        oc = origin - centre[None, None, :]
        d_par = np.sum(dirs * axis[None, None, :], axis=2)
        o_par = np.sum(oc * axis[None, None, :], axis=2)
        dp = dirs - d_par[:, :, None] * axis[None, None, :]
        op = oc - o_par[:, :, None] * axis[None, None, :]
        a = np.sum(dp * dp, axis=2)
        b = np.sum(dp * op, axis=2)
        c = np.sum(op * op, axis=2) - BRIDGE_R ** 2
        disc = b * b - a * c
        hit = (disc > 0) & (a > 1e-9)
        t = np.where(hit, (-b - np.sqrt(np.maximum(disc, 0))) / np.maximum(a, 1e-9), np.inf)
        point = origin + dirs * t[:, :, None]
        with np.errstate(invalid="ignore"):
            axial = np.sum((point - centre[None, None, :]) * axis[None, None, :], axis=2)
        closer = hit & (t > 0) & (t < best_t) & (np.abs(axial) <= CELL * 0.5)
        if not closer.any():
            continue
        best_t = np.where(closer, t, best_t)
        n = point - centre[None, None, :] - axial[:, :, None] * axis[None, None, :]
        n /= np.maximum(np.linalg.norm(n, axis=2, keepdims=True), 1e-9)
        normal[closer] = n[closer]
        albedo[closer] = colour
        rough[closer] = 0.16

    # Board: march the height field between the datum plane and the case bottom.
    down = dirs[:, :, 1] < -1e-6
    with np.errstate(divide="ignore", invalid="ignore"):
        t_in = np.where(down, (0.02 - origin[0, 0, 1]) / dirs[:, :, 1], np.inf)
        t_out = np.where(down, (-CASE_H - origin[0, 0, 1]) / dirs[:, :, 1], np.inf)
    t_in = np.maximum(t_in, 0.0)
    steps = 220
    step = np.where(down, (t_out - t_in) / steps, 0.0)
    t = t_in.copy()
    hit_t = np.full((height, width), np.inf)
    alive = down.copy()
    for _ in range(steps):
        point = origin + dirs * t[:, :, None]
        inside = (np.abs(point[:, :, 0]) < CASE_HW + CELL) & (np.abs(point[:, :, 2]) < CASE_HD + CELL)
        below = board_sdf_above(point[:, :, 0], point[:, :, 1], point[:, :, 2]) <= 0
        crossed = alive & inside & below
        hit_t = np.where(crossed, t, hit_t)
        alive = alive & ~crossed
        t = np.where(alive, t + step, t)

    board_hit = np.isfinite(hit_t) & (hit_t < best_t)
    if board_hit.any():
        point = origin + dirs * hit_t[:, :, None]
        eps = 0.00025
        hx = board_height(point[:, :, 0] + eps, point[:, :, 2]) - board_height(point[:, :, 0] - eps, point[:, :, 2])
        hz = board_height(point[:, :, 0], point[:, :, 2] + eps) - board_height(point[:, :, 0], point[:, :, 2] - eps)
        n = np.stack([-hx, np.full_like(hx, 2 * eps), -hz], axis=2)
        n /= np.maximum(np.linalg.norm(n, axis=2, keepdims=True), 1e-9)
        normal[board_hit] = n[board_hit]
        albedo[board_hit] = np.array([0.102, 0.110, 0.133])
        rough[board_hit] = 0.60
        best_t = np.where(board_hit, hit_t, best_t)

    # Shading: the same three-point rig as the Swift scene.
    lights = [
        (np.array([-0.32, 0.78, 0.46]), np.array([1.0, 0.94, 0.86]), 1.00),
        (np.array([0.62, 0.42, 0.55]), np.array([0.74, 0.82, 1.00]), 0.26),
        (np.array([0.08, 0.30, -0.86]), np.array([0.86, 0.92, 1.00]), 0.38),
    ]
    view = -dirs
    colour = np.zeros((height, width, 3))
    for direction, tint, power in lights:
        ldir = direction / np.linalg.norm(direction)
        ndl = np.clip(np.sum(normal * ldir[None, None, :], axis=2), 0, 1)
        half = ldir[None, None, :] + view
        half /= np.maximum(np.linalg.norm(half, axis=2, keepdims=True), 1e-9)
        ndh = np.clip(np.sum(normal * half, axis=2), 0, 1)
        shininess = 2 / np.maximum(rough, 0.02) ** 2
        spec = np.power(ndh, shininess) * (1 - rough) * 0.9
        colour += (albedo * ndl[:, :, None] + spec[:, :, None]) * tint[None, None, :] * power

    sky = np.clip(normal[:, :, 1] * 0.5 + 0.5, 0, 1)
    colour += albedo * sky[:, :, None] * 0.12

    hit_any = np.isfinite(best_t)
    gradient = np.linspace(0.10, 0.04, height)[:, None, None] * np.array([0.9, 1.0, 1.2])[None, None, :]
    background = np.broadcast_to(gradient, (height, width, 3))
    image = np.where(hit_any[:, :, None], colour, background)

    image = np.clip(image, 0, None)
    image = image / (image + 1.0) * 1.22          # Reinhard
    image = np.clip(image, 0, 1) ** (1 / 2.2)     # gamma
    return (image * 255).astype(np.uint8)


def write_png(path: str, rgb: np.ndarray) -> None:
    height, width, _ = rgb.shape
    raw = b"".join(b"\x00" + rgb[y].tobytes() for y in range(height))

    def chunk(tag: bytes, data: bytes) -> bytes:
        return (struct.pack(">I", len(data)) + tag + data
                + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF))

    png = (b"\x89PNG\r\n\x1a\n"
           + chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0))
           + chunk(b"IDAT", zlib.compress(raw, 6))
           + chunk(b"IEND", b""))
    with open(path, "wb") as handle:
        handle.write(png)


def main(argv: list[str]) -> int:
    out = argv[1] if len(argv) > 1 else "board-preview.png"
    width = 420
    filled = 40
    for index, arg in enumerate(argv):
        if arg == "--width" and index + 1 < len(argv):
            width = int(argv[index + 1])
        if arg == "--filled" and index + 1 < len(argv):
            filled = int(argv[index + 1])
    image = render(width, filled)
    write_png(out, image)
    print(f"wrote {out} ({image.shape[1]}×{image.shape[0]})")
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))

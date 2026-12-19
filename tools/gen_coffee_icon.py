"""Genera la taza de café del enlace de donación (Options.lua, junto al botón del
Discord, abajo de la lista de categorías): una taza con su plato y dos hilos de vapor,
en los tonos del addon. El juego no trae una taza que se lea bien a 20 px.

Sale en Media/Options/Coffee.tga, 64x64 sin compresión, con alfa.

    python tools/gen_coffee_icon.py
"""
import math
import struct
from pathlib import Path

from gen_assistant_buttons import SS, mix

OUT = Path(__file__).resolve().parent.parent / "Media" / "Options" / "Coffee.tga"
SIZE = 64

CUP_TOP, CUP_BOTTOM = (250, 238, 214), (206, 182, 140)
COFFEE = (96, 54, 22)
STEAM = (236, 226, 206)
EDGE = (40, 24, 8)
OUTLINE = 2.2


def box_dist(x, y, cx, cy, hw, hh, r):
    # rectángulo redondeado (distancia con signo)
    qx, qy = abs(x - cx) - hw + r, abs(y - cy) - hh + r
    return math.hypot(max(qx, 0.0), max(qy, 0.0)) + min(max(qx, qy), 0.0) - r


def cup_dist(x, y):
    # el cuerpo se estrecha un poco hacia abajo
    t = max(0.0, min(1.0, (y + 2.0) / 22.0))
    hw = 15.0 - 3.0 * t
    return box_dist(x, y, -3.0, 9.0, hw, 11.0, 5.0)


def handle_dist(x, y):
    # anilla a la derecha del cuerpo
    return abs(math.hypot(x - 13.0, y - 7.5) - 6.0) - 2.6


def saucer_dist(x, y):
    # elipse aplastada bajo la taza
    return (math.hypot((x + 3.0) / 25.0, (y - 21.5) / 3.6) - 1.0) * 3.6


def steam_dist(x, y):
    d = 1e9
    for ox in (-9.0, 2.0):
        for i in range(24):
            t0, t1 = i / 24.0, (i + 1) / 24.0
            ya, yb = -6.0 - 22.0 * t0, -6.0 - 22.0 * t1
            xa = ox + 3.2 * math.sin(t0 * 2.0 * math.pi)
            xb = ox + 3.2 * math.sin(t1 * 2.0 * math.pi)
            dx, dy = xb - xa, yb - ya
            k = max(0.0, min(1.0, ((x - xa) * dx + (y - ya) * dy) / (dx * dx + dy * dy)))
            d = min(d, math.hypot(x - (xa + k * dx), y - (ya + k * dy)))
    return d - 2.2


def sample(x, y):
    body = min(cup_dist(x, y), handle_dist(x, y), saucer_dist(x, y))
    if body <= 0:
        # la superficie del café, arriba del cuerpo
        if cup_dist(x, y) <= 0 and y < 0.5 and abs(x + 3.0) < 12.0:
            return COFFEE, 1.0
        return mix(CUP_TOP, CUP_BOTTOM, max(0.0, min(1.0, (y + 2.0) / 26.0))), 1.0
    st = steam_dist(x, y)
    if st <= 0:
        return STEAM, 0.85
    if min(body, st) <= OUTLINE:
        return EDGE, 1.0
    return (0, 0, 0), 0.0


def render():
    pixels = []
    for py in range(SIZE):
        for px in range(SIZE):
            r = g = b = a = 0.0
            for sy in range(SS):
                for sx in range(SS):
                    x = px + (sx + 0.5) / SS - SIZE / 2
                    y = py + (sy + 0.5) / SS - SIZE / 2
                    (cr, cg, cb), ca = sample(x, y)
                    r, g, b, a = r + cr * ca, g + cg * ca, b + cb * ca, a + ca
            if a > 0:
                r, g, b = r / a, g / a, b / a
            a = a / (SS * SS)
            pixels.append((int(r + 0.5), int(g + 0.5), int(b + 0.5), int(a * 255 + 0.5)))
    return pixels


def write_tga(path, pixels):
    # Sin compresión, 32 bits, origen arriba a la izquierda
    header = struct.pack("<BBBHHBHHHHBB", 0, 0, 2, 0, 0, 0, 0, 0, SIZE, SIZE, 32, 0x28)
    body = bytearray()
    for r, g, b, a in pixels:
        body += bytes((b, g, r, a))
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(header + bytes(body))


def main():
    write_tga(OUT, render())
    print("escrito", OUT)


if __name__ == "__main__":
    main()

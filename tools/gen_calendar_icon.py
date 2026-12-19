"""Genera el icono del calendario de lotes de Ganar dinero (EarnUI.lua, botón de la
cabecera): una hoja de calendario con la franja roja arriba, dos anillas y la hoja
color crema. El número del día lo pone el addon encima (FontString).

Sale en Media/Earn/Calendar.tga, 64x64 (sin compresión, con alfa). Antes se dibujaba
con texturas planas dentro del botón y el número se salía de la hoja (Bruno, 14-12).
Sin dependencias: se dibuja a mano con supermuestreo.

    python tools/gen_calendar_icon.py
"""
import struct
from pathlib import Path

OUT = Path(__file__).resolve().parent.parent / "Media" / "Earn"
SIZE = 64
SS = 4

OUTLINE = (40, 22, 12)
PAGE_TOP, PAGE_BOTTOM = (250, 246, 234), (214, 204, 182)
RED_TOP, RED_BOTTOM = (214, 52, 36), (138, 18, 10)
RING, RING_HI = (70, 62, 56), (200, 196, 190)
SHADOW = (0, 0, 0)

# Hoja: de x0..x1, y0..y1 (en píxeles de 64), esquinas redondeadas
X0, X1, Y0, Y1, R = 6, 58, 9, 59, 7
BAND = 25  # la franja roja llega hasta aquí


def rounded(x, y, x0, y0, x1, y1, r):
    cx = min(max(x, x0 + r), x1 - r)
    cy = min(max(y, y0 + r), y1 - r)
    return (x - cx) ** 2 + (y - cy) ** 2 <= r * r and x0 <= x <= x1 and y0 <= y <= y1


def mix(a, b, t):
    return tuple(a[i] + (b[i] - a[i]) * t for i in range(3))


def sample(x, y):
    """Color y alfa (0-1) del punto (x, y), de delante hacia atrás."""
    # Anillas: dos barras verticales que asoman por arriba de la hoja
    for rx in (20, 44):
        if abs(x - rx) <= 3 and 4 <= y <= 15:
            t = (x - (rx - 3)) / 6
            return mix(RING_HI, RING, abs(t - 0.35) * 1.5), 1.0
    if rounded(x, y, X0, Y0, X1, Y1, R):
        inner = rounded(x, y, X0 + 2, Y0 + 2, X1 - 2, Y1 - 2, R - 2)
        if not inner:
            return OUTLINE, 1.0
        if y <= BAND:
            c = mix(RED_TOP, RED_BOTTOM, (y - Y0) / (BAND - Y0))
            if y >= BAND - 1.5:
                c = mix(c, OUTLINE, 0.6)
            # agujeros de las anillas
            for rx in (20, 44):
                if (x - rx) ** 2 + (y - 15) ** 2 <= 9:
                    return (60, 10, 6), 1.0
            return c, 1.0
        return mix(PAGE_TOP, PAGE_BOTTOM, (y - BAND) / (Y1 - BAND)), 1.0
    # Sombra suave abajo a la derecha
    if rounded(x - 2, y - 2, X0, Y0, X1, Y1, R):
        return SHADOW, 0.35
    return (0, 0, 0), 0.0


def render():
    pixels = []
    for py in range(SIZE):
        for px in range(SIZE):
            acc = [0.0, 0.0, 0.0]
            alpha = 0.0
            for sy in range(SS):
                for sx in range(SS):
                    c, a = sample(px + (sx + 0.5) / SS, py + (sy + 0.5) / SS)
                    for i in range(3):
                        acc[i] += c[i] * a
                    alpha += a
            n = SS * SS
            if alpha > 0:
                r, g, b = (acc[i] / alpha for i in range(3))
            else:
                r = g = b = 0
            pixels.append((int(r + 0.5), int(g + 0.5), int(b + 0.5), int(alpha / n * 255 + 0.5)))
    return pixels


def write_tga(path, pixels):
    # Sin compresión, 32 bits, origen arriba a la izquierda (descriptor 0x28)
    header = struct.pack("<BBBHHBHHHHBB", 0, 0, 2, 0, 0, 0, 0, 0, SIZE, SIZE, 32, 0x28)
    body = bytearray()
    for r, g, b, a in pixels:
        body += bytes((b, g, r, a))
    path.write_bytes(header + bytes(body))


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    write_tga(OUT / "Calendar.tga", render())
    print("escrito", OUT / "Calendar.tga")


if __name__ == "__main__":
    main()

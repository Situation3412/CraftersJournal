"""Monta las imágenes de Novedades con el estilo de marketing (como la de Investments de la 0.66).

Cada página: marco dorado sobre fondo oscuro, arriba «CRAFTER'S JOURNAL · v0.79 · NEW TAB», el
título grande en dorado, la captura del juego enmarcada en el centro y, abajo, tres frases cortas
separadas por rombos. Los textos van en inglés (la imagen es la misma en todos los idiomas; la
novedad lleva además su título traducido).

Las capturas salen de tools/whatsnew/shots/ (recortes de capturas del juego, PNG) y las páginas se
escriben en tools/whatsnew/<nombre>.png (1600x1070). Después, para el addon:

    python tools/make_whatsnew.py
    python tools/gen_whatsnew_images.py        (TGA en Media/WhatsNew/ e imprime w y h)

Necesita Pillow. Letra: Palatino Linotype de Windows (como tools/make_marketing.ps1).
"""
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = Path(__file__).resolve().parent.parent
SHOTS = ROOT / "tools" / "whatsnew" / "shots"
OUT = ROOT / "tools" / "whatsnew"
W, H = 1600, 1070
FONTS = Path(r"C:\Windows\Fonts")
GOLD_LIGHT, GOLD, GOLD_DARK = (255, 236, 170), (232, 190, 92), (170, 118, 32)
CREAM = (236, 226, 204)
BG_CENTER, BG_EDGE = (54, 43, 33), (10, 7, 5)
DOT = "\u00b7"

# Recortes de las capturas del juego (2560x1440, carpeta Screenshots de WoW Forever) a shots/:
# nombre -> (captura, (x0, y0, x1, y1)). Con --cut se vuelven a cortar (solo en el PC de Bruno)
SCREENSHOTS = Path(r"C:\Program Files (x86)\World of Warcraft\_forever_\Screenshots")
CUTS = {
    "app-header.png": ("WoWScrnShot_121926_105917.jpg", (798, 146, 1825, 445)),
    "farming.png": ("WoWScrnShot_121926_105917.jpg", (802, 270, 1820, 888)),
    "farm-spot.png": ("WoWScrnShot_121926_105931.jpg", (824, 396, 1790, 850)),
    "farm-run.png": ("WoWScrnShot_121926_105944.jpg", (824, 548, 1800, 850)),
    "make-money.png": ("WoWScrnShot_121926_105951.jpg", (824, 280, 1800, 840)),
    "session.png": ("WoWScrnShot_121926_113535.jpg", (20, 0, 388, 512)),
}

# Las páginas de la 0.79.0, en el orden en que salen. shots: los recortes de shots/ (varios, uno
# bajo otro); eyebrow: la línea pequeña de arriba; foot: tres frases cortas; app: la etiqueta de
# precios de la app y su tooltip sobre la cabecera (ver app_overlay)
PAGES = [
    {"name": "App", "shots": ["app-header.png"], "eyebrow": "FREE WINDOWS APP", "app": True,
     "title": "Scan less with the app",
     "foot": ["The latest scan any player uploaded", "Of your own Auction House", "Recent? No need to scan"]},
    {"name": "Farming", "shots": ["farming.png"], "eyebrow": "NEW TAB",
     "title": "Where to farm gold",
     "foot": ["Spots with their gold per hour", "What drops, and what it's worth", "Dungeons too"]},
    {"name": "Session", "shots": ["session.png"], "eyebrow": "FARMING",
     "title": "Your farm, live",
     "side": [("Gold per hour", "At the addon's prices, as you loot"),
              ("Mobs, items and total", "Every kill counted, with mobs per hour"),
              ("In dungeons too", "With your resets and instances in the last hour"),
              ("/cj farm", "Opens the panel anywhere")],
     "foot": ["Press \"Let's farm!\"", "Loot as usual", "Save the run when you finish"]},
    {"name": "FarmSpot", "shots": ["farm-spot.png", "farm-run.png"], "eyebrow": "FARMING",
     "title": "Every spot, on the map",
     "foot": ["Where you really killed", "Every run, item by item", "Gold and mobs per hour"]},
    {"name": "MakeMoney", "shots": ["make-money.png"], "eyebrow": "MAKE MONEY",
     "title": "Craft what really sells",
     "foot": ["Profit at the usual price", "Only what pays today and always", "You never overpay"]},
]

# La etiqueta de la cabecera y el tooltip de la app (los textos de Locales/enUS.lua). La captura
# dice «your scan»: se escribe encima «from the app», con el mismo verde, y el tooltip debajo
LABEL_BOX = (600, 74, 817, 98)  # (en app-header.png) dónde está «Prices: your scan · 5 min ago»
LABEL = "Prices: from the app \u00b7 5 min ago"
TIP_TITLE = "Prices from the Crafter's Journal app"
TIP_TEXT = "The Windows app brings you the latest full scan of this Auction House shared by another player. 41,236 items."


def cut():
    SHOTS.mkdir(parents=True, exist_ok=True)
    for name, (src, box) in CUTS.items():
        Image.open(SCREENSHOTS / src).convert("RGB").crop(box).save(SHOTS / name)
        print("ok", SHOTS / name)


def wrap(draw, text, fnt, width):
    lines, line = [], ""
    for word in text.split():
        t = (line + " " + word).strip()
        if draw.textlength(t, font=fnt) <= width:
            line = t
        else:
            lines.append(line)
            line = word
    return lines + [line]


def app_overlay(img):
    """«Prices: from the app» en la cabecera y, debajo, su tooltip, como en el juego."""
    d = ImageDraw.Draw(img, "RGBA")
    x0, y0, x1, y1 = LABEL_BOX
    d.rectangle(LABEL_BOX, fill=img.getpixel((x0 - 4, y0 + 2)))
    lf = font("seguisb.ttf", 14)
    w = d.textlength(LABEL, font=lf)
    d.text((x1 - w, y0 + 1), LABEL, font=lf, fill=(64, 255, 64))
    tf, sf = font("seguisb.ttf", 16), font("segoeui.ttf", 15)
    tw = 330
    lines = wrap(d, TIP_TEXT, sf, tw - 24)
    th = 14 + 22 + len(lines) * 20 + 10
    tx, ty = int(x1 - w / 2 - tw / 2), y1 + 8
    d.rounded_rectangle((tx, ty, tx + tw, ty + th), 5, fill=(6, 8, 14, 238), outline=(150, 150, 160, 255), width=2)
    d.text((tx + 12, ty + 10), TIP_TITLE, font=tf, fill=(255, 209, 0))
    for i, ln in enumerate(lines):
        d.text((tx + 12, ty + 36 + i * 20), ln, font=sf, fill=(204, 204, 204))
    return img


def stack(names, app=False):
    """Los recortes, uno bajo otro, centrados (con 14 px entre ellos, del fondo de la ventana)."""
    ims = [Image.open(SHOTS / n).convert("RGB") for n in names]
    if app:
        ims[0] = app_overlay(ims[0])
    if len(ims) == 1:
        return ims[0]
    gap = 14
    w = max(i.width for i in ims)
    h = sum(i.height for i in ims) + gap * (len(ims) - 1)
    out = Image.new("RGB", (w, h), (30, 24, 17))
    y = 0
    for i in ims:
        out.paste(i, ((w - i.width) // 2, y))
        y += i.height + gap
    return out


def font(name, size):
    return ImageFont.truetype(str(FONTS / name), size)


def background():
    """Fondo oscuro con una luz cálida arriba, en el centro."""
    small = Image.new("RGB", (160, 107))
    px = small.load()
    cx, cy = 80, 30
    for y in range(107):
        for x in range(160):
            d = min(1.0, (((x - cx) / 110) ** 2 + ((y - cy) / 85) ** 2) ** 0.5)
            px[x, y] = tuple(int(BG_CENTER[i] * (1 - d) + BG_EDGE[i] * d) for i in range(3))
    return small.resize((W, H), Image.BICUBIC)


def frame(draw):
    """Dos filetes dorados alrededor, como en la de Investments."""
    draw.rectangle((14, 14, W - 15, H - 15), outline=GOLD_DARK + (255,), width=3)
    draw.rectangle((24, 24, W - 25, H - 25), outline=(92, 66, 26, 255), width=1)


def spaced(draw, xy, text, fnt, fill, spacing, anchor_center=True):
    """Texto con letras separadas (la línea de arriba), centrado en x."""
    widths = [draw.textlength(c, font=fnt) for c in text]
    total = sum(widths) + spacing * (len(text) - 1)
    x, y = xy
    if anchor_center:
        x -= total / 2
    for c, w in zip(text, widths):
        draw.text((x, y), c, font=fnt, fill=fill)
        x += w + spacing


def gold_text(img, cx, y, text, fnt):
    """Título dorado con degradado vertical y sombra."""
    d = ImageDraw.Draw(img)
    w = d.textlength(text, font=fnt)
    asc, desc = fnt.getmetrics()
    h = asc + desc
    x = int(cx - w / 2)
    shadow = Image.new("L", img.size, 0)
    ImageDraw.Draw(shadow).text((x + 3, y + 5), text, font=fnt, fill=200)
    shadow = shadow.filter(ImageFilter.GaussianBlur(4))
    img.paste((0, 0, 0), (0, 0), shadow)
    mask = Image.new("L", img.size, 0)
    ImageDraw.Draw(mask).text((x, y), text, font=fnt, fill=255)
    grad = Image.new("RGB", img.size)
    gd = ImageDraw.Draw(grad)
    for yy in range(y, y + h + 1):
        t = min(1.0, max(0.0, (yy - y - asc * 0.15) / (asc * 0.95)))
        c = tuple(int(GOLD_LIGHT[i] * (1 - t) + GOLD_DARK[i] * t) for i in range(3))
        gd.line((0, yy, W, yy), fill=c)
    img.paste(grad, (0, 0), mask)
    return y + h


def rule(img, y, half):
    """Línea dorada fina bajo el título, que se desvanece por los lados."""
    d = ImageDraw.Draw(img, "RGBA")
    cx = W // 2
    for i in range(-half, half):
        a = int(220 * (1 - abs(i) / half) ** 0.8)
        d.point((cx + i, y), fill=GOLD + (a,))
        d.point((cx + i, y + 1), fill=GOLD_DARK + (a // 2,))


def cutout(s):
    """El panel sin el paisaje de alrededor (la nieve de Tanaris en las esquinas): se pinta
    del color del fondo de la página desde los bordes, solo lo que se parece al paisaje."""
    s = s.convert("RGB")
    w, h = s.size
    seeds = [(x, 0) for x in range(0, w, 12)] + [(x, h - 1) for x in range(0, w, 12)]
    seeds += [(0, y) for y in range(0, h, 12)] + [(w - 1, y) for y in range(0, h, 12)]
    for x, y in seeds:
        r, g, b = s.getpixel((x, y))
        if b > 150 and r > 110:  # (nieve o cielo claro, no el marco oscuro del panel)
            ImageDraw.floodfill(s, (x, y), (31, 24, 17), thresh=70)
    return s


def shot(img, s, box, framed=True):
    """La captura, lo más grande que cabe en `box`, con sombra y marco dorado."""
    bx0, by0, bx1, by1 = box
    k = min((bx1 - bx0) / s.width, (by1 - by0) / s.height)
    sw, sh = int(s.width * k), int(s.height * k)
    s = s.resize((sw, sh), Image.LANCZOS)
    x, y = bx0 + (bx1 - bx0 - sw) // 2, by0 + int((by1 - by0 - sh) * 0.4)  # (algo más arriba: cerca del título)
    shadow = Image.new("L", img.size, 0)
    ImageDraw.Draw(shadow).rectangle((x - 6, y + 4, x + sw + 6, y + sh + 18), fill=210)
    shadow = shadow.filter(ImageFilter.GaussianBlur(16))
    img.paste((0, 0, 0), (0, 0), shadow)
    if not framed:
        img.paste(s, (x, y))
        return
    img.paste(s, (x, y))
    d = ImageDraw.Draw(img)
    d.rectangle((x - 3, y - 3, x + sw + 2, y + sh + 2), outline=GOLD, width=3)
    d.rectangle((x - 6, y - 6, x + sw + 5, y + sh + 5), outline=(70, 50, 22), width=2)


def footer(img, y, parts):
    """Las tres frases de abajo, separadas por rombos dorados."""
    d = ImageDraw.Draw(img)
    fnt = font("pala.ttf", 30)
    gap, dia = 26, 9
    widths = [d.textlength(p, font=fnt) for p in parts]
    total = sum(widths) + (len(parts) - 1) * (2 * gap + 2 * dia)
    x = W / 2 - total / 2
    for i, (p, w) in enumerate(zip(parts, widths)):
        d.text((x, y), p, font=fnt, fill=CREAM)
        x += w
        if i < len(parts) - 1:
            cx, cy = x + gap + dia, y + 17
            d.polygon([(cx, cy - dia), (cx + dia, cy), (cx, cy + dia), (cx - dia, cy)], fill=GOLD_LIGHT)
            x += 2 * gap + 2 * dia


def side(img, x, y, items):
    """A la derecha de una captura estrecha: rombo dorado, título en dorado y una línea."""
    d = ImageDraw.Draw(img)
    tf, sf = font("palab.ttf", 40), font("pala.ttf", 28)
    for title, text in items:
        dia = 10
        d.polygon([(x, y + 22 - dia), (x + dia, y + 22), (x, y + 22 + dia), (x - dia, y + 22)], fill=GOLD_LIGHT)
        d.text((x + 28, y), title, font=tf, fill=GOLD)
        d.text((x + 28, y + 52), text, font=sf, fill=CREAM)
        y += 140


def page(p, version):
    img = background()
    frame(ImageDraw.Draw(img, "RGBA"))
    d = ImageDraw.Draw(img)
    spaced(d, (W / 2, 46), f"CRAFTER'S JOURNAL  {DOT}  v{version}  {DOT}  {p['eyebrow']}",
           font("pala.ttf", 28), GOLD, 2)
    bottom = gold_text(img, W / 2, 84, p["title"], font("palab.ttf", 86))
    rule(img, bottom + 8, 430)
    if p.get("side"):
        # (una captura estrecha, el panel: a la izquierda, y a la derecha lo que hace)
        shot(img, cutout(stack(p["shots"])), (150, bottom + 46, 760, H - 132), framed=False)
        side(img, 820, bottom + 110, p["side"])
    else:
        shot(img, stack(p["shots"], p.get("app")), (150, bottom + 46, W - 150, H - 132))
    footer(img, H - 92, p["foot"])
    out = OUT / (p["name"] + ".png")
    img.save(out)
    print("ok", out)


def main():
    version = "0.79"
    if "--cut" in sys.argv:
        cut()
    only = set(a for a in sys.argv[1:] if not a.startswith("--"))
    for p in PAGES:
        if not only or p["name"] in only:
            page(p, version)


if __name__ == "__main__":
    main()

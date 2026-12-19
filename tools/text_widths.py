"""Ancho estimado de los textos del addon en los 4 idiomas (fit-ui-texts).

Mide con Arial de Windows un 12 % más ancha (como la letra del juego) para ver si un texto
cabe en su caja sin cortarse en ningún idioma. Es una estimación: la letra del juego, y la
de cada jugador si la cambia, varía unos píxeles; deja aire.

  python tools/text_widths.py key "Empezar ruta" 12        el texto en cada idioma, en px (letra de 12)
  python tools/text_widths.py fit "Empezar ruta" 116 12    ¿cabe en 116 px? (código 1 si no)
  python tools/text_widths.py candidates                   textos del código que en alemán, francés
                                                           o ruso son mucho más anchos que en español
                                                           e inglés (para repasar dónde se usan)

Letra: 12 = GameFontNormal / Highlight; 10 = las Small; 16 = Large; 20 = Huge. Un %s
cuenta como 8 letras y un %d como 4 cifras. Necesita Pillow (pip install pillow).
"""
import glob
import os
import re
import sys

from PIL import ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
LANGS = ["en", "de", "fr", "ru"]
FILES = {"en": "enUS", "de": "deDE", "fr": "frFR", "ru": "ruRU"}
STR = r'"((?:[^"\\]|\\.)*)"'
PAIR = re.compile(r'^\s*\[' + STR + r'\]\s*=\s*' + STR + r'\s*,', re.M)
FONT_FILE = os.path.join(os.environ.get("WINDIR", r"C:\Windows"), "Fonts", "arial.ttf")
WIDER = 1.12  # la letra del juego es algo más ancha que Arial


def unescape(s):
    return s.replace('\\"', '"').replace("\\n", "\n").replace("\\\\", "\\")


def load_locales():
    loc = {}
    for lang in LANGS:
        path = os.path.join(ROOT, "Locales", FILES[lang] + ".lua")
        text = open(path, encoding="utf-8").read()
        loc[lang] = {unescape(k): unescape(v) for k, v in PAIR.findall(text)}
    return loc


LOC = load_locales()
FONT = ImageFont.truetype(FONT_FILE, 100)


def plain(s):
    s = re.sub(r"\|c[0-9a-fA-F]{8}", "", s).replace("|r", "")
    s = re.sub(r"\|T[^|]*\|t", "WW", s)  # un icono
    s = re.sub(r"%[-0-9.]*d", "1234", s)
    s = re.sub(r"%[-0-9.]*s", "Xxxxxxxx", s)
    return s.replace("%%", "%")


def width(text, px=12):
    return max(FONT.getlength(line) for line in plain(text).split("\n")) * px / 100 * WIDER


def translate(key, lang):
    """Como ES.L: sin traducción, en alemán, francés y ruso sale el inglés."""
    if lang == "es":
        return key
    v = LOC[lang].get(key)
    if v is None and lang != "en":
        v = LOC["en"].get(key)
    return key if v is None else v


def widths(key, px):
    return {lang: width(translate(key, lang), px) for lang in ["es"] + LANGS}


def candidates():
    used = {}
    for path in glob.glob(os.path.join(ROOT, "*.lua")):
        name = os.path.basename(path)
        for i, line in enumerate(open(path, encoding="utf-8").read().split("\n")):
            if line.strip().startswith("--") or re.search(r"AddLine|AddDoubleLine|Print\(", line):
                continue
            for k in re.findall(r"L\[" + STR + r"\]", line):
                used.setdefault(unescape(k), []).append(f"{name}:{i + 1}")
    rows = []
    for key, where in used.items():
        if len(plain(key)) > 45:
            continue  # los largos van en tooltips o en varias líneas
        w = widths(key, 12)
        base = max(w["es"], w["en"])
        worst = max(LANGS[1:], key=lambda lang: w[lang])
        if w[worst] - base > 10 and w[worst] > base * 1.12:
            rows.append((w[worst] - base, key, worst, where))
    for extra, key, worst, where in sorted(rows, reverse=True):
        print(f"+{extra:4.0f} px ({worst}) {key!r} -> {translate(key, worst)!r}  {', '.join(where[:3])}")


def main(argv):
    if len(argv) >= 2 and argv[0] == "key":
        px = float(argv[2]) if len(argv) > 2 else 12
        for lang, w in widths(argv[1], px).items():
            print(f"{lang}  {w:5.0f} px  {translate(argv[1], lang)}")
        return 0
    if len(argv) >= 3 and argv[0] == "fit":
        box, px = float(argv[2]), float(argv[3]) if len(argv) > 3 else 12
        bad = 0
        for lang, w in widths(argv[1], px).items():
            ok = w <= box
            bad += not ok
            print(f"{'ok   ' if ok else 'CORTA'} {lang}  {w:5.0f} / {box:.0f} px  {translate(argv[1], lang)}")
        return 1 if bad else 0
    if argv[:1] == ["candidates"]:
        candidates()
        return 0
    print(__doc__)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))

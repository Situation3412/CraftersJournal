"""Genera el precio de venta al vendedor de todos los objetos para la web
(CraftersJournal-Services/server/src/data/item-sell-prices.json, farm-sell-price-table).

La web valora lo que no está en la AH a precio de vendedor, como el addon (Farm.ItemValue, con el
precio del juego). El addon 0.80.0+ sube ese precio con cada despojo; esta tabla cubre lo que aún no
ha subido nadie (los azules de mazmorra de quien farmea con un addon anterior).

Fuentes, de menos a más prioridad:
  * CMaNGOS classic-db (GPL-2.0, https://github.com/cmangos/classic-db, Full_DB/ClassicDB_*.sql.gz):
    item_template.SellPrice, la misma que usan gen_containers.py y extract_cmangos.py.
  * El ItemSparse del cliente de Forever en wago.tools (https://wago.tools/db2/ItemSparse/csv?build=<build>):
    SellPrice de lo que Forever cambió o añadió. El de tools/wago está recortado: hace falta el completo.
Lo que no está en ninguna (los objetos nuevos de Forever que el cliente no trae) se queda fuera.

Uso:  python -I tools/gen_sell_prices.py <ClassicDB_*.sql.gz> <ItemSparse.csv completo> --services <CraftersJournal-Services>
"""
import csv
import gzip
import json
import re
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
from gen_containers import tuples  # noqa: E402


def from_cmangos(path):
    cols, rows, cur = [], [], None
    with gzip.open(path, "rt", encoding="utf-8", errors="replace") as fh:
        for line in fh:
            m = re.match(r"CREATE TABLE `(\w+)`", line)
            if m:
                cur = m.group(1)
                continue
            if cur == "item_template" and line.strip().startswith("`") and not rows:
                cols.append(line.strip().split("`")[1].lower())
            if line.startswith("INSERT INTO `item_template`"):
                rows.extend(tuples(line[line.index("VALUES") + 6:]))
    ie, isell = cols.index("entry"), cols.index("sellprice")
    return {int(r[ie]): int(r[isell]) for r in rows if r[isell].isdigit()}


def from_wago(path):
    with open(path, encoding="utf-8", newline="") as fh:
        return {int(r["ID"]): int(r["SellPrice"] or 0) for r in csv.DictReader(fh)}


def main(argv):
    if "--services" not in argv or len(argv) < 4:
        print(__doc__)
        return 2
    i = argv.index("--services")
    services = Path(argv[i + 1])
    args = argv[:i] + argv[i + 2:]
    sell = from_cmangos(args[0])
    n_cmangos = sum(1 for v in sell.values() if v > 0)
    wago = from_wago(args[1])
    sell.update(wago)  # (Forever manda: también un 0, lo que ya no se vende)
    prices = {str(k): v for k, v in sorted(sell.items()) if v > 0}
    dest = services / "server" / "src" / "data" / "item-sell-prices.json"
    data = {
        "_": "Generado por tools/gen_sell_prices.py del addon. No editar a mano.",
        "source": "CMaNGOS classic-db (GPL-2.0) item_template.SellPrice; WoW Forever client ItemSparse.SellPrice (wago.tools)",
        "prices": prices,
    }
    dest.write_text(json.dumps(data, separators=(",", ":")) + "\n", encoding="utf-8")
    print(f"{len(prices)} objetos con precio de vendedor (classic-db: {n_cmangos}, ItemSparse de Forever: {len(wago)}) -> {dest}")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))

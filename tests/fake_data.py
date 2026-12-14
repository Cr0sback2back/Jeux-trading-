"""Crée de fausses données de marché (prix, historiques, dividendes, actus, scénarios rétro)
pour tester le jeu sans accès à Yahoo Finance.  Usage : python tests/fake_data.py _site/data"""
import json, math, os, random, sys, time

OUT = sys.argv[1] if len(sys.argv) > 1 else "_site/data"
ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "scripts")
CATALOG = json.load(open(os.path.join(ROOT, "catalog.json"), encoding="utf-8"))
SCEN = json.load(open(os.path.join(ROOT, "scenarios.json"), encoding="utf-8"))
random.seed(1)
NOW = int(time.time())
os.makedirs(os.path.join(OUT, "history"), exist_ok=True)
os.makedirs(os.path.join(OUT, "scenarios"), exist_ok=True)
safe = lambda s: "".join(c if c.isalnum() else "_" for c in s)

assets = []
for i, a in enumerate(CATALOG):
    p = random.uniform(20, 900) if a["type"] == "stock" else 50000 if a["type"] == "crypto" else 7500
    daily = [[NOW - (260 - k) * 86400, round(p * (1 + 0.2 * math.sin(k / 20 + i)), 2)] for k in range(260)]
    intra = [[NOW - (100 - k) * 900, round(p * (1 + 0.01 * math.sin(k / 5 + i)), 2)] for k in range(100)]
    price = intra[-1][1]
    # Quelques fortes variations du jour pour tester les alertes
    prev = round(price / (1.07 if i % 25 == 3 else 0.93 if i % 25 == 4 else 1.01), 2)
    divs = [[NOW - 200 * 86400, round(p * 0.01, 2)], [NOW - 2 * 86400, round(p * 0.012, 2)]] if a["type"] == "stock" else []
    eu = a["s"].endswith(".PA") or a["s"] in ("^FCHI", "^GDAXI", "^STOXX50E") or a["s"].endswith("-EUR")
    assets.append({"symbol": a["s"], "name": a["name"], "type": a["type"], "region": a["region"], "idx": a["idx"], "desc": a["desc"],
                   "currency": "EUR" if eu else "USD", "price": price, "prevClose": prev, "time": NOW - 60,
                   "open": {"start": NOW - 3600 * 4, "end": NOW + 3600 * 4}, "spark": intra[-40:], "file": safe(a["s"]), "divs": divs})
    json.dump({"intraday": intra, "daily": daily}, open(os.path.join(OUT, "history", safe(a["s"]) + ".json"), "w"))
json.dump({"updated": NOW, "source": "faux", "fx": {"EUR": 1, "USD": 1.08, "GBP": 0.85, "JPY": 160}, "failed": [], "assets": assets},
          open(os.path.join(OUT, "prices.json"), "w"), ensure_ascii=False)
news = [{"t": "Le CAC 40 termine en hausse après les résultats", "s": "Test", "l": "https://example.com", "d": NOW - 3600, "tags": ["resultats"]}]
json.dump({"updated": NOW, "market": news, "bySym": {"MC.PA": news}, "earnings": {}}, open(os.path.join(OUT, "news.json"), "w"), ensure_ascii=False)

index = []
for sc in SCEN:
    n = 120
    days = [int(time.mktime(time.strptime(sc["start"], "%Y-%m-%d"))) + 43200 + k * 86400 for k in range(n)]
    sa = []
    for j, (s, name) in enumerate(sc["assets"]):
        base = 100 + 50 * j
        c = [round(base * (1 - 0.3 * math.sin(k / 25) + 0.05 * math.sin(k / 3 + j)), 2) for k in range(n)]
        cur = "EUR" if s.endswith((".PA", ".DE", "-EUR")) or s == "^FCHI" else "USD"
        sa.append({"s": s, "name": name, "cur": cur, "type": "index" if s.startswith("^") else "crypto" if s.endswith("-EUR") else "stock", "c": c})
    json.dump({"v": "test", "id": sc["id"], "ref": sc["ref"], "days": days, "fx": [1.1] * n, "assets": sa, "events": sc["events"]},
              open(os.path.join(OUT, "scenarios", sc["id"] + ".json"), "w"), ensure_ascii=False)
    index.append({k: sc[k] for k in ("id", "ic", "title", "start", "end", "pitch", "level", "ref")} | {"days": n, "n": len(sa)})
json.dump(index, open(os.path.join(OUT, "scenarios", "index.json"), "w"), ensure_ascii=False)
print("Fausses données écrites dans", OUT)

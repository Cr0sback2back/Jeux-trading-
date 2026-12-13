"""Prépare les scénarios du mode « Remonter le temps » (krach du Covid, crise de 2008…).
Pour chaque scénario de scripts/scenarios.json, télécharge les prix de clôture quotidiens de la période
(Yahoo Finance via yfinance) et écrit data/scenarios/<id>.json, plus data/scenarios/index.json.
Ces prix du passé ne changent plus : on réutilise les fichiers déjà publiés quand le scénario n'a pas changé."""
import hashlib, json, math, os, sys, time, urllib.request
from datetime import datetime, timezone

import pandas as pd
import yfinance as yf

OUT = os.path.join(sys.argv[1] if len(sys.argv) > 1 else "site/data", "scenarios")
SITE = os.environ.get("SITE_URL", "https://cr0sback2back.github.io/Jeux-trading-/")
HERE = os.path.dirname(os.path.abspath(__file__))
SCENARIOS = json.load(open(os.path.join(HERE, "scenarios.json"), encoding="utf-8"))
FORMAT = 1  # à augmenter si le format des fichiers change


def version(sc):
    return hashlib.sha1((str(FORMAT) + json.dumps(sc, sort_keys=True)).encode()).hexdigest()[:12]


def previous(sc):
    try:
        url = SITE.rstrip("/") + "/data/scenarios/%s.json?t=%d" % (sc["id"], time.time())
        with urllib.request.urlopen(url, timeout=20) as r:
            d = json.load(r)
        return d if d.get("v") == version(sc) else None
    except Exception:  # noqa: BLE001
        return None


def currency(s):
    return "EUR" if s.endswith((".PA", ".DE", ".AS", "-EUR")) or s in ("^FCHI", "^GDAXI", "^STOXX50E") else "USD"


def build(sc):
    syms = [s for s, _ in sc["assets"]]
    usd = any(currency(s) == "USD" for s in syms)
    dl = syms + (["EURUSD=X"] if usd else [])
    end = (pd.Timestamp(sc["end"]) + pd.Timedelta(days=1)).strftime("%Y-%m-%d")
    for i in range(3):
        try:
            df = yf.download(dl, start=sc["start"], end=end, interval="1d", group_by="ticker",
                             auto_adjust=False, actions=False, progress=False, threads=4)
            if df is not None and not df.empty:
                break
        except Exception as e:  # noqa: BLE001
            print("  essai", i + 1, sc["id"], e, file=sys.stderr)
        time.sleep(5 * (i + 1))
    else:
        raise RuntimeError("échec " + sc["id"])
    closes = {}
    for s in dl:
        try:
            col = df[s]["Close"] if isinstance(df.columns, pd.MultiIndex) else df["Close"]
        except KeyError:
            continue
        col = col.dropna()
        if len(col) > 10:
            col.index = [pd.Timestamp(t).tz_localize(None).normalize() if getattr(t, "tzinfo", None) else pd.Timestamp(t).normalize() for t in col.index]
            closes[s] = col[~col.index.duplicated(keep="last")]
    ref = sc["ref"]
    if ref not in closes:
        raise RuntimeError("indice de référence manquant " + ref)
    # Axe des jours : les jours de cotation de l'indice de référence
    days = closes[ref].index
    full = pd.DataFrame({s: c for s, c in closes.items()}).sort_index().ffill().bfill()
    table = full.reindex(days).ffill().bfill()
    fx = [round(float(x), 5) for x in table["EURUSD=X"]] if "EURUSD=X" in table else None
    assets = []
    for s, name in sc["assets"]:
        if s not in closes:
            print("  absent :", s, file=sys.stderr)
            continue
        # Une action qui n'existait pas encore au début (ex : entrée en bourse plus tard) est écartée
        if closes[s].index[0] > days[0] + pd.Timedelta(days=10):
            print("  trop récent :", s, file=sys.stderr)
            continue
        cur = currency(s)
        typ = "index" if s.startswith("^") else "crypto" if s.endswith("-EUR") else "stock"
        assets.append({"s": s, "name": name, "cur": cur, "type": typ,
                       "c": [round(float(v), 4) for v in table[s]]})
    stamps = [int(datetime(t.year, t.month, t.day, 12, tzinfo=timezone.utc).timestamp()) for t in days]
    return {"v": version(sc), "id": sc["id"], "ref": ref, "days": stamps, "fx": fx, "assets": assets}


def main():
    os.makedirs(OUT, exist_ok=True)
    index = []
    for sc in SCENARIOS:
        d = previous(sc)
        how = "réutilisé"
        if not d:
            try:
                d = build(sc)
                how = "téléchargé"
            except Exception as e:  # noqa: BLE001
                print("FAIL", sc["id"], e, file=sys.stderr)
                continue
        d["events"] = sc["events"]
        with open(os.path.join(OUT, sc["id"] + ".json"), "w") as f:
            json.dump(d, f, ensure_ascii=False, separators=(",", ":"))
        index.append({k: sc[k] for k in ("id", "ic", "title", "start", "end", "pitch", "level", "ref")} | {"days": len(d["days"]), "n": len(d["assets"])})
        print(f"{sc['id']} : {how}, {len(d['days'])} jours, {len(d['assets'])} actifs")
        time.sleep(1)
    with open(os.path.join(OUT, "index.json"), "w") as f:
        json.dump(index, f, ensure_ascii=False, separators=(",", ":"))


if __name__ == "__main__":
    main()

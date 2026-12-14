"""Récupère les prix (Yahoo Finance via yfinance, gratuit, sans clé) et écrit les fichiers lus par le jeu :
  data/prices.json         -> prix actuels de tous les actifs (petit fichier, relu chaque minute)
  data/history/<x>.json    -> graphiques détaillés d'un actif (chargés quand on ouvre sa fiche)
  data/daily.json          -> historique 1 an, réutilisé d'une exécution à l'autre pour limiter les requêtes
Lancé automatiquement par GitHub Actions."""
import json, math, os, re, sys, time, urllib.request
from datetime import datetime, timezone
from zoneinfo import ZoneInfo

import pandas as pd
import yfinance as yf

OUT = sys.argv[1] if len(sys.argv) > 1 else "site/data"
SITE = os.environ.get("SITE_URL", "https://cr0sback2back.github.io/Jeux-trading-/")
HERE = os.path.dirname(os.path.abspath(__file__))
CATALOG = json.load(open(os.path.join(HERE, "catalog.json"), encoding="utf-8"))
FX = {"USD": "EURUSD=X", "GBP": "EURGBP=X", "JPY": "EURJPY=X"}
DAILY_MAX_AGE = 6 * 3600  # on retélécharge l'historique 1 an toutes les 6 h
NOW = int(time.time())


def safe(sym):
    return re.sub(r"[^A-Za-z0-9]", "_", sym)


def ts(x):
    if x is None:
        return None
    return int(x.timestamp()) if hasattr(x, "timestamp") else int(x)


def noon(d):
    return int(datetime(d.year, d.month, d.day, 12, tzinfo=timezone.utc).timestamp())


def ok(v):
    return v is not None and not (isinstance(v, float) and math.isnan(v))


def intraday_points(close):
    close = close.dropna()
    idx = close.index
    if getattr(idx, "tz", None) is None:
        idx = idx.tz_localize("UTC")
    return [[int(t.timestamp()), round(float(v), 4)] for t, v in zip(idx, close.values) if ok(v)]


def daily_points(close, tz):
    close = close.dropna()
    out = []
    for t, v in zip(close.index, close.values):
        if not ok(v):
            continue
        d = t.tz_convert(tz).date() if getattr(t, "tzinfo", None) else t.date()
        out.append([noon(d), round(float(v), 4)])
    return out


def retry(fn, what, tries=3):
    for i in range(tries):
        try:
            r = fn()
            if r is not None and not getattr(r, "empty", False):
                return r
        except Exception as e:  # noqa: BLE001
            print("  essai", i + 1, what, e, file=sys.stderr)
        time.sleep(3 * (i + 1))
    raise RuntimeError(f"échec : {what}")


def bulk(symbols, actions=False, **kw):
    """Télécharge plusieurs actions d'un coup. Renvoie {symbole: tableau (Close, et Dividends si actions=True)}."""
    res = {}
    for i in range(0, len(symbols), 40):
        chunk = symbols[i:i + 40]
        df = retry(lambda: yf.download(chunk, group_by="ticker", auto_adjust=False, actions=actions,
                                       progress=False, threads=4, **kw), f"lot {chunk[0]}…")
        for s in chunk:
            try:
                sub = df[s] if isinstance(df.columns, pd.MultiIndex) else df
                if sub["Close"].dropna().size:
                    res[s] = sub
            except KeyError:
                pass
        time.sleep(1)
    return res


def dividend_points(sub, tz):
    """Dividendes versés (date de détachement, montant par action)."""
    if "Dividends" not in sub:
        return []
    out = []
    for t, v in sub["Dividends"].items():
        if ok(v) and float(v) > 0:
            d = t.tz_convert(tz).date() if getattr(t, "tzinfo", None) else t.date()
            out.append([noon(d), round(float(v), 4)])
    return out


def load_previous_daily():
    try:
        with urllib.request.urlopen(SITE.rstrip("/") + "/data/daily.json?t=%d" % NOW, timeout=20) as r:
            d = json.load(r)
        print("Historique précédent récupéré (%d actifs, il y a %d min)" % (len(d["series"]), (NOW - d["updated"]) // 60))
        return d
    except Exception as e:  # noqa: BLE001
        print("Pas d'historique précédent :", e)
        return None


def main():
    os.makedirs(os.path.join(OUT, "history"), exist_ok=True)
    fx = {"EUR": 1}
    for cur, sym in FX.items():
        try:
            df = retry(lambda: yf.Ticker(sym).history(period="5d", interval="1d"), sym)
            fx[cur] = round(float(df["Close"].dropna().iloc[-1]), 6)
        except Exception as e:  # noqa: BLE001
            print("FX", cur, e, file=sys.stderr)

    prev = load_previous_daily()
    # (on retélécharge aussi si l'ancien fichier n'avait pas encore les dividendes)
    fresh_daily = not prev or "divs" not in prev or NOW - prev.get("updated", 0) > DAILY_MAX_AGE
    daily_store = {} if fresh_daily else prev["series"]
    div_store = {} if fresh_daily else prev["divs"]

    singles = [a for a in CATALOG if a["type"] != "stock"]
    stocks = [a for a in CATALOG if a["type"] == "stock"]
    quotes, failed = {}, []

    # 1) Indices et cryptos : un par un (on a besoin des horaires d'ouverture fournis par Yahoo)
    meta_by = {}
    for a in singles:
        s = a["s"]
        try:
            tk = yf.Ticker(s)
            intra = intraday_points(retry(lambda: tk.history(period="5d", interval="15m", auto_adjust=False), s)["Close"])
            meta = dict(tk.history_metadata or {})
            meta_by[s] = meta
            tz = meta.get("exchangeTimezoneName") or "UTC"
            if fresh_daily or s not in daily_store:
                df = retry(lambda: tk.history(period="1y", interval="1d", auto_adjust=False), s + " 1an")
                daily_store[s] = daily_points(df["Close"], ZoneInfo(tz))
            tp = (meta.get("currentTradingPeriod") or {}).get("regular") or {}
            div = 100.0 if meta.get("currency") == "GBp" else 1.0
            quotes[s] = dict(a=a, intra=intra, tz=tz, currency="GBP" if div == 100 else (meta.get("currency") or "EUR"),
                             price=(meta.get("regularMarketPrice") or intra[-1][1]), div=div,
                             time=ts(meta.get("regularMarketTime")) or intra[-1][0],
                             open={"start": ts(tp["start"]), "end": ts(tp["end"])} if tp.get("start") is not None else None)
            print("ok", s)
        except Exception as e:  # noqa: BLE001
            failed.append(s)
            print("FAIL", s, e, file=sys.stderr)
        time.sleep(0.3)
    if len(quotes) < len(singles) / 2:
        sys.exit("Yahoo Finance ne répond pas, on arrête.")

    # 2) Actions : téléchargées par lots
    syms = [a["s"] for a in stocks]
    intra_all = {s: sub["Close"] for s, sub in bulk(syms, period="5d", interval="15m").items()}
    need_daily = [s for s in syms if fresh_daily or s not in daily_store]
    if need_daily:
        for s, sub in bulk(need_daily, actions=True, period="1y", interval="1d").items():
            tz = ZoneInfo("Europe/Paris" if s.endswith((".PA", ".AS")) else "America/New_York")
            daily_store[s] = daily_points(sub["Close"], tz)
            div_store[s] = dividend_points(sub, tz)
    ref_fr, ref_us = quotes.get("^FCHI"), quotes.get("^GSPC")
    for a in stocks:
        s = a["s"]
        if s not in intra_all:
            failed.append(s)
            print("FAIL", s, file=sys.stderr)
            continue
        eu = s.endswith((".PA", ".AS"))
        intra = intraday_points(intra_all[s])
        ref = ref_fr if eu else ref_us
        quotes[s] = dict(a=a, intra=intra, tz="Europe/Paris" if eu else "America/New_York",
                         currency="EUR" if eu else "USD", price=intra[-1][1], div=1.0, time=intra[-1][0],
                         open=ref["open"] if ref else None)

    # 3) Assemblage
    assets = []
    for a in CATALOG:
        q = quotes.get(a["s"])
        if not q:
            continue
        tz, div = ZoneInfo(q["tz"]), q["div"]
        intra = [[t, round(v / div, 4)] for t, v in q["intra"]]
        price = round(float(q["price"]) / div, 4)
        daily = [[t, round(v / div, 4)] for t, v in daily_store.get(a["s"], [])] if div != 1 else list(daily_store.get(a["s"], []))
        today = datetime.fromtimestamp(q["time"], tz).date()
        prev_close = next((v for t, v in reversed(daily) if datetime.fromtimestamp(t, timezone.utc).date() < today), None)
        # Met à jour la bougie du jour dans l'historique
        if daily and datetime.fromtimestamp(daily[-1][0], timezone.utc).date() == today:
            daily[-1][1] = price
        elif a["type"] == "crypto" or not q["open"] or q["open"]["start"] <= q["time"]:
            daily.append([noon(today), price])
        if div == 1:
            daily_store[a["s"]] = daily
        last_day = datetime.fromtimestamp(intra[-1][0], tz).date() if intra else today
        session = [p for p in intra if (p[0] >= intra[-1][0] - 86400 if a["type"] == "crypto" else datetime.fromtimestamp(p[0], tz).date() == last_day)]
        step = max(1, math.ceil(len(session) / 40))
        spark = session[::step]
        if session and spark[-1] != session[-1]:
            spark.append(session[-1])
        assets.append({"symbol": a["s"], "name": a["name"], "type": a["type"], "region": a["region"], "idx": a["idx"],
                       "desc": a["desc"], "currency": q["currency"], "price": price, "prevClose": prev_close,
                       "time": q["time"], "open": q["open"], "spark": spark, "file": safe(a["s"]),
                       "divs": div_store.get(a["s"], [])[-6:]})
        with open(os.path.join(OUT, "history", safe(a["s"]) + ".json"), "w") as f:
            json.dump({"intraday": intra, "daily": daily[-260:]}, f, separators=(",", ":"))

    if len(assets) < len(CATALOG) / 2:
        sys.exit(f"Trop d'échecs ({len(failed)}), on n'écrit rien.")
    with open(os.path.join(OUT, "prices.json"), "w") as f:
        json.dump({"updated": NOW, "source": "Yahoo Finance", "fx": fx, "failed": failed, "assets": assets}, f, ensure_ascii=False, separators=(",", ":"))
    with open(os.path.join(OUT, "daily.json"), "w") as f:
        json.dump({"updated": NOW if fresh_daily else prev["updated"], "series": {k: v[-260:] for k, v in daily_store.items()},
                   "divs": div_store}, f, separators=(",", ":"))
    print(f"Écrit : {len(assets)} actifs, {len(failed)} échecs {failed}, historique {'retéléchargé' if fresh_daily else 'réutilisé'}")


if __name__ == "__main__":
    main()

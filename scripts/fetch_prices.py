"""Récupère les prix (Yahoo Finance via la bibliothèque yfinance, gratuit, sans clé)
et écrit le fichier JSON lu par le jeu. Lancé automatiquement par GitHub Actions."""
import json, math, os, sys, time
from datetime import datetime
from zoneinfo import ZoneInfo

import yfinance as yf

OUT = sys.argv[1] if len(sys.argv) > 1 else "site/data/prices.json"

# (symbole, nom, type, région)
ASSETS = [
    ('^FCHI', 'CAC 40', 'index', 'France'),
    ('^GSPC', 'S&P 500', 'index', 'USA'),
    ('^IXIC', 'NASDAQ Composite', 'index', 'USA'),
    ('^NDX', 'NASDAQ 100', 'index', 'USA'),
    ('^DJI', 'Dow Jones', 'index', 'USA'),
    ('^GDAXI', 'DAX (Allemagne)', 'index', 'Europe'),
    ('^STOXX50E', 'Euro Stoxx 50', 'index', 'Europe'),
    ('^FTSE', 'FTSE 100 (Londres)', 'index', 'Europe'),
    ('^N225', 'Nikkei 225 (Japon)', 'index', 'Asie'),
    ('MC.PA', 'LVMH', 'stock', 'France'),
    ('TTE.PA', 'TotalEnergies', 'stock', 'France'),
    ('OR.PA', "L'Oréal", 'stock', 'France'),
    ('RMS.PA', 'Hermès', 'stock', 'France'),
    ('AIR.PA', 'Airbus', 'stock', 'France'),
    ('SAN.PA', 'Sanofi', 'stock', 'France'),
    ('BNP.PA', 'BNP Paribas', 'stock', 'France'),
    ('SU.PA', 'Schneider Electric', 'stock', 'France'),
    ('AI.PA', 'Air Liquide', 'stock', 'France'),
    ('SAF.PA', 'Safran', 'stock', 'France'),
    ('KER.PA', 'Kering', 'stock', 'France'),
    ('DG.PA', 'Vinci', 'stock', 'France'),
    ('GLE.PA', 'Société Générale', 'stock', 'France'),
    ('RNO.PA', 'Renault', 'stock', 'France'),
    ('STLAP.PA', 'Stellantis', 'stock', 'France'),
    ('ORA.PA', 'Orange', 'stock', 'France'),
    ('CA.PA', 'Carrefour', 'stock', 'France'),
    ('UBI.PA', 'Ubisoft', 'stock', 'France'),
    ('AAPL', 'Apple', 'stock', 'USA'),
    ('MSFT', 'Microsoft', 'stock', 'USA'),
    ('NVDA', 'Nvidia', 'stock', 'USA'),
    ('AMZN', 'Amazon', 'stock', 'USA'),
    ('GOOGL', 'Alphabet (Google)', 'stock', 'USA'),
    ('META', 'Meta (Facebook)', 'stock', 'USA'),
    ('TSLA', 'Tesla', 'stock', 'USA'),
    ('NFLX', 'Netflix', 'stock', 'USA'),
    ('AMD', 'AMD', 'stock', 'USA'),
    ('DIS', 'Disney', 'stock', 'USA'),
    ('KO', 'Coca-Cola', 'stock', 'USA'),
    ('NKE', 'Nike', 'stock', 'USA'),
    ('JPM', 'JPMorgan', 'stock', 'USA'),
    ('BTC-EUR', 'Bitcoin', 'crypto', 'Crypto'),
    ('ETH-EUR', 'Ethereum', 'crypto', 'Crypto'),
    ('SOL-EUR', 'Solana', 'crypto', 'Crypto'),
]

# Taux de change pour tout convertir en euros (unités de devise pour 1 €)
FX = {"USD": "EURUSD=X", "GBP": "EURGBP=X", "JPY": "EURJPY=X"}


def series(df, div=1.0):
    out = []
    if df is None or df.empty:
        return out
    for ts, v in df["Close"].items():
        if v is None or (isinstance(v, float) and math.isnan(v)):
            continue
        out.append([int(ts.timestamp()), round(float(v) / div, 4)])
    return out


def ts(x):
    """Convertit une date (nombre, Timestamp pandas ou datetime) en secondes Unix."""
    if x is None:
        return None
    if hasattr(x, "timestamp"):
        return int(x.timestamp())
    return int(x)


def history(tk, **kw):
    for attempt in range(3):
        try:
            df = tk.history(auto_adjust=False, actions=False, **kw)
            if not df.empty:
                return df
        except Exception as e:  # noqa: BLE001
            err = e
            time.sleep(2 * (attempt + 1))
            continue
        time.sleep(1)
    raise RuntimeError(f"{tk.ticker} {kw}: {locals().get('err', 'vide')}")


def one(sym, name, typ, region):
    tk = yf.Ticker(sym)
    intra_df = history(tk, period="5d", interval="15m")
    meta = dict(tk.history_metadata or {})
    daily_df = history(tk, period="1y", interval="1d")
    cur = meta.get("currency") or "EUR"
    div = 100.0 if cur == "GBp" else 1.0
    if cur == "GBp":
        cur = "GBP"
    intra = series(intra_df, div)
    daily = series(daily_df, div)
    price = meta.get("regularMarketPrice")
    price = float(price) / div if price else (intra[-1][1] if intra else daily[-1][1])
    mtime = ts(meta.get("regularMarketTime")) or (intra[-1][0] if intra else int(time.time()))
    # Clôture de la veille = dernière clôture journalière avant le jour de la dernière cotation
    try:
        tz = ZoneInfo(meta.get("exchangeTimezoneName") or "UTC")
    except Exception:  # noqa: BLE001
        tz = ZoneInfo("UTC")
    today = datetime.fromtimestamp(mtime, tz).date()
    prev = meta.get("chartPreviousClose")
    prev = float(prev) / div if prev else None
    for t, v in reversed(daily):
        if datetime.fromtimestamp(t, tz).date() < today:
            prev = v
            break
    tp = (meta.get("currentTradingPeriod") or {}).get("regular") or {}
    return {
        "symbol": sym, "name": name, "type": typ, "region": region,
        "currency": cur, "price": round(price, 4), "prevClose": prev, "time": mtime,
        "open": {"start": ts(tp["start"]), "end": ts(tp["end"])} if tp.get("start") is not None else None,
        "exchangeTz": meta.get("exchangeTimezoneName"),
        "intraday": intra, "daily": daily,
    }


def main():
    fx = {"EUR": 1}
    for cur, sym in FX.items():
        try:
            df = history(yf.Ticker(sym), period="5d", interval="1d")
            fx[cur] = round(float(df["Close"].dropna().iloc[-1]), 6)
        except Exception as e:  # noqa: BLE001
            print("FX", cur, e, file=sys.stderr)
    assets, failed = [], []
    for a in ASSETS:
        try:
            assets.append(one(*a))
            print("ok", a[0])
        except Exception as e:  # noqa: BLE001
            failed.append(a[0])
            print("FAIL", a[0], e, file=sys.stderr)
            if len(failed) >= 6 and not assets:
                print("Yahoo Finance ne répond pas, on arrête.", file=sys.stderr)
                sys.exit(1)
        time.sleep(0.3)
    if len(assets) < len(ASSETS) / 2:
        print(f"Trop d'échecs ({len(failed)}), on n'écrit rien.", file=sys.stderr)
        sys.exit(1)
    data = {"updated": int(time.time()), "source": "Yahoo Finance", "fx": fx, "failed": failed, "assets": assets}
    os.makedirs(os.path.dirname(OUT) or ".", exist_ok=True)
    with open(OUT, "w") as f:
        json.dump(data, f, separators=(",", ":"))
    print(f"Écrit {OUT} : {len(assets)} actifs, {len(failed)} échecs")


if __name__ == "__main__":
    main()

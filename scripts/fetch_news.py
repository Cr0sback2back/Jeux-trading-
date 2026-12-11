"""Récupère les actualités (Google Actualités en français, gratuit) et les dates de résultats
(Yahoo Finance via yfinance), puis écrit data/news.json pour l'onglet « Actus » du jeu.
Pour rester discret, chaque exécution ne met à jour qu'une partie des entreprises (rotation),
et réutilise le reste depuis la version déjà en ligne."""
import json, os, re, sys, time, urllib.error, urllib.parse, urllib.request
import xml.etree.ElementTree as ET
from datetime import datetime, timezone, date
from email.utils import parsedate_to_datetime

import yfinance as yf

OUT = sys.argv[1] if len(sys.argv) > 1 else "site/data"
SITE = os.environ.get("SITE_URL", "https://cr0sback2back.github.io/Jeux-trading-/")
HERE = os.path.dirname(os.path.abspath(__file__))
CATALOG = json.load(open(os.path.join(HERE, "catalog.json"), encoding="utf-8"))
NOW = int(time.time())
CHUNK = 15
BLOCKED = {"n": 0}  # nombre de refus d'affilée de Google
MAX_AGE = 7 * 86400
UA = {"User-Agent": "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124 Safari/537.36"}

# Mots-clés -> catégorie d'information (expliquée dans le jeu)
TAGS = {
    "resultats": r"résultat|bénéfice|chiffre d.affaires|\bventes\b|trimestr|semestr|prévision|perspectives|guidance|earnings",
    "dividende": r"dividende|rachat d.actions|buyback",
    "operation": r"acqui|fusion|\bopa\b|offre publique|rachète|rachat de|cession|cède|rapprochement|scission",
    "taux": r"\bbce\b|\bfed\b|\btaux\b|banque centrale|powell|lagarde|réserve fédérale",
    "inflation": r"inflation|prix à la consommation|\bcpi\b|\bpce\b",
    "emploi": r"emploi|chômage|licenci|suppression.{0,10}postes|plan social",
    "justice": r"amende|procès|enquête|plainte|condamn|sanction|régulat|antitrust|justice",
    "analyste": r"relève|abaisse|recommandation|objectif de cours|analyste|surpondér|sous-pondér|dégrad|note de",
    "energie": r"pétrole|brent|\bgaz\b|opep",
    "geopolitique": r"guerre|douane|tarif|sanctions|élection|géopoliti|tension|conflit",
    "produit": r"lance|lancement|contrat|commande|partenariat|accord|nouveau|nouvelle",
    "ia": r"\bia\b|intelligence artificielle|puces?\b|semi-conducteur|data ?center",
}


# Pages de cotation ou de forum qui ne sont pas de vraies actualités
JUNK = re.compile(r"cours action|cotation bourse|cours de bourse|cours de l.action .* en temps réel|^cours |forum|historique des cours", re.I)


def tags_of(title):
    t = title.lower()
    return [k for k, rx in TAGS.items() if re.search(rx, t)][:3]


def gnews(query, n=8):
    if BLOCKED["n"] >= 3:
        raise RuntimeError("Google limite les demandes, on reprendra à la prochaine exécution")
    for attempt in range(2):
        try:
            res = _gnews(query, n)
            BLOCKED["n"] = 0
            return res
        except urllib.error.HTTPError as e:
            if e.code != 429:
                raise
            BLOCKED["n"] += 1
            if attempt == 0 and BLOCKED["n"] < 3:
                time.sleep(15)
    raise RuntimeError("HTTP 429")


def _gnews(query, n=8):
    url = "https://news.google.com/rss/search?" + urllib.parse.urlencode({"q": query + " when:7d", "hl": "fr", "gl": "FR", "ceid": "FR:fr"})
    req = urllib.request.Request(url, headers=UA)
    with urllib.request.urlopen(req, timeout=20) as r:
        root = ET.fromstring(r.read())
    items = []
    for it in root.iter("item"):
        title = (it.findtext("title") or "").strip()
        src = (it.findtext("source") or "").strip()
        if src and title.endswith(" - " + src):
            title = title[: -len(src) - 3]
        try:
            d = int(parsedate_to_datetime(it.findtext("pubDate")).timestamp())
        except Exception:  # noqa: BLE001
            d = NOW
        if NOW - d > MAX_AGE or not title or JUNK.search(title):
            continue
        items.append({"t": title, "s": src, "l": it.findtext("link"), "d": d, "tags": tags_of(title)})
    items.sort(key=lambda x: -x["d"])
    seen, out = set(), []
    for x in items:
        k = re.sub(r"\W+", "", x["t"].lower())[:60]
        if k not in seen:
            seen.add(k); out.append(x)
    return out[:n]


def base_name(n):
    return re.sub(r"\s*\(.*?\)", "", n).strip()


def earnings_date(sym):
    try:
        cal = yf.Ticker(sym).calendar
        ed = cal.get("Earnings Date") if isinstance(cal, dict) else None
        if ed:
            d = ed[0] if isinstance(ed, (list, tuple)) else ed
            if isinstance(d, (date, datetime)):
                return d.isoformat()[:10]
    except Exception as e:  # noqa: BLE001
        print("  calendrier", sym, e, file=sys.stderr)
    return None


def main():
    os.makedirs(OUT, exist_ok=True)
    prev = {}
    try:
        with urllib.request.urlopen(SITE.rstrip("/") + "/data/news.json?t=%d" % NOW, timeout=20) as r:
            prev = json.load(r)
        print("Actus précédentes récupérées")
    except Exception as e:  # noqa: BLE001
        print("Pas d'actus précédentes :", e)
    by_sym = {k: [x for x in v if NOW - x["d"] <= MAX_AGE] for k, v in (prev.get("bySym") or {}).items()}
    earnings = {k: v for k, v in (prev.get("earnings") or {}).items() if v >= date.today().isoformat()}

    # Actualités générales du marché (à chaque exécution)
    queries = ["CAC 40 Bourse de Paris", "Wall Street bourse", "BCE Fed taux", "marchés financiers inflation", "Bourse de Paris séance"]
    r = (NOW // 600) % len(queries)
    market = [x for x in prev.get("market", []) if NOW - x["d"] <= 3 * 86400]
    for q in (queries if not prev else [queries[r], queries[(r + 1) % len(queries)]]):
        try:
            market += gnews(q, 8)
        except Exception as e:  # noqa: BLE001
            print("FAIL actus", q, e, file=sys.stderr)
        time.sleep(3)
    seen, m2 = set(), []
    for x in sorted(market, key=lambda x: -x["d"]):
        k = re.sub(r"\W+", "", x["t"].lower())[:60]
        if k not in seen:
            seen.add(k); m2.append(x)
    if not m2:
        m2 = prev.get("market", [])

    # Entreprises et indices : une partie à chaque exécution (rotation)
    targets = [a for a in CATALOG if a["type"] != "crypto"] + [a for a in CATALOG if a["type"] == "crypto"]
    n_chunks = max(1, -(-len(targets) // CHUNK))
    k = (NOW // 600) % n_chunks
    missing = [a for a in targets if a["s"] not in by_sym]
    todo = []
    for a in missing + targets[k * CHUNK:(k + 1) * CHUNK]:
        if a not in todo:
            todo.append(a)
    todo = todo[:CHUNK]
    ok = 0
    for a in todo:
        name = base_name(a["name"])
        q = f'"{name}"' + ("" if a["type"] == "index" else " (bourse OR action OR crypto)" if a["type"] == "crypto" else " (bourse OR action)")
        try:
            by_sym[a["s"]] = gnews(q, 6)
            ok += 1
        except Exception as e:  # noqa: BLE001
            print("FAIL actus", a["s"], e, file=sys.stderr)
        if a["type"] == "stock":
            ed = earnings_date(a["s"])
            if ed:
                earnings[a["s"]] = ed
            else:
                earnings.pop(a["s"], None)
        time.sleep(3)

    data = {"updated": NOW, "market": m2[:30], "bySym": by_sym, "earnings": earnings}
    with open(os.path.join(OUT, "news.json"), "w") as f:
        json.dump(data, f, ensure_ascii=False, separators=(",", ":"))
    for x in m2[:5]:
        print("  marché :", x["t"], "|", x["s"], x["tags"])
    for s_ in ["MC.PA", "AAPL", "^FCHI"]:
        for x in by_sym.get(s_, [])[:2]:
            print("  ", s_, ":", x["t"], "|", x["s"], x["tags"])
    print("  résultats :", sorted(earnings.items(), key=lambda kv: kv[1])[:8])
    print(f"Actus : {len(m2)} du marché, {ok}/{len(todo)} entreprises mises à jour, {len(by_sym)} au total, {len(earnings)} dates de résultats")


if __name__ == "__main__":
    main()

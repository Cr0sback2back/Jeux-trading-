// Récupère les prix (Yahoo Finance, gratuit, sans clé) et écrit un fichier JSON
// lu par le jeu. Lancé automatiquement par GitHub Actions toutes les ~10 minutes.
import { writeFile, mkdir } from "node:fs/promises";
import { dirname } from "node:path";

const OUT = process.argv[2] || "site/data/prices.json";

// type: index | stock | crypto ; cur: devise de cotation
const ASSETS = [
  // Indices
  { s: "^FCHI", name: "CAC 40", type: "index", region: "France" },
  { s: "^GSPC", name: "S&P 500", type: "index", region: "USA" },
  { s: "^IXIC", name: "NASDAQ Composite", type: "index", region: "USA" },
  { s: "^NDX", name: "NASDAQ 100", type: "index", region: "USA" },
  { s: "^DJI", name: "Dow Jones", type: "index", region: "USA" },
  { s: "^GDAXI", name: "DAX (Allemagne)", type: "index", region: "Europe" },
  { s: "^STOXX50E", name: "Euro Stoxx 50", type: "index", region: "Europe" },
  { s: "^FTSE", name: "FTSE 100 (Londres)", type: "index", region: "Europe" },
  { s: "^N225", name: "Nikkei 225 (Japon)", type: "index", region: "Asie" },
  // Actions françaises (CAC 40)
  { s: "MC.PA", name: "LVMH", type: "stock", region: "France" },
  { s: "TTE.PA", name: "TotalEnergies", type: "stock", region: "France" },
  { s: "OR.PA", name: "L'Oréal", type: "stock", region: "France" },
  { s: "RMS.PA", name: "Hermès", type: "stock", region: "France" },
  { s: "AIR.PA", name: "Airbus", type: "stock", region: "France" },
  { s: "SAN.PA", name: "Sanofi", type: "stock", region: "France" },
  { s: "BNP.PA", name: "BNP Paribas", type: "stock", region: "France" },
  { s: "SU.PA", name: "Schneider Electric", type: "stock", region: "France" },
  { s: "AI.PA", name: "Air Liquide", type: "stock", region: "France" },
  { s: "SAF.PA", name: "Safran", type: "stock", region: "France" },
  { s: "KER.PA", name: "Kering", type: "stock", region: "France" },
  { s: "DG.PA", name: "Vinci", type: "stock", region: "France" },
  { s: "GLE.PA", name: "Société Générale", type: "stock", region: "France" },
  { s: "RNO.PA", name: "Renault", type: "stock", region: "France" },
  { s: "STLAP.PA", name: "Stellantis", type: "stock", region: "France" },
  { s: "ORA.PA", name: "Orange", type: "stock", region: "France" },
  { s: "CA.PA", name: "Carrefour", type: "stock", region: "France" },
  { s: "UBI.PA", name: "Ubisoft", type: "stock", region: "France" },
  // Actions américaines
  { s: "AAPL", name: "Apple", type: "stock", region: "USA" },
  { s: "MSFT", name: "Microsoft", type: "stock", region: "USA" },
  { s: "NVDA", name: "Nvidia", type: "stock", region: "USA" },
  { s: "AMZN", name: "Amazon", type: "stock", region: "USA" },
  { s: "GOOGL", name: "Alphabet (Google)", type: "stock", region: "USA" },
  { s: "META", name: "Meta (Facebook)", type: "stock", region: "USA" },
  { s: "TSLA", name: "Tesla", type: "stock", region: "USA" },
  { s: "NFLX", name: "Netflix", type: "stock", region: "USA" },
  { s: "AMD", name: "AMD", type: "stock", region: "USA" },
  { s: "DIS", name: "Disney", type: "stock", region: "USA" },
  { s: "KO", name: "Coca-Cola", type: "stock", region: "USA" },
  { s: "NKE", name: "Nike", type: "stock", region: "USA" },
  { s: "JPM", name: "JPMorgan", type: "stock", region: "USA" },
  // Crypto (24h/24)
  { s: "BTC-EUR", name: "Bitcoin", type: "crypto", region: "Crypto" },
  { s: "ETH-EUR", name: "Ethereum", type: "crypto", region: "Crypto" },
  { s: "SOL-EUR", name: "Solana", type: "crypto", region: "Crypto" },
];

// Taux de change pour tout convertir en euros
const FX = { USD: "EURUSD=X", GBP: "EURGBP=X", JPY: "EURJPY=X" };

const UA = "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124 Safari/537.36";
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

async function chart(symbol, range, interval) {
  const hosts = ["query1.finance.yahoo.com", "query2.finance.yahoo.com"];
  let lastErr;
  for (let attempt = 0; attempt < 4; attempt++) {
    const host = hosts[attempt % 2];
    const url = `https://${host}/v8/finance/chart/${encodeURIComponent(symbol)}?range=${range}&interval=${interval}&includePrePost=false`;
    try {
      const res = await fetch(url, { headers: { "User-Agent": UA, Accept: "application/json" } });
      if (!res.ok) throw new Error(`HTTP ${res.status}`);
      const j = await res.json();
      const r = j?.chart?.result?.[0];
      if (!r) throw new Error(j?.chart?.error?.description || "no result");
      return r;
    } catch (e) {
      lastErr = e;
      await sleep(500 * (attempt + 1));
    }
  }
  throw new Error(`${symbol} ${range}: ${lastErr?.message}`);
}

function series(r, decimals = 4) {
  const ts = r.timestamp || [];
  const close = r.indicators?.quote?.[0]?.close || [];
  const out = [];
  for (let i = 0; i < ts.length; i++) {
    if (close[i] == null) continue;
    out.push([ts[i], +close[i].toFixed(decimals)]);
  }
  return out;
}

async function one(asset) {
  const intra = await chart(asset.s, "5d", "15m");
  await sleep(150);
  const daily = await chart(asset.s, "1y", "1d");
  const m = intra.meta;
  const tp = m.currentTradingPeriod?.regular;
  const intraSeries = series(intra);
  const last = intraSeries.length ? intraSeries[intraSeries.length - 1] : null;
  const price = m.regularMarketPrice ?? last?.[1];
  // Clôture de la veille : avant-dernière bougie journalière
  const d = series(daily);
  const today = new Date((m.regularMarketTime || 0) * 1000).toISOString().slice(0, 10);
  let prevClose = m.chartPreviousClose;
  for (let i = d.length - 1; i >= 0; i--) {
    const day = new Date(d[i][0] * 1000).toISOString().slice(0, 10);
    if (day < today) { prevClose = d[i][1]; break; }
  }
  return {
    symbol: asset.s,
    name: asset.name,
    type: asset.type,
    region: asset.region,
    currency: m.currency || "EUR",
    price,
    prevClose,
    time: m.regularMarketTime,
    open: tp ? { start: tp.start, end: tp.end } : null,
    exchangeTz: m.exchangeTimezoneName,
    intraday: intraSeries.filter(([t]) => t >= (intraSeries.at(-1)?.[0] ?? 0) - 5 * 86400),
    daily: d,
  };
}

async function main() {
  const fx = { EUR: 1 };
  for (const [cur, sym] of Object.entries(FX)) {
    try {
      const r = await chart(sym, "1d", "15m");
      fx[cur] = r.meta.regularMarketPrice;
    } catch (e) {
      console.error("FX", cur, e.message);
    }
  }
  const assets = [];
  const failed = [];
  for (const a of ASSETS) {
    try {
      assets.push(await one(a));
      console.log("ok", a.s);
    } catch (e) {
      failed.push(a.s);
      console.error("FAIL", e.message);
    }
    await sleep(200);
  }
  if (assets.length < ASSETS.length / 2) {
    console.error(`Trop d'échecs (${failed.length}), on n'écrit rien.`);
    process.exit(1);
  }
  // Pence -> livres pour la bourse de Londres (GBp)
  for (const a of assets) {
    if (a.currency === "GBp") {
      a.currency = "GBP";
      a.price /= 100; a.prevClose /= 100;
      a.intraday = a.intraday.map(([t, p]) => [t, p / 100]);
      a.daily = a.daily.map(([t, p]) => [t, p / 100]);
    }
  }
  const data = { updated: Math.floor(Date.now() / 1000), source: "Yahoo Finance", fx, failed, assets };
  await mkdir(dirname(OUT), { recursive: true });
  await writeFile(OUT, JSON.stringify(data));
  console.log(`Écrit ${OUT} : ${assets.length} actifs, ${failed.length} échecs`);
}

main().catch((e) => { console.error(e); process.exit(1); });

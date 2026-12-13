/* BourseLab — jeu de trading virtuel. Tout tourne dans le navigateur. */
(() => {
"use strict";

// ---------- Utilitaires ----------
const $ = (s, el = document) => el.querySelector(s);
const $$ = (s, el = document) => [...el.querySelectorAll(s)];
const C = window.CONTENT;
const eur = new Intl.NumberFormat("fr-FR", { style: "currency", currency: "EUR" });
const fmtE = (v) => eur.format(v || 0);
const fmtN = (v, d = 2) => (v ?? 0).toLocaleString("fr-FR", { minimumFractionDigits: d, maximumFractionDigits: d });
const fmtQ = (q) => (+q).toLocaleString("fr-FR", { maximumFractionDigits: 4 });
const fmtP = (v) => (v > 0 ? "+" : "") + fmtN(v * 100) + " %";
const sign = (v) => (v > 0 ? "up" : v < 0 ? "down" : "");
const plus = (v) => (v > 0 ? "+" : "") + fmtE(v);
const CUR_SYM = { EUR: "€", USD: "$", GBP: "£", JPY: "¥" };
const nowS = () => Date.now() / 1000;
const uid = () => Math.random().toString(36).slice(2, 10);
const esc = (s) => String(s).replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]));

// ---------- Joueurs (profils) et sauvegarde ----------
// Chaque joueur a sa propre partie. « default » = la partie d'origine (clé historique).
const PKEY = "boursolab.profiles";
let P;
try { P = JSON.parse(localStorage.getItem(PKEY)); } catch { P = null; }
if (!P || !Array.isArray(P.list) || !P.list.length) P = { current: "default", list: [{ id: "default", name: "Joueur 1" }] };
if (!P.list.some((x) => x.id === P.current)) P.current = P.list[0].id;
const saveProfiles = () => localStorage.setItem(PKEY, JSON.stringify(P));
saveProfiles();
const keyFor = (id) => (id === "default" ? "boursolab.v1" : "boursolab.v1:" + id);
const KEY = keyFor(P.current);
const me = () => P.list.find((x) => x.id === P.current);
const newState = (cash) => ({
  v: 1, start: cash, cash, positions: {}, orders: [], history: [], snaps: [],
  lessons: [], quizBest: 0, trophies: {}, favs: [], settings: { fees: true },
  welcomeClosed: false, created: Date.now(), realized: 0, fees: 0,
  // Ventes à découvert, dividendes, alertes et mode rétro (ajoutés en déc. 2026 : les anciennes parties les reçoivent vides)
  shorts: {}, divPaid: {}, divTotal: 0,
  alertCfg: { on: true, pct: 5, favs: false, notif: false }, alertLog: [], alertSeen: {}, alertUnread: 0, priceAlerts: [],
  retro: { best: {}, game: null },
});
let S;
try { S = JSON.parse(localStorage.getItem(KEY)) || newState(10000); } catch { S = newState(10000); }
S = Object.assign(newState(S.start || 10000), S);
const save = () => { localStorage.setItem(KEY, JSON.stringify(S)); cloudPushSoon(); };

// ---------- Comptes en ligne (Supabase) ----------
const CFG = window.BOURSOLAB_CONFIG || {};
const CLOUD_ON = !!(CFG.supabaseUrl && CFG.supabaseKey);
let SB = null, cloudUser = null, cloudState = "", pushTimer = null;
const pseudoToEmail = (p) => p.toLowerCase().normalize("NFD").replace(/[^a-z0-9]/g, "") + "@joueurs.boursolab.app";
function loadScript(src) { return new Promise((ok, ko) => { const s = document.createElement("script"); s.src = src; s.onload = ok; s.onerror = ko; document.head.appendChild(s); }); }
async function cloudInit() {
  if (!CLOUD_ON) return;
  try {
    await loadScript("https://cdn.jsdelivr.net/npm/@supabase/supabase-js@2");
    SB = window.supabase.createClient(CFG.supabaseUrl, CFG.supabaseKey);
    const { data } = await SB.auth.getSession();
    cloudUser = data.session ? data.session.user : null;
    // Si le joueur actuel est un compte en ligne mais qu'il n'est plus connecté, on revient à un profil local
    if (P.current.startsWith("cloud:") && (!cloudUser || P.current !== "cloud:" + cloudUser.id)) {
      P.current = P.list.find((x) => !x.id.startsWith("cloud:"))?.id || "default"; saveProfiles(); location.reload(); return;
    }
    if (cloudUser && P.current === "cloud:" + cloudUser.id) await cloudPull();
  } catch (e) { console.error(e); cloudState = "⚠️ Connexion aux comptes impossible pour l'instant."; }
  renderAccountChip();
}
async function cloudPull() {
  const { data, error } = await SB.from("games").select("data, updated_at").eq("user_id", cloudUser.id).maybeSingle();
  if (error) throw error;
  if (data && data.data && (!S.savedAt || new Date(data.updated_at).getTime() > S.savedAt + 1000)) {
    S = Object.assign(newState(data.data.start || 10000), data.data);
    localStorage.setItem(KEY, JSON.stringify(S));
    renderAll();
  }
  cloudState = "☁️ Partie sauvegardée en ligne";
}
function cloudPushSoon() {
  if (!SB || !cloudUser || P.current !== "cloud:" + cloudUser.id) return;
  clearTimeout(pushTimer);
  pushTimer = setTimeout(cloudPush, 3000);
}
async function cloudPush() {
  try {
    S.savedAt = Date.now();
    localStorage.setItem(KEY, JSON.stringify(S));
    const v = D ? totalValue() : S.start;
    const { error } = await SB.from("games").upsert({ user_id: cloudUser.id, pseudo: me()?.name || "Joueur", data: S, value: v, start: S.start, perf: v / S.start - 1, updated_at: new Date().toISOString() });
    cloudState = error ? "⚠️ Sauvegarde en ligne impossible : " + error.message : "☁️ Partie sauvegardée en ligne";
  } catch (e) { cloudState = "⚠️ Sauvegarde en ligne impossible"; }
}
async function cloudAuth(mode, pseudo, pass) {
  pseudo = (pseudo || "").trim();
  if (!/^[A-Za-zÀ-ÿ0-9 _.-]{3,20}$/.test(pseudo)) return "Ton pseudo doit faire entre 3 et 20 caractères (lettres, chiffres).";
  if ((pass || "").length < 6) return "Ton mot de passe doit faire au moins 6 caractères.";
  const email = pseudoToEmail(pseudo);
  const r = mode === "signup"
    ? await SB.auth.signUp({ email, password: pass, options: { data: { pseudo } } })
    : await SB.auth.signInWithPassword({ email, password: pass });
  if (r.error) {
    const m = r.error.message || "";
    if (/already registered|already exists/i.test(m)) return "Ce pseudo est déjà pris. Choisis-en un autre, ou connecte-toi si c'est le tien.";
    if (/invalid login/i.test(m)) return "Pseudo ou mot de passe incorrect.";
    if (/confirm/i.test(m)) return "Les comptes doivent encore être activés (option « Confirm email » à désactiver dans Supabase).";
    return "Erreur : " + m;
  }
  if (!r.data.session) return "Compte créé, mais la connexion automatique est bloquée : il faut désactiver « Confirm email » dans Supabase.";
  cloudUser = r.data.session.user;
  const id = "cloud:" + cloudUser.id;
  if (!P.list.some((x) => x.id === id)) P.list.push({ id, name: pseudo });
  const { data } = await SB.from("games").select("data").eq("user_id", cloudUser.id).maybeSingle();
  // Nouveau compte : on y met la partie en cours de ce profil (elle n'est pas perdue)
  const game = data && data.data ? data.data : (mode === "signup" ? S : newState(10000));
  game.savedAt = Date.now();
  localStorage.setItem(keyFor(id), JSON.stringify(game));
  P.current = id; saveProfiles();
  if (!data) await SB.from("games").upsert({ user_id: cloudUser.id, pseudo, data: game, value: game.start, start: game.start, perf: 0, updated_at: new Date().toISOString() });
  location.reload();
  return null;
}
async function cloudLogout() {
  if (SB) await SB.auth.signOut();
  P.list = P.list.filter((x) => !x.id.startsWith("cloud:"));
  if (!P.list.length) P.list = [{ id: "default", name: "Joueur 1" }];
  P.current = P.list[0].id; saveProfiles(); location.reload();
}
async function leaderboardHtml() {
  if (!SB) return "";
  const { data, error } = await SB.from("leaderboard").select("pseudo, perf, value, updated_at").order("perf", { ascending: false }).limit(30);
  if (error) return `<div class="muted small">Classement indisponible : ${esc(error.message)}</div>`;
  if (!data.length) return `<div class="empty small">Personne n'est encore classé. Crée un compte pour être le premier !</div>`;
  const myName = cloudUser && me()?.name;
  return `<table><tr><th>#</th><th>Joueur</th><th class="num">Performance</th><th class="num">Portefeuille</th></tr>${data.map((r, i) => `<tr class="${r.pseudo === myName ? "me-row" : ""}"><td>${["🥇", "🥈", "🥉"][i] || i + 1}</td><td><b>${esc(r.pseudo)}</b></td><td class="num ${sign(r.perf)}"><b>${fmtP(r.perf)}</b></td><td class="num">${fmtE(r.value)}</td></tr>`).join("")}</table>
    <p class="muted small">Classé selon le % gagné depuis le début de la partie (pour être juste, peu importe la somme de départ). Mis à jour quand chaque joueur ouvre le jeu.</p>`;
}

// ---------- Données de marché ----------
let D = null; // contenu de prices.json
let BY = {};  // symbole -> actif
let loadError = null;

const toEUR = (v, cur) => v / ((D && D.fx && D.fx[cur]) || 1);
const priceEUR = (a) => toEUR(a.price, a.currency);
const dayChg = (a) => (a.prevClose ? (a.price - a.prevClose) / a.prevClose : 0);

function isOpen(a) {
  if (a.type === "crypto") return true;
  if (!a.open) return false;
  const n = nowS();
  return n >= a.open.start && n <= a.open.end;
}
function nextOpen(a) {
  if (!a.open) return null;
  let s = a.open.start;
  while (s < nowS()) s += 86400;
  for (let i = 0; i < 7; i++) {
    const d = new Date(s * 1000).getDay();
    if (d !== 0 && d !== 6) break;
    s += 86400;
  }
  return new Date(s * 1000);
}
const hm = (t) => new Date(t * 1000).toLocaleTimeString("fr-FR", { hour: "2-digit", minute: "2-digit" });
function openText(a) {
  if (a.type === "crypto") return "Ouvert 24h/24, 7j/7";
  if (isOpen(a)) return `Ouvert · ferme à ${hm(a.open.end)}`;
  const n = nextOpen(a);
  if (!n) return "Fermé";
  const today = new Date().toDateString() === n.toDateString();
  const day = today ? "aujourd'hui" : n.toLocaleDateString("fr-FR", { weekday: "long" });
  return `Fermé · rouvre ${day} à ${n.toLocaleTimeString("fr-FR", { hour: "2-digit", minute: "2-digit" })}`;
}
function priceStr(a, v = a.price) {
  if (a.type === "index") return fmtN(v) + " pts";
  return fmtN(v, v < 10 ? 3 : 2) + " " + (CUR_SYM[a.currency] || a.currency);
}

async function loadData(first) {
  try {
    const r = await fetch("data/prices.json?t=" + Date.now(), { cache: "no-store" });
    if (!r.ok) throw new Error("HTTP " + r.status);
    D = await r.json();
    BY = Object.fromEntries(D.assets.map((a) => [a.symbol, a]));
    loadError = null;
    if (!S.refs) S.refs = {};
    for (const r of ["^FCHI", "^GSPC"]) if (!S.refs[r] && BY[r]) S.refs[r] = BY[r].price;
    processOrders();
    payDividends();
    checkAlerts();
    snapshot();
    checkTrophies();
  } catch (e) {
    loadError = e.message;
    if (first) console.error(e);
  }
  renderAll();
}

// ---------- Portefeuille ----------
function holdingsValue() {
  let v = 0;
  for (const [sym, p] of Object.entries(S.positions)) {
    const a = BY[sym];
    v += a ? p.qty * priceEUR(a) : p.cost;
  }
  return v;
}
// Ventes à découvert : on doit racheter plus tard les actions empruntées (c'est une dette)
function shortsValue() {
  let v = 0;
  for (const [sym, p] of Object.entries(S.shorts)) { const a = BY[sym]; v += a ? p.qty * priceEUR(a) : p.proceeds; }
  return v;
}
const totalValue = () => S.cash + holdingsValue() - shortsValue();
const shortRoom = () => Math.max(0, totalValue() - shortsValue()); // on peut parier à la baisse jusqu'à la valeur du portefeuille
const SIDE = { buy: "Achat", sell: "Vente", short: "Vente à découvert", cover: "Rachat", div: "Dividende" };
const feeFor = (gross) => (S.settings.fees ? Math.max(1, gross * 0.001) : 0);

function snapshot() {
  const v = totalValue();
  const last = S.snaps[S.snaps.length - 1];
  const t = Math.floor(nowS());
  if (!last) S.snaps.push([Math.floor(S.created / 1000), S.start]);
  if (!last || t - last[0] > 600 || Math.abs(last[1] - v) > 0.01) S.snaps.push([t, +v.toFixed(2)]);
  if (S.snaps.length > 3000) S.snaps.splice(1, S.snaps.length - 3000);
  save();
}

// Exécute une transaction. Renvoie un message d'erreur ou null.
function execute(sym, side, qty, reason = "Ordre au marché") {
  const a = BY[sym];
  if (!a) return "Prix indisponible.";
  qty = Math.round(qty * 1e6) / 1e6;
  if (!(qty > 0)) return "Quantité invalide.";
  const px = priceEUR(a);
  const gross = qty * px;
  const fee = feeFor(gross);
  if (side === "short") {
    if (a.type === "crypto") return "La vente à découvert n'est pas possible sur les cryptos dans le jeu.";
    if (gross > shortRoom() + 1e-6) return `Limite atteinte : tu peux encore parier à la baisse pour ${fmtE(shortRoom())} (au total, pas plus que la valeur de ton portefeuille).`;
    S.cash += gross - fee;
    const sp = S.shorts[sym] || { qty: 0, proceeds: 0, since: Date.now() };
    sp.qty += qty; sp.proceeds += gross - fee;
    S.shorts[sym] = sp;
  } else if (side === "cover") {
    const sp = S.shorts[sym];
    if (!sp || sp.qty < qty - 1e-9) return "Tu n'as pas autant d'actions à racheter.";
    const per = sp.proceeds / sp.qty;
    const pnl = per * qty - gross - fee;
    S.cash -= gross + fee;
    S.realized += pnl;
    sp.qty -= qty; sp.proceeds -= per * qty;
    if (sp.qty < 1e-6) delete S.shorts[sym];
    S.history.unshift({ t: Date.now(), sym, side, qty, px, native: a.price, fee, pnl, reason });
    S.fees += fee;
    save();
    return null;
  } else if (side === "buy") {
    if (gross + fee > S.cash + 1e-6) return `Pas assez d'argent disponible (il te faut ${fmtE(gross + fee)}).`;
    S.cash -= gross + fee;
    const p = S.positions[sym] || { qty: 0, cost: 0, since: Date.now() };
    p.qty += qty; p.cost += gross + fee;
    S.positions[sym] = p;
  } else {
    const p = S.positions[sym];
    if (!p || p.qty < qty - 1e-9) return "Tu ne possèdes pas assez de cet actif.";
    const pru = p.cost / p.qty;
    const pnl = gross - fee - pru * qty;
    S.cash += gross - fee;
    S.realized += pnl;
    p.qty -= qty; p.cost -= pru * qty;
    if (p.qty < 1e-6) delete S.positions[sym];
    if (pnl > 0) S.trophies.profit_sale ??= Date.now();
    S.history.unshift({ t: Date.now(), sym, side, qty, px, native: a.price, fee, pnl, reason });
    S.fees += fee;
    save();
    return null;
  }
  S.fees += fee;
  S.history.unshift({ t: Date.now(), sym, side, qty, px, native: a.price, fee, reason });
  save();
  return null;
}

const ORDER_LABEL = { market: "Ordre au marché (en attente)", limit: "Ordre limite", stop: "Stop-loss", trail: "Stop suiveur" };
// Prix qui déclenche un stop suiveur : il suit le plus haut atteint depuis la pose de l'ordre
const trailTrigger = (o) => o.peak * (1 - o.trail);
function processOrders() {
  const keep = [];
  for (const o of S.orders) {
    const a = BY[o.sym];
    if (!a || !isOpen(a)) { keep.push(o); continue; }
    const lowSide = o.side === "buy" || o.side === "cover"; // côté « acheteur » : on veut un prix bas
    let go = false;
    if (o.type === "market") go = a.time * 1000 > o.created || a.type === "crypto";
    else if (o.type === "limit") go = lowSide ? a.price <= o.limit : a.price >= o.limit;
    else if (o.type === "stop") go = o.side === "cover" ? a.price >= o.limit : a.price <= o.limit;
    else if (o.type === "trail") { o.peak = Math.max(o.peak || a.price, a.price); go = a.price <= trailTrigger(o); }
    if (!go) { keep.push(o); continue; }
    const label = ORDER_LABEL[o.type];
    let qty = o.qty;
    if (o.side === "sell" && S.positions[o.sym]) qty = Math.min(qty, S.positions[o.sym].qty);
    if (o.side === "cover" && S.shorts[o.sym]) qty = Math.min(qty, S.shorts[o.sym].qty);
    const err = execute(o.sym, o.side, qty, label);
    if (err) toast(`❌ ${label} sur ${a.name} annulé : ${err}`, "err");
    else toast(`✅ ${label} exécuté : ${SIDE[o.side].toLowerCase()} de ${fmtQ(qty)} ${a.name} à ${priceStr(a)}`, "ok");
  }
  S.orders = keep;
  // Appel de marge : si un pari à la baisse perd trop (le prix a monté de 50 %), le courtier rachète d'office
  for (const [sym, sp] of Object.entries(S.shorts)) {
    const a = BY[sym];
    if (!a || !isOpen(a) || sp.qty * priceEUR(a) < sp.proceeds * 1.5) continue;
    const err = execute(sym, "cover", sp.qty, "Appel de marge (rachat forcé)");
    if (!err) toast(`⚠️ Appel de marge : ${a.name} a trop monté, ta vente à découvert a été rachetée d'office pour limiter la casse.`, "err");
  }
  save();
}

// ---------- Dividendes ----------
// Quantité détenue (positive) ou vendue à découvert (négative) à un instant donné, d'après l'historique
function qtyAt(sym, tMs) {
  let q = 0;
  for (const h of S.history) {
    if (h.sym !== sym || h.t >= tMs) continue;
    q += h.side === "buy" || h.side === "cover" ? h.qty : h.side === "sell" || h.side === "short" ? -h.qty : 0;
  }
  return Math.abs(q) < 1e-6 ? 0 : q;
}
function payDividends() {
  if (!S.divFrom) S.divFrom = Math.max(S.created, Date.now() - 7 * 864e5); // pas d'arriérés au-delà d'une semaine
  const now = Date.now();
  for (const a of D.assets) {
    if (!a.divs || !a.divs.length) continue;
    if (!S.positions[a.symbol] && !S.shorts[a.symbol] && !S.history.some((h) => h.sym === a.symbol)) continue;
    for (const [t, amt] of a.divs) {
      const tMs = t * 1000, key = a.symbol + ":" + t;
      if (tMs > now || tMs < S.divFrom || S.divPaid[key]) continue;
      // Il fallait détenir l'action avant le jour du détachement
      const q = qtyAt(a.symbol, tMs - 12 * 3600e3);
      if (!q) continue;
      const per = toEUR(amt, a.currency), total = q * per;
      S.cash += total;
      S.divTotal = (S.divTotal || 0) + total;
      S.divPaid[key] = t;
      const day = new Date(tMs).toLocaleDateString("fr-FR", { day: "numeric", month: "long" });
      S.history.unshift({ t: now, sym: a.symbol, side: "div", qty: Math.abs(q), px: per, native: amt, fee: 0, pnl: total,
        reason: q > 0 ? `Dividende de ${fmtN(amt, amt < 1 ? 3 : 2)} ${CUR_SYM[a.currency] || a.currency} par action (détaché le ${day})` : `Dividende payé au prêteur des actions (vente à découvert, détaché le ${day})` });
      if (q > 0) { toast(`💶 Dividende reçu : ${a.name} t'a versé ${fmtE(total)} !`, "ok"); }
      else toast(`💸 Tu as payé ${fmtE(-total)} de dividende sur ta vente à découvert de ${a.name}.`, "err");
    }
  }
  // Ménage : on oublie les dividendes de plus de 400 jours
  for (const [k, t] of Object.entries(S.divPaid)) if (now / 1000 - t > 400 * 86400) delete S.divPaid[k];
}
// Dividendes des 12 derniers mois et rendement
function divInfo(a) {
  const year = (a.divs || []).filter(([t]) => nowS() - t < 365 * 86400);
  const sum = year.reduce((s, d) => s + d[1], 0);
  return { list: a.divs || [], sum, yield: a.price ? sum / a.price : 0, last: (a.divs || [])[a.divs.length - 1] };
}

// ---------- Alertes ----------
function notify(text, sym) {
  S.alertLog.unshift({ t: Date.now(), sym, text });
  S.alertLog = S.alertLog.slice(0, 40);
  S.alertUnread = (S.alertUnread || 0) + 1;
  toast("🔔 " + text, "gold");
  if (S.alertCfg.notif && "Notification" in window && Notification.permission === "granted") {
    const opts = { body: text, icon: "icon.svg", tag: sym || "boursolab" };
    (navigator.serviceWorker ? navigator.serviceWorker.getRegistration() : Promise.resolve(null))
      .then((r) => (r ? r.showNotification("BourseLab", opts) : new Notification("BourseLab", opts)))
      .catch(() => { try { new Notification("BourseLab", opts); } catch {} });
  }
}
function checkAlerts() {
  const cfg = S.alertCfg;
  const today = new Date().toISOString().slice(0, 10);
  if (cfg.on) {
    const watch = new Set([...Object.keys(S.positions), ...Object.keys(S.shorts), ...(cfg.favs ? S.favs : [])]);
    for (const sym of watch) {
      const a = BY[sym];
      if (!a || !a.prevClose) continue;
      const ch = dayChg(a);
      if (Math.abs(ch) * 100 < cfg.pct) continue;
      const day = new Date(a.time * 1000).toISOString().slice(0, 10);
      const key = `${sym}:${day}:${ch > 0 ? "u" : "d"}`;
      if (S.alertSeen[key]) continue;
      S.alertSeen[key] = today;
      const why = S.positions[sym] ? "que tu possèdes" : S.shorts[sym] ? "que tu as vendue à découvert" : "de tes favoris";
      notify(`${a.name} (${why}) ${ch > 0 ? "📈 monte" : "📉 baisse"} de ${fmtP(ch).replace(/^[+-]/, "")} aujourd'hui (${priceStr(a)}).`, sym);
    }
  }
  const keepPA = [];
  for (const pa of S.priceAlerts) {
    const a = BY[pa.sym];
    if (a && (pa.dir === "above" ? a.price >= pa.px : a.price <= pa.px)) notify(`${a.name} est passé ${pa.dir === "above" ? "au-dessus" : "en dessous"} de ${priceStr(a, pa.px)} : il est à ${priceStr(a)}.`, pa.sym);
    else keepPA.push(pa);
  }
  S.priceAlerts = keepPA;
  for (const [k, d] of Object.entries(S.alertSeen)) if (d < new Date(Date.now() - 5 * 864e5).toISOString().slice(0, 10)) delete S.alertSeen[k];
  renderBell();
}
function renderBell() {
  const b = $("#bellChip");
  if (b) b.innerHTML = `🔔${S.alertUnread ? `<i class="bell-n">${S.alertUnread > 9 ? "9+" : S.alertUnread}</i>` : ""}`;
}

// ---------- Trophées ----------
const TROPHIES = [
  { id: "first_buy", ic: "🚀", t: "Premier pas", d: "Faire ton premier achat" },
  { id: "first_sell", ic: "💰", t: "Encaisser", d: "Faire ta première vente" },
  { id: "profit_sale", ic: "🤑", t: "Bonne affaire", d: "Revendre avec un gain" },
  { id: "index", ic: "📊", t: "Investisseur malin", d: "Acheter un indice" },
  { id: "crypto", ic: "🪙", t: "Crypto-curieux", d: "Acheter une crypto-monnaie" },
  { id: "diversified", ic: "🧺", t: "Bien diversifié", d: "Détenir 5 actifs différents" },
  { id: "world", ic: "🌍", t: "Tour du monde", d: "Détenir des actifs français, américains et d'ailleurs" },
  { id: "limit", ic: "🎯", t: "Stratège", d: "Placer un ordre à cours limité" },
  { id: "stop", ic: "🛡️", t: "Prudent", d: "Placer un stop-loss" },
  { id: "trail", ic: "🪢", t: "Stop suiveur", d: "Placer un stop suiveur qui protège tes gains" },
  { id: "short", ic: "🐻", t: "L'ours", d: "Parier à la baisse avec une vente à découvert" },
  { id: "short_win", ic: "🎯", t: "Bien vu !", d: "Racheter une vente à découvert avec un gain" },
  { id: "dividend", ic: "💶", t: "Rentier", d: "Toucher ton premier dividende" },
  { id: "retro", ic: "⏳", t: "Voyageur du temps", d: "Terminer un scénario « Remonter le temps »" },
  { id: "retro_beat", ic: "🦸", t: "Plus fort que l'histoire", d: "Faire mieux que l'indice dans un scénario rétro" },
  { id: "retro_all", ic: "🕰️", t: "Historien de la bourse", d: "Terminer tous les scénarios rétro" },
  { id: "active", ic: "⚡", t: "Trader actif", d: "Réaliser 10 opérations" },
  { id: "plus5", ic: "📈", t: "+5 %", d: "Portefeuille en hausse de 5 %" },
  { id: "plus10", ic: "🔥", t: "+10 %", d: "Portefeuille en hausse de 10 %" },
  { id: "plus25", ic: "👑", t: "+25 %", d: "Portefeuille en hausse de 25 %" },
  { id: "beat", ic: "🏁", t: "Plus fort que le marché", d: "Faire mieux que le CAC 40 et le S&P 500 après 3 jours de jeu" },
  { id: "patient", ic: "🌱", t: "Patient", d: "Garder une position 7 jours" },
  { id: "student", ic: "📚", t: "Bon élève", d: "Terminer 5 leçons" },
  { id: "graduate", ic: "🎓", t: "Diplômé", d: "Terminer toutes les leçons" },
  { id: "streak3", ic: "🔥", t: "Régulier", d: "Réussir la question du jour 3 jours de suite" },
  { id: "quiz80", ic: "✅", t: "Quiz réussi", d: "Avoir au moins 80 % de bonnes réponses au quiz" },
  { id: "quiz100", ic: "🧠", t: "Sans faute", d: "Faire un sans-faute au quiz" },
  { id: "news5", ic: "📰", t: "Bien informé", d: "Lire 5 actualités" },
];
function checkTrophies() {
  const got = (id) => { if (!S.trophies[id]) { S.trophies[id] = Date.now(); const tr = TROPHIES.find((x) => x.id === id); toast(`🏆 Trophée débloqué : ${tr.ic} ${tr.t}`, "gold"); confetti(); } };
  const h = S.history;
  if (h.some((x) => x.side === "buy")) got("first_buy");
  if (h.some((x) => x.side === "sell")) got("first_sell");
  if (h.some((x) => x.side === "sell" && x.pnl > 0)) got("profit_sale");
  if (h.some((x) => x.side === "buy" && BY[x.sym]?.type === "index")) got("index");
  if (h.some((x) => x.side === "buy" && BY[x.sym]?.type === "crypto")) got("crypto");
  const syms = Object.keys(S.positions);
  if (syms.length >= 5) got("diversified");
  const regions = new Set(syms.map((s) => BY[s]?.region));
  if (regions.has("France") && regions.has("USA") && [...regions].some((r) => r && r !== "France" && r !== "USA")) got("world");
  if (S.everLimit) got("limit");
  if (S.everStop) got("stop");
  if (S.everTrail) got("trail");
  if (h.some((x) => x.side === "short")) got("short");
  if (h.some((x) => x.side === "cover" && x.pnl > 0)) got("short_win");
  if (h.some((x) => x.side === "div" && x.pnl > 0)) got("dividend");
  const rb = S.retro.best || {};
  if (Object.keys(rb).length) got("retro");
  if (Object.values(rb).some((r) => r.perf > r.ref)) got("retro_beat");
  if (RETRO_LIST && RETRO_LIST.length && RETRO_LIST.every((x) => rb[x.id])) got("retro_all");
  if (h.filter((x) => x.side !== "div").length >= 10) got("active");
  if (D) {
    const perf = totalValue() / S.start - 1;
    if (perf >= 0.05) got("plus5");
    if (perf >= 0.10) got("plus10");
    if (perf >= 0.25) got("plus25");
  }
  if (D && S.refs && S.history.length && Date.now() - S.created > 3 * 864e5) {
    const me = totalValue() / S.start - 1;
    if (["^FCHI", "^GSPC"].every((r) => S.refs[r] && BY[r] && me > BY[r].price / S.refs[r] - 1)) got("beat");
  }
  if (Object.values(S.positions).some((p) => Date.now() - (p.since || Date.now()) > 7 * 864e5)) got("patient");
  if (S.lessons.length >= 5) got("student");
  if (S.lessons.length >= C.lessons.length) got("graduate");
  if ((S.qstreak || 0) >= 3) got("streak3");
  if (S.quizBest >= Math.ceil(C.quiz.length * 0.8)) got("quiz80");
  if ((S.newsRead || 0) >= 5) got("news5");
  if (S.quizBest >= C.quiz.length) got("quiz100");
  save();
}

// ---------- Graphiques SVG ----------
function lineChart(box, pts, opts = {}) {
  box.innerHTML = "";
  if (!pts || pts.length < 2) { box.innerHTML = `<div class="empty"><div class="big">📉</div>Pas encore assez de données pour tracer un graphique.</div>`; return; }
  const W = box.clientWidth || 600, H = box.clientHeight || 260, P = { l: 8, r: 64, t: 12, b: 24 };
  const xs = pts.map((p) => p[0]), ys = pts.map((p) => p[1]);
  let min = Math.min(...ys), max = Math.max(...ys);
  if (opts.base != null) { min = Math.min(min, opts.base); max = Math.max(max, opts.base); }
  if (min === max) { min -= 1; max += 1; }
  const pad = (max - min) * 0.08; min -= pad; max += pad;
  // Axe X par index (évite les trous des nuits et week-ends)
  const X = (i) => P.l + (i / (pts.length - 1)) * (W - P.l - P.r);
  const Y = (v) => P.t + (1 - (v - min) / (max - min)) * (H - P.t - P.b);
  const ref = opts.base ?? ys[0];
  const color = opts.color || (ys[ys.length - 1] >= ref ? "var(--up)" : "var(--down)");
  const gid = "g" + uid();
  const d = pts.map((p, i) => `${i ? "L" : "M"}${X(i).toFixed(1)},${Y(p[1]).toFixed(1)}`).join("");
  const area = `${d}L${X(pts.length - 1)},${H - P.b}L${X(0)},${H - P.b}Z`;
  const fmt = opts.fmt || ((v) => fmtN(v));
  let grid = "";
  for (let k = 0; k <= 4; k++) {
    const v = min + ((max - min) * k) / 4, y = Y(v);
    grid += `<line x1="${P.l}" x2="${W - P.r}" y1="${y}" y2="${y}" stroke="var(--line)" stroke-dasharray="2 4"/><text x="${W - P.r + 6}" y="${y + 4}" fill="var(--muted)" font-size="11">${fmt(v)}</text>`;
  }
  const tf = opts.timeFmt || ((t) => new Date(t * 1000).toLocaleDateString("fr-FR", { day: "numeric", month: "short" }));
  let xl = "";
  for (let k = 0; k < 4; k++) {
    const i = Math.round((k / 3) * (pts.length - 1));
    xl += `<text x="${X(i)}" y="${H - 6}" fill="var(--muted)" font-size="11" text-anchor="${k === 0 ? "start" : k === 3 ? "end" : "middle"}">${tf(xs[i])}</text>`;
  }
  const baseLine = opts.base != null ? `<line x1="${P.l}" x2="${W - P.r}" y1="${Y(opts.base)}" y2="${Y(opts.base)}" stroke="var(--muted)" stroke-dasharray="5 4" opacity=".7"/>` : "";
  box.innerHTML = `<svg viewBox="0 0 ${W} ${H}" preserveAspectRatio="none">
    <defs><linearGradient id="${gid}" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="${color}" stop-opacity=".35"/><stop offset="1" stop-color="${color}" stop-opacity="0"/></linearGradient></defs>
    ${grid}${xl}${baseLine}
    <path d="${area}" fill="url(#${gid})"/><path d="${d}" fill="none" stroke="${color}" stroke-width="2.2" stroke-linejoin="round"/>
    <line class="cx" y1="${P.t}" y2="${H - P.b}" stroke="var(--muted)" opacity="0"/><circle class="cd" r="4.5" fill="${color}" stroke="var(--bg)" stroke-width="2" opacity="0"/>
  </svg><div class="chart-hover" hidden></div>`;
  const svg = $("svg", box), hov = $(".chart-hover", box), cx = $(".cx", box), cd = $(".cd", box);
  const tfull = opts.hoverTime || ((t) => new Date(t * 1000).toLocaleString("fr-FR", { day: "numeric", month: "short", hour: "2-digit", minute: "2-digit" }));
  const move = (ev) => {
    const r = svg.getBoundingClientRect();
    const cxp = ((ev.touches ? ev.touches[0].clientX : ev.clientX) - r.left) * (W / r.width);
    const i = Math.max(0, Math.min(pts.length - 1, Math.round(((cxp - P.l) / (W - P.l - P.r)) * (pts.length - 1))));
    const x = X(i), y = Y(pts[i][1]);
    cx.setAttribute("x1", x); cx.setAttribute("x2", x); cx.setAttribute("opacity", ".5");
    cd.setAttribute("cx", x); cd.setAttribute("cy", y); cd.setAttribute("opacity", "1");
    hov.hidden = false;
    hov.style.left = (x * r.width) / W + "px"; hov.style.top = (y * r.height) / H + "px";
    const ch = (pts[i][1] - ref) / ref;
    hov.innerHTML = `<b>${fmt(pts[i][1])}</b> <span class="${sign(ch)}">${fmtP(ch)}</span><br><span class="muted">${tfull(pts[i][0])}</span>`;
  };
  const leave = () => { hov.hidden = true; cx.setAttribute("opacity", "0"); cd.setAttribute("opacity", "0"); };
  svg.addEventListener("mousemove", move); svg.addEventListener("touchmove", move, { passive: true });
  svg.addEventListener("mouseleave", leave); svg.addEventListener("touchend", leave);
}
function sparkline(pts, w = 90, h = 30, base) {
  if (!pts || pts.length < 2) return "";
  const ys = pts.map((p) => p[1]);
  let min = Math.min(...ys), max = Math.max(...ys);
  if (base != null) { min = Math.min(min, base); max = Math.max(max, base); }
  if (min === max) max = min + 1;
  const d = ys.map((v, i) => `${i ? "L" : "M"}${((i / (ys.length - 1)) * w).toFixed(1)},${(h - 2 - ((v - min) / (max - min)) * (h - 4)).toFixed(1)}`).join("");
  const up = ys[ys.length - 1] >= (base ?? ys[0]);
  return `<svg width="${w}" height="${h}" viewBox="0 0 ${w} ${h}"><path d="${d}" fill="none" stroke="${up ? "var(--up)" : "var(--down)"}" stroke-width="1.6"/></svg>`;
}
function lastSession(a) {
  const h = HIST[a.symbol];
  const pts = h ? h.intraday : null;
  if (!pts || !pts.length) return a.spark || [];
  if (a.type === "crypto") return pts.filter((p) => p[0] >= pts[pts.length - 1][0] - 86400);
  const lastDay = new Date(pts[pts.length - 1][0] * 1000).toDateString();
  return pts.filter((p) => new Date(p[0] * 1000).toDateString() === lastDay);
}
// Historique détaillé d'un actif, chargé à la demande
const HIST = {};
async function loadHist(a) {
  if (HIST[a.symbol] && Date.now() - HIST[a.symbol].at < 120000) return HIST[a.symbol];
  try {
    const r = await fetch(`data/history/${a.file}.json?t=${Math.floor(Date.now() / 60000)}`);
    if (!r.ok) throw new Error("HTTP " + r.status);
    const h = await r.json();
    HIST[a.symbol] = { intraday: h.intraday || [], daily: h.daily || [], at: Date.now() };
  } catch (e) {
    if (!HIST[a.symbol]) HIST[a.symbol] = { intraday: [], daily: [], at: 0, err: true };
  }
  return HIST[a.symbol];
}
const INDEX_MEMBERS = { "^FCHI": "CAC 40", "^DJI": "Dow Jones", "^NDX": "NASDAQ 100", "^IXIC": "NASDAQ 100" };
const descOf = (a) => a.desc || C.descriptions[a.symbol] || "";
function donut(parts) {
  const total = parts.reduce((s, p) => s + p.v, 0) || 1;
  let acc = 0, segs = "";
  const R = 70, c = 2 * Math.PI * R;
  for (const p of parts) {
    const len = (p.v / total) * c;
    segs += `<circle r="${R}" cx="90" cy="90" fill="none" stroke="${p.color}" stroke-width="26" stroke-dasharray="${len} ${c - len}" stroke-dashoffset="${-acc}" transform="rotate(-90 90 90)"/>`;
    acc += len;
  }
  return `<svg width="180" height="180" viewBox="0 0 180 180">${segs}<text x="90" y="86" text-anchor="middle" fill="var(--muted)" font-size="12">Total</text><text x="90" y="106" text-anchor="middle" fill="var(--text)" font-size="15" font-weight="800">${fmtE(total).replace(/,\d\d/, "")}</text></svg>`;
}
const PALETTE = ["#7c5cff", "#22d3ee", "#22c55e", "#f59e0b", "#f43f5e", "#a855f7", "#14b8a6", "#eab308", "#3b82f6", "#ec4899"];

// ---------- Rendu ----------
let filter = "all", query = "", sortBy = "default", currentView = "marche";

function renderAll() {
  renderTop(); renderStatus();
  if (currentView === "marche") renderMarket();
  if (currentView === "portefeuille") renderPortfolio();
  if (currentView === "ordres") renderOrders();
  if (currentView === "trophees") renderTrophies();
  if (openSym) renderDetail(false);
}

function renderAccountChip() {
  const el = $("#accountChip");
  if (el) el.innerHTML = `${P.current.startsWith("cloud:") ? "☁️" : "👤"} <span>${esc(me()?.name || "Joueur")}</span> ▾`;
}
function openAccount() {
  $("#accountModal").hidden = false;
  renderAccount();
}
function renderAccount() {
  const box = $("#accountBody");
  const local = P.list.filter((x) => !x.id.startsWith("cloud:"));
  const cloudProfile = P.list.find((x) => x.id.startsWith("cloud:"));
  box.innerHTML = `
    <h1>👥 Qui joue ?</h1>
    <p class="muted">Chaque joueur a sa propre partie, ses 10 000 €, ses trophées et ses leçons.</p>
    <div class="profiles">${P.list.map((x) => `<div class="profile ${x.id === P.current ? "on" : ""}">
      <span class="pf-ic">${x.id.startsWith("cloud:") ? "☁️" : "👤"}</span><b>${esc(x.name)}</b>
      ${x.id === P.current ? `<span class="badge own">en train de jouer</span>` : `<button class="btn small primary" data-profile="${x.id}">Jouer</button>`}
      ${!x.id.startsWith("cloud:") && local.length > 1 ? `<button class="btn small danger" data-delprofile="${x.id}" title="Supprimer ce joueur">🗑</button>` : ""}
    </div>`).join("")}</div>
    <button class="btn ghost" id="addProfile">➕ Ajouter un joueur sur cet appareil</button>
    <div class="card" style="margin-top:18px">
      <h2>☁️ Compte en ligne</h2>
      ${!CLOUD_ON ? `<p class="muted small">Les comptes en ligne ne sont pas encore activés sur ce jeu. En attendant, chaque joueur peut avoir son profil sur cet appareil (ci-dessus), et chaque appareil a ses propres parties.</p>`
      : cloudUser && cloudProfile ? `<p>Connecté en tant que <b>${esc(cloudProfile.name)}</b>. Ta partie est sauvegardée en ligne : connecte-toi sur n'importe quel appareil pour la retrouver.</p><p class="muted small">${esc(cloudState)}</p><button class="btn danger" id="logoutBtn">Se déconnecter</button>`
      : `<p class="muted small">Avec un compte, ta partie est sauvegardée en ligne (tu la retrouves sur ton téléphone et ton ordi) et tu apparais dans le <b>classement</b> des joueurs.</p>
        <div class="field"><label>Pseudo</label><input id="authPseudo" maxlength="20" autocomplete="username" placeholder="ex : TraderPro" /></div>
        <div class="field"><label>Mot de passe (6 caractères minimum)</label><input id="authPass" type="password" autocomplete="current-password" /></div>
        <div class="reset-row"><button class="btn primary" id="signupBtn">Créer mon compte</button><button class="btn ghost" id="loginBtn">J'ai déjà un compte</button></div>
        <p class="muted small">⚠️ Note bien ton mot de passe : il n'y a pas d'adresse e-mail, donc pas de récupération possible. Ne réutilise pas un mot de passe important.</p>
        <div id="authMsg"></div>`}
    </div>`;
}

function renderTop() {
  const v = totalValue(), perf = v / S.start - 1;
  $("#topCash").innerHTML = `Portefeuille <b>${fmtE(v)}</b><span class="${sign(perf)}">${fmtP(perf)}</span>`;
}
function renderStatus() {
  const el = $("#status");
  if (!D) {
    el.innerHTML = loadError
      ? `⚠️ Impossible de charger les prix pour l'instant (${esc(loadError)}). Nouvel essai dans une minute…`
      : "⏳ Chargement des prix…";
    return;
  }
  const age = Math.max(0, Math.round((nowS() - D.updated) / 60));
  const ageTxt = age < 1 ? "à l'instant" : age < 60 ? `il y a ${age} min` : `il y a ${Math.round(age / 60)} h`;
  const markets = [["Paris", "^FCHI"], ["New York", "^GSPC"], ["Tokyo", "^N225"]]
    .map(([n, s]) => BY[s] ? `<span><i class="dot ${isOpen(BY[s]) ? "open" : "closed"}"></i>${n} ${isOpen(BY[s]) ? "ouvert" : "fermé"}</span>` : "").join("");
  el.innerHTML = `<span>🔄 Prix mis à jour ${ageTxt} <span class="term" data-term="__delay">ⓘ</span></span>${markets}`;
}

function assetCard(a) {
  const ch = dayChg(a), own = S.positions[a.symbol], fav = S.favs.includes(a.symbol);
  return `<div class="asset" data-sym="${a.symbol}">
    <div class="asset-top">
      <div><div class="name">${esc(a.name)}</div><div class="sym">${esc(a.symbol)} · ${a.type === "index" ? "Indice" : a.type === "crypto" ? "Crypto" : (a.idx && a.idx.length ? a.idx.join(" · ") : a.region)}</div></div>
      <div style="display:flex;gap:6px;align-items:center">${own ? `<span class="badge own">En portefeuille</span>` : ""}<button class="star ${fav ? "on" : ""}" data-fav="${a.symbol}" title="Favori">${fav ? "⭐" : "☆"}</button></div>
    </div>
    <div class="asset-bottom">
      <div><div class="price">${priceStr(a)}</div><span class="chg ${sign(ch)}">${fmtP(ch)}</span> <span class="muted small">aujourd'hui</span></div>
      ${sparkline(lastSession(a), 90, 36, a.prevClose)}
    </div>
    <div class="muted small"><i class="dot ${isOpen(a) ? "open" : "closed"}"></i>${openText(a)}</div>
  </div>`;
}

function renderMarket() {
  $("#welcome").hidden = S.welcomeClosed;
  if (!D) { $("#assetGrid").innerHTML = `<div class="empty"><div class="big">⏳</div>Chargement des prix…</div>`; return; }
  const strip = ["^FCHI", "^GSPC", "^IXIC", "^DJI", "^GDAXI", "BTC-EUR"].map((s) => BY[s]).filter(Boolean);
  $("#indexStrip").innerHTML = strip.map((a) => {
    const ch = dayChg(a);
    return `<div class="idx" data-sym="${a.symbol}"><div class="n">${esc(a.name)}</div><div class="p">${priceStr(a)}</div><div class="${sign(ch)} small"><b>${fmtP(ch)}</b></div>${sparkline(lastSession(a), 60, 26, a.prevClose)}</div>`;
  }).join("");
  const stocks = D.assets.filter((a) => a.type === "stock" && a.prevClose);
  const ups = [...stocks].sort((a, b) => dayChg(b) - dayChg(a)).slice(0, 5);
  const downs = [...stocks].sort((a, b) => dayChg(a) - dayChg(b)).slice(0, 5);
  const mv = (a) => `<button class="member" data-sym="${a.symbol}"><span>${esc(a.name)}</span><b class="${sign(dayChg(a))}">${fmtP(dayChg(a))}</b></button>`;
  $("#movers").innerHTML = `<div class="card"><div class="card-head"><h2>🚀 Plus fortes hausses du jour</h2></div><div class="mv-list">${ups.map(mv).join("")}</div></div>
    <div class="card"><div class="card-head"><h2>📉 Plus fortes baisses du jour</h2></div><div class="mv-list">${downs.map(mv).join("")}</div></div>
    <div class="card qday" id="qday">${qdayHtml()}</div>`;
  let list = D.assets.filter((a) => {
    if (filter === "index") return a.type === "index";
    if (filter === "crypto") return a.type === "crypto";
    if (filter === "fav") return S.favs.includes(a.symbol);
    if (filter === "CAC 40" || filter === "Dow Jones" || filter === "NASDAQ 100") return (a.idx || []).includes(filter);
    return true;
  });
  if (query) {
    const q = query.toLowerCase().normalize("NFD").replace(/[̀-ͯ]/g, "");
    list = list.filter((a) => (a.name + " " + a.symbol).toLowerCase().normalize("NFD").replace(/[̀-ͯ]/g, "").includes(q));
  }
  if (sortBy === "up") list.sort((a, b) => dayChg(b) - dayChg(a));
  if (sortBy === "down") list.sort((a, b) => dayChg(a) - dayChg(b));
  if (sortBy === "name") list.sort((a, b) => a.name.localeCompare(b.name, "fr"));
  $("#assetGrid").innerHTML = list.length ? list.map(assetCard).join("") :
    `<div class="empty"><div class="big">🔎</div>${filter === "fav" ? "Aucun favori. Clique sur ☆ pour en ajouter." : "Aucun résultat."}</div>`;
}

function benchHtml(v) {
  const me = v / S.start - 1;
  const rows = [["Toi", me, true]];
  for (const [sym, n] of [["^FCHI", "CAC 40"], ["^GSPC", "S&P 500"]]) if (S.refs?.[sym] && BY[sym]) rows.push([n, BY[sym].price / S.refs[sym] - 1]);
  const max = Math.max(0.02, ...rows.map((r) => Math.abs(r[1])));
  const beat = rows.length > 1 && rows.slice(1).every((r) => me > r[1]);
  const days = Math.floor((Date.now() - S.created) / 864e5);
  return `<div class="card bench"><div class="card-head"><h2>🏁 Est-ce que tu bats le marché ?</h2><span class="muted small">depuis le début de ta partie (${days ? days + " jour" + (days > 1 ? "s" : "") : "aujourd'hui"})</span></div>
    ${rows.map(([n, p, mine]) => `<div class="bench-row ${mine ? "me" : ""}"><span>${n}</span><div class="bench-bar"><i class="${p >= 0 ? "pos" : "neg"}" style="width:${Math.abs(p) / max * 50}%"></i></div><b class="${sign(p)}">${fmtP(p)}</b></div>`).join("")}
    <p class="muted small" style="margin-bottom:0">${!S.history.length ? "Achète tes premiers actifs pour entrer dans la course !" : beat ? "🎉 Pour l'instant, tu fais mieux que le marché. Sur la durée, même la plupart des professionnels n'y arrivent pas !" : "Le marché fait mieux que toi pour l'instant. Normal : battre un indice est très difficile, c'est pour ça que beaucoup d'investisseurs achètent simplement l'indice."}</p></div>`;
}

// Question du jour : une question du quiz différente chaque jour
function qdayIndex() { const d = new Date(); return (d.getFullYear() * 400 + d.getMonth() * 31 + d.getDate()) % C.quiz.length; }
function qdayHtml() {
  const today = new Date().toDateString(), q = C.quiz[qdayIndex()];
  const done = S.qday && S.qday.date === today;
  return `<div class="card-head"><h2>❓ Question du jour</h2>${S.qstreak ? `<span class="small">🔥 ${S.qstreak} jour${S.qstreak > 1 ? "s" : ""} de suite</span>` : ""}</div>
    <div style="font-weight:600;margin-bottom:8px">${q.q}</div>
    <div class="answers small-ans">${q.a.map((t, i) => `<button data-qday="${i}" ${done ? "disabled" : ""} class="${done ? (i === q.c ? "ok" : i === S.qday.pick ? "ko" : "") : ""}">${t}</button>`).join("")}</div>
    ${done ? `<div class="help">${S.qday.pick === q.c ? "✅ Bravo !" : "❌ Raté."} ${q.e} Reviens demain pour une nouvelle question.</div>` : ""}`;
}

function renderPortfolio() {
  const hv = holdingsValue(), sv = shortsValue(), v = S.cash + hv - sv, perf = v - S.start;
  $("#bench").innerHTML = D ? benchHtml(v) : "";
  const latent = Object.entries(S.positions).reduce((s, [sym, p]) => s + (BY[sym] ? p.qty * priceEUR(BY[sym]) - p.cost : 0), 0)
    + Object.entries(S.shorts).reduce((s, [sym, p]) => s + (BY[sym] ? p.proceeds - p.qty * priceEUR(BY[sym]) : 0), 0);
  $("#kpis").innerHTML = `
    <div class="kpi main"><div class="l">Valeur totale</div><div class="v">${fmtE(v)}</div><div class="${sign(perf)}"><b>${plus(perf)} (${fmtP(perf / S.start)})</b> depuis le début</div></div>
    <div class="kpi"><div class="l">💵 Argent disponible</div><div class="v">${fmtE(S.cash)}</div><div class="muted small">pour acheter</div></div>
    <div class="kpi"><div class="l">📦 Investi (valeur actuelle)</div><div class="v">${fmtE(hv)}</div><div class="muted small">${Object.keys(S.positions).length} position(s)${sv ? ` · <span class="down">à découvert : −${fmtE(sv)}</span> <span class="term" data-term="Vente à découvert">ⓘ</span>` : ""}</div></div>
    <div class="kpi"><div class="l"><span class="term" data-term="Plus-value latente">Gains latents</span> · réalisés</div><div class="v ${sign(latent)}">${plus(latent)}</div><div class="small">Réalisés : <b class="${sign(S.realized)}">${plus(S.realized)}</b> · Frais payés : ${fmtE(S.fees)}${S.divTotal ? ` · <span class="term" data-term="Dividende">Dividendes</span> : <b class="${sign(S.divTotal)}">${plus(S.divTotal)}</b>` : ""}</div></div>`;
  lineChart($("#perfChart"), S.snaps.length > 1 ? S.snaps.concat(D ? [[nowS(), v]] : []) : null, { base: S.start, fmt: (x) => fmtE(x).replace(/,\d\d/, ""), timeFmt: (t) => new Date(t * 1000).toLocaleDateString("fr-FR", { day: "numeric", month: "short" }) });

  const pos = Object.entries(S.positions).map(([sym, p]) => ({ sym, p, a: BY[sym] })).filter((x) => x.a);
  const parts = pos.map((x, i) => ({ label: x.a.name, v: x.p.qty * priceEUR(x.a), color: PALETTE[i % PALETTE.length] }));
  parts.push({ label: "Argent disponible", v: S.cash, color: "#3a4577" });
  const maxShare = hv ? Math.max(...parts.slice(0, -1).map((p) => p.v)) / v : 0;
  let advice = "";
  if (!pos.length) advice = `<div class="advice">Tu n'as encore rien acheté. Va dans <b>Marchés</b> pour investir !</div>`;
  else if (maxShare > 0.5) advice = `<div class="advice">⚠️ Plus de la moitié de ton argent est sur un seul actif. C'est risqué : pense à <span class="term" data-term="Diversification">diversifier</span>.</div>`;
  else if (pos.length >= 5) advice = `<div class="advice good">👍 Bien joué, ton portefeuille est diversifié.</div>`;
  else advice = `<div class="advice">💡 Avec ${pos.length} actif(s), tu es encore peu diversifié. Les pros répartissent sur plusieurs entreprises et pays.</div>`;
  $("#alloc").innerHTML = `<div class="alloc">${donut(parts)}<div class="legend">${parts.map((p) => `<div><span><i style="background:${p.color}"></i>${esc(p.label)}</span><b>${fmtN((p.v / v) * 100, 1)} %</b></div>`).join("")}</div>${advice}</div>`;

  const shorts = Object.entries(S.shorts).map(([sym, p]) => ({ sym, p, a: BY[sym] })).filter((x) => x.a);
  const shortRows = shorts.map(({ sym, p, a }) => {
    const val = p.qty * priceEUR(a), pnl = p.proceeds - val;
    return `<tr class="click" data-sym="${sym}"><td><b>${esc(a.name)}</b> <span class="badge short">📉 à découvert</span><div class="muted small">${sym}</div></td><td class="num">−${fmtQ(p.qty)}</td><td class="num">${fmtE(p.proceeds / p.qty)}<div class="muted small">vendu à</div></td><td class="num">${priceStr(a)}</td><td class="num"><b>−${fmtE(val)}</b></td><td class="num ${sign(pnl)}"><b>${plus(pnl)}</b><div class="small">${fmtP(pnl / p.proceeds)}</div></td><td class="num ${sign(dayChg(a))}">${fmtP(dayChg(a))}</td></tr>`;
  }).join("");
  $("#positions").innerHTML = pos.length || shorts.length ? `<div class="table-wrap"><table>
    <tr><th>Actif</th><th class="num">Quantité</th><th class="num"><span class="term" data-term="PRU">PRU</span></th><th class="num">Cours</th><th class="num">Valeur</th><th class="num">+/- value</th><th class="num">Jour</th></tr>
    ${pos.map(({ sym, p, a }) => {
      const val = p.qty * priceEUR(a), pnl = val - p.cost, pru = p.cost / p.qty;
      return `<tr class="click" data-sym="${sym}"><td><b>${esc(a.name)}</b><div class="muted small">${sym}</div></td><td class="num">${fmtQ(p.qty)}</td><td class="num">${fmtE(pru)}</td><td class="num">${priceStr(a)}</td><td class="num"><b>${fmtE(val)}</b></td><td class="num ${sign(pnl)}"><b>${plus(pnl)}</b><div class="small">${fmtP(pnl / p.cost)}</div></td><td class="num ${sign(dayChg(a))}">${fmtP(dayChg(a))}</td></tr>`;
    }).join("")}${shortRows}</table></div><p class="muted small">Clique sur une ligne pour acheter plus, vendre, racheter ou poser un stop-loss. Les valeurs des actifs étrangers sont converties en euros.${shorts.length ? " Une vente à découvert est une dette : tu devras racheter les actions, donc sa valeur compte en négatif." : ""}</p>`
    : `<div class="empty"><div class="big">💼</div>Aucune position pour l'instant.<br><button class="btn primary" data-goto="marche" style="margin-top:10px">Explorer les marchés</button></div>`;
}

function renderOrders() {
  renderAlerts();
  const typeName = { market: "Au marché (attend l'ouverture)", limit: "À cours limité", stop: "Stop-loss", trail: "Stop suiveur" };
  const sideCls = (x) => (x === "buy" || x === "cover" || x === "div" ? "up" : "down");
  $("#pending").innerHTML = S.orders.length ? `<div class="table-wrap"><table><tr><th>Date</th><th>Actif</th><th>Sens</th><th>Type</th><th class="num">Quantité</th><th class="num">Prix déclencheur</th><th class="num">Cours actuel</th><th></th></tr>
    ${S.orders.map((o) => { const a = BY[o.sym]; const trig = o.type === "trail" ? (a ? priceStr(a, trailTrigger(o)) : "—") + `<div class="muted small">−${fmtN(o.trail * 100, 1)} % sous le plus haut</div>` : o.limit ? priceStr(a, o.limit) : "—"; return `<tr><td>${new Date(o.created).toLocaleString("fr-FR", { dateStyle: "short", timeStyle: "short" })}</td><td><b>${esc(a?.name || o.sym)}</b></td><td class="${sideCls(o.side)}">${SIDE[o.side]}</td><td>${typeName[o.type]}</td><td class="num">${fmtQ(o.qty)}</td><td class="num">${trig}</td><td class="num">${a ? priceStr(a) : "—"}</td><td><button class="btn small danger" data-cancel="${o.id}">Annuler</button></td></tr>`; }).join("")}
    </table></div>` : `<div class="empty">Aucun ordre en attente.<div class="small">Astuce : dans la fiche d'un actif, choisis « Limite », « Stop » ou « Suiveur » pour programmer un ordre.</div></div>`;
  $("#history").innerHTML = S.history.length ? `<div class="table-wrap"><table><tr><th>Date</th><th>Actif</th><th>Opération</th><th class="num">Quantité</th><th class="num">Prix</th><th class="num">Montant</th><th class="num">Frais</th><th class="num">Gain réalisé</th></tr>
    ${S.history.map((h) => { const a = BY[h.sym]; return `<tr><td>${new Date(h.t).toLocaleString("fr-FR", { dateStyle: "short", timeStyle: "short" })}</td><td><b>${esc(a?.name || h.sym)}</b></td><td class="${sideCls(h.side)}">${h.side === "div" ? (h.pnl >= 0 ? "💶 Dividende reçu" : "💸 Dividende payé") : SIDE[h.side] || h.side}<div class="muted small">${esc(h.reason)}</div></td><td class="num">${fmtQ(h.qty)}</td><td class="num">${h.side === "div" ? fmtE(h.px) + "/action" : a ? priceStr(a, h.native) : fmtE(h.px)}</td><td class="num">${fmtE(h.side === "div" ? Math.abs(h.pnl) : h.qty * h.px)}</td><td class="num">${fmtE(h.fee)}</td><td class="num ${sign(h.pnl)}">${h.pnl != null ? plus(h.pnl) : "—"}</td></tr>`; }).join("")}
    </table></div>` : `<div class="empty"><div class="big">📜</div>Aucune opération pour l'instant.</div>`;
}
function renderAlerts() {
  const cfg = S.alertCfg, box = $("#alertsBody");
  if (!box) return;
  S.alertUnread = 0; save(); renderBell();
  const perm = "Notification" in window ? Notification.permission : "unsupported";
  box.innerHTML = `
    <div class="settings">
      <label class="switch-row"><input type="checkbox" id="alertOn" ${cfg.on ? "checked" : ""}/> <span>M'alerter quand une action que je possède bouge de plus de
        <select id="alertPct">${[3, 5, 10].map((x) => `<option value="${x}" ${cfg.pct === x ? "selected" : ""}>${x} %</option>`).join("")}</select> dans la journée</span></label>
      <label class="switch-row"><input type="checkbox" id="alertFavs" ${cfg.favs ? "checked" : ""}/> <span>Aussi pour mes ⭐ favoris</span></label>
      <div class="reset-row">${cfg.notif && perm === "granted"
        ? `<span class="small">✅ Notifications du navigateur activées</span><button class="btn small ghost" id="notifOff">Désactiver</button>`
        : `<button class="btn ghost" id="notifBtn">📲 Recevoir aussi des notifications</button>`}</div>
      <p class="muted small">Le jeu vérifie les prix toutes les minutes tant qu'il est ouvert (même dans un autre onglet). Quand tu reviens après une absence, les alertes du jour s'affichent aussitôt. Sur iPhone, les notifications ne marchent que si BourseLab est ajouté à l'écran d'accueil.</p>
    </div>
    ${S.priceAlerts.length ? `<h3 class="small" style="margin:14px 0 6px">🎯 Mes alertes de prix</h3>${S.priceAlerts.map((x) => { const a = BY[x.sym]; return `<div class="alert-item"><span><b>${esc(a?.name || x.sym)}</b> ${x.dir === "above" ? "au-dessus de" : "en dessous de"} ${a ? priceStr(a, x.px) : x.px} <span class="muted small">(actuellement ${a ? priceStr(a) : "—"})</span></span><button class="btn small danger" data-delalert="${x.id}">Supprimer</button></div>`; }).join("")}` : `<p class="muted small">💡 Pour être prévenu à un prix précis, ouvre la fiche d'une action : en bas de la case d'achat, « M'alerter si le prix passe… ».</p>`}
    <h3 class="small" style="margin:14px 0 6px">Dernières alertes</h3>
    ${S.alertLog.length ? S.alertLog.slice(0, 15).map((x) => `<div class="alert-item ${x.sym ? "click" : ""}" ${x.sym ? `data-sym="${esc(x.sym)}"` : ""}><span>${esc(x.text)}</span><span class="muted small">${new Date(x.t).toLocaleString("fr-FR", { dateStyle: "short", timeStyle: "short" })}</span></div>`).join("") : `<div class="muted small">Aucune alerte pour l'instant.</div>`}`;
}

async function renderLeaderboard() {
  const box = $("#leaderboard");
  if (!box) return;
  if (!CLOUD_ON) { box.hidden = true; return; }
  box.hidden = false;
  $("#leaderBody").innerHTML = SB ? await leaderboardHtml() : "Chargement…";
}
function renderTrophies() {
  renderLeaderboard();
  const n = TROPHIES.filter((t) => S.trophies[t.id]).length;
  $("#trophyCount").textContent = `${n} / ${TROPHIES.length} débloqués`;
  $("#trophies").innerHTML = TROPHIES.map((t) => `<div class="trophy ${S.trophies[t.id] ? "got" : ""}"><div class="ic">${t.ic}</div><div><div class="t">${t.t}</div><div class="d">${t.d}</div></div></div>`).join("");
  $("#setFees").checked = S.settings.fees;
}

// ---------- Fiche actif + passage d'ordre ----------
let openSym = null, range = "1J", tr = { side: "buy", type: "market", mode: "eur" };

function stats(a) {
  const d = (HIST[a.symbol] && HIST[a.symbol].daily) || [];
  if (d.length < 2) return null;
  const ys = d.map((p) => p[1]);
  const rets = [];
  for (let i = 1; i < ys.length; i++) rets.push(Math.log(ys[i] / ys[i - 1]));
  const mean = rets.reduce((s, r) => s + r, 0) / (rets.length || 1);
  const vol = Math.sqrt(rets.reduce((s, r) => s + (r - mean) ** 2, 0) / (rets.length || 1)) * Math.sqrt(a.type === "crypto" ? 365 : 252);
  const volLbl = vol < 0.18 ? ["Faible", "up"] : vol < 0.32 ? ["Moyenne", ""] : vol < 0.55 ? ["Élevée", "down"] : ["Très élevée", "down"];
  return { hi: Math.max(...ys), lo: Math.min(...ys), y1: ys.length ? a.price / ys[0] - 1 : 0, vol, volLbl };
}

function openAsset(sym) {
  openSym = sym; range = "1J";
  tr = { side: tr.side, type: "market", mode: "eur" };
  if (!S.positions[sym] && tr.side === "sell") tr.side = "buy";
  if (!S.shorts[sym] && tr.side === "cover") tr.side = "buy";
  if (tr.side === "short" && BY[sym]?.type === "crypto") tr.side = "buy";
  $("#assetModal").hidden = false;
  $("#assetModal .modal-card").scrollTop = 0;
  document.body.style.overflow = "hidden";
  renderDetail(true);
}
function closeAsset() { openSym = null; $("#assetModal").hidden = true; document.body.style.overflow = ""; }

function seriesFor(a) {
  const h = HIST[a.symbol] || { intraday: [], daily: [] };
  const d = h.daily;
  switch (range) {
    case "1J": return { pts: lastSession(a), base: a.prevClose, tf: (t) => hm(t), ht: (t) => hm(t) };
    case "5J": return { pts: h.intraday, tf: (t) => new Date(t * 1000).toLocaleDateString("fr-FR", { weekday: "short" }) };
    case "1M": return { pts: d.slice(-22), ht: (t) => new Date(t * 1000).toLocaleDateString("fr-FR") };
    case "6M": return { pts: d.slice(-126), ht: (t) => new Date(t * 1000).toLocaleDateString("fr-FR") };
    default: return { pts: d, ht: (t) => new Date(t * 1000).toLocaleDateString("fr-FR") };
  }
}

function renderDetail(full) {
  const a = BY[openSym];
  if (!a) return;
  const box = $("#assetDetail");
  const ch = dayChg(a), st = stats(a), p = S.positions[a.symbol];
  if (full || !$("#chartArea", box)) {
    box.innerHTML = `
      <div class="detail-head">
        <div><div class="muted small">${esc(a.symbol)} · ${a.type === "index" ? "Indice" : a.type === "crypto" ? "Crypto-monnaie" : "Action " + a.region} · ${a.currency}</div><h1 style="margin:0">${esc(a.name)}</h1></div>
        <div style="text-align:right"><div class="price" id="dPrice"></div><div id="dChg"></div></div>
      </div>
      <div class="detail-grid">
        <div>
          <div class="ranges" id="ranges">${["1J", "5J", "1M", "6M", "1A"].map((r) => `<button data-r="${r}" class="${r === range ? "active" : ""}">${r}</button>`).join("")}</div>
          <div id="chartArea" class="chart-box"></div>
          <div class="stats" id="dStats"></div>
          <div class="about"><b>C'est quoi ?</b> ${esc(descOf(a))}${a.type === "index" ? `<div class="muted small" style="margin-top:6px">Dans le jeu, 1 point d'indice = 1 ${CUR_SYM[a.currency] || a.currency}. Dans la vraie vie, on achète un indice via un <span class="term" data-term="ETF">ETF</span>.</div>` : ""}</div>
        </div>
        <div class="trade" id="trade"></div>
      </div>
      <div id="members"></div>
      <div id="assetNews"></div>`;
    renderMembers(a);
    renderAssetNews(a);
    if (!HIST[a.symbol] || Date.now() - HIST[a.symbol].at > 120000) loadHist(a).then(() => { if (openSym === a.symbol) renderDetail(false); });
  }
  $("#dPrice").textContent = priceStr(a);
  $("#dChg").innerHTML = `<span class="chg ${sign(ch)}">${fmtP(ch)}</span> <span class="muted small">aujourd'hui · <i class="dot ${isOpen(a) ? "open" : "closed"}"></i>${openText(a)}</span>`;
  const s = seriesFor(a);
  if (!HIST[a.symbol] && range !== "1J") $("#chartArea").innerHTML = `<div class="empty"><div class="big">⏳</div>Chargement du graphique…</div>`;
  else lineChart($("#chartArea"), s.pts, { base: s.base, fmt: (v) => fmtN(v, v < 10 ? 3 : v > 10000 ? 0 : 2), timeFmt: s.tf, hoverTime: s.ht });
  if (!st) { $("#dStats").innerHTML = `<div class="stat" style="grid-column:1/-1"><div class="l">Statistiques</div><div class="v muted">${HIST[a.symbol]?.err ? "Historique indisponible pour l'instant." : "Chargement…"}</div></div>`; return full && renderTrade(); }
  $("#dStats").innerHTML = `
    <div class="stat"><div class="l"><span class="term" data-term="Clôture">Clôture de la veille</span></div><div class="v">${priceStr(a, a.prevClose)}</div></div>
    <div class="stat"><div class="l">Variation sur 1 an</div><div class="v ${sign(st.y1)}">${fmtP(st.y1)}</div></div>
    <div class="stat"><div class="l">Plus haut 1 an</div><div class="v">${priceStr(a, st.hi)}</div></div>
    <div class="stat"><div class="l">Plus bas 1 an</div><div class="v">${priceStr(a, st.lo)}</div></div>
    <div class="stat"><div class="l"><span class="term" data-term="Volatilité">Volatilité (risque)</span></div><div class="v ${st.volLbl[1]}">${st.volLbl[0]} · ${fmtN(st.vol * 100, 0)} %/an</div></div>
    <div class="stat"><div class="l">Prix en euros</div><div class="v">${fmtE(priceEUR(a))}</div></div>
    ${a.type === "stock" ? (() => { const di = divInfo(a); return `<div class="stat" style="grid-column:1/-1"><div class="l"><span class="term" data-term="Rendement du dividende">Dividende sur 12 mois</span></div><div class="v">${di.sum ? `${fmtN(di.sum, di.sum < 1 ? 3 : 2)} ${CUR_SYM[a.currency] || a.currency} par action · rendement <b class="up">${fmtN(di.yield * 100, 1)} %</b><div class="muted small">Dernier détachement : ${new Date(di.last[0] * 1000).toLocaleDateString("fr-FR", { day: "numeric", month: "long", year: "numeric" })} (${fmtN(di.last[1], di.last[1] < 1 ? 3 : 2)} ${CUR_SYM[a.currency] || a.currency}). Si tu as l'action la veille du prochain détachement, tu touches le dividende.</div>` : `<span class="muted">Aucun dividende versé ces 12 derniers mois</span>`}</div></div>`; })() : ""}
    ${S.shorts[a.symbol] ? (() => { const sp = S.shorts[a.symbol], val = sp.qty * priceEUR(a); return `<div class="stat" style="grid-column:1/-1;background:rgba(244,63,94,.12)"><div class="l">Ta vente à découvert</div><div class="v">${fmtQ(sp.qty)} × vendues à ${fmtE(sp.proceeds / sp.qty)} · à racheter ${fmtE(val)} · <span class="${sign(sp.proceeds - val)}">${plus(sp.proceeds - val)}</span></div></div>`; })() : ""}
    ${p ? `<div class="stat" style="grid-column:1/-1;background:rgba(124,92,255,.15)"><div class="l">Ta position</div><div class="v">${fmtQ(p.qty)} × · PRU ${fmtE(p.cost / p.qty)} · valeur ${fmtE(p.qty * priceEUR(a))} · <span class="${sign(p.qty * priceEUR(a) - p.cost)}">${plus(p.qty * priceEUR(a) - p.cost)}</span></div></div>` : ""}`;
  if (full) renderTrade();
}

function renderMembers(a) {
  const box = $("#members");
  const tag = INDEX_MEMBERS[a.symbol];
  if (!box || !tag) return;
  const list = D.assets.filter((x) => (x.idx || []).includes(tag)).sort((x, y) => dayChg(y) - dayChg(x));
  if (!list.length) return;
  const chip = (x) => `<button class="member" data-sym="${x.symbol}"><span>${esc(x.name)}</span><b class="${sign(dayChg(x))}">${fmtP(dayChg(x))}</b></button>`;
  box.innerHTML = `<div class="about" style="margin-top:16px">
    <div class="card-head" style="margin-bottom:8px"><h2>🧩 Les ${list.length} actions ${a.symbol === "^IXIC" ? "principales du NASDAQ (NASDAQ 100)" : "du " + tag}</h2><span class="muted small">clique sur une entreprise pour l'acheter</span></div>
    <p class="muted small" style="margin-top:0">Un indice, c'est un panier d'entreprises. Tu peux acheter l'indice entier (c'est diversifié) ou choisir une seule de ces entreprises (c'est plus risqué).</p>
    <div class="members">${list.map(chip).join("")}</div></div>`;
}

const TYPES = {
  buy: [["market", "Au marché"], ["limit", "Limite"]],
  sell: [["market", "Marché"], ["limit", "Limite"], ["stop", "Stop"], ["trail", "Suiveur"]],
  short: [["market", "Au marché"], ["limit", "Limite"]],
  cover: [["market", "Au marché"], ["limit", "Limite"], ["stop", "Stop-loss"]],
};
const TYPE_HELP = {
  buy: { market: "Tu achètes tout de suite au prix actuel.", limit: "L'achat se fera seulement si le prix descend à ton prix limite (ou en dessous)." },
  sell: {
    market: "Tu vends tout de suite au prix actuel.",
    limit: "La vente se fera seulement si le prix monte à ton prix limite (ou au-dessus). Pratique pour encaisser un gain.",
    stop: "Stop-loss : filet de sécurité. Vente automatique si le prix tombe à ce niveau ou en dessous.",
    trail: "Stop suiveur : un stop-loss qui monte tout seul quand le prix monte. Il vend si le prix recule de X % depuis son plus haut. Tu protèges tes gains sans plafonner la hausse.",
  },
  short: {
    market: "Tu empruntes des actions et tu les vends tout de suite. Tu gagnes si le prix baisse (tu les rachèteras moins cher), tu perds s'il monte.",
    limit: "La vente à découvert se fera seulement si le prix monte jusqu'à ton prix limite.",
  },
  cover: {
    market: "Tu rachètes tout de suite les actions empruntées pour clôturer ton pari à la baisse.",
    limit: "Rachat automatique si le prix descend à ce niveau : tu encaisses ton gain.",
    stop: "Stop-loss de vente à découvert : rachat automatique si le prix MONTE à ce niveau, pour limiter ta perte.",
  },
};
function renderTrade() {
  const a = BY[openSym], p = S.positions[a.symbol], sp = S.shorts[a.symbol], open = isOpen(a);
  const el = $("#trade");
  if (tr.side === "cover" && !sp) tr.side = "short";
  const types = TYPES[tr.side];
  if (!types.some((t) => t[0] === tr.type)) tr.type = "market";
  const unit = a.type === "index" ? "points" : CUR_SYM[a.currency] || a.currency;
  const defPx = { limit: { buy: 0.98, sell: 1.05, short: 1.03, cover: 0.95 }, stop: { sell: 0.95, cover: 1.08 } }[tr.type]?.[tr.side];
  const sides = [["buy", "Acheter"], ["sell", "Vendre"], ["short", "📉 À découvert"]].concat(sp ? [["cover", "Racheter"]] : []);
  const btn = { buy: "Acheter", sell: "Vendre", short: "Vendre à découvert", cover: "Racheter" }[tr.side];
  el.innerHTML = `
    <div class="seg sides" style="grid-template-columns:repeat(${sides.length},1fr)">${sides.map(([k, l]) => `<button class="${k} ${tr.side === k ? "active" : ""} ${k === "sell" && !p ? "na" : ""} ${k === "short" && a.type === "crypto" ? "na" : ""}" data-side="${k}">${l}</button>`).join("")}</div>
    <div class="seg mode" style="grid-template-columns:repeat(${types.length},1fr)">${types.map(([k, l]) => `<button data-type="${k}" class="${tr.type === k ? "active" : ""}">${l}</button>`).join("")}</div>
    <div class="help" style="margin:-4px 0 10px">${TYPE_HELP[tr.side][tr.type]} ${tr.side === "short" ? `<span class="term" data-term="Vente à découvert">ⓘ</span>` : tr.type === "trail" ? `<span class="term" data-term="Stop suiveur">ⓘ</span>` : ""}</div>
    ${!open && tr.type === "market" ? `<div class="warnbox">🌙 Le marché est fermé. Ton ordre sera exécuté automatiquement à la réouverture, au premier prix disponible.</div>` : ""}
    ${tr.type === "limit" || tr.type === "stop" ? `<div class="field"><label>${tr.type === "stop" ? "Prix de déclenchement" : "Prix limite"} (${unit})</label><input type="number" id="limitPx" step="any" value="${(a.price * defPx).toFixed(2)}"></div>` : ""}
    ${tr.type === "trail" ? `<div class="field"><label>Écart sous le plus haut (%)</label><input type="number" id="trailPct" min="1" max="50" step="0.5" value="5"><div class="help" id="trailHelp"></div></div>` : ""}
    <div class="seg mode" style="margin-bottom:8px"><button data-mode="eur" class="${tr.mode === "eur" ? "active" : ""}">Montant en €</button><button data-mode="qty" class="${tr.mode === "qty" ? "active" : ""}">Quantité</button></div>
    <div class="field"><label>${tr.mode === "eur" ? { buy: "Combien veux-tu investir ? (€)", sell: "Combien veux-tu vendre ? (€)", short: "Pour combien veux-tu parier à la baisse ? (€)", cover: "Pour combien veux-tu racheter ? (€)" }[tr.side] : "Nombre de parts"}</label><input type="number" id="amt" min="0" step="any" placeholder="${tr.mode === "eur" ? "ex : 500" : "ex : 2"}">
      <div class="quick">${[0.1, 0.25, 0.5, 1].map((f) => `<button data-q="${f}">${f === 1 ? "Max" : f * 100 + " %"}</button>`).join("")}</div></div>
    <div class="summary" id="summary"></div>
    <button class="btn ${tr.side === "buy" || tr.side === "cover" ? "buy" : "sell"}" id="go">${btn} ${esc(a.name)}</button>
    <div class="help">💵 Disponible : <b>${fmtE(S.cash)}</b>${p ? ` · Tu possèdes <b>${fmtQ(p.qty)}</b> part(s)` : ""}${sp ? ` · Vendu à découvert : <b>${fmtQ(sp.qty)}</b> part(s)` : ""}
      ${tr.side === "short" ? `<br>📉 Tu peux encore parier à la baisse pour <b>${fmtE(shortRoom())}</b>.` : ""}<br>Les parts fractionnées (ex : 0,5 action) sont autorisées, comme sur certaines applis.</div>
    <div class="alert-box">
      <div class="small"><b>🔔 M'alerter si le prix passe</b></div>
      <div class="alert-row"><input type="number" id="alertPx" step="any" value="${(a.price * 1.05).toFixed(2)}"><span class="muted small">${unit}</span><button class="btn small ghost" id="addAlert">Créer l'alerte</button></div>
      ${S.priceAlerts.filter((x) => x.sym === a.symbol).map((x) => `<div class="small">• ${x.dir === "above" ? "au-dessus de" : "en dessous de"} ${priceStr(a, x.px)} <button class="linkish" data-delalert="${x.id}">supprimer</button></div>`).join("")}
    </div>`;
  updateSummary();
}

function readOrder() {
  const a = BY[openSym], p = S.positions[a.symbol], sp = S.shorts[a.symbol];
  const v = parseFloat(($("#amt")?.value || "").replace(",", "."));
  const lim = tr.type === "limit" || tr.type === "stop" ? parseFloat(($("#limitPx")?.value || "").replace(",", ".")) : null;
  const trail = tr.type === "trail" ? parseFloat(($("#trailPct")?.value || "").replace(",", ".")) / 100 : null;
  const refNative = lim || a.price;
  const refEUR = toEUR(refNative, a.currency);
  let qty = !(v > 0) ? 0 : tr.mode === "eur" ? v / refEUR : v;
  if ((tr.side === "buy" || tr.side === "cover") && tr.mode === "eur" && S.settings.fees && qty > 0) qty = (v - feeFor(v)) / refEUR;
  qty = Math.floor(qty * 1e4) / 1e4;
  return { a, p, sp, qty, lim, trail, refEUR, gross: qty * refEUR, fee: qty > 0 ? feeFor(qty * refEUR) : 0 };
}
function updateSummary() {
  const o = readOrder();
  const pays = tr.side === "buy" || tr.side === "cover";
  const total = pays ? o.gross + o.fee : o.gross - o.fee;
  let warn = "";
  if (tr.side === "buy" && o.gross + o.fee > S.cash + 1e-6) warn = `<div class="down small">⚠️ Pas assez d'argent disponible.</div>`;
  if (tr.side === "sell" && o.p && o.qty > o.p.qty + 1e-9) warn = `<div class="down small">⚠️ Tu n'as que ${fmtQ(o.p.qty)} part(s).</div>`;
  if (tr.side === "short" && o.gross > shortRoom() + 1e-6) warn = `<div class="down small">⚠️ Tu ne peux parier à la baisse que pour ${fmtE(shortRoom())} de plus.</div>`;
  if (tr.side === "cover" && o.sp && o.qty > o.sp.qty + 1e-9) warn = `<div class="down small">⚠️ Tu n'as que ${fmtQ(o.sp.qty)} part(s) à racheter.</div>`;
  if (tr.type === "trail" && $("#trailHelp")) $("#trailHelp").innerHTML = o.trail > 0 ? `Aujourd'hui, la vente se déclencherait sous <b>${priceStr(o.a, o.a.price * (1 - o.trail))}</b>. Si le prix monte, ce seuil monte avec lui.` : "";
  $("#summary").innerHTML = `
    <div><span>Quantité</span><b>${fmtQ(o.qty)}</b></div>
    <div><span>Prix ${tr.type === "market" || tr.type === "trail" ? "actuel" : "visé"} (en €)</span><span>${fmtE(o.refEUR)}</span></div>
    <div><span><span class="term" data-term="Frais de courtage">Frais</span></span><span>${fmtE(o.fee)}</span></div>
    <div class="total"><span>${pays ? "Total à payer" : "Tu recevras"}</span><span>${fmtE(total)}</span></div>${warn}
    ${tr.side === "buy" && o.qty > 0 ? `<div class="risk">🎲 Si le prix <b class="up">monte de 10 %</b> : <b class="up">+${fmtE(o.gross * 0.1)}</b> · s'il <b class="down">baisse de 10 %</b> : <b class="down">−${fmtE(o.gross * 0.1)}</b><br>Ça représenterait <b>${fmtN((o.gross / totalValue()) * 100, 0)} %</b> de ton portefeuille${o.gross / totalValue() > 0.3 ? " : c'est beaucoup sur un seul actif ⚠️" : "."}</div>` : ""}
    ${tr.side === "short" && o.qty > 0 ? `<div class="risk">🎲 Si le prix <b class="down">baisse de 10 %</b> : <b class="up">+${fmtE(o.gross * 0.1)}</b> · s'il <b class="up">monte de 10 %</b> : <b class="down">−${fmtE(o.gross * 0.1)}</b><br>⚠️ Ton gain est limité (le prix ne peut pas descendre sous 0), mais ta perte ne l'est pas : si l'action double, tu perds 100 %. Si elle monte de 50 %, le courtier rachète d'office (<span class="term" data-term="Appel de marge">appel de marge</span>).</div>` : ""}
    ${tr.side === "sell" && o.qty > 0 && o.p ? (() => { const g = o.gross - o.fee - (o.p.cost / o.p.qty) * o.qty; return `<div class="risk">Résultat de cette vente : <b class="${sign(g)}">${plus(g)}</b> ${g >= 0 ? "de plus-value 🎉" : "de moins-value"}</div>`; })() : ""}
    ${tr.side === "cover" && o.qty > 0 && o.sp ? (() => { const g = (o.sp.proceeds / o.sp.qty) * o.qty - o.gross - o.fee; return `<div class="risk">Résultat de ce rachat : <b class="${sign(g)}">${plus(g)}</b> ${g >= 0 ? "de gain 🎉 (le prix a baissé)" : "de perte (le prix a monté)"}</div>`; })() : ""}`;
  $("#go").classList.toggle("soft", !(o.qty > 0) || !!warn);
  return warn;
}

function submitOrder() {
  const o = readOrder(), a = o.a;
  if (!(o.qty > 0)) { $("#amt").focus(); return toast(tr.mode === "eur" ? "✏️ Écris d'abord le montant en euros (ou clique sur 10 %, 25 %…)." : "✏️ Écris d'abord le nombre de parts (ou clique sur 10 %, 25 %…).", "err"); }
  if (tr.side === "buy" && o.gross + o.fee > S.cash + 1e-6) return toast(`❌ Pas assez d'argent disponible : il te faut ${fmtE(o.gross + o.fee)} et tu as ${fmtE(S.cash)}.`, "err");
  if (tr.side === "sell" && (!o.p || o.qty > o.p.qty + 1e-9)) return toast(`❌ Tu n'as que ${fmtQ(o.p ? o.p.qty : 0)} part(s) à vendre.`, "err");
  if (tr.side === "short" && a.type === "crypto") return toast("❌ La vente à découvert n'est pas possible sur les cryptos dans le jeu.", "err");
  if (tr.side === "short" && o.gross > shortRoom() + 1e-6) return toast(`❌ Tu ne peux parier à la baisse que pour ${fmtE(shortRoom())} de plus (pas plus que la valeur de ton portefeuille au total).`, "err");
  if (tr.side === "cover" && (!o.sp || o.qty > o.sp.qty + 1e-9)) return toast(`❌ Tu n'as que ${fmtQ(o.sp ? o.sp.qty : 0)} part(s) à racheter.`, "err");
  if ((tr.type === "limit" || tr.type === "stop") && !(o.lim > 0)) return toast("Indique un prix valide.", "err");
  if (tr.type === "trail" && !(o.trail > 0 && o.trail < 0.9)) return toast("Indique un écart valide (par exemple 5 %).", "err");
  if (tr.type === "market" && isOpen(a)) {
    const err = execute(a.symbol, tr.side, o.qty);
    if (err) return toast("❌ " + err, "err");
    toast(`✅ ${SIDE[tr.side]} de ${fmtQ(o.qty)} ${a.name} à ${priceStr(a)}`, "ok");
  } else {
    const ord = { id: uid(), sym: a.symbol, side: tr.side, type: tr.type, qty: o.qty, limit: o.lim, created: Date.now() };
    if (tr.type === "trail") { ord.trail = o.trail; ord.peak = a.price; }
    S.orders.push(ord);
    if (tr.type === "limit") S.everLimit = true;
    if (tr.type === "stop" || tr.type === "trail") S.everStop = true;
    if (tr.type === "trail") S.everTrail = true;
    save();
    toast(`📝 Ordre enregistré. Il s'exécutera automatiquement ${tr.type === "market" ? "à l'ouverture du marché" : "quand le prix sera atteint"}. Retrouve-le dans l'onglet Ordres.`, "ok");
    processOrders();
  }
  snapshot(); checkTrophies();
  if (tr.side === "sell" && !S.positions[a.symbol]) tr.side = "buy";
  if (tr.side === "cover" && !S.shorts[a.symbol]) tr.side = "short";
  renderAll(); renderDetail(true);
}

// ---------- Actualités ----------
let NEWS = null, newsAt = 0;
async function loadNews() {
  if (NEWS && Date.now() - newsAt < 300000) return NEWS;
  try {
    const r = await fetch("data/news.json?t=" + Math.floor(Date.now() / 300000));
    if (!r.ok) throw new Error();
    NEWS = await r.json(); newsAt = Date.now();
  } catch { if (!NEWS) NEWS = { market: [], bySym: {}, earnings: {}, err: true }; }
  return NEWS;
}
const ago = (d) => {
  const m = Math.round((Date.now() / 1000 - d) / 60);
  if (m < 60) return `il y a ${Math.max(1, m)} min`;
  if (m < 1440) return `il y a ${Math.round(m / 60)} h`;
  const j = Math.round(m / 1440); return `il y a ${j} jour${j > 1 ? "s" : ""}`;
};
function newsItem(x, sym) {
  const a = sym && BY[sym];
  return `<div class="news">
    <a href="${esc(x.l)}" target="_blank" rel="noopener" data-newsread>${esc(x.t)}</a>
    <div class="news-meta">${a ? `<button class="chip-mini" data-sym="${a.symbol}">${esc(a.name)}</button>` : ""}<span>${esc(x.s || "")}</span><span>· ${ago(x.d)}</span>
    ${(x.tags || []).map((t) => C.tags[t] ? `<span class="tag" data-tag="${t}">${C.tags[t].ic} ${C.tags[t].n}</span>` : "").join("")}</div></div>`;
}
function upcomingEvents(days = 21) {
  const today = new Date(); today.setHours(0, 0, 0, 0);
  const lim = new Date(today.getTime() + days * 864e5);
  const ev = C.events.map((e) => ({ ...e }));
  // Rapport sur l'emploi américain : en général le 1er vendredi du mois, 14h30
  for (let m = 0; m < 2; m++) {
    const d = new Date(today.getFullYear(), today.getMonth() + m, 1);
    while (d.getDay() !== 5) d.setDate(d.getDate() + 1);
    if (d.getDate() <= 2) d.setDate(d.getDate() + 7); // jour férié ou trop tôt : publication décalée d'une semaine
    const iso = `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, "0")}-${String(d.getDate()).padStart(2, "0")}`;
    ev.push({ d: iso, h: "14:30", type: "emploi", t: "Chiffres de l'emploi aux États-Unis (date habituelle)", ic: "👷" });
  }
  for (const [sym, d] of Object.entries((NEWS && NEWS.earnings) || {})) {
    const a = BY[sym]; if (a) ev.push({ d, type: "resultats", t: `Résultats de ${a.name}`, ic: "📊", sym });
  }
  return ev.map((e) => ({ ...e, date: new Date(e.d + "T00:00:00") }))
    .filter((e) => e.date >= today && e.date <= lim)
    .sort((x, y) => x.date - y.date || (x.sym ? 1 : 0) - (y.sym ? 1 : 0));
}
function eventsHtml(list) {
  if (!list.length) return `<div class="empty small">Pas de grand rendez-vous prévu dans les 3 prochaines semaines.</div>`;
  let html = "", last = "";
  for (const e of list) {
    const day = e.date.toLocaleDateString("fr-FR", { weekday: "long", day: "numeric", month: "long" });
    if (day !== last) { html += `<div class="ev-day">${day}</div>`; last = day; }
    const own = e.sym && S.positions[e.sym];
    html += `<details class="ev ${own ? "own" : ""}"><summary><span>${e.ic}</span><b>${esc(e.t)}</b>${e.h ? `<span class="muted small">${e.h}</span>` : ""}${own ? `<span class="badge own">dans ton portefeuille</span>` : ""}</summary>
      <div class="help">${C.eventHelp[e.type] || ""}${e.sym ? ` <button class="linkish" data-sym="${e.sym}">Voir la fiche →</button>` : ""}</div></details>`;
  }
  return html;
}
async function renderActus() {
  const box = $("#actusBody");
  const n = await loadNews();
  if (currentView !== "actus") return;
  const ev = upcomingEvents();
  const mine = [...new Set([...Object.keys(S.positions), ...S.favs])];
  const mineNews = mine.flatMap((s) => (n.bySym[s] || []).map((x) => ({ x, s }))).sort((a, b) => b.x.d - a.x.d).slice(0, 12);
  const all = Object.entries(n.bySym).filter(([s]) => BY[s] && BY[s].type === "stock")
    .flatMap(([s, l]) => l.slice(0, 2).map((x) => ({ x, s }))).sort((a, b) => b.x.d - a.x.d).slice(0, 25);
  const tagCount = {};
  for (const x of [...n.market, ...all.map((y) => y.x)]) for (const t of x.tags || []) tagCount[t] = (tagCount[t] || 0) + 1;
  const hot = Object.entries(tagCount).sort((a, b) => b[1] - a[1]).slice(0, 4);
  box.innerHTML = `
    ${n.err ? `<div class="warnbox">Les actualités ne sont pas encore disponibles. Elles arrivent quelques minutes après la mise à jour du jeu.</div>` : ""}
    ${hot.length ? `<div class="card"><div class="card-head"><h2>🔥 Les sujets du moment</h2></div><div class="hot">${hot.map(([t, c]) => `<div class="hot-item"><div class="hot-h">${C.tags[t].ic} <b>${C.tags[t].n}</b> <span class="muted small">${c} info${c > 1 ? "s" : ""}</span></div><div class="small">${C.tags[t].e}</div></div>`).join("")}</div></div>` : ""}
    <div class="two-col">
      <div>
        ${mine.length ? `<div class="card"><div class="card-head"><h2>💼 Infos sur tes actions et favoris</h2></div>${mineNews.length ? mineNews.map((y) => newsItem(y.x, y.s)).join("") : `<div class="empty small">Pas d'info récente sur tes actions.</div>`}</div>` : ""}
        <div class="card"><div class="card-head"><h2>🗞️ Le marché en ce moment</h2>${n.updated ? `<span class="muted small">mis à jour ${ago(n.updated)}</span>` : ""}</div>${n.market.length ? n.market.slice(0, 15).map((x) => newsItem(x)).join("") : `<div class="empty small">Aucune actualité pour l'instant.</div>`}</div>
        <div class="card"><div class="card-head"><h2>🏢 Dernières infos des entreprises</h2></div>${all.length ? all.map((y) => newsItem(y.x, y.s)).join("") : `<div class="empty small">Aucune actualité pour l'instant.</div>`}</div>
      </div>
      <div><div class="card"><div class="card-head"><h2>📅 À venir</h2><span class="muted small">3 prochaines semaines · clique pour comprendre</span></div>${eventsHtml(ev)}</div></div>
    </div>
    <p class="disclaimer">Actualités : Google Actualités (titres et liens vers les médias). Dates des résultats : Yahoo Finance. Dates BCE et Fed : sites officiels.</p>`;
}
async function renderAssetNews(a) {
  const box = $("#assetNews");
  if (!box || a.type === "crypto" && false) return;
  const n = await loadNews();
  if (openSym !== a.symbol || !$("#assetNews")) return;
  const list = (n.bySym[a.symbol] || []).slice(0, 6);
  const ed = n.earnings && n.earnings[a.symbol];
  box.innerHTML = `<div class="about" style="margin-top:16px"><div class="card-head" style="margin-bottom:6px"><h2>📰 Actualités ${a.type === "index" ? "du " : "de "}${esc(a.name)}</h2></div>
    ${ed ? `<div class="warnbox">📊 Prochains résultats : <b>${new Date(ed + "T00:00:00").toLocaleDateString("fr-FR", { weekday: "long", day: "numeric", month: "long" })}</b>. ${C.eventHelp.resultats}</div>` : ""}
    ${list.length ? list.map((x) => newsItem(x)).join("") : `<div class="muted small">Pas d'actualité récente trouvée${n.err ? " (actualités pas encore disponibles)" : ""}.</div>`}</div>`;
}

// ---------- Apprendre ----------
let learnTab = "lessons", lessonIdx = null, quiz = null;

function renderLearn() {
  const done = S.lessons.length, tot = C.lessons.length;
  $("#learnProgress").innerHTML = `<div style="font-size:1.6rem">${done}/${tot}</div><div class="muted small">leçons terminées</div><div class="bar" style="margin-top:6px"><i style="width:${(done / tot) * 100}%"></i></div>`;
  $$("#learnTabs .chip").forEach((b) => b.classList.toggle("active", b.dataset.l === learnTab));
  const body = $("#learnBody");
  if (learnTab === "lessons") {
    if (lessonIdx == null) {
      body.innerHTML = `<div class="lessons">${C.lessons.map((l, i) => `<div class="lesson-card" data-lesson="${i}">${S.lessons.includes(l.id) ? `<span class="done">✓ Lu</span>` : ""}<div class="ic">${l.icon}</div><div class="muted small">Leçon ${i + 1}</div><h3>${l.title}</h3></div>`).join("")}</div>`;
    } else {
      const l = C.lessons[lessonIdx];
      body.innerHTML = `<div class="card lesson"><button class="btn ghost small" data-lesson-back>← Toutes les leçons</button>
        <div class="muted small" style="margin-top:12px">Leçon ${lessonIdx + 1} / ${tot}</div><h1>${l.icon} ${l.title}</h1>
        <div class="body">${l.body}</div><div class="keybox">💡 <b>À retenir :</b> ${l.key}</div>
        <div class="lesson-nav">${lessonIdx > 0 ? `<button class="btn ghost" data-lesson="${lessonIdx - 1}">← Précédente</button>` : "<span></span>"}
        <button class="btn primary" data-lesson-done>${lessonIdx < tot - 1 ? "J'ai compris ✓ Leçon suivante →" : "J'ai compris ✓ Terminer"}</button></div></div>`;
    }
  } else if (learnTab === "glossary") {
    body.innerHTML = `<div class="glossary">${Object.entries(C.glossary).sort((x, y) => x[0].localeCompare(y[0], "fr")).map(([k, v]) => `<div class="gloss"><b>${k}</b><div>${v}</div></div>`).join("")}</div>`;
  } else if (learnTab === "quiz") renderQuiz();
  else if (learnTab === "sim") renderSim();
}

function renderQuiz() {
  const body = $("#learnBody");
  if (!quiz) {
    body.innerHTML = `<div class="card quiz" style="text-align:center"><div style="font-size:3rem">❓</div><h1>Quiz de la bourse</h1><p>${C.quiz.length} questions pour tester tes connaissances. Meilleur score : <b>${S.quizBest}/${C.quiz.length}</b></p><button class="btn primary" data-quiz-start>Commencer le quiz</button></div>`;
    return;
  }
  if (quiz.i >= quiz.qs.length) {
    const sc = quiz.score, tot = quiz.qs.length;
    if (sc > S.quizBest) { S.quizBest = sc; save(); checkTrophies(); }
    const msg = sc === tot ? "Parfait ! Tu es prêt(e) à investir 🧠" : sc >= Math.ceil(tot * 0.8) ? "Très bien ! Tu as compris l'essentiel 👏" : sc >= 8 ? "Pas mal ! Relis quelques leçons pour progresser 📚" : "Courage ! Les leçons vont t'aider 💪";
    body.innerHTML = `<div class="card quiz" style="text-align:center"><div style="font-size:3rem">${sc >= Math.ceil(tot * 0.8) ? "🏆" : "📚"}</div><h1>${sc} / ${tot}</h1><p>${msg}</p><button class="btn primary" data-quiz-start>Recommencer</button></div>`;
    return;
  }
  const q = quiz.qs[quiz.i];
  body.innerHTML = `<div class="card quiz"><div class="bar"><i style="width:${(quiz.i / quiz.qs.length) * 100}%"></i></div>
    <div class="muted small" style="margin-top:10px">Question ${quiz.i + 1} / ${quiz.qs.length} · Score : ${quiz.score}</div>
    <div class="q">${q.q}</div><div class="answers">${q.a.map((t, i) => `<button data-ans="${i}">${t}</button>`).join("")}</div><div id="quizFb"></div></div>`;
}
function answerQuiz(i) {
  const q = quiz.qs[quiz.i];
  $$(".answers button").forEach((b, k) => { b.disabled = true; if (k === q.c) b.classList.add("ok"); else if (k === i) b.classList.add("ko"); });
  if (i === q.c) quiz.score++;
  $("#quizFb").innerHTML = `<div class="keybox">${i === q.c ? "✅ Bonne réponse !" : "❌ Raté."} ${q.e}</div><button class="btn primary" data-quiz-next>${quiz.i < quiz.qs.length - 1 ? "Question suivante →" : "Voir mon score"}</button>`;
}

function renderSim() {
  const body = $("#learnBody");
  body.innerHTML = `<div class="card"><h2>🧮 La magie des intérêts composés</h2><p class="muted">Combien deviendrait ton argent si tu l'investissais régulièrement pendant des années ? Change les chiffres pour voir.</p>
    <div class="sim"><div>
      <div class="field"><label>Somme de départ (€)</label><input type="number" id="simStart" value="1000"></div>
      <div class="field"><label>Ajout chaque mois (€)</label><input type="number" id="simMonth" value="50"></div>
      <div class="field"><label>Rendement moyen par an (%)</label><input type="number" id="simRate" value="7" step="0.5"></div>
      <div class="field"><label>Durée (années)</label><input type="number" id="simYears" value="20"></div>
      <div id="simOut" class="summary"></div>
      <p class="muted small">7 %/an ≈ moyenne historique des grands indices d'actions sur très longue période, mais ce n'est jamais garanti : certaines années sont fortement négatives.</p>
    </div><div><div id="simChart" class="chart-box" style="height:320px"></div></div></div></div>`;
  updateSim();
}
function updateSim() {
  const s = +$("#simStart").value || 0, m = +$("#simMonth").value || 0, r = (+$("#simRate").value || 0) / 100, y = Math.min(60, Math.max(1, +$("#simYears").value || 1));
  let v = s, dep = s; const pts = [[0, s]];
  for (let k = 1; k <= y * 12; k++) { v = v * (1 + r / 12) + m; dep += m; if (k % 12 === 0) pts.push([k / 12, v]); }
  $("#simOut").innerHTML = `<div><span>Total versé</span><b>${fmtE(dep)}</b></div><div><span>Gains des intérêts</span><b class="up">${plus(v - dep)}</b></div><div class="total"><span>Capital final</span><span>${fmtE(v)}</span></div>`;
  lineChart($("#simChart"), pts, { color: "var(--accent2)", fmt: (x) => fmtE(x).replace(/,\d\d/, ""), timeFmt: (t) => `${t} an${t > 1 ? "s" : ""}`, hoverTime: (t) => `Après ${t} an${t > 1 ? "s" : ""}` });
}

// ---------- Infobulles & notifications ----------
const tip = $("#tooltip");
function showTip(el) {
  if (el.dataset.tag) {
    const g = C.tags[el.dataset.tag]; if (!g) return;
    tip.innerHTML = `<b>${g.ic} ${g.n}</b><br>${g.e}`; tip.hidden = false;
    const r = el.getBoundingClientRect();
    tip.style.left = Math.min(window.innerWidth - 310, Math.max(8, r.left)) + "px";
    tip.style.top = (r.bottom + 8 + tip.offsetHeight > window.innerHeight ? r.top - tip.offsetHeight - 8 : r.bottom + 8) + "px";
    return;
  }
  const k = el.dataset.term;
  const def = k === "__delay"
    ? "Les prix viennent de Yahoo Finance et sont rafraîchis automatiquement toutes les 10 à 15 minutes environ. Ils peuvent donc avoir un petit retard sur le marché réel. La page se met à jour toute seule."
    : C.glossary[k];
  if (!def) return;
  tip.innerHTML = k === "__delay" ? def : `<b>${k}</b><br>${def}`;
  tip.hidden = false;
  const r = el.getBoundingClientRect();
  const left = Math.min(window.innerWidth - 310, Math.max(8, r.left));
  tip.style.left = left + "px";
  tip.style.top = (r.bottom + 8 + tip.offsetHeight > window.innerHeight ? r.top - tip.offsetHeight - 8 : r.bottom + 8) + "px";
}
document.addEventListener("mouseover", (e) => { const t = e.target.closest(".term, .tag"); if (t) showTip(t); });
document.addEventListener("mouseout", (e) => { if (e.target.closest(".term, .tag")) tip.hidden = true; });

function confetti() {
  if (window.matchMedia("(prefers-reduced-motion: reduce)").matches) return;
  const box = document.createElement("div");
  box.className = "confetti";
  const colors = ["#7c5cff", "#22d3ee", "#22c55e", "#f59e0b", "#f43f5e"];
  for (let i = 0; i < 60; i++) {
    const p = document.createElement("i");
    p.style.left = Math.random() * 100 + "vw";
    p.style.background = colors[i % colors.length];
    p.style.animationDelay = Math.random() * 0.4 + "s";
    p.style.animationDuration = 1.6 + Math.random() * 1.2 + "s";
    p.style.transform = `rotate(${Math.random() * 360}deg)`;
    box.appendChild(p);
  }
  document.body.appendChild(box);
  setTimeout(() => box.remove(), 3500);
}

function toast(msg, kind = "") {
  const t = document.createElement("div");
  t.className = "toast " + kind; t.textContent = msg;
  const box = $("#toasts");
  box.appendChild(t);
  while (box.children.length > 3) box.firstChild.remove();
  setTimeout(() => t.remove(), 4000);
}

// ---------- Remonter le temps (mode rétro) ----------
// Rejoue une vraie période passée en accéléré, avec une partie séparée de 10 000 €.
let RETRO_LIST = null, RETRO = null, retroTimer = null, retroSpeed = 1, retroErr = null;
const RSTART = 10000;
const rg = () => S.retro.game;
async function loadRetroList() {
  if (RETRO_LIST) return RETRO_LIST;
  try {
    const r = await fetch("data/scenarios/index.json?t=" + Math.floor(Date.now() / 3600e3));
    if (!r.ok) throw new Error("HTTP " + r.status);
    RETRO_LIST = await r.json();
  } catch (e) { retroErr = e.message; RETRO_LIST = []; }
  return RETRO_LIST;
}
async function loadRetro(id) {
  if (RETRO && RETRO.id === id) return RETRO;
  const r = await fetch(`data/scenarios/${id}.json?t=${Math.floor(Date.now() / 3600e3)}`);
  if (!r.ok) throw new Error("HTTP " + r.status);
  const d = await r.json();
  d.evs = (d.events || []).map(([date, ic, text]) => ({ t: Date.parse(date + "T12:00:00Z") / 1000, date, ic, text }));
  d.by = Object.fromEntries(d.assets.map((a) => [a.s, a]));
  d.info = (RETRO_LIST || []).find((x) => x.id === id) || { title: id, ic: "⏳" };
  RETRO = d;
  return d;
}
const rFx = (day) => (RETRO.fx && RETRO.fx[day]) || 1;
const rPx = (a, day) => (a.cur === "USD" ? a.c[day] / rFx(day) : a.c[day]);
const rNative = (a, v) => (a.type === "index" ? fmtN(v, 0) + " pts" : fmtN(v, v < 10 ? 3 : 2) + " " + (CUR_SYM[a.cur] || a.cur));
const rDate = (day, opts = { day: "numeric", month: "long", year: "numeric" }) => new Date(RETRO.days[day] * 1000).toLocaleDateString("fr-FR", opts);
function rValue(g = rg()) {
  let v = g.cash;
  for (const [sym, p] of Object.entries(g.pos)) { const a = RETRO.by[sym]; if (a) v += p.qty * rPx(a, g.day); }
  return v;
}
function retroPause() { clearInterval(retroTimer); retroTimer = null; }
function retroPlay() {
  retroPause();
  if (!rg() || rg().done) return;
  retroTimer = setInterval(() => retroStep(1, true), 1000 / retroSpeed);
}
function retroStep(n, auto) {
  const g = rg();
  if (!g || g.done || !RETRO) return retroPause();
  const last = RETRO.days.length - 1;
  for (let k = 0; k < n && g.day < last; k++) {
    g.day++;
    g.vals.push(+rValue(g).toFixed(2));
    const ev = RETRO.evs.findIndex((e, i) => i > g.ev && e.t <= RETRO.days[g.day]);
    if (ev >= 0) {
      g.ev = RETRO.evs.reduce((m, e, i) => (e.t <= RETRO.days[g.day] ? i : m), g.ev);
      g.flash = true;
      if (auto) retroPause(); // on fait une pause pour lire l'info
      break;
    }
  }
  const wasDone = g.done;
  if (g.day >= last) retroFinish();
  save();
  if (auto && retroTimer && !wasDone && !g.done) retroUpdate(); else renderRetro();
}
function retroFinish() {
  const g = rg(), ref = RETRO.by[RETRO.ref];
  retroPause();
  g.done = true;
  const perf = rValue(g) / g.start - 1, refPerf = ref ? ref.c[ref.c.length - 1] / ref.c[0] - 1 : 0;
  const prev = S.retro.best[g.id];
  if (!prev || perf > prev.perf) S.retro.best[g.id] = { perf, ref: refPerf, at: Date.now() };
  if (perf > refPerf) confetti();
  checkTrophies();
}
function retroTrade(sym, side) {
  const g = rg(), a = RETRO.by[sym];
  if (!g || g.done || !a) return;
  const px = rPx(a, g.day), want = g.amt === "max" ? Infinity : +g.amt;
  if (side === "buy") {
    const spend = Math.min(want, g.cash);
    if (spend < 1) return toast("Plus assez d'argent disponible : vends quelque chose d'abord.", "err");
    const p = g.pos[sym] || { qty: 0, cost: 0 };
    p.qty += spend / px; p.cost += spend; g.pos[sym] = p; g.cash -= spend;
  } else {
    const p = g.pos[sym];
    if (!p) return toast(`Tu n'as pas de ${a.name} à vendre.`, "err");
    const q = Math.min(p.qty, want / px);
    p.cost -= (p.cost / p.qty) * q; p.qty -= q; g.cash += q * px;
    if (p.qty < 1e-6) delete g.pos[sym];
  }
  g.trades++;
  g.vals[g.vals.length - 1] = +rValue(g).toFixed(2);
  save(); retroUpdate();
}
async function retroStart(id) {
  try { await loadRetroList(); await loadRetro(id); } catch (e) { return toast("❌ Impossible de charger ce scénario : " + e.message, "err"); }
  S.retro.game = { id, day: 0, cash: RSTART, start: RSTART, pos: {}, vals: [RSTART], ev: -1, amt: "1000", trades: 0, done: false };
  retroSpeed = 1; save(); await renderRetro(); window.scrollTo({ top: 0 });
}

async function renderRetro() {
  const box = $("#retroBody");
  if (!box) return;
  const g = rg();
  if (!RETRO_LIST) { box.innerHTML = `<div class="empty"><div class="big">⏳</div>Chargement des scénarios…</div>`; await loadRetroList(); }
  if (g && (!RETRO || RETRO.id !== g.id)) {
    try { await loadRetro(g.id); } catch (e) { S.retro.game = null; save(); }
  }
  if (!rg()) return renderRetroList(box);
  renderRetroGame(box);
}
function renderRetroList(box) {
  const list = RETRO_LIST || [];
  box.innerHTML = `
    <div class="card learn-head"><div>
      <h1>⏳ Remonter le temps</h1>
      <p>Rejoue une <b>vraie période</b> de l'histoire de la bourse, en accéléré, avec les vrais prix de l'époque. Tu pars avec <b>10 000 €</b>, les jours défilent (1 seconde = 1 jour de bourse) et les grandes nouvelles de l'époque tombent au bon moment. À toi de décider : acheter, vendre, ou attendre !</p>
      <p class="muted small">Ce mode est séparé de ta vraie partie : il ne touche pas à ton portefeuille. Pour aller vite, il n'y a pas de frais et tu achètes au prix de clôture du jour.</p>
    </div></div>
    ${!list.length ? `<div class="empty"><div class="big">🕰️</div>Les scénarios ne sont pas encore disponibles${retroErr ? ` (${esc(retroErr)})` : ""}. Reviens dans quelques minutes !</div>` : ""}
    <div class="scen-grid">${list.map((x) => { const b = S.retro.best[x.id]; return `<div class="card scen">
      <div class="scen-ic">${x.ic}</div>
      <h2>${esc(x.title)}</h2>
      <div class="muted small">${new Date(x.start).toLocaleDateString("fr-FR", { month: "long", year: "numeric" })} → ${new Date(x.end).toLocaleDateString("fr-FR", { month: "long", year: "numeric" })} · ${x.days} jours de bourse · <span class="badge">${esc(x.level)}</span></div>
      <p>${esc(x.pitch)}</p>
      ${b ? `<div class="small">🏅 Ton record : <b class="${sign(b.perf)}">${fmtP(b.perf)}</b> <span class="muted">(l'indice : ${fmtP(b.ref)})</span>${b.perf > b.ref ? " 🦸" : ""}</div>` : ""}
      <button class="btn primary" data-rstart="${x.id}">${b ? "Rejouer" : "Jouer"} ▶</button>
    </div>`; }).join("")}</div>`;
}
// Rendu complet (boutons compris), puis mise à jour légère à chaque jour qui passe
// (on ne recrée pas les boutons pendant la lecture, sinon ils deviennent impossibles à cliquer)
function renderRetroGame(box) {
  const g = rg(), R = RETRO, ref = R.by[R.ref];
  const playing = !!retroTimer;
  const rows = R.assets.map((a) => `<tr data-row="${a.s}"><td><b>${esc(a.name)}</b><div class="muted small">${a.type === "index" ? "Indice" : a.type === "crypto" ? "Crypto" : esc(a.s)}</div></td>
      <td class="c-sp"></td><td class="num c-px"></td><td class="num c-ch0"></td><td class="num c-have"></td>
      <td class="rbtns">${g.done ? "" : `<button class="btn small buy" data-rbuy="${a.s}">Acheter</button><button class="btn small sell" data-rsell="${a.s}">Vendre</button>`}</td></tr>`).join("");
  box.innerHTML = `
    <div class="card retro-top">
      <div class="retro-title"><span class="scen-ic">${R.info.ic}</span><div><div class="muted small">${esc(R.info.title)}</div><div class="retro-date" id="rDate"></div></div></div>
      <div class="retro-prog"><i id="rProg"></i></div>
      <div class="muted small" id="rDay"></div>
      ${g.done ? "" : `<div class="retro-ctrl">
        <button class="btn ${playing ? "ghost" : "primary"}" data-rplay>${playing ? "⏸ Pause" : "▶ Lecture"}</button>
        ${[1, 3, 8].map((x) => `<button class="chip ${retroSpeed === x ? "active" : ""}" data-rspeed="${x}">×${x}</button>`).join("")}
        <button class="btn ghost" data-rnext="1">+1 jour</button><button class="btn ghost" data-rnext="5">+1 semaine</button>
        <button class="btn small danger" data-rquit>Abandonner</button>
      </div>`}
    </div>
    <div id="rEnd"></div>
    <div id="rFlash"></div>
    <div class="kpis" id="rKpis"></div>
    <div class="two-col">
      <div class="card"><div class="card-head"><h2>📊 ${esc(ref?.name || "Indice")}</h2></div><div id="retroRef" class="chart-box small-chart"></div></div>
      <div class="card"><div class="card-head"><h2>💼 Ton portefeuille</h2></div><div id="retroMe" class="chart-box small-chart"></div></div>
    </div>
    <div class="card">
      <div class="card-head"><h2>Les actifs de l'époque</h2>
        ${g.done ? "" : `<label class="small">Montant par clic : <select id="rAmt">${["250", "500", "1000", "2500", "max"].map((x) => `<option value="${x}" ${g.amt === x ? "selected" : ""}>${x === "max" ? "Tout" : fmtE(+x).replace(/,00/, "")}</option>`).join("")}</select></label>`}</div>
      <div class="table-wrap"><table class="retro-table"><tr><th>Actif</th><th>60 j</th><th class="num">Cours</th><th class="num">Depuis le début</th><th class="num">Tu as</th><th></th></tr>${rows}</table></div>
      ${R.fx ? "" : `<p class="muted small">À l'époque, 1 dollar valait à peu près 1 euro : le jeu utilise ce taux.</p>`}
    </div>
    <div id="rTl"></div>`;
  box.dataset.flash = "";
  retroUpdate();
}
function retroUpdate() {
  const g = rg(), R = RETRO, box = $("#retroBody");
  if (!g || !R || !$("#rDate", box)) return;
  const last = R.days.length - 1, ref = R.by[R.ref];
  const v = rValue(g), perf = v / g.start - 1;
  const refPerf = ref ? ref.c[g.day] / ref.c[0] - 1 : 0;
  const shown = R.evs.slice(0, g.ev + 1);
  const flash = g.flash && shown.length ? shown[shown.length - 1] : null;
  $("#rDate").textContent = rDate(g.day, { weekday: "long", day: "numeric", month: "long", year: "numeric" });
  $("#rProg").style.width = (g.day / last) * 100 + "%";
  $("#rDay").textContent = `Jour ${g.day + 1} sur ${last + 1}`;
  const fkey = flash ? flash.t + ":" + !!retroTimer : "";
  if (box.dataset.flash !== fkey) {
    box.dataset.flash = fkey;
    $("#rFlash").innerHTML = flash ? `<div class="card flash"><div class="small muted">📰 FLASH INFO · ${new Date(flash.t * 1000).toLocaleDateString("fr-FR", { day: "numeric", month: "long", year: "numeric" })}</div><div class="flash-t">${flash.ic} ${esc(flash.text)}</div>${g.done ? "" : `<button class="btn primary small" data-rok>Continuer ▶</button>`}</div>` : "";
  }
  $("#rKpis").innerHTML = `
      <div class="kpi main"><div class="l">Ton portefeuille</div><div class="v">${fmtE(v)}</div><div class="${sign(perf)}"><b>${fmtP(perf)}</b> depuis le début</div></div>
      <div class="kpi"><div class="l">💵 Argent disponible</div><div class="v">${fmtE(g.cash)}</div></div>
      <div class="kpi"><div class="l">📊 ${esc(ref?.name || "Indice")}</div><div class="v ${sign(refPerf)}">${fmtP(refPerf)}</div><div class="muted small">depuis le début du scénario</div></div>`;
  for (const a of R.assets) {
    const tr = $(`tr[data-row="${CSS.escape(a.s)}"]`, box);
    if (!tr) continue;
    const px = a.c[g.day], ch0 = px / a.c[0] - 1, chD = g.day ? px / a.c[g.day - 1] - 1 : 0, p = g.pos[a.s];
    const val = p ? p.qty * rPx(a, g.day) : 0;
    $(".c-sp", tr).innerHTML = sparkline(a.c.slice(Math.max(0, g.day - 60), g.day + 1).map((y, i) => [i, y]), 80, 28);
    $(".c-px", tr).innerHTML = `${rNative(a, px)}<div class="small ${sign(chD)}">${fmtP(chD)}</div>`;
    $(".c-ch0", tr).className = `num c-ch0 ${sign(ch0)}`;
    $(".c-ch0", tr).innerHTML = `<b>${fmtP(ch0)}</b>`;
    $(".c-have", tr).innerHTML = p ? `<b>${fmtE(val)}</b><div class="small ${sign(val - p.cost)}">${plus(val - p.cost)}</div>` : `<span class="muted">—</span>`;
    $("[data-rsell]", tr)?.classList.toggle("soft", !p);
  }
  const best = S.retro.best[g.id];
  $("#rEnd").innerHTML = g.done ? `<div class="card retro-end">
      <h1>${perf > refPerf ? "🦸 Bravo, tu as battu le marché !" : perf >= 0 ? "👍 Tu finis en positif !" : "📉 Période difficile…"}</h1>
      <div class="bench-row me"><span>Toi</span><b class="${sign(perf)}">${fmtP(perf)}</b><span>${fmtE(v)}</span></div>
      <div class="bench-row"><span>${esc(ref?.name || "Indice")}</span><b class="${sign(refPerf)}">${fmtP(refPerf)}</b><span>sans rien faire</span></div>
      <p>${perf > refPerf ? "Tu as fait mieux que celui qui aurait simplement acheté l'indice au début et attendu. Bien joué !" : "Celui qui aurait acheté l'indice au début et n'aurait plus rien touché a fait mieux que toi. C'est la grande leçon de la bourse : vendre dans la panique ou trop bouger coûte souvent cher."}</p>
      ${best ? `<p class="muted small">Ton record sur ce scénario : ${fmtP(best.perf)}.</p>` : ""}
      <div class="reset-row"><button class="btn primary" data-rstart="${g.id}">Rejouer ce scénario</button><button class="btn ghost" data-rback>Choisir une autre période</button></div>
    </div>` : "";
  $("#rTl").innerHTML = shown.length ? `<div class="card"><div class="card-head"><h2>📰 Ce qui s'est passé</h2></div>${shown.slice().reverse().map((e) => `<div class="tl"><span class="muted small">${new Date(e.t * 1000).toLocaleDateString("fr-FR", { day: "numeric", month: "short", year: "numeric" })}</span><span>${e.ic} ${esc(e.text)}</span></div>`).join("")}</div>` : "";
  const tf = (t) => new Date(t * 1000).toLocaleDateString("fr-FR", { month: "short", year: "2-digit" }), ht = (t) => new Date(t * 1000).toLocaleDateString("fr-FR");
  if (ref) lineChart($("#retroRef"), ref.c.slice(0, g.day + 1).map((y, i) => [R.days[i], y]), { base: ref.c[0], fmt: (x) => fmtN(x, 0), hoverTime: ht, timeFmt: tf });
  lineChart($("#retroMe"), g.vals.map((y, i) => [R.days[i], y]), { base: g.start, fmt: (x) => fmtE(x).replace(/,\d\d/, ""), hoverTime: ht, timeFmt: tf });
}

// ---------- Navigation & événements ----------
function go(view) {
  currentView = view;
  $$("#tabs button").forEach((b) => b.classList.toggle("active", b.dataset.view === view));
  $$(".view").forEach((v) => v.classList.toggle("active", v.id === "view-" + view));
  if (view === "apprendre") renderLearn();
  if (view === "actus") renderActus();
  if (view === "retro") renderRetro(); else retroPause();
  renderAll();
  window.scrollTo({ top: 0 });
}

document.addEventListener("click", (e) => {
  const t = e.target;
  const tagEl = t.closest(".tag");
  if (tagEl) { showTip(tagEl); setTimeout(() => (tip.hidden = true), 6000); return; }
  if (t.closest("[data-newsread]")) { S.newsRead = (S.newsRead || 0) + 1; save(); checkTrophies(); return; }
  const gl = t.closest("[data-goto-lesson]");
  if (gl) { learnTab = "lessons"; lessonIdx = C.lessons.findIndex((l) => l.id === gl.dataset.gotoLesson); go("apprendre"); return; }
  const term = t.closest(".term");
  if (term) { e.preventDefault(); showTip(term); setTimeout(() => (tip.hidden = true), 4000); return; }
  const c = (sel) => t.closest(sel);
  let el;
  if ((el = c("[data-view]"))) return go(el.dataset.view);
  if ((el = c("[data-goto]"))) { if (el.dataset.goto === "apprendre") { S.welcomeClosed = true; save(); } return go(el.dataset.goto); }
  if ((el = c("[data-fav]"))) { const s = el.dataset.fav; S.favs = S.favs.includes(s) ? S.favs.filter((x) => x !== s) : [...S.favs, s]; save(); return renderMarket(); }
  if ((el = c("[data-close]"))) return closeAsset();
  if ((el = c("[data-sym]"))) return openAsset(el.dataset.sym);
  if ((el = c("#filters [data-f]"))) { filter = el.dataset.f; $$("#filters .chip").forEach((b) => b.classList.toggle("active", b === el)); return renderMarket(); }
  if ((el = c("[data-r]"))) { range = el.dataset.r; $$("#ranges button").forEach((b) => b.classList.toggle("active", b === el)); return renderDetail(false); }
  if ((el = c("[data-side]"))) {
    if (el.dataset.side === "sell" && !S.positions[openSym]) return toast(`Tu ne possèdes pas encore ${BY[openSym]?.name || "cet actif"} : achète-en d'abord pour pouvoir le vendre. Pour parier sur une baisse, utilise « À découvert ».`, "err");
    if (el.dataset.side === "short" && BY[openSym]?.type === "crypto") return toast("La vente à découvert n'est pas possible sur les cryptos dans le jeu.", "err");
    tr.side = el.dataset.side; return renderTrade();
  }
  if ((el = c("[data-type]"))) { tr.type = el.dataset.type; return renderTrade(); }
  if ((el = c("[data-mode]"))) { tr.mode = el.dataset.mode; return renderTrade(); }
  if ((el = c("[data-q]"))) {
    const f = +el.dataset.q, a = BY[openSym];
    const p = tr.side === "cover" ? S.shorts[openSym] : S.positions[openSym];
    const ref = toEUR(parseFloat($("#limitPx")?.value) || a.price, a.currency);
    if (tr.side === "buy") $("#amt").value = tr.mode === "eur" ? Math.floor(S.cash * f * 100) / 100 : Math.floor(((S.cash * f - feeFor(S.cash * f)) / ref) * 1e4) / 1e4;
    else if (tr.side === "short") { const room = shortRoom() * f; $("#amt").value = tr.mode === "eur" ? Math.floor(room * 100) / 100 : Math.floor((room / ref) * 1e4) / 1e4; }
    else if (p) $("#amt").value = tr.mode === "eur" ? Math.floor(p.qty * ref * f * 100) / 100 : Math.floor(p.qty * f * 1e4) / 1e4;
    if ((tr.side === "sell" || tr.side === "cover") && f === 1 && p) { tr.mode = "qty"; renderTrade(); $("#amt").value = p.qty; }
    return updateSummary();
  }
  if (t.id === "go") return submitOrder();
  if ((el = c("[data-rstart]"))) return retroStart(el.dataset.rstart);
  if (c("[data-rplay]")) { if (retroTimer) retroPause(); else { if (rg()) rg().flash = false; retroPlay(); } return renderRetro(); }
  if ((el = c("[data-rspeed]"))) { retroSpeed = +el.dataset.rspeed; if (retroTimer) retroPlay(); return renderRetro(); }
  if ((el = c("[data-rnext]"))) { if (rg()) rg().flash = false; return retroStep(+el.dataset.rnext, false); }
  if (c("[data-rok]")) { rg().flash = false; save(); if (!retroTimer) retroPlay(); return renderRetro(); }
  if ((el = c("[data-rbuy]"))) return retroTrade(el.dataset.rbuy, "buy");
  if ((el = c("[data-rsell]"))) return retroTrade(el.dataset.rsell, "sell");
  if (c("[data-rquit]")) { if (confirm("Abandonner ce scénario ? Ta progression sera perdue.")) { retroPause(); S.retro.game = null; save(); renderRetro(); } return; }
  if (c("[data-rback]")) { retroPause(); S.retro.game = null; save(); return renderRetro(); }
  if (t.id === "addAlert") {
    const a = BY[openSym], px = parseFloat(($("#alertPx").value || "").replace(",", "."));
    if (!(px > 0)) return toast("Indique un prix valide.", "err");
    if (Math.abs(px - a.price) / a.price < 0.001) return toast("Choisis un prix différent du prix actuel.", "err");
    S.priceAlerts.push({ id: uid(), sym: a.symbol, dir: px > a.price ? "above" : "below", px, created: Date.now() });
    save(); toast(`🔔 Alerte créée : tu seras prévenu si ${a.name} passe ${px > a.price ? "au-dessus" : "en dessous"} de ${priceStr(a, px)}.`, "ok");
    return renderTrade();
  }
  if ((el = c("[data-delalert]"))) { S.priceAlerts = S.priceAlerts.filter((x) => x.id !== el.dataset.delalert); save(); return openSym && $("#trade") && !$("#assetModal").hidden ? renderTrade() : renderOrders(); }
  if (t.closest("#bellChip")) return go("ordres"); // les alertes sont en haut de l'onglet Ordres
  if (t.id === "notifBtn") {
    if (!("Notification" in window)) return toast("Ton navigateur ne permet pas les notifications. Sur iPhone, ajoute d'abord BourseLab à l'écran d'accueil.", "err");
    Notification.requestPermission().then((r) => {
      S.alertCfg.notif = r === "granted"; save(); renderOrders();
      toast(r === "granted" ? "✅ Notifications activées !" : "Notifications refusées. Tu peux les autoriser dans les réglages du navigateur.", r === "granted" ? "ok" : "err");
    });
    return;
  }
  if (t.id === "notifOff") { S.alertCfg.notif = false; save(); return renderOrders(); }
  if (t.id === "closeWelcome") { S.welcomeClosed = true; save(); return renderMarket(); }
  if ((el = c("[data-cancel]"))) { S.orders = S.orders.filter((o) => o.id !== el.dataset.cancel); save(); toast("Ordre annulé."); return renderOrders(); }
  if ((el = c("#learnTabs [data-l]"))) { learnTab = el.dataset.l; lessonIdx = null; return renderLearn(); }
  if ((el = c("[data-lesson]"))) { lessonIdx = +el.dataset.lesson; renderLearn(); return window.scrollTo({ top: 0 }); }
  if (c("[data-lesson-back]")) { lessonIdx = null; return renderLearn(); }
  if (c("[data-lesson-done]")) {
    const l = C.lessons[lessonIdx];
    if (!S.lessons.includes(l.id)) { S.lessons.push(l.id); save(); checkTrophies(); }
    lessonIdx = lessonIdx < C.lessons.length - 1 ? lessonIdx + 1 : null;
    renderLearn(); return window.scrollTo({ top: 0 });
  }
  if (c("[data-quiz-start]")) { quiz = { i: 0, score: 0, qs: [...C.quiz].sort(() => Math.random() - 0.5) }; return renderQuiz(); }
  if ((el = c("[data-qday]"))) {
    const today = new Date().toDateString(), q = C.quiz[qdayIndex()], pick = +el.dataset.qday;
    if (S.qday?.date === today) return;
    const yest = new Date(Date.now() - 864e5).toDateString();
    S.qstreak = pick === q.c ? (S.qday?.date === yest && S.qday.ok ? (S.qstreak || 0) + 1 : 1) : 0;
    S.qday = { date: today, pick, ok: pick === q.c };
    save(); if (pick === q.c) confetti(); checkTrophies();
    return ($("#qday").innerHTML = qdayHtml());
  }
  if ((el = c("[data-ans]"))) return answerQuiz(+el.dataset.ans);
  if (c("[data-quiz-next]")) { quiz.i++; return renderQuiz(); }
  if (t.closest("#accountChip")) return openAccount();
  if (t.closest("[data-close-account]")) { $("#accountModal").hidden = true; return; }
  if ((el = c("[data-profile]"))) { P.current = el.dataset.profile; saveProfiles(); location.reload(); return; }
  if ((el = c("[data-delprofile]"))) {
    const pr = P.list.find((x) => x.id === el.dataset.delprofile);
    if (pr && confirm(`Supprimer le joueur « ${pr.name} » et sa partie ? C'est définitif.`)) {
      localStorage.removeItem(keyFor(pr.id)); P.list = P.list.filter((x) => x !== pr);
      if (P.current === pr.id) { P.current = P.list[0].id; saveProfiles(); location.reload(); return; }
      saveProfiles(); renderAccount();
    }
    return;
  }
  if (t.id === "addProfile") {
    const name = (prompt("Prénom ou pseudo du nouveau joueur :") || "").trim().slice(0, 20);
    if (!name) return;
    const id = "p" + uid();
    P.list.push({ id, name }); P.current = id; saveProfiles(); location.reload(); return;
  }
  if (t.id === "signupBtn" || t.id === "loginBtn") {
    if (!SB) return ($("#authMsg").innerHTML = `<div class="warnbox">Connexion en cours, réessaie dans un instant…</div>`);
    t.disabled = true; $("#authMsg").innerHTML = `<div class="muted small">⏳ Un instant…</div>`;
    cloudAuth(t.id === "signupBtn" ? "signup" : "login", $("#authPseudo").value, $("#authPass").value)
      .then((err) => { if (err) { $("#authMsg").innerHTML = `<div class="warnbox">${esc(err)}</div>`; t.disabled = false; } })
      .catch((e) => { $("#authMsg").innerHTML = `<div class="warnbox">Erreur : ${esc(e.message || e)}</div>`; t.disabled = false; });
    return;
  }
  if (t.id === "logoutBtn") { if (confirm("Se déconnecter ? Ta partie reste sauvegardée en ligne.")) cloudLogout(); return; }
  if (t.id === "exportBtn") {
    const code = btoa(unescape(encodeURIComponent(JSON.stringify(S))));
    $("#saveCode").value = code; $("#saveCode").hidden = false; $("#saveCode").select();
    navigator.clipboard?.writeText(code).then(() => toast("📋 Code copié ! Colle-le sur ton autre appareil.", "ok"), () => toast("Sélectionne le code et copie-le.", "ok"));
    return;
  }
  if (t.id === "importBtn") {
    const code = prompt("Colle ici ton code de sauvegarde :");
    if (!code) return;
    try {
      const obj = JSON.parse(decodeURIComponent(escape(atob(code.trim()))));
      if (typeof obj.cash !== "number" || !obj.positions) throw new Error();
      if (!confirm("Remplacer ta partie actuelle par celle du code ?")) return;
      S = Object.assign(newState(obj.start || 10000), obj); save(); toast("✅ Partie chargée !", "ok"); renderAll();
    } catch { toast("❌ Ce code de sauvegarde n'est pas valide.", "err"); }
    return;
  }
  if (t.id === "resetBtn") {
    const amt = +$("#resetAmount").value;
    if (confirm(`Tout effacer et recommencer avec ${fmtE(amt)} ? (tes leçons et ton quiz sont conservés)`)) {
      const keep = { lessons: S.lessons, quizBest: S.quizBest, favs: S.favs, settings: S.settings, welcomeClosed: true, alertCfg: S.alertCfg, retro: S.retro };
      S = Object.assign(newState(amt), keep);
      S.refs = {}; for (const r of ["^FCHI", "^GSPC"]) if (BY[r]) S.refs[r] = BY[r].price;
      snapshot(); save(); toast("Nouvelle partie lancée !", "ok"); renderAll();
    }
  }
});
document.addEventListener("input", (e) => {
  if (e.target.id === "search") { query = e.target.value.trim(); renderMarket(); }
  if (e.target.id === "amt" || e.target.id === "limitPx") updateSummary();
  if (e.target.id?.startsWith("sim")) updateSim();
});
$("#sort").addEventListener("change", (e) => { sortBy = e.target.value; renderMarket(); });
$("#setFees").addEventListener("change", (e) => { S.settings.fees = e.target.checked; save(); });
document.addEventListener("change", (e) => {
  const id = e.target.id;
  if (id === "rAmt") { if (rg()) { rg().amt = e.target.value; save(); } return; }
  if (id === "alertOn") S.alertCfg.on = e.target.checked;
  else if (id === "alertFavs") S.alertCfg.favs = e.target.checked;
  else if (id === "alertPct") S.alertCfg.pct = +e.target.value;
  else return;
  save(); if (D) checkAlerts();
});
document.addEventListener("keydown", (e) => { if (e.key === "Escape") { closeAsset(); $("#accountModal").hidden = true; } });
let rz; window.addEventListener("resize", () => { clearTimeout(rz); rz = setTimeout(renderAll, 200); });

$("#tip").innerHTML = "💡 <b>Conseil :</b> " + C.tips[Math.floor(Math.random() * C.tips.length)];
renderAccountChip();
renderBell();
loadRetroList();
renderAll();
loadData(true).then(() => { if (SB && cloudUser) cloudPushSoon(); });
cloudInit();
setInterval(loadData, 60000);
})();

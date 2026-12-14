// Test automatique : ouvre le jeu, clique sur tous les boutons et signale les problèmes.
// Usage : node tests/smoke.js http://localhost:8765/
const { chromium, devices } = require("playwright");
const URL = process.argv[2] || "http://localhost:8765/";
const problems = [];
const bad = (m) => { problems.push(m); console.log("❌", m); };

// Vérifie que chaque élément cliquable visible n'est pas recouvert par autre chose
async function checkHits(page, where) {
  const blocked = await page.evaluate(() => {
    const out = [];
    const modal = document.querySelector(".modal:not([hidden]) .modal-card");
    const root = modal || document;
    const els = root.querySelectorAll("button, select, input, .asset, .idx, .lesson-card, tr.click, .term");
    for (const el of els) {
      const r = el.getBoundingClientRect();
      if (!r.width || !r.height || r.bottom < 0 || r.top > innerHeight || r.right < 0 || r.left > innerWidth) continue;
      if (getComputedStyle(el).visibility === "hidden") continue;
      if (el.closest("details:not([open])") && !el.closest("summary")) continue; // contenu replié
      if (modal) { const m = modal.getBoundingClientRect(); if (r.top < m.top || r.bottom > m.bottom) continue; } // caché par le défilement de la fiche
      const x = Math.min(innerWidth - 1, Math.max(0, r.left + r.width / 2));
      const y = Math.min(innerHeight - 1, Math.max(0, r.top + r.height / 2));
      const hit = document.elementFromPoint(x, y);
      if (hit && (hit.closest(".toasts") || (hit.closest(".tabs") && !el.closest(".tabs")))) continue; // notifications passagères / barre du bas (on peut défiler)
      if (hit && !el.contains(hit) && !hit.contains(el)) out.push(`${el.tagName}.${el.className} "${(el.textContent || "").trim().slice(0, 30)}" recouvert par ${hit.tagName}.${hit.className}`);
    }
    return out;
  });
  blocked.forEach((b) => bad(`${where}: ${b}`));
}

async function click(page, sel, where) {
  try { await page.locator(sel).first().click({ timeout: 3000 }); await page.waitForTimeout(150); }
  catch (e) { bad(`${where}: impossible de cliquer ${sel} → ${e.message.split("\n")[0]}`); }
}

async function run(name, ctxOpts) {
  const browser = await chromium.launch();
  const ctx = await browser.newContext(ctxOpts);
  const page = await ctx.newPage();
  page.on("pageerror", (e) => bad(`${name}: erreur JavaScript : ${e.message}`));
  page.on("dialog", (d) => { if (d.type() === "confirm") d.accept().catch(() => {}); });
  // On simule des marchés ouverts (sinon, le week-end, les ordres restent en attente et on ne peut rien tester)
  await page.route("**/data/prices.json*", async (route) => {
    const r = await route.fetch(); const d = await r.json(); const n = Math.floor(Date.now() / 1000);
    for (const a of d.assets) if (a.type !== "crypto") { a.open = { start: n - 3600, end: n + 3600 }; a.time = n - 60; }
    route.fulfill({ response: r, json: d });
  });
  await page.goto(URL);
  await page.waitForSelector(".asset", { timeout: 15000 });
  const W = `${name}`;
  await checkHits(page, W + " marchés");
  // Accueil
  if (await page.locator("#welcome").isVisible()) {
    await click(page, "#closeWelcome", W);
    if (await page.locator("#welcome").isVisible()) bad(`${W}: « Je commence à jouer » ne ferme pas l'accueil`);
  }
  // Filtres, tri, recherche, favoris
  for (const f of ["index", "CAC 40", "Dow Jones", "NASDAQ 100", "crypto", "fav", "all"]) {
    await click(page, `#filters [data-f="${f}"]`, W);
    const n = await page.locator(".asset").count();
    if (!n && f !== "fav") bad(`${W}: le filtre ${f} n'affiche rien`);
  }
  for (const s of ["up", "down", "name", "default"]) await page.selectOption("#sort", s);
  await page.fill("#search", "apple");
  if ((await page.locator(".asset").count()) !== 1) bad(`${W}: la recherche « apple » ne donne pas 1 résultat`);
  await page.fill("#search", "");
  await click(page, '.asset [data-fav]', W);
  await click(page, '#filters [data-f="fav"]', W);
  if ((await page.locator(".asset").count()) !== 1) bad(`${W}: favori non ajouté`);
  await click(page, '#filters [data-f="all"]', W);
  // Bandeau indices
  await click(page, ".idx", W);
  if (!(await page.locator("#assetModal").isVisible())) bad(`${W}: le bandeau d'indices n'ouvre pas la fiche`);
  await click(page, ".modal-x", W);

  // Bouton Vendre sur un actif non possédé → message d'explication
  await click(page, '.asset[data-sym="KO"]', W);
  await click(page, '[data-side="sell"]', W);
  if (!(await page.locator(".toast").count())) bad(`${W}: « Vendre » sans position ne dit rien`);
  await click(page, "#go", W);
  await page.keyboard.press("Escape");
  // Composition d'un indice : on clique sur une de ses actions
  for (const [idx, n] of [["^FCHI", 40], ["^DJI", 30], ["^NDX", 100]]) {
    await click(page, `.asset[data-sym="${idx}"]`, W);
    const m = await page.locator("#members .member").count();
    if (m < n * 0.9) bad(`${W}: la fiche ${idx} ne montre que ${m} actions sur ${n}`);
    if (idx !== "^NDX") await page.keyboard.press("Escape");
  }
  await click(page, "#members .member", W);
  if (!(await page.locator("#trade").isVisible())) bad(`${W}: cliquer une action de l'indice n'ouvre pas sa fiche`);
  await page.waitForTimeout(800);
  if (await page.locator("#dStats .v.muted").count()) bad(`${W}: l'historique d'une action ne se charge pas`);
  await page.keyboard.press("Escape");
  const counts = {};
  for (const f of ["CAC 40", "Dow Jones", "NASDAQ 100"]) { await click(page, `#filters [data-f="${f}"]`, W); counts[f] = await page.locator(".asset").count(); }
  console.log(name, "actions par filtre :", JSON.stringify(counts));
  if (counts["CAC 40"] < 36 || counts["Dow Jones"] < 27 || counts["NASDAQ 100"] < 90) bad(`${W}: il manque des actions dans les filtres`);
  await click(page, '#filters [data-f="all"]', W);
  // Hausses / baisses du jour et question du jour
  if ((await page.locator("#movers .member").count()) < 10) bad(`${W}: les plus fortes hausses/baisses ne s'affichent pas`);
  await click(page, "#movers .member", W);
  if (!(await page.locator("#assetModal").isVisible())) bad(`${W}: une forte hausse n'ouvre pas sa fiche`);
  await page.keyboard.press("Escape");
  await click(page, "[data-qday]", W);
  if (!(await page.locator("#qday .help").count())) bad(`${W}: la question du jour ne donne pas la réponse`);
  // Achats sur différents actifs
  for (const sym of ["AAPL", "MC.PA", "BTC-EUR", "^FCHI"]) {
    await click(page, `.asset[data-sym="${sym}"]`, W);
    if (!(await page.locator("#assetModal").isVisible())) { bad(`${W}: la fiche ${sym} ne s'ouvre pas`); continue; }
    await checkHits(page, `${W} fiche ${sym}`);
    for (const r of ["5J", "1M", "6M", "1A", "1J"]) await click(page, `#ranges [data-r="${r}"]`, W);
    await click(page, '[data-type="limit"]', W);
    await click(page, '[data-type="market"]', W);
    await click(page, '[data-mode="qty"]', W);
    await click(page, '[data-mode="eur"]', W);
    await click(page, '[data-q="0.1"]', W);
    const v = await page.inputValue("#amt");
    if (!(parseFloat(v) > 0)) bad(`${W}: le bouton 10 % ne remplit pas le montant (${sym})`);
    if (await page.locator("#go.soft").count()) bad(`${W}: bouton Acheter désactivé pour ${sym} avec montant ${v}`);
    if (!(await page.locator("#summary .risk").count())) bad(`${W}: l'aperçu du risque ne s'affiche pas (${sym})`);
    await click(page, "#go", W);
    await page.waitForTimeout(200);
    await page.keyboard.press("Escape");
  }
  const st = await page.evaluate(() => JSON.parse(localStorage["boursolab.v1"]));
  console.log(name, "positions:", Object.keys(st.positions), "ordres en attente:", st.orders.length, "cash:", st.cash.toFixed(2));
  // Vente + stop-loss sur une position
  const owned = Object.keys(st.positions)[0];
  if (owned) {
    await click(page, `.asset[data-sym="${owned}"]`, W);
    await click(page, '[data-side="sell"]', W);
    await click(page, '[data-type="stop"]', W);
    await click(page, '[data-q="0.5"]', W);
    await click(page, "#go", W);
    await click(page, '[data-side="sell"]', W);
    await click(page, '[data-type="market"]', W);
    await click(page, '[data-q="1"]', W);
    await click(page, "#go", W);
    await click(page, ".modal-x", W);
  } else bad(`${W}: aucune position après les achats`);

  // Vente à découvert puis rachat
  const getS = () => page.evaluate(() => JSON.parse(localStorage["boursolab.v1"]));
  await click(page, '.asset[data-sym="KO"]', W);
  await click(page, '[data-side="short"]', W);
  await checkHits(page, `${W} vente à découvert`);
  await click(page, '[data-q="0.1"]', W);
  if (!(await page.locator("#summary .risk").count())) bad(`${W}: l'aperçu du risque de la vente à découvert ne s'affiche pas`);
  await click(page, "#go", W);
  if (!(await getS()).shorts?.KO) bad(`${W}: la vente à découvert n'a pas créé de position`);
  await click(page, '[data-side="cover"]', W);
  await click(page, '[data-type="stop"]', W);
  await click(page, '[data-q="0.5"]', W);
  await click(page, "#go", W);
  await click(page, '[data-side="cover"]', W);
  await click(page, '[data-type="market"]', W);
  await click(page, '[data-q="1"]', W);
  await click(page, "#go", W);
  const s3 = await getS();
  if (s3.shorts?.KO) bad(`${W}: le rachat n'a pas clôturé la vente à découvert`);
  if (!s3.history.some((h) => h.side === "cover")) bad(`${W}: le rachat n'apparaît pas dans l'historique`);
  // Vente à découvert interdite sur crypto
  await page.keyboard.press("Escape");
  await click(page, '.asset[data-sym="BTC-EUR"]', W);
  await click(page, '[data-side="short"]', W);
  if ((await page.locator('.seg.sides .short.active').count())) bad(`${W}: la vente à découvert est possible sur une crypto`);
  // Alerte de prix
  await click(page, "#addAlert", W);
  if (!(await getS()).priceAlerts?.length) bad(`${W}: l'alerte de prix n'a pas été créée`);
  await page.keyboard.press("Escape");
  // Stop suiveur sur une position
  await click(page, '.asset[data-sym="MC.PA"]', W);
  await click(page, '[data-side="sell"]', W);
  await click(page, '[data-type="trail"]', W);
  if (!(await page.locator("#trailHelp b").count())) bad(`${W}: le stop suiveur n'affiche pas son seuil`);
  await click(page, '[data-q="0.5"]', W);
  await click(page, "#go", W);
  if (!(await getS()).orders.some((o) => o.type === "trail")) bad(`${W}: le stop suiveur n'a pas été enregistré`);
  await page.keyboard.press("Escape");
  // Dividendes et alertes : on simule une action achetée il y a 10 jours et un favori qui bouge fort
  const mover = await page.evaluate(() => fetch("data/prices.json").then((r) => r.json()).then((d) => d.assets
    .filter((a) => a.prevClose && a.divs?.length && a.divs[a.divs.length - 1][0] * 1000 < Date.now() - 864e5)
    .sort((a, b) => Math.abs(b.price / b.prevClose - 1) - Math.abs(a.price / a.prevClose - 1))[0]));
  const bigMove = Math.abs(mover.price / mover.prevClose - 1) >= 0.05;
  await page.evaluate((m) => {
    const sym = m.symbol, S = JSON.parse(localStorage["boursolab.v1"]);
    const t = m.divs[m.divs.length - 1][0] * 1000 - 2 * 864e5; // acheté 2 jours avant le dernier détachement
    S.created = t; S.divFrom = t; S.divPaid = {};
    S.positions[sym] = { qty: 10, cost: 1000, since: t };
    S.history.push({ t, sym, side: "buy", qty: 10, px: 100, native: 100, fee: 0, reason: "test" });
    S.alertSeen = {}; S.alertLog = []; S.alertCfg.on = true;
    localStorage["boursolab.v1"] = JSON.stringify(S);
  }, mover);
  const moverSym = mover.symbol;
  await page.reload();
  await page.waitForSelector(".asset");
  await page.waitForTimeout(800);
  const s4 = await getS();
  if (!(s4.divTotal > 0)) bad(`${W}: le dividende de ${moverSym} n'a pas été versé`);
  if (bigMove && !s4.alertLog.some((x) => x.sym === moverSym)) bad(`${W}: pas d'alerte pour ${moverSym} qui bouge de plus de 5 %`);
  if (bigMove && !(await page.locator("#bellChip .bell-n").count())) bad(`${W}: la cloche n'affiche pas les alertes non lues`);
  await click(page, "#bellChip", W);
  if (bigMove && !(await page.locator("#alertsBody .alert-item").count())) bad(`${W}: la liste des alertes est vide`);
  await checkHits(page, `${W} alertes`);
  await click(page, "#alertFavs", W);
  await page.selectOption("#alertPct", "10");
  if ((await getS()).alertCfg.pct !== 10) bad(`${W}: le seuil d'alerte ne s'enregistre pas`);
  await page.selectOption("#alertPct", "5");
  await click(page, "#alertsBody [data-delalert]", W);
  // Remonter le temps
  await click(page, '#tabs [data-view="retro"]', W);
  await page.waitForSelector("[data-rstart]", { timeout: 5000 }).catch(() => bad(`${W}: aucun scénario rétro`));
  if ((await page.locator("[data-rstart]").count()) < 5) bad(`${W}: il manque des scénarios rétro`);
  await checkHits(page, `${W} liste rétro`);
  await click(page, "[data-rstart]", W);
  await page.waitForSelector("[data-rbuy]", { timeout: 5000 }).catch(() => bad(`${W}: le scénario rétro ne démarre pas`));
  await checkHits(page, `${W} partie rétro`);
  await page.selectOption("#rAmt", "2500");
  await click(page, "[data-rbuy]", W);
  await click(page, '[data-rnext="5"]', W);
  await click(page, '[data-rnext="5"]', W);
  let rs = (await getS()).retro.game;
  if (!rs || rs.day < 2) bad(`${W}: les jours ne défilent pas en mode rétro`);
  if (!rs || !Object.keys(rs.pos).length) bad(`${W}: l'achat en mode rétro ne marche pas`);
  await click(page, '[data-rspeed="8"]', W);
  await click(page, "[data-rplay]", W);
  await page.waitForTimeout(1500);
  if ((await getS()).retro.game.day <= rs.day) bad(`${W}: la lecture automatique ne fait pas avancer le temps`);
  if (await page.locator("[data-rplay]").count()) { const txt = await page.locator("[data-rplay]").innerText(); if (txt.includes("Pause")) await click(page, "[data-rplay]", W); }
  await click(page, "[data-rsell]", W);
  for (let i = 0; i < 80 && !(await page.locator("[data-rback]").count()); i++) await page.locator('[data-rnext="5"]').click().catch(() => {});
  if (!(await page.locator("[data-rback]").count())) bad(`${W}: impossible de finir un scénario rétro`);
  if (!Object.keys((await getS()).retro.best).length) bad(`${W}: le score rétro n'est pas enregistré`);
  await checkHits(page, `${W} fin rétro`);
  await page.screenshot({ path: `smoke-${name}-retro.png`, fullPage: true });
  await click(page, "[data-rback]", W);

  // Onglets
  for (const v of ["portefeuille", "ordres", "actus", "apprendre", "trophees", "retro", "marche"]) {
    await click(page, `#tabs [data-view="${v}"]`, W);
    if (!(await page.locator(`#view-${v}`).isVisible())) bad(`${W}: l'onglet ${v} ne s'affiche pas`);
    await checkHits(page, `${W} onglet ${v}`);
  }
  await click(page, '#tabs [data-view="portefeuille"]', W);
  if (await page.locator("#positions tr.click").count()) {
    await click(page, "#positions tr.click", W);
    if (!(await page.locator("#assetModal").isVisible())) bad(`${W}: une ligne du portefeuille n'ouvre pas la fiche`);
    await page.keyboard.press("Escape");
  }
  if (!(await page.locator("#bench .bench-row").count())) bad(`${W}: la comparaison avec le marché ne s'affiche pas`);
  await click(page, '#tabs [data-view="ordres"]', W);
  if (await page.locator("[data-cancel]").count()) await click(page, "[data-cancel]", W);
  // Actus
  await click(page, '#tabs [data-view="actus"]', W);
  await page.waitForTimeout(800);
  if (!(await page.locator("#actusBody .ev, #actusBody .news").count())) bad(`${W}: l'onglet Actus est vide`);
  if (await page.locator("#actusBody .ev").count()) { await click(page, "#actusBody .ev summary", W); }
  if (await page.locator("#actusBody .tag").count()) await click(page, "#actusBody .tag", W);
  if (await page.locator("#actusBody .chip-mini").count()) { await click(page, "#actusBody .chip-mini", W); await page.waitForTimeout(600); if (!(await page.locator("#assetNews .about").count())) bad(`${W}: les actus ne s'affichent pas dans la fiche`); await page.keyboard.press("Escape"); }
  await click(page, '#tabs [data-view="actus"]', W);
  await click(page, "[data-goto-lesson]", W);
  if (!(await page.locator(".lesson h1").count())) bad(`${W}: le lien vers la leçon sur les infos ne marche pas`);
  await click(page, "[data-lesson-back]", W);
  // Apprendre
  await click(page, '#tabs [data-view="apprendre"]', W);
  await click(page, '[data-lesson="0"]', W);
  while (await page.locator("[data-lesson-done]").count()) { await page.locator("[data-lesson-done]").click(); await page.waitForTimeout(50); }
  await click(page, '#learnTabs [data-l="quiz"]', W);
  await click(page, "[data-quiz-start]", W);
  while (await page.locator("[data-ans]").count()) { await click(page, '[data-ans="1"]', W); await click(page, "[data-quiz-next]", W); }
  await click(page, '#learnTabs [data-l="glossary"]', W);
  await click(page, '#learnTabs [data-l="sim"]', W);
  await page.fill("#simYears", "30");
  await click(page, '#learnTabs [data-l="lessons"]', W);
  await click(page, ".term", W);
  // Joueurs : ajouter un 2e joueur, vérifier que sa partie est séparée, revenir au 1er
  await click(page, "#accountChip", W);
  if (!(await page.locator("#accountModal").isVisible())) bad(`${W}: le bouton joueur n'ouvre pas la fenêtre`);
  await checkHits(page, `${W} fenêtre joueurs`);
  page.once("dialog", (d) => d.accept("Alice"));
  await Promise.all([page.waitForNavigation(), page.locator("#addProfile").click()]);
  await page.waitForSelector(".asset");
  if (!(await page.locator("#accountChip").innerText()).includes("Alice")) bad(`${W}: le nouveau joueur n'est pas sélectionné`);
  const cashAlice = await page.evaluate(() => { const P = JSON.parse(localStorage["boursolab.profiles"]); return JSON.parse(localStorage["boursolab.v1:" + P.current] || "{}").cash; });
  if (cashAlice !== undefined && cashAlice !== 10000) bad(`${W}: le nouveau joueur ne démarre pas avec 10 000 €`);
  await click(page, "#accountChip", W);
  await Promise.all([page.waitForNavigation(), page.locator("[data-profile]").first().click()]);
  await page.waitForSelector(".asset");
  const back = await page.evaluate(() => JSON.parse(localStorage["boursolab.profiles"]).current);
  if (back !== "default") bad(`${W}: impossible de revenir au premier joueur`);
  await click(page, "#accountChip", W);
  await click(page, "[data-delprofile]:not([data-delprofile='default'])", W);
  await page.keyboard.press("Escape");
  // Trophées & réglages
  await click(page, '#tabs [data-view="trophees"]', W);
  await click(page, "#setFees", W);
  await click(page, "#exportBtn", W);
  if (!(await page.inputValue("#saveCode")).length) bad(`${W}: le code de sauvegarde est vide`);
  await click(page, "#resetBtn", W);
  const st2 = await page.evaluate(() => JSON.parse(localStorage["boursolab.v1"]));
  if (Object.keys(st2.positions).length) bad(`${W}: « Recommencer à zéro » n'a pas vidé le portefeuille`);
  await page.screenshot({ path: `smoke-${name}.png` });
  await browser.close();
}

(async () => {
  await run("ordinateur", { viewport: { width: 1300, height: 850 } });
  await run("telephone", { ...devices["iPhone 13"] });
  console.log(problems.length ? `\n${problems.length} problème(s) trouvé(s)` : "\n✅ Aucun problème trouvé");
  process.exit(problems.length ? 1 : 0);
})();

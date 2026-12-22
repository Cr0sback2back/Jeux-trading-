-- Teste le vrai fichier de jeu dans un faux Roblox : règles, sécurité, sauvegarde, puis tous les boutons.
-- Usage : lune run tests/run.luau <jeu.rbxl> <données de tests/fake_data.py> <regles|sauvegarde|ordinateur|telephone|paysage> [dossier des écrans]
local fs = require("@lune/fs")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")
local task = require("@lune/task")
local Fake = require("./fake_roblox")

local place, data, mode, shots = process.args[1], process.args[2], process.args[3], process.args[4]
local checks, failures = 0, 0
local function check(name: string, ok: any, detail: any?)
	checks += 1
	if not ok then
		failures += 1
		print("❌ " .. name .. (detail ~= nil and " : " .. tostring(detail) or ""))
	end
end
local function near(a: number, b: number): boolean
	return math.abs(a - b) < 0.02
end
local function shared(name: string): any
	return Fake.server(Fake.game:GetService("ReplicatedStorage").Shared[name])
end
local function server(name: string): any
	return Fake.server(Fake.game:GetService("ServerScriptService").Server[name])
end
local function unlimited()
	for _, a in server("Actions") do
		a.rate, a.burst = 1e6, 1e6
	end
end
local function ask(...): any
	Fake.clock += 60 -- le temps passe : la limite de vitesse ne gêne pas les tests
	return Fake.copy(Fake.invoke(Fake.player, ...))
end
local function state(): any
	return Fake.client(Fake.game:GetService("StarterPlayer").StarterPlayerScripts.Client.App).S
end
local function shot(name: string)
	if shots then
		task.wait(0.1)
		fs.writeFile(shots .. "/" .. mode .. "-" .. name .. ".json", serde.encode("json", Fake.dump()))
	end
end

---------- Règles du jeu et sécurité ----------
local function rules()
	Fake.start(place, data, 42)
	local Logic, Market = shared("Logic"), server("Market")
	local M = Market.data
	check("les prix sont chargés", M and #M.D.assets > 150)
	local emits = {}
	local function emit(text)
		table.insert(emits, text)
	end
	local lvmh, apple = M.BY["MC.PA"], M.BY["AAPL"]
	local function fresh(cash: number?): any
		local S = Logic.newState(cash or 10000)
		S.divFrom = os.time()
		return S
	end

	-- Achat puis vente, frais compris
	local S = fresh()
	lvmh.price = 100
	check("achat", Logic.execute(S, M, "MC.PA", "buy", 10) == nil)
	check("argent après achat (frais 1 €)", near(S.cash, 8999), S.cash)
	lvmh.price = 120
	check("valeur totale", near(Logic.totalValue(S, M), 10199))
	check("vente", Logic.execute(S, M, "MC.PA", "sell", 10) == nil)
	check("argent après vente", near(S.cash, 8999 + 1200 - 1.2), S.cash)
	check("gain réalisé", near(S.realized, 1200 - 1.2 - 1001), S.realized)
	check("position fermée", S.positions["MC.PA"] == nil)
	check("vente sans action refusée", Logic.execute(S, M, "MC.PA", "sell", 1) ~= nil)
	check("achat trop cher refusé", Logic.execute(S, M, "MC.PA", "buy", 1000) ~= nil)

	-- Devise
	S = fresh()
	apple.price = 108
	Logic.execute(S, M, "AAPL", "buy", 1)
	check("dollars convertis en euros", near(S.cash, 10000 - 100 - 1), S.cash)

	-- Vente à découvert, puis appel de marge
	S = fresh()
	lvmh.price = 100
	check("découvert", Logic.execute(S, M, "MC.PA", "short", 50) == nil)
	check("découvert : valeur stable", near(Logic.totalValue(S, M), 9995), Logic.totalValue(S, M))
	check("découvert : plafond", Logic.execute(S, M, "MC.PA", "short", 60) ~= nil)
	lvmh.price = 80
	check("découvert : gain si ça baisse", near(Logic.totalValue(S, M), 10995))
	lvmh.price = 151
	Logic.processOrders(S, M, emit)
	check("appel de marge à +50 %", S.shorts["MC.PA"] == nil)
	check("crypto à découvert refusée", Logic.execute(S, M, "BTC-EUR", "short", 0.01) ~= nil)

	-- Ordres programmés
	S = fresh()
	lvmh.price = 100
	Logic.execute(S, M, "MC.PA", "buy", 10)
	S.orders = {
		{ id = "a", sym = "MC.PA", side = "sell", type = "trail", qty = 5, trail = 0.1, peak = 100, created = 0 },
		{ id = "b", sym = "MC.PA", side = "sell", type = "stop", qty = 5, limit = 90, created = 0 },
		{ id = "c", sym = "MC.PA", side = "buy", type = "limit", qty = 1, limit = 70, created = 0 },
	}
	Logic.processOrders(S, M, emit)
	check("rien ne part trop tôt", #S.orders == 3)
	lvmh.price = 130
	Logic.processOrders(S, M, emit)
	lvmh.price = 116
	Logic.processOrders(S, M, emit)
	check("stop suiveur déclenché à -10 % du plus haut", #S.orders == 2 and near(S.positions["MC.PA"].qty, 5))
	lvmh.price = 89
	Logic.processOrders(S, M, emit)
	check("stop-loss déclenché", #S.orders == 1 and S.positions["MC.PA"] == nil)
	lvmh.price = 69
	Logic.processOrders(S, M, emit)
	check("ordre limite déclenché", #S.orders == 0 and S.positions["MC.PA"] ~= nil)

	-- Dividende : payé une seule fois, et seulement si on avait l'action
	S = fresh()
	S.divFrom = os.time() - 86400 * 7
	S.positions["MC.PA"] = { qty = 10, cost = 1000, since = 0 }
	S.history = { { t = os.time() - 86400 * 5, sym = "MC.PA", side = "buy", qty = 10, px = 100, fee = 0 } }
	local before = S.cash
	Logic.payDividends(S, M, emit)
	Logic.payDividends(S, M, emit)
	check("dividende payé une fois", near(S.cash - before, lvmh.divs[2][2] * 10), S.cash - before)

	-- Alertes de prix
	S = fresh()
	S.priceAlerts = { { id = "x", sym = "MC.PA", dir = "above", px = 70 } }
	lvmh.price = 71
	Logic.checkAlerts(S, M, emit)
	check("alerte de prix", #S.priceAlerts == 0 and S.alertUnread == 1)

	-- Marché fermé : l'ordre attend l'ouverture
	lvmh.price = 100
	local hello = ask("hello")
	check("première connexion", hello and near(hello.state.cash, 10000))
	unlimited()
	local open = lvmh.open
	lvmh.open = { start = os.time() + 3600, ["end"] = os.time() + 7200 }
	check("marché fermé : ordre accepté", ask("order", { sym = "MC.PA", side = "buy", type = "market", qty = 1 }) == true)
	check("marché fermé : ordre en attente", #ask("hello").state.orders == 1)
	ask("cancelOrder", "o1")
	check("ordre annulé", #ask("hello").state.orders == 0)
	lvmh.open = open

	-- Demandes d'un tricheur : jamais acceptées, jamais de plantage
	local nan = 0 / 0
	for _, req in {
		"x", 12, {}, { sym = "MC.PA" }, { sym = {}, side = {}, type = {}, qty = {} },
		{ sym = "MC.PA", side = "buy", type = "market", qty = nan }, { sym = "MC.PA", side = "buy", type = "market", qty = math.huge },
		{ sym = "MC.PA", side = "buy", type = "market", qty = -5 }, { sym = "MC.PA", side = "div", type = "market", qty = 5 },
		{ sym = "MC.PA", side = "buy", type = "stop", qty = 5, limit = 1 }, { sym = "MC.PA", side = "sell", type = "market", qty = 5 },
		{ sym = "MC.PA", side = "buy", type = "limit", qty = 1, limit = nan }, { sym = "MC.PA", side = "buy", type = "market", qty = 1e6 },
		{ sym = "BTC-EUR", side = "short", type = "market", qty = 0.01 }, { sym = "MC.PA", side = "cover", type = "trail", qty = 1, trail = 0.1 },
	} :: { any } do
		check("ordre truqué refusé", not Fake.invoke(Fake.player, "order", req), serde.encode("json", type(req) == "table" and { req.side, req.type } or req))
	end
	local Actions = server("Actions")
	for name in Actions do
		for _, bad in { nan, math.huge, -1, "x", {}, true } :: { any } do
			Fake.invoke(Fake.player, name, bad, bad, bad, bad)
		end
		Fake.invoke(Fake.player, name)
	end
	for _, name in { "nope", 12, {}, nan } :: { any } do
		check("action inconnue ignorée", Fake.invoke(Fake.player, name) == nil)
	end
	hello = ask("hello")
	check("l'argent n'a pas bougé", near(hello.state.cash, 10000), hello.state.cash)
	check("aucun trophée volé", hello.state.trophies.graduate == nil and hello.state.trophies.quiz100 == nil)

	-- Limite de vitesse
	Actions.fees.rate, Actions.fees.burst = 0.001, 2
	Fake.invoke(Fake.player, "fees", true)
	local passed = 0
	for _ = 1, 20 do
		passed += Fake.invoke(Fake.player, "fees", true) and 1 or 0
	end
	check("trop de demandes : bloquées", passed <= 2, passed)

	-- Rétro : la partie du serveur suit et le record est noté
	for _, x in ask("scenarios") do
		local R = ask("scenario", x.id)
		check("scénario " .. x.id, R and #R.days == #R.assets[1].c and R.by[R.ref] ~= nil)
		ask("retroStart", x.id)
		ask("retroTrade", 1, R.assets[1].s, "buy", "max")
		ask("retroAdvance", 1e9)
		check("record " .. x.id, ask("hello").state.retroBest[x.id] ~= nil)
	end
	check("trophée « tous les scénarios »", ask("hello").state.trophies.retro_all ~= nil)

	-- Quiz corrigé par le serveur
	local answers = {}
	for i, q in shared("Content").quiz do
		answers[i] = q.c
	end
	ask("quiz", answers)
	check("quiz sans faute", ask("hello").state.trophies.quiz100 ~= nil)

	-- Nouvelle partie
	check("montant de départ inventé refusé", not ask("reset", 1e9))
	ask("reset", 50000)
	hello = ask("hello")
	check("nouvelle partie", hello.state.cash == 50000 and hello.state.quizBest > 0)

	-- Actus : les titres refusés par Roblox disparaissent
	check("actus", #ask("news").market > 0)
end

---------- Sauvegarde ----------
local function saving()
	Fake.start(place, data, 42)
	unlimited()
	ask("hello")
	ask("order", { sym = "BTC-EUR", side = "buy", type = "market", qty = 0.01 })
	Fake.players.PlayerRemoving:Fire(Fake.player)
	task.wait(0.2)
	local saved = serde.decode("json", Fake.stores["BourseLab_v1"].p_42)
	check("partie sauvegardée au départ", saved.state.positions["BTC-EUR"].qty == 0.01)
	check("verrou rendu", saved.lock == nil)
	check("score envoyé au classement", next(Fake.stores) and server("Leaderboard") ~= nil)

	Fake.jobId = "job-2"
	Fake.start(place, data, 42)
	check("partie retrouvée", ask("hello").state.positions["BTC-EUR"].qty == 0.01)
	local rows = ask("leaderboard")
	check("classement lisible", rows and rows.ok and #rows.rows == 1, rows and #rows.rows)
	Fake.close()
	check("sauvegarde à l'arrêt du serveur", serde.decode("json", Fake.stores["BourseLab_v1"].p_42).lock == nil)

	-- Une autre partie du même joueur est encore ouverte ailleurs : on n'écrase rien
	saved.lock = { job = "job-9", t = os.time() }
	Fake.stores["BourseLab_v1"].p_42 = serde.encode("json", saved)
	Fake.start(place, data, 42)
	task.wait(1)
	local res = server("Store").save(42, { cash = 0 }, false)
	check("un serveur sans verrou n'écrit pas", res == false and serde.decode("json", Fake.stores["BourseLab_v1"].p_42).state.positions["BTC-EUR"] ~= nil)

	-- Panne de sauvegarde : on n'ouvre pas une partie vide par-dessus la vraie
	Fake.storeDown = true
	Fake.start(place, data, 42)
	task.wait(8)
	check("panne : joueur prévenu", Fake.player.kicked ~= nil)
	Fake.storeDown = false

	-- Dans Studio, sans publication : on joue sans sauvegarde
	Fake.studio = true
	Fake.start(place, data, 7)
	local hello = ask("hello")
	check("Studio : jouable sans sauvegarde", hello and hello.persistent == false)
	Fake.studio = false

	-- Requêtes HTTP coupées : le jeu l'explique
	Fake.httpDown = true
	Fake.start(place, data, 8)
	Fake.startClient()
	check("message si les prix sont bloqués", Fake.textOf(Fake.gui):find("Allow HTTP Requests", 1, true))
	shot("sans-internet")
	Fake.httpDown = false
	Fake.warnings = {}
end

---------- Tous les boutons ----------
local TABS = { "marche", "portefeuille", "ordres", "actus", "retro", "apprendre", "trophees" }
local clicked = 0
local function closeAll()
	for _ = 1, 5 do
		local overlay = Fake.gui.BourseLab.Root.Overlay
		local top = overlay:FindFirstChild("Menu") or overlay:FindFirstChild("AssetModal") or overlay:FindFirstChildWhichIsA("TextButton")
		if not top then
			return
		end
		Fake.press(top)
	end
end
-- Clique une fois sur chaque bouton de la page (la page est remise à neuf avant chaque clic)
local function crawl(where: string, open: () -> any)
	local seen, i = {}, 0
	while true do
		closeAll()
		local root = open()
		local todo = nil
		for _, b in Fake.buttons(root) do
			local id = b.Name .. "|" .. Fake.textOf(b):gsub("%d", ""):sub(1, 40)
			if not seen[id] and b.Name ~= "Window" and b.Name ~= "AssetModal" and b.Name ~= "LessonModal" then
				seen[id] = true
				todo = b
				break
			end
		end
		if not todo or i > 90 then
			break
		end
		i += 1
		clicked += 1
		local n = #Fake.errors
		Fake.press(todo)
		check(where .. " : clic sans erreur", #Fake.errors == n, Fake.errors[n + 1])
	end
	closeAll()
end

local function interface()
	if mode == "telephone" then
		Fake.screen = roblox.Vector2.new(390, 844)
	elseif mode == "paysage" then
		Fake.screen = roblox.Vector2.new(844, 390)
	end
	Fake.start(place, data, 42)
	Fake.startClient()
	unlimited()
	local gui = Fake.gui
	local function overlay(): any
		return Fake.gui.BourseLab.Root.Overlay
	end
	for _, t in TABS do
		Fake.click("Tab_" .. t)
		shot("vide-" .. t)
	end

	-- Un vrai parcours de joueur
	Fake.click("Tab_marche")
	Fake.click("LVMH")
	task.wait(0.2)
	shot("fiche")
	local modal = overlay().AssetModal
	local function amount(text: string)
		Fake.write(modal:FindFirstChild("Amount", true), text)
	end
	amount("1000")
	shot("fiche-montant")
	Fake.click("Go", modal)
	check("achat depuis la fiche", state().positions["MC.PA"], Fake.textOf(overlay()):sub(1, 300))
	check("achat : environ 1000 €", near(10000 - state().cash, 1000) or math.abs(10000 - state().cash - 1000) < 0.2, 10000 - state().cash)
	Fake.click("Vendre", modal)
	Fake.click("Suiveur", modal)
	Fake.click("Max", modal)
	shot("fiche-suiveur")
	Fake.click("Go", modal)
	check("stop suiveur posé", #state().orders == 1)
	for _, r in { "5J", "1M", "6M", "1A", "1J" } do
		Fake.click(r, modal)
	end
	Fake.click("À découvert", modal)
	Fake.click("Montant en €", modal)
	amount("500")
	shot("fiche-decouvert")
	Fake.click("Go", modal)
	check("vente à découvert", state().shorts["MC.PA"], Fake.textOf(overlay()):sub(-600))
	Fake.click("Créer l'alerte", modal)
	check("alerte créée", #state().priceAlerts == 1)
	closeAll()
	for _, sym in { "AAPL", "BTC-EUR", "^FCHI", "^N225", "AIR.PA" } do
		check("ordre " .. sym, Fake.invoke(Fake.player, "order", { sym = sym, side = "buy", type = "market", qty = if sym == "BTC-EUR" then 0.01 else 0.1 }))
	end
	Fake.client(Fake.game:GetService("StarterPlayer").StarterPlayerScripts.Client.App).openAsset("^FCHI")
	task.wait(0.2)
	check("composition du CAC 40", Fake.textOf(overlay()):find("actions du CAC 40", 1, true))
	closeAll()
	for _, t in TABS do
		Fake.click("Tab_" .. t)
		shot("jeu-" .. t)
	end
	Fake.click("Tab_marche")
	Fake.write(gui:FindFirstChildWhichIsA("TextBox", true), "hermes")
	task.wait(0.3)
	check("recherche sans accent", Fake.textOf(gui):find("Hermès", 1, true))
	shot("recherche")
	Fake.write(gui:FindFirstChildWhichIsA("TextBox", true), "")

	-- Une partie rétro complète
	Fake.click("Tab_retro")
	Fake.click("Jouer", gui.BourseLab.Root.View)
	Fake.click("Acheter", gui.BourseLab.Root.View)
	for _ = 1, 5 do
		Fake.click("+1 semaine")
	end
	shot("retro-partie")
	Fake.click("×8")
	Fake.click("Lecture")
	task.wait(1)
	for _ = 1, 60 do
		if state().retroGame.done then
			break
		end
		Fake.click("+1 semaine")
	end
	check("scénario terminé", state().retroGame.done)
	check("record enregistré", next(state().retroBest) ~= nil)
	shot("retro-fin")

	-- Leçon
	Fake.click("Tab_apprendre")
	Fake.click("Leçon 1", gui.BourseLab.Root.View)
	shot("lecon")
	closeAll()

	for _, t in TABS do
		crawl(t, function()
			Fake.click("Tab_" .. t)
			return gui.BourseLab.Root.View
		end)
	end
	for _, sym in { "MC.PA", "^FCHI", "BTC-EUR" } do
		crawl("fiche " .. sym, function()
			Fake.client(Fake.game:GetService("StarterPlayer").StarterPlayerScripts.Client.App).openAsset(sym)
			task.wait(0.03)
			return overlay():FindFirstChild("AssetModal")
		end)
	end
	-- L'écran tourne
	Fake.camera.ViewportSize = roblox.Vector2.new(1024, 768)
	Fake.signal(gui, "camera:ViewportSize"):Fire()
	task.wait(0.5)
	check("rotation de l'écran", Fake.textOf(gui) ~= "")
	print("   " .. clicked .. " boutons différents cliqués")
end

local ok, err = xpcall(if mode == "regles" then rules elseif mode == "sauvegarde" then saving else interface, Fake.trace)
check("le test va au bout", ok, err)
for i, e in Fake.errors do
	if i <= 5 then
		check("erreur du jeu", false, e)
	end
end
for i, w in Fake.warnings do
	if i <= 5 and mode ~= "sauvegarde" then
		check("avertissement du jeu", false, w)
	end
end
print((failures == 0 and "✅ " or "❌ ") .. mode .. " : " .. checks - failures .. "/" .. checks)
process.exit(failures == 0 and 0 or 1)

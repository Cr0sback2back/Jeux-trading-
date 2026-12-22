-- Onglet Rétro (« Remonter le temps ») : rejoue une vraie période de l'histoire en accéléré.
-- L'écran avance tout seul pour rester fluide ; le serveur refait la même partie de son côté.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Client = script.Parent.Parent
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Retro = require(Shared.RetroLogic)
local Util = require(Shared.Util)
local App = require(Client.App)
local Chart = require(Client.Chart)
local Common = require(Client.Common)
local UI = require(Client.UI)

local C = UI.C
local View = {}

local scenarios: { any }? = nil
local R: any = nil -- scénario chargé
local speed = 1
local playing = false
local playId = 0
local flash = false -- une grande nouvelle vient de tomber
local container: any = nil
local refs: any = nil -- éléments mis à jour pendant la lecture
local lastDraw, lastSync = 0, 0
local loadFailed = false

local function game_(): any
	return App.S.retroGame
end

local function sync()
	local g = game_()
	if g then
		lastSync = os.clock()
		App.act("retroAdvance", g.day)
	end
end

local function pause()
	if playing then
		playing = false
		playId += 1
		sync()
	end
end

function View.leave()
	pause()
end

local update, mount

-- Avance de n jours, en s'arrêtant sur une grande nouvelle
local function advance(n: number)
	local g = game_()
	if not g or g.done or not R then
		return
	end
	for _ = 1, n do
		if Retro.step(g, R) then
			flash = true
			break
		end
		if g.done then
			break
		end
	end
	if g.done then
		playing = false
		playId += 1
		local perf = Retro.value(g, R) / g.start - 1
		if perf > Retro.refPerf(R, #R.days) then
			App.confetti()
		end
		sync()
	elseif flash and playing then
		pause() -- on laisse le temps de lire l'info
	elseif not playing or os.clock() - lastSync > 3 then
		sync()
	end
end

local function play()
	playing = true
	flash = false
	playId += 1
	local id = playId
	task.spawn(function()
		while playing and id == playId do
			task.wait(1 / speed)
			if not playing or id ~= playId then
				break
			end
			advance(1)
			if playing then
				update(false)
			else
				mount()
			end
		end
	end)
end

local function start(id: string)
	pause()
	local scenario = if R and R.id == id then R else App.ask("scenario", id)
	local g = scenario and App.ask("retroStart", id)
	if not g then
		App.toast("❌ Impossible de charger ce scénario. Réessaie dans un instant.", "err")
		return
	end
	R, speed, flash = scenario, 1, false
	App.S.retroGame = g
	mount()
	if container then
		container.CanvasPosition = Vector2.zero
	end
end

local function quit()
	pause()
	App.S.retroGame = false
	App.act("retroQuit")
	mount()
end

---------- Liste des scénarios ----------
local function listPage(): { any }
	local out: { any } = { UI.card({
		UI.h1("⏳ Remonter le temps"),
		UI.text("Rejoue une <b>vraie période</b> de l'histoire de la bourse, en accéléré, avec les vrais prix de l'époque. Tu pars avec <b>10 000 €</b>, les jours défilent (1 seconde = 1 jour de bourse) et les grandes nouvelles de l'époque tombent au bon moment. À toi de décider : acheter, vendre, ou attendre !"),
		UI.muted("Ce mode est séparé de ta vraie partie : il ne touche pas à ton portefeuille. Pour aller vite, il n'y a pas de frais et tu achètes au prix de clôture du jour."),
	}) }
	local cards = {}
	for _, x in scenarios or {} do
		local best = App.S.retroBest[x.id]
		local card = UI.card({
			UI.text(x.ic, { TextSize = UI.S.icon }),
			UI.h2(Util.escape(x.title)),
			UI.muted(Util.date(Util.isoNoon(x.start), "my") .. " → " .. Util.date(Util.isoNoon(x["end"]), "my") .. " · " .. x.days .. " jours de bourse"),
			UI.badge(Util.escape(x.level)),
			UI.text(Util.escape(x.pitch), { TextSize = 16 }),
			best and UI.text("🏅 Ton record : <b>" .. UI.tint(Util.pct(best.perf), best.perf) .. "</b> " .. UI.grey("(l'indice : " .. Util.pct(best.ref) .. ")") .. (best.perf > best.ref and " 🦸" or ""), { TextSize = UI.S.small }),
			UI.button((best and "Rejouer" or "Jouer") .. " ▶", function()
				start(x.id)
			end, { Style = "primary" }),
		}, { Gap = 8 })
		table.insert(cards, card)
	end
	if #cards > 0 then
		table.insert(out, UI.grid(math.max(1, App.contentWidth() // 300), 14, cards))
	else
		table.insert(out, UI.empty("🕰️", loadFailed and "Les scénarios ne sont pas encore disponibles. Reviens dans quelques minutes !" or "Chargement des scénarios…"))
	end
	return out
end

---------- Partie en cours ----------
local function trade(sym: string, side: string)
	local g = game_()
	local err = Retro.trade(g, R, sym, side, g.amt)
	if err then
		App.toast(err, "err")
		return
	end
	App.act("retroTrade", g.day, sym, side, g.amt)
	update(true)
end

local function controls(): any
	local items = {
		UI.button(playing and "⏸ Pause" or "▶ Lecture", function()
			if playing then
				pause()
			else
				play()
			end
			mount()
		end, { Style = playing and "ghost" or "primary" }),
	}
	for _, x in { 1, 3, 8 } do
		table.insert(items, UI.button("×" .. x, function()
			speed = x
			mount()
		end, { Style = speed == x and "chipOn" or "chip", Small = true }))
	end
	for _, step in { { 1, "+1 jour" }, { 5, "+1 semaine" } } do
		table.insert(items, UI.button(step[2], function()
			flash = false
			pause()
			advance(step[1])
			mount()
		end, { Small = true }))
	end
	table.insert(items, UI.button("Abandonner", function()
		App.confirm("Abandonner ce scénario ? Ta progression sera perdue.", "Abandonner", quit)
	end, { Style = "danger", Small = true }))
	return UI.row(8, items)
end

local function flashCard(): any
	local g = game_()
	local e = flash and R.evs[g.ev]
	if not e then
		return nil
	end
	return UI.card({
		UI.muted("📰 FLASH INFO · " .. Util.date(e.t, "dmony")),
		UI.text(e.ic .. " " .. Util.escape(e.text), { FontFace = UI.bold, TextSize = 18 }),
		not g.done and UI.button("Continuer ▶", function()
			play()
			mount()
		end, { Style = "primary", Small = true }),
	}, { Stroke = C.warn, From = Color3.fromHex("332d3a"), To = C.card })
end

local function endCard(): any
	local g = game_()
	if not g.done then
		return nil
	end
	local value = Retro.value(g, R)
	local perf, refPerf = value / g.start - 1, Retro.refPerf(R, #R.days)
	local best = App.S.retroBest[g.id]
	local right = Enum.TextXAlignment.Right
	return UI.card({
		UI.h1(if perf > refPerf then "🦸 Bravo, tu as battu le marché !" elseif perf >= 0 then "👍 Tu finis en positif !" else "📉 Période difficile…"),
		UI.cols({ 1, 1, 1 }, 8, { UI.text("<b>Toi</b>"), UI.text("<b>" .. UI.tint(Util.pct(perf), perf) .. "</b>", { TextXAlignment = right }), UI.text(Util.eur(value), { TextXAlignment = right }) }),
		UI.cols({ 1, 1, 1 }, 8, { UI.text(Util.escape(R.by[R.ref].name)), UI.text("<b>" .. UI.tint(Util.pct(refPerf), refPerf) .. "</b>", { TextXAlignment = right }), UI.text("sans rien faire", { TextXAlignment = right }) }),
		UI.text(if perf > refPerf then "Tu as fait mieux que celui qui aurait simplement acheté l'indice au début et attendu. Bien joué !" else "Celui qui aurait acheté l'indice au début et n'aurait plus rien touché a fait mieux que toi. C'est la grande leçon de la bourse : vendre dans la panique ou trop bouger coûte souvent cher."),
		best and UI.muted("Ton record sur ce scénario : " .. Util.pct(math.max(best.perf, perf)) .. "."),
		UI.row(10, {
			UI.button("Rejouer ce scénario", function()
				start(g.id)
			end, { Style = "primary" }),
			UI.button("Choisir une autre période", quit),
		}),
	}, { Stroke = C.accent })
end

local function assetRows(): any
	local g, mobile = game_(), App.mobile()
	local right = Enum.TextXAlignment.Right
	local list: { any } = { UI.row(10, {
		UI.inline("Les actifs de l'époque", { TextSize = UI.S.h2, FontFace = UI.bold }),
		not g.done and UI.inline("Montant par clic :", { TextSize = UI.S.small, TextColor3 = C.muted }),
		not g.done and App.select({ { "250", "250 €" }, { "500", "500 €" }, { "1000", "1 000 €" }, { "2500", "2 500 €" }, { "max", "Tout" } }, g.amt, function(v)
			g.amt = v
			mount()
		end),
	}) }
	refs.rows = {}
	for _, a in R.assets do
		local row: any = {
			spark = UI.new("Frame", { Size = UDim2.fromOffset(0, 30) }),
			price = UI.text("", { TextSize = UI.S.small, TextXAlignment = right }),
			since = UI.text("", { TextSize = UI.S.small, TextXAlignment = right, FontFace = UI.bold }),
			have = UI.text("", { TextSize = UI.S.small, TextXAlignment = right }),
			a = a,
		}
		refs.rows[a.s] = row
		local buttons = UI.new("Frame", { Size = UDim2.new() })
		if not g.done then
			local buy = UI.button("Acheter", function()
				trade(a.s, "buy")
			end, { Style = "buy", Small = true, Full = true })
			local sell = UI.button("Vendre", function()
				trade(a.s, "sell")
			end, { Style = "sell", Small = true, Full = true })
			row.sell = sell
			buttons = if mobile then UI.col(4, { buy, sell }) else UI.cols({ 1, 1 }, 6, { buy, sell })
		end
		local name = UI.text("<b>" .. Util.escape(a.name) .. "</b>\n" .. UI.grey(if a.type == "index" then "Indice" elseif a.type == "crypto" then "Crypto" else Util.escape(a.s)), { TextSize = UI.S.small })
		table.insert(list, UI.line())
		table.insert(list, if mobile
			then UI.cols({ 1.5, 1.2, 1.2, 1.2 }, 8, { name, UI.col(0, { row.price, row.since }), row.have, buttons }, Enum.ItemLineAlignment.Center)
			else UI.cols({ 2, 1, 1.2, 1, 1.3, 2 }, 10, { name, row.spark, row.price, row.since, row.have, buttons }, Enum.ItemLineAlignment.Center))
	end
	if not R.fx then
		table.insert(list, UI.muted("À l'époque, 1 dollar valait à peu près 1 euro : le jeu utilise ce taux."))
	end
	return UI.card(list, { Gap = 8 })
end

local function gamePage(): { any }
	local ref = R.by[R.ref]
	refs = {
		date = UI.text("", { TextSize = 23, FontFace = UI.heavy }),
		progress = UI.progress(0),
		day = UI.muted(""),
		kpis = UI.col(0, {}),
		refChart = UI.col(0, {}),
		myChart = UI.col(0, {}),
		events = UI.col(0, {}),
	}
	local left = UI.card({ UI.h2("📊 " .. Util.escape(ref.name)), refs.refChart })
	local right = UI.card({ UI.h2("💼 Ton portefeuille"), refs.myChart })
	return {
		UI.card({
			UI.cols(if App.mobile() then { 0.15, 0.85 } else { 0.08, 0.92 }, 10, { UI.text(R.info.ic, { TextSize = 30 }), UI.col(0, { UI.muted(Util.escape(R.info.title)), refs.date }) }),
			refs.progress, refs.day,
			not game_().done and controls(),
		}, { Gap = 8 }),
		endCard(), flashCard(), refs.kpis,
		if App.wide() then UI.cols({ 1, 1 }, 16, { left, right }) else UI.col(14, { left, right }),
		assetRows(), refs.events,
	}
end

-- Met à jour les chiffres sans recréer les boutons (sinon ils seraient impossibles à cliquer pendant la lecture)
function update(force: boolean)
	local g = game_()
	if not g or not R or not refs or App.view ~= "retro" then
		return
	end
	refs.date.Text = Util.date(R.days[g.day], "full")
	refs.day.Text = "Jour " .. g.day .. " sur " .. #R.days
	refs.progress.Frame.Size = UDim2.fromScale(g.day / #R.days, 1)
	local value = Retro.value(g, R)
	local perf, refPerf = value / g.start - 1, Retro.refPerf(R, g.day)
	for sym, row in refs.rows do
		local a, p = row.a, g.pos[sym]
		local px = a.c[g.day]
		local since, today = px / a.c[1] - 1, g.day > 1 and px / a.c[g.day - 1] - 1 or 0
		row.price.Text = Retro.native(a, px) .. "\n" .. UI.tint(Util.pct(today), today)
		row.since.Text = UI.tint(Util.pct(since), since)
		if p then
			local val = p.qty * Retro.price(R, a, g.day)
			row.have.Text = "<b>" .. Util.eur(val) .. "</b>\n" .. UI.tint(Util.plus(val - p.cost), val - p.cost)
		else
			row.have.Text = UI.grey("—")
		end
		if row.sell then
			row.sell.TextTransparency = p and 0 or 0.5
			row.sell.BackgroundTransparency = p and 0 or 0.5
		end
	end
	-- Les dessins coûtent plus cher : deux fois par seconde suffisent
	if not force and os.clock() - lastDraw < 0.45 then
		return
	end
	lastDraw = os.clock()
	UI.set(refs.kpis, { UI.grid(App.width >= 560 and 3 or 1, 12, {
		Common.kpi("Ton portefeuille", Util.eur(value), "<b>" .. UI.tint(Util.pct(perf), perf) .. "</b> depuis le début", true),
		Common.kpi("💵 Argent disponible", Util.eur(g.cash)),
		Common.kpi("📊 " .. Util.escape(R.by[R.ref].name), Util.pct(refPerf), UI.grey("depuis le début du scénario"), false, UI.sign(refPerf)),
	}) })
	local function series(values: { number }): { any }
		local out = {}
		for i = 1, g.day do
			out[i] = { R.days[i], values[i] }
		end
		return out
	end
	local function month(t: number): string
		return Util.date(t, "my2")
	end
	local function day(t: number): string
		return Util.date(t, "num")
	end
	UI.set(refs.refChart, { Chart.line(series(R.by[R.ref].c), { height = 200, base = R.by[R.ref].c[1], time = month, hoverTime = day, fmt = function(x)
		return Util.num(x, 0)
	end }) })
	UI.set(refs.myChart, { Chart.line(series(g.vals), { height = 200, base = g.start, time = month, hoverTime = day, fmt = function(x)
		return Util.eur(x, 0)
	end }) })
	if not App.mobile() then
		for _, row in refs.rows do
			local pts = {}
			for i = math.max(1, g.day - 60), g.day do
				table.insert(pts, { i, row.a.c[i] })
			end
			UI.set(row.spark, { Chart.spark(pts, 80, 28) })
		end
	end
	local news = { UI.h2("📰 Ce qui s'est passé") }
	for i = g.ev, 1, -1 do
		local e = R.evs[i]
		table.insert(news, UI.text(UI.grey(Util.date(e.t, "dmony")) .. "\n" .. e.ic .. " " .. Util.escape(e.text), { TextSize = 16 }))
	end
	UI.set(refs.events, { g.ev > 0 and UI.card(news) })
end

function mount()
	if not container or App.view ~= "retro" then
		return
	end
	refs = nil
	local g = game_()
	if g and R and R.id == g.id then
		UI.set(container, gamePage())
		update(true)
	else
		UI.set(container, listPage())
	end
end

function View.mount(body: any)
	container = body
	mount()
	local g = game_()
	local needScenario = g and not (R and R.id == g.id)
	if not scenarios or needScenario then
		task.spawn(function()
			if not scenarios then
				local list = App.ask("scenarios")
				loadFailed = not list or #list == 0
				scenarios = if loadFailed then nil else list
			end
			if needScenario then
				local loaded = App.ask("scenario", g.id)
				if loaded and game_() == g then
					R = loaded
				end
			end
			mount()
		end)
	end
end

-- Les vrais prix n'influencent pas ce mode ; on rafraîchit seulement la liste (records) et la fin de partie
function View.update()
	local g = game_()
	if not g or g.done then
		mount()
	end
end

return View

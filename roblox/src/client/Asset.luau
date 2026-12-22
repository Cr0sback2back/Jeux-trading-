-- Fiche d'un actif : graphique, statistiques, passage d'ordre, alerte de prix, composition d'un indice, actualités.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Content = require(Shared.Content)
local Logic = require(Shared.Logic)
local Util = require(Shared.Util)
local App = require(script.Parent.App)
local Chart = require(script.Parent.Chart)
local Common = require(script.Parent.Common)
local UI = require(script.Parent.UI)

local C = UI.C
local Asset = {}

local openSym: string? = nil
local closeModal: (() -> ())? = nil
local parts: any = nil
local range = "1J"
local tr = { side = "buy", type = "market", mode = "eur", amount = "", limit = "", trail = "5" }
local alertText = ""

local RANGES = { "1J", "5J", "1M", "6M", "1A" }
local INDEX_MEMBERS = { ["^FCHI"] = "CAC 40", ["^DJI"] = "Dow Jones", ["^NDX"] = "NASDAQ 100", ["^IXIC"] = "NASDAQ 100" }
local TYPES = {
	buy = { { "market", "Au marché" }, { "limit", "Limite" } },
	sell = { { "market", "Marché" }, { "limit", "Limite" }, { "stop", "Stop" }, { "trail", "Suiveur" } },
	short = { { "market", "Au marché" }, { "limit", "Limite" } },
	cover = { { "market", "Au marché" }, { "limit", "Limite" }, { "stop", "Stop-loss" } },
}
local HELP = {
	buy = { market = "Tu achètes tout de suite au prix actuel.", limit = "L'achat se fera seulement si le prix descend à ton prix limite (ou en dessous)." },
	sell = {
		market = "Tu vends tout de suite au prix actuel.",
		limit = "La vente se fera seulement si le prix monte à ton prix limite (ou au-dessus). Pratique pour encaisser un gain.",
		stop = "Stop-loss : filet de sécurité. Vente automatique si le prix tombe à ce niveau ou en dessous.",
		trail = "Stop suiveur : un stop-loss qui monte tout seul quand le prix monte. Il vend si le prix recule de X % depuis son plus haut. Tu protèges tes gains sans plafonner la hausse.",
	},
	short = {
		market = "Tu empruntes des actions et tu les vends tout de suite. Tu gagnes si le prix baisse (tu les rachèteras moins cher), tu perds s'il monte.",
		limit = "La vente à découvert se fera seulement si le prix monte jusqu'à ton prix limite.",
	},
	cover = {
		market = "Tu rachètes tout de suite les actions empruntées pour clôturer ton pari à la baisse.",
		limit = "Rachat automatique si le prix descend à ce niveau : tu encaisses ton gain.",
		stop = "Stop-loss de vente à découvert : rachat automatique si le prix MONTE à ce niveau, pour limiter ta perte.",
	},
}
local DEFAULT_LIMIT = { limit = { buy = 0.98, sell = 1.05, short = 1.03, cover = 0.95 }, stop = { sell = 0.95, cover = 1.08 } }
local QUESTION = {
	buy = "Combien veux-tu investir ? (€)", sell = "Combien veux-tu vendre ? (€)",
	short = "Pour combien veux-tu parier à la baisse ? (€)", cover = "Pour combien veux-tu racheter ? (€)",
}
local VERB = { buy = "Acheter", sell = "Vendre", short = "Vendre à découvert", cover = "Racheter" }

local function current(): any
	return openSym and App.M and App.M.BY[openSym]
end

local function unit(a: any): string
	return a.type == "index" and "points" or Util.symbol(a.currency)
end

---------- Partie gauche : prix, graphique, statistiques ----------
local function stats(a: any): any
	local h = App.hist(a.symbol)
	local d = h and h.daily or {}
	if #d < 2 then
		return nil
	end
	local hi, lo, sum, rets = -math.huge, math.huge, 0, {}
	for i, p in d do
		hi, lo = math.max(hi, p[2]), math.min(lo, p[2])
		if i > 1 then
			local r = math.log(p[2] / d[i - 1][2])
			table.insert(rets, r)
			sum += r
		end
	end
	local mean, var = sum / #rets, 0
	for _, r in rets do
		var += (r - mean) ^ 2
	end
	local vol = math.sqrt(var / #rets) * math.sqrt(a.type == "crypto" and 365 or 252)
	local label, v = "Très élevée", -1
	if vol < 0.18 then
		label, v = "Faible", 1
	elseif vol < 0.32 then
		label, v = "Moyenne", 0
	elseif vol < 0.55 then
		label = "Élevée"
	end
	return { hi = hi, lo = lo, y1 = a.price / d[1][2] - 1, vol = vol, label = label, sign = v }
end

local function stat(label: any, value: string): any
	return UI.box({ if type(label) == "string" then UI.muted(label, { TextSize = UI.S.tiny }) else label, UI.text(value, { FontFace = UI.bold, TextSize = 16 }) }, C.card, { Gap = 2 })
end

local function statTerm(label: string, term: string): any
	return UI.row(6, { UI.inline(label, { TextSize = UI.S.tiny, TextColor3 = C.muted }), App.term(term) })
end

local function tail(list: { any }, n: number): { any }
	return table.move(list, math.max(1, #list - n + 1), #list, 1, {})
end

local function chart(a: any): any
	local h = App.hist(a.symbol)
	if not h and range ~= "1J" then
		return UI.empty("⏳", "Chargement du graphique…")
	end
	local last = a.price
	local opts: any = { fmt = function(v)
		return Util.num(v, if last < 10 then 3 elseif last > 10000 then 0 else 2)
	end }
	local function dateOnly(t: number): string
		return Util.date(t, "num")
	end
	local pts
	if range == "1J" then
		pts = App.session(a)
		opts.base = a.prevClose
		opts.time = function(t)
			return Util.date(t, "hm")
		end
		opts.hoverTime = opts.time
	elseif range == "5J" then
		pts = h.intraday
		opts.time = function(t)
			return Util.date(t, "wd3")
		end
	else
		pts = if range == "1M" then tail(h.daily, 22) elseif range == "6M" then tail(h.daily, 126) else h.daily
		opts.hoverTime = dateOnly
	end
	return Chart.line(pts, opts)
end

local function renderInfo()
	local a = current()
	if not parts or not a then
		return
	end
	local S, M = App.S, App.M
	local ch = Logic.dayChg(a)
	parts.price.Text = Util.price(a)
	parts.change.Text = "<b>" .. UI.tint(Util.pct(ch), ch) .. "</b> " .. UI.grey("aujourd'hui · " .. (Logic.isOpen(a) and "🟢 " or "⚪ ") .. Common.openText(a))

	local tabs = {}
	for _, r in RANGES do
		table.insert(tabs, UI.button(r, function()
			range = r
			renderInfo()
		end, { Style = range == r and "segOn" or "seg", Small = true }))
	end
	UI.set(parts.ranges, tabs)
	UI.set(parts.chart, { chart(a) })

	local list, h = {}, App.hist(a.symbol)
	local st = stats(a)
	if st then
		table.insert(list, UI.grid(2, 8, {
			stat(statTerm("Clôture de la veille", "Clôture"), a.prevClose and Util.price(a, a.prevClose) or "—"),
			stat("Variation sur 1 an", UI.tint(Util.pct(st.y1), st.y1)),
			stat("Plus haut 1 an", Util.price(a, st.hi)),
			stat("Plus bas 1 an", Util.price(a, st.lo)),
			stat(statTerm("Volatilité (risque)", "Volatilité"), UI.tint(st.label, st.sign) .. " · " .. Util.num(st.vol * 100, 0) .. " %/an"),
			stat("Prix en euros", Util.eur(Logic.priceEUR(M, a))),
		}))
	else
		table.insert(list, stat("Statistiques", UI.grey(h and "Historique indisponible pour l'instant." or "Chargement…")))
	end
	if a.type == "stock" then
		local di = Logic.divInfo(a)
		local cur = Util.symbol(a.currency)
		table.insert(list, stat(statTerm("Dividende sur 12 mois", "Rendement du dividende"), if di.sum > 0
			then Util.num(di.sum, di.sum < 1 and 3 or 2) .. " " .. cur .. " par action · rendement " .. UI.tint(Util.num(di.yield * 100, 1) .. " %", 1) .. "\n"
				.. UI.grey("Dernier détachement : " .. Util.date(di.last[1], "dmony") .. " (" .. Util.num(di.last[2], di.last[2] < 1 and 3 or 2) .. " " .. cur .. "). Si tu as l'action la veille du prochain détachement, tu touches le dividende.")
			else UI.grey("Aucun dividende versé ces 12 derniers mois")))
	end
	local sp, p = S.shorts[a.symbol], S.positions[a.symbol]
	if sp then
		local val = sp.qty * Logic.priceEUR(M, a)
		table.insert(list, UI.box({ UI.muted("Ta vente à découvert"), UI.text("<b>" .. Util.qty(sp.qty) .. "</b> × vendues à " .. Util.eur(sp.proceeds / sp.qty) .. " · à racheter " .. Util.eur(val) .. " · <b>" .. UI.tint(Util.plus(sp.proceeds - val), sp.proceeds - val) .. "</b>", { TextSize = 16 }) }, Color3.fromHex("371f41")))
	end
	if p then
		local val = p.qty * Logic.priceEUR(M, a)
		table.insert(list, UI.box({ UI.muted("Ta position"), UI.text("<b>" .. Util.qty(p.qty) .. "</b> × · PRU " .. Util.eur(p.cost / p.qty) .. " · valeur " .. Util.eur(val) .. " · <b>" .. UI.tint(Util.plus(val - p.cost), val - p.cost) .. "</b>", { TextSize = 16 }) }, Color3.fromHex("282759")))
	end
	UI.set(parts.stats, list)
end

---------- Passage d'ordre ----------
local renderTrade

local function readOrder(): any
	local a, S = current(), App.S
	local v = Util.parse(tr.amount) or 0
	local limit = if tr.type == "limit" or tr.type == "stop" then Util.parse(tr.limit) else nil
	local trail = if tr.type == "trail" then (Util.parse(tr.trail) or 0) / 100 else nil
	local ref = Logic.toEUR(App.M, if limit and limit > 0 then limit else a.price, a.currency)
	local pays = tr.side == "buy" or tr.side == "cover"
	local qty = 0
	if v > 0 then
		if tr.mode == "qty" then
			qty = v
		else
			qty = (if pays then math.max(0, v - Logic.feeFor(S, v)) else v) / ref
		end
	end
	qty = math.floor(qty * 1e4 + 1e-7) / 1e4
	-- « Max » en quantité : on vend exactement tout, sans laisser de miettes
	local held = if tr.side == "sell" then S.positions[a.symbol] elseif tr.side == "cover" then S.shorts[a.symbol] else nil
	if tr.mode == "qty" and held and math.abs(held.qty - v) < 1e-4 then
		qty = held.qty
	end
	local gross = qty * ref
	return { a = a, held = held, qty = qty, limit = limit, trail = trail, ref = ref, gross = gross, fee = if qty > 0 then Logic.feeFor(S, gross) else 0, pays = pays }
end

local function warning(o: any): string?
	local S = App.S
	if tr.side == "buy" and o.gross + o.fee > S.cash + 1e-6 then
		return "Pas assez d'argent disponible : il te faut " .. Util.eur(o.gross + o.fee) .. " et tu as " .. Util.eur(S.cash) .. "."
	elseif tr.side == "sell" and o.qty > (o.held and o.held.qty or 0) + 1e-6 then
		return "Tu n'as que " .. Util.qty(o.held and o.held.qty or 0) .. " part(s) à vendre."
	elseif tr.side == "cover" and o.qty > (o.held and o.held.qty or 0) + 1e-6 then
		return "Tu n'as que " .. Util.qty(o.held and o.held.qty or 0) .. " part(s) à racheter."
	elseif tr.side == "short" and o.gross > Logic.shortRoom(S, App.M) + 1e-6 then
		return "Tu ne peux parier à la baisse que pour " .. Util.eur(Logic.shortRoom(S, App.M)) .. " de plus."
	end
	return nil
end

local function updateSummary()
	local o = readOrder()
	local list = {
		UI.kv("Quantité", Util.qty(o.qty)),
		UI.kv((tr.type == "market" or tr.type == "trail") and "Prix actuel (en €)" or "Prix visé (en €)", Util.eur(o.ref)),
		UI.kv("Frais", Util.eur(o.fee)),
		UI.line(),
		UI.kv(o.pays and "<b>Total à payer</b>" or "<b>Tu recevras</b>", Util.eur(if o.pays then o.gross + o.fee else math.max(0, o.gross - o.fee)), { TextSize = UI.S.base }),
	}
	local warn = o.qty > 0 and warning(o)
	if warn then
		table.insert(list, UI.text("⚠️ " .. warn, { TextSize = UI.S.small, TextColor3 = C.down }))
	end
	local risk: string? = nil
	if tr.type == "trail" and o.trail > 0 and o.trail < 0.9 then
		table.insert(list, UI.muted("Aujourd'hui, la vente se déclencherait sous <b>" .. Util.price(o.a, o.a.price * (1 - o.trail)) .. "</b>. Si le prix monte, ce seuil monte avec lui."))
	end
	if o.qty > 0 then
		local ten = Util.eur(o.gross * 0.1)
		if tr.side == "buy" then
			local share = o.gross / math.max(1, Logic.totalValue(App.S, App.M))
			risk = "🎲 Si le prix monte de 10 % : <b>" .. UI.tint("+" .. ten, 1) .. "</b> · s'il baisse de 10 % : <b>" .. UI.tint("−" .. ten, -1) .. "</b>\nÇa représenterait <b>" .. Util.num(share * 100, 0) .. " %</b> de ton portefeuille" .. (share > 0.3 and " : c'est beaucoup sur un seul actif ⚠️" or ".")
		elseif tr.side == "short" then
			risk = "🎲 Si le prix baisse de 10 % : <b>" .. UI.tint("+" .. ten, 1) .. "</b> · s'il monte de 10 % : <b>" .. UI.tint("−" .. ten, -1) .. "</b>\n⚠️ Ton gain est limité (le prix ne peut pas descendre sous 0), mais ta perte ne l'est pas : si l'action double, tu perds 100 %. Si elle monte de 50 %, le courtier rachète d'office (appel de marge)."
		elseif o.held and tr.side == "sell" then
			local g = o.gross - o.fee - o.held.cost / o.held.qty * o.qty
			risk = "Résultat de cette vente : <b>" .. UI.tint(Util.plus(g), g) .. "</b> " .. (g >= 0 and "de plus-value 🎉" or "de moins-value")
		elseif o.held and tr.side == "cover" then
			local g = o.held.proceeds / o.held.qty * o.qty - o.gross - o.fee
			risk = "Résultat de ce rachat : <b>" .. UI.tint(Util.plus(g), g) .. "</b> " .. (g >= 0 and "de gain 🎉 (le prix a baissé)" or "de perte (le prix a monté)")
		end
	end
	if risk then
		table.insert(list, UI.box({ UI.text(risk, { TextSize = 14 }) }, Color3.fromHex("1c1e46")))
	end
	UI.set(parts.summary, list)
end

local busy = false
local function submit()
	local o = readOrder()
	if busy then
		return
	elseif not (o.qty > 0) then
		App.toast(tr.mode == "eur" and "✏️ Écris d'abord le montant en euros (ou clique sur 10 %, 25 %…)." or "✏️ Écris d'abord le nombre de parts (ou clique sur 10 %, 25 %…).", "err")
		return
	end
	local warn = warning(o)
	if warn then
		App.toast("❌ " .. warn, "err")
		return
	end
	busy = true
	local ok = App.ask("order", { sym = o.a.symbol, side = tr.side, type = tr.type, qty = o.qty, limit = o.limit, trail = o.trail })
	busy = false
	if ok then
		tr.amount = ""
	end
end

-- Boutons 10 %, 25 %, 50 %, Max
local function quick(f: number)
	local S, o = App.S, readOrder()
	local held = o.held
	if tr.side == "buy" or tr.side == "short" then
		local budget = (if tr.side == "buy" then S.cash else Logic.shortRoom(S, App.M)) * f
		if tr.mode == "eur" then
			tr.amount = Util.input(math.floor(budget * 100) / 100, 2)
		else
			local fee = if tr.side == "buy" then Logic.feeFor(S, budget) else 0
			tr.amount = Util.input(math.floor(math.max(0, budget - fee) / o.ref * 1e4) / 1e4, 4)
		end
	elseif held then
		if f == 1 then
			tr.mode = "qty"
			tr.amount = Util.input(held.qty, 6)
		elseif tr.mode == "eur" then
			tr.amount = Util.input(math.floor(held.qty * o.ref * f * 100) / 100, 2)
		else
			tr.amount = Util.input(math.floor(held.qty * f * 1e4) / 1e4, 4)
		end
	end
	renderTrade()
end

local function setSide(side: string)
	local a = current()
	if side == "sell" and not App.S.positions[a.symbol] then
		App.toast("Tu ne possèdes pas encore " .. a.name .. " : achète-en d'abord pour pouvoir le vendre. Pour parier sur une baisse, utilise « À découvert ».", "err")
		return
	elseif side == "short" and a.type == "crypto" then
		App.toast("La vente à découvert n'est pas possible sur les cryptos dans le jeu.", "err")
		return
	end
	tr.side, tr.type, tr.limit, tr.amount = side, "market", "", ""
	renderTrade()
end

local function alertBox(a: any): any
	local list: { any } = {
		UI.text("<b>🔔 M'alerter si le prix passe</b> " .. UI.grey("(" .. unit(a) .. ")"), { TextSize = UI.S.small }),
		UI.cols({ 1, 1 }, 8, {
			UI.input(alertText, "", function(t)
				alertText = t
			end),
			UI.button("Créer l'alerte", function()
				App.act("addAlert", a.symbol, Util.parse(alertText) or 0)
			end, { Small = true, Full = true }),
		}),
	}
	for _, x in App.S.priceAlerts do
		if x.sym == a.symbol then
			table.insert(list, UI.row(6, {
				UI.inline("• " .. (x.dir == "above" and "au-dessus de " or "en dessous de ") .. Util.price(a, x.px), { TextSize = UI.S.small }),
				UI.button("supprimer", function()
					App.act("delAlert", x.id)
				end, { Style = "link", Small = true }),
			}))
		end
	end
	return UI.col(8, list)
end

function renderTrade()
	local a = current()
	if not parts or not a then
		return
	end
	local S = App.S
	local p, sp = S.positions[a.symbol], S.shorts[a.symbol]
	if (tr.side == "sell" and not p) or (tr.side == "short" and a.type == "crypto") then
		tr.side, tr.type = "buy", "market"
	elseif tr.side == "cover" and not sp then
		tr.side, tr.type = "short", "market"
	end
	local side = tr.side
	local function pick(s: string): () -> ()
		return function()
			setSide(s)
		end
	end
	local sides = {
		{ "Acheter", side == "buy", pick("buy"), "buy" },
		{ "Vendre", side == "sell", pick("sell"), "sell", not p },
		{ "📉 À découvert", side == "short", pick("short"), "shortOn", a.type == "crypto" },
	}
	if sp then
		table.insert(sides, { "Racheter", side == "cover", pick("cover"), "coverOn" })
	end
	local types = {}
	for _, t in TYPES[side] do
		table.insert(types, { t[2], tr.type == t[1], function()
			tr.type, tr.limit = t[1], ""
			renderTrade()
		end })
	end
	local list: { any } = {
		UI.segmented(sides), UI.segmented(types),
		UI.muted((HELP :: any)[side][tr.type]),
		side == "short" and App.term("Vente à découvert", "C'est quoi, la vente à découvert ?") or tr.type == "trail" and App.term("Stop suiveur", "C'est quoi, un stop suiveur ?"),
		tr.type == "market" and not Logic.isOpen(a) and UI.warnbox("🌙 Le marché est fermé. Ton ordre sera exécuté automatiquement à la réouverture, au premier prix disponible."),
	}
	if tr.type == "limit" or tr.type == "stop" then
		if tr.limit == "" then
			tr.limit = string.format("%.2f", a.price * (DEFAULT_LIMIT :: any)[tr.type][side])
		end
		local input = UI.input(tr.limit, "", function(t)
			tr.limit = t
			updateSummary()
		end)
		input.Name = "Limit"
		table.insert(list, UI.field((tr.type == "stop" and "Prix de déclenchement" or "Prix limite") .. " (" .. unit(a) .. ")", input))
	elseif tr.type == "trail" then
		table.insert(list, UI.field("Écart sous le plus haut (%)", UI.input(tr.trail, "", function(t)
			tr.trail = t
			updateSummary()
		end)))
	end
	local function mode(m: string): () -> ()
		return function()
			if tr.mode ~= m then
				tr.mode, tr.amount = m, ""
				renderTrade()
			end
		end
	end
	table.insert(list, UI.segmented({ { "Montant en €", tr.mode == "eur", mode("eur") }, { "Quantité", tr.mode == "qty", mode("qty") } }))
	local amount = UI.input(tr.amount, tr.mode == "eur" and "ex : 500" or "ex : 2", function(t)
		tr.amount = t
		updateSummary()
	end)
	amount.Name = "Amount"
	local quicks = {}
	for _, f in { 0.1, 0.25, 0.5, 1 } do
		table.insert(quicks, UI.button(f == 1 and "Max" or f * 100 .. " %", function()
			quick(f)
		end, { Style = "ghost", Small = true, Full = true }))
	end
	table.insert(list, UI.field(tr.mode == "eur" and QUESTION[side] or "Nombre de parts", amount, UI.cols({ 1, 1, 1, 1 }, 6, quicks)))
	parts.summary = UI.box({}, C.bg, { Gap = 6 })
	table.insert(list, parts.summary)
	local go = UI.button(VERB[side] .. " " .. Util.escape(a.name), submit, { Style = (side == "buy" or side == "cover") and "buy" or "sell", Full = true })
	go.Name = "Go"
	table.insert(list, go)
	table.insert(list, UI.muted("💵 Disponible : <b>" .. Util.eur(S.cash) .. "</b>" .. (p and " · Tu possèdes <b>" .. Util.qty(p.qty) .. "</b> part(s)" or "") .. (sp and " · Vendu à découvert : <b>" .. Util.qty(sp.qty) .. "</b> part(s)" or "")
		.. (side == "short" and "\n📉 Tu peux encore parier à la baisse pour <b>" .. Util.eur(Logic.shortRoom(S, App.M)) .. "</b>." or "")
		.. "\nLes parts fractionnées (ex : 0,5 action) sont autorisées, comme sur certaines applis."))
	table.insert(list, UI.line())
	table.insert(list, alertBox(a))
	UI.set(parts.trade, list)
	updateSummary()
end

---------- Bas de la fiche ----------
local function members(a: any): any
	local tag = INDEX_MEMBERS[a.symbol]
	if not tag then
		return nil
	end
	local list = {}
	for _, x in App.M.D.assets do
		if table.find(x.idx or {}, tag) then
			table.insert(list, x)
		end
	end
	table.sort(list, function(x, y)
		return Logic.dayChg(x) > Logic.dayChg(y)
	end)
	local chips = {}
	for i, x in list do
		chips[i] = Common.member(x)
	end
	return UI.card({
		UI.h2("🧩 Les " .. #list .. " actions " .. (a.symbol == "^IXIC" and "principales du NASDAQ (NASDAQ 100)" or "du " .. tag)),
		UI.muted("Un indice, c'est un panier d'entreprises. Tu peux acheter l'indice entier (c'est diversifié) ou choisir une seule de ces entreprises (c'est plus risqué). Clique sur une entreprise pour l'acheter."),
		UI.grid(math.max(1, math.min(980, App.width) // 235), 6, chips),
	})
end

local function loadNews(a: any)
	local n = App.ask("assetNews", a.symbol)
	if openSym ~= a.symbol or not parts then
		return
	end
	local list: { any } = { UI.h2("📰 Actualités " .. (a.type == "index" and "du " or "de ") .. Util.escape(a.name)) }
	if n and n.earnings then
		table.insert(list, UI.warnbox("📊 Prochains résultats : <b>" .. Util.date(Util.isoNoon(n.earnings), "wdmon") .. "</b>. " .. Content.eventHelp.resultats))
	end
	for _, x in n and n.list or {} do
		table.insert(list, Common.news(x))
	end
	if not n or #n.list == 0 then
		table.insert(list, UI.muted("Pas d'actualité récente trouvée."))
	end
	UI.set(parts.news, { UI.card(list, { Gap = 8 }) })
end

function Asset.open(sym: string)
	if not App.M or not App.M.BY[sym] then
		return
	end
	if closeModal then
		closeModal()
	end
	openSym, range = sym, "1J"
	tr.type, tr.mode, tr.amount, tr.limit, tr.trail = "market", "eur", "", "", "5"
	local a = App.M.BY[sym]
	alertText = string.format("%.2f", a.price * 1.05)
	closeModal = App.modal("AssetModal", 980, function(body)
		parts = {
			price = UI.text("", { TextSize = 30, FontFace = UI.heavy }), change = UI.text(""), ranges = UI.row(4, {}), chart = UI.col(0, {}), stats = UI.col(8, {}),
			trade = UI.col(10, {}), news = UI.col(0, {}),
		}
		local kind = if a.type == "index" then "Indice" elseif a.type == "crypto" then "Crypto-monnaie" else "Action " .. a.region
		local left = UI.col(10, {
			parts.ranges, parts.chart, parts.stats,
			UI.box({
				UI.text("<b>C'est quoi ?</b> " .. Util.escape(a.desc or Content.descriptions[sym] or ""), { TextSize = 16 }),
				a.type == "index" and UI.muted("Dans le jeu, 1 point d'indice = 1 " .. Util.symbol(a.currency) .. ". Dans la vraie vie, on achète un indice via un ETF."),
				a.type == "index" and App.term("ETF", "C'est quoi, un ETF ?"),
			}, C.card),
		})
		local right = UI.card({ parts.trade })
		UI.fill(body, {
			UI.col(2, {
				UI.muted(Util.escape(sym) .. " · " .. kind .. " · " .. a.currency),
				UI.text(Util.escape(a.name), { TextSize = UI.S.h1, FontFace = UI.heavy, Size = UDim2.new(1, -56, 0, 0) }),
				parts.price, parts.change,
			}),
			if App.wide() then UI.cols({ 3, 2 }, 18, { left, right }) else UI.col(14, { left, right }),
			members(a), parts.news,
		})
	end, function()
		openSym, closeModal, parts = nil, nil, nil
	end)
	renderInfo()
	renderTrade()
	task.spawn(function()
		App.loadHist(sym)
		if openSym == sym then
			renderInfo()
		end
	end)
	task.spawn(loadNews, a)
end

-- Appelé quand les prix ou la partie changent
local seen = ""
function Asset.update()
	local a = current()
	if not a or not parts then
		return
	end
	renderInfo()
	-- La case d'achat n'est redessinée que si la partie a changé : sinon on perdrait ce qu'on est en train d'écrire
	local S = App.S
	local p, sp = S.positions[a.symbol], S.shorts[a.symbol]
	local now = table.concat({ a.symbol, S.cash, p and p.qty or 0, sp and sp.qty or 0, #S.priceAlerts, tostring(S.settings.fees), tostring(Logic.isOpen(a)) }, "|")
	if now ~= seen then
		seen = now
		renderTrade()
	else
		updateSummary()
	end
end

return Asset

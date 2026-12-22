-- Tout ce qu'un joueur peut demander au serveur. Chaque demande est vérifiée avant d'être appliquée :
-- le client propose, le serveur décide (prix, argent, trophées).
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Content = require(Shared.Content)
local Logic = require(Shared.Logic)
local RetroLogic = require(Shared.RetroLogic)
local Util = require(Shared.Util)
local Leaderboard = require(script.Parent.Leaderboard)
local Market = require(script.Parent.Market)
local News = require(script.Parent.News)

-- session = { player, S, emit }
type Session = any
type Action = { rate: number, burst: number, run: (Session, ...any) -> any }

local Actions: { [string]: Action } = {}

local function add(name: string, rate: number, burst: number, run: (Session, ...any) -> any)
	Actions[name] = { rate = rate, burst = burst, run = run }
end

local function positive(x: any, max: number): boolean
	return Util.isFinite(x) and x > 0 and x <= max
end

local function asset(sym: any): any
	return if type(sym) == "string" and Market.data then Market.data.BY[sym] else nil
end

local function trophies(session: Session)
	Logic.checkTrophies(session.S, Market.data, Market.scenarioIds(), session.emit)
end

---------- Lecture ----------
add("history", 4, 10, function(_, sym)
	return if asset(sym) then Market.history(sym) else nil
end)
add("news", 0.5, 4, function(session)
	local mine, seen = {}, {}
	local function push(sym: string)
		if not seen[sym] and #mine < 40 then
			seen[sym] = true
			table.insert(mine, sym)
		end
	end
	for sym in session.S.positions do
		push(sym)
	end
	for _, sym in session.S.favs do
		push(sym)
	end
	local res = News.overview(session.player.UserId, mine)
	res.hasMine = #mine > 0
	return res
end)
add("assetNews", 2, 8, function(session, sym)
	return if asset(sym) then News.asset(session.player.UserId, sym) else nil
end)
add("scenarios", 1, 4, function()
	return Market.scenarioList()
end)
add("scenario", 1, 6, function(_, id)
	return if type(id) == "string" then Market.scenario(id) else nil
end)
add("leaderboard", 1, 4, function()
	local rows, ok = Leaderboard.top()
	return { rows = rows, ok = ok }
end)

---------- Ordres ----------
add("order", 3, 6, function(session, req)
	local S, M, emit = session.S, Market.data, session.emit
	local function fail(text: string)
		emit(text, "err")
		return false
	end
	if type(req) ~= "table" then
		return false
	end
	local a = asset(req.sym)
	local side, kind = req.side, req.type
	if not a or type(side) ~= "string" or type(kind) ~= "string" or not Logic.TYPES[side] or not Logic.TYPES[side][kind] or not positive(req.qty, 1e9) then
		return false
	end
	local limit: number? = nil
	if kind == "limit" or kind == "stop" then
		if not positive(req.limit, 1e9) then
			return fail("Indique un prix valide.")
		end
		limit = req.limit
	end
	if kind == "trail" and not (Util.isFinite(req.trail) and req.trail > 0 and req.trail < 0.9) then
		return fail("Indique un écart valide (par exemple 5 %).")
	end

	local qty = req.qty
	local gross = qty * Logic.toEUR(M, limit or a.price, a.currency)
	local fee = Logic.feeFor(S, gross)
	if side == "buy" and gross + fee > S.cash + 1e-6 then
		return fail("❌ Pas assez d'argent disponible : il te faut " .. Util.eur(gross + fee) .. " et tu as " .. Util.eur(S.cash) .. ".")
	elseif side == "sell" or side == "cover" then
		local held = if side == "sell" then S.positions[a.symbol] else S.shorts[a.symbol]
		if not held or qty > held.qty + 1e-6 then
			return fail("❌ Tu n'as que " .. Util.qty(held and held.qty or 0) .. " part(s) à " .. (side == "sell" and "vendre." or "racheter."))
		end
		qty = math.min(qty, held.qty)
	elseif side == "short" then
		if a.type == "crypto" then
			return fail("❌ La vente à découvert n'est pas possible sur les cryptos dans le jeu.")
		elseif gross > Logic.shortRoom(S, M) + 1e-6 then
			return fail("❌ Tu ne peux parier à la baisse que pour " .. Util.eur(Logic.shortRoom(S, M)) .. " de plus (pas plus que la valeur de ton portefeuille au total).")
		end
	end

	if kind == "market" and Logic.isOpen(a) then
		local err = Logic.execute(S, M, a.symbol, side, qty)
		if err then
			return fail("❌ " .. err)
		end
		emit("✅ " .. Logic.SIDE[side] .. " de " .. Util.qty(qty) .. " " .. a.name .. " à " .. Util.price(a), "ok")
	else
		if #S.orders >= Config.MAX_ORDERS then
			return fail("❌ Tu as déjà " .. Config.MAX_ORDERS .. " ordres en attente : annules-en d'abord.")
		end
		local o: any = { id = Logic.newId(S), sym = a.symbol, side = side, type = kind, qty = qty, limit = limit, created = os.time() }
		if kind == "trail" then
			o.trail, o.peak = req.trail, a.price
			S.everTrail = true
		end
		S.everLimit = S.everLimit or kind == "limit"
		S.everStop = S.everStop or kind == "stop" or kind == "trail"
		table.insert(S.orders, o)
		emit("📝 Ordre enregistré. Il s'exécutera automatiquement " .. (kind == "market" and "à l'ouverture du marché" or "quand le prix sera atteint") .. ". Retrouve-le dans l'onglet Ordres.", "ok")
		Logic.processOrders(S, M, emit)
	end
	Logic.snapshot(S, M)
	trophies(session)
	return true
end)

local function removeById(list: { any }, id: any): boolean
	for i, x in list do
		if x.id == id then
			table.remove(list, i)
			return true
		end
	end
	return false
end

add("cancelOrder", 5, 10, function(session, id)
	if removeById(session.S.orders, id) then
		session.emit("Ordre annulé.")
	end
	return true
end)

---------- Favoris et alertes ----------
add("fav", 5, 15, function(session, sym)
	if not asset(sym) then
		return false
	end
	local favs = session.S.favs
	local i = table.find(favs, sym)
	if i then
		table.remove(favs, i)
	else
		table.insert(favs, sym)
	end
	return true
end)
add("addAlert", 2, 6, function(session, sym, px)
	local a, S = asset(sym), session.S
	if not a then
		return false
	elseif not positive(px, 1e9) then
		session.emit("Indique un prix valide.", "err")
		return false
	elseif math.abs(px - a.price) / a.price < 0.001 then
		session.emit("Choisis un prix différent du prix actuel.", "err")
		return false
	elseif #S.priceAlerts >= Config.MAX_PRICE_ALERTS then
		session.emit("Tu as déjà beaucoup d'alertes : supprimes-en d'abord.", "err")
		return false
	end
	local above = px > a.price
	table.insert(S.priceAlerts, { id = Logic.newId(S), sym = sym, dir = above and "above" or "below", px = px })
	session.emit("🔔 Alerte créée : tu seras prévenu si " .. a.name .. " passe " .. (above and "au-dessus" or "en dessous") .. " de " .. Util.price(a, px) .. ".", "ok")
	return true
end)
add("delAlert", 5, 10, function(session, id)
	return removeById(session.S.priceAlerts, id)
end)
add("alertCfg", 4, 10, function(session, field, value)
	local cfg = session.S.alertCfg
	if (field == "on" or field == "favs") and type(value) == "boolean" then
		cfg[field] = value
	elseif field == "pct" and (value == 3 or value == 5 or value == 10) then
		cfg.pct = value
	else
		return false
	end
	if Market.data then
		Logic.checkAlerts(session.S, Market.data, session.emit)
	end
	return true
end)
add("alertsSeen", 2, 5, function(session)
	session.S.alertUnread = 0
	return true
end)

---------- Apprendre ----------
add("lesson", 3, 6, function(session, id)
	local S = session.S
	for _, l in Content.lessons do
		if l.id == id and not table.find(S.lessons, id) then
			table.insert(S.lessons, id)
			trophies(session)
		end
	end
	return true
end)
-- Le serveur recorrige lui-même le quiz
add("quiz", 0.5, 2, function(session, answers)
	if type(answers) ~= "table" then
		return false
	end
	local score = 0
	for i, q in Content.quiz do
		if answers[i] == q.c then
			score += 1
		end
	end
	session.S.quizBest = math.max(session.S.quizBest, score)
	trophies(session)
	return true
end)
add("qday", 1, 3, function(session, pick)
	if type(pick) ~= "number" or not Content.quiz[1].a[pick] then
		return false
	end
	local answered = Logic.answerQday(session.S, pick)
	trophies(session)
	return answered
end)
add("newsRead", 1, 3, function(session)
	session.S.newsRead += 1
	trophies(session)
	return true
end)

---------- Réglages ----------
add("welcome", 1, 3, function(session)
	session.S.welcomeClosed = true
	return true
end)
add("fees", 3, 6, function(session, on)
	if type(on) == "boolean" then
		session.S.settings.fees = on
	end
	return true
end)
add("reset", 0.2, 2, function(session, amount)
	if not table.find(Config.START_CHOICES, amount) then
		return false
	end
	local old, new = session.S, Logic.newState(amount)
	for _, k in { "lessons", "quizBest", "favs", "settings", "alertCfg", "retroBest", "retroGame", "qday", "qstreak", "newsRead" } do
		new[k] = old[k]
	end
	new.welcomeClosed = true
	new.divFrom = os.time()
	session.S = new
	if Market.data then
		Logic.setRefs(new, Market.data)
		Logic.snapshot(new, Market.data)
	end
	trophies(session)
	session.emit("Nouvelle partie lancée !", "ok")
	return true
end)

---------- Remonter le temps ----------
local function retro(session: Session): (any, any)
	local g = session.S.retroGame
	return g, g and Market.scenario(g.id)
end

add("retroStart", 1, 4, function(session, id)
	if type(id) ~= "string" or not Market.scenario(id) then
		return nil
	end
	session.S.retroGame = RetroLogic.newGame(id)
	return session.S.retroGame
end)
-- Avance jusqu'au jour affiché par le client (le temps ne recule jamais)
add("retroAdvance", 4, 12, function(session, day)
	local g, R = retro(session)
	if not R or not Util.isFinite(day) then
		return false
	end
	while g.day < math.min(day, #R.days) and not g.done do
		RetroLogic.step(g, R)
	end
	if g.done and not g.counted then
		g.counted = true
		local perf = RetroLogic.value(g, R) / g.start - 1
		local best = session.S.retroBest[g.id]
		if not best or perf > best.perf then
			session.S.retroBest[g.id] = { perf = perf, ref = RetroLogic.refPerf(R, #R.days), at = os.time() }
		end
		trophies(session)
	end
	return true
end)
add("retroTrade", 8, 20, function(session, day, sym, side, amt)
	local g, R = retro(session)
	if not R or not Util.isFinite(day) or type(sym) ~= "string" or (side ~= "buy" and side ~= "sell") or not table.find(Config.RETRO_AMOUNTS, amt) then
		return nil
	end
	while g.day < math.min(day, #R.days - 1) do
		RetroLogic.step(g, R)
	end
	g.amt = amt
	RetroLogic.trade(g, R, sym, side, amt)
	return true
end)
add("retroQuit", 1, 4, function(session)
	session.S.retroGame = false
	return true
end)

return Actions

-- Règles du jeu (mêmes calculs que site/app.js). Le serveur les applique, le client s'en sert seulement pour afficher.
--   S : la partie du joueur      M : les prix du marché { D = contenu de prices.json, BY = symbole -> actif }
local Config = require(script.Parent.Config)
local Content = require(script.Parent.Content)
local Trophies = require(script.Parent.Trophies)
local Util = require(script.Parent.Util)

export type State = { [string]: any }
export type Market = { D: any, BY: { [string]: any } }
export type Emit = (text: string, kind: string?) -> ()

local DAY = 86400
local EPS = 1e-6

local Logic = {}

Logic.SIDE = { buy = "Achat", sell = "Vente", short = "Vente à découvert", cover = "Rachat", div = "Dividende" }
Logic.ORDER_LABEL = { market = "Ordre au marché (en attente)", limit = "Ordre limite", stop = "Stop-loss", trail = "Stop suiveur" }
-- Types d'ordres possibles pour chaque sens
Logic.TYPES = {
	buy = { market = true, limit = true },
	sell = { market = true, limit = true, stop = true, trail = true },
	short = { market = true, limit = true },
	cover = { market = true, limit = true, stop = true },
}
local REFS = { "^FCHI", "^GSPC" }

function Logic.newState(cash: number): State
	return {
		v = 1, start = cash, cash = cash, created = os.time(), nextId = 1,
		positions = {}, shorts = {}, orders = {}, history = {}, histBase = {}, snaps = {}, refs = {},
		realized = 0, fees = 0, divPaid = {}, divTotal = 0,
		lessons = {}, quizBest = 0, trophies = {}, favs = {}, settings = { fees = true }, welcomeClosed = false, newsRead = 0,
		qday = false, qstreak = 0,
		alertCfg = { on = true, pct = 5, favs = false }, alertLog = {}, alertSeen = {}, alertUnread = 0, priceAlerts = {},
		retroBest = {}, retroGame = false,
	}
end

-- Ajoute aux anciennes sauvegardes les champs apparus depuis
function Logic.fill(saved: State): State
	for k, v in Logic.newState(saved.start or Config.START_CASH) do
		if saved[k] == nil then
			saved[k] = v
		end
	end
	return saved
end

function Logic.newId(S: State): string
	local id = "o" .. S.nextId
	S.nextId += 1
	return id
end

---------- Prix ----------
function Logic.toEUR(M: Market, v: number, cur: string): number
	return v / (M.D.fx[cur] or 1)
end

function Logic.priceEUR(M: Market, a: any): number
	return Logic.toEUR(M, a.price, a.currency)
end

function Logic.dayChg(a: any): number
	return if a.prevClose and a.prevClose ~= 0 then (a.price - a.prevClose) / a.prevClose else 0
end

function Logic.isOpen(a: any): boolean
	if a.type == "crypto" then
		return true
	elseif not a.open then
		return false
	end
	local now = os.time()
	return now >= a.open.start and now <= a.open["end"]
end

function Logic.nextOpen(a: any): number?
	if not a.open then
		return nil
	end
	local s = a.open.start
	while s < os.time() do
		s += DAY
	end
	for _ = 1, 7 do
		local wday = (os.date("!*t", s) :: any).wday
		if wday ~= 1 and wday ~= 7 then
			break
		end
		s += DAY
	end
	return s
end

function Logic.divInfo(a: any): any
	local sum, last = 0, nil
	for _, d in a.divs or {} do
		if os.time() - d[1] < 365 * DAY then
			sum += d[2]
		end
		last = d
	end
	return { sum = sum, yield = a.price > 0 and sum / a.price or 0, last = last }
end

---------- Portefeuille ----------
function Logic.holdingsValue(S: State, M: Market): number
	local v = 0
	for sym, p in S.positions do
		local a = M.BY[sym]
		v += if a then p.qty * Logic.priceEUR(M, a) else p.cost
	end
	return v
end

-- Ventes à découvert : il faudra racheter les actions empruntées, c'est donc une dette
function Logic.shortsValue(S: State, M: Market): number
	local v = 0
	for sym, p in S.shorts do
		local a = M.BY[sym]
		v += if a then p.qty * Logic.priceEUR(M, a) else p.proceeds
	end
	return v
end

function Logic.totalValue(S: State, M: Market): number
	return S.cash + Logic.holdingsValue(S, M) - Logic.shortsValue(S, M)
end

function Logic.shortRoom(S: State, M: Market): number
	return math.max(0, Logic.totalValue(S, M) - Logic.shortsValue(S, M))
end

function Logic.feeFor(S: State, gross: number): number
	return if S.settings.fees then math.max(1, gross * 0.001) else 0
end

local function signed(h: any): number
	if h.side == "buy" or h.side == "cover" then
		return h.qty
	elseif h.side == "sell" or h.side == "short" then
		return -h.qty
	end
	return 0
end

local function addHistory(S: State, entry: any)
	table.insert(S.history, 1, entry)
	while #S.history > Config.MAX_HISTORY do
		-- On garde le total des vieilles opérations : le calcul des dividendes reste juste
		local old = table.remove(S.history) :: any
		S.histBase[old.sym] = (S.histBase[old.sym] or 0) + signed(old)
	end
end

-- Exécute une transaction au prix actuel. Renvoie un message d'erreur, ou nil si tout va bien.
function Logic.execute(S: State, M: Market, sym: string, side: string, rawQty: number, reason: string?): string?
	local a = M.BY[sym]
	if not a then
		return "Prix indisponible."
	end
	local qty = math.floor(rawQty * 1e6 + 0.5) / 1e6
	if not (qty > 0) then
		return "Quantité invalide."
	end
	local px = Logic.priceEUR(M, a)
	local gross = qty * px
	local fee = Logic.feeFor(S, gross)
	local pnl: number? = nil

	if side == "short" then
		if a.type == "crypto" then
			return "La vente à découvert n'est pas possible sur les cryptos dans le jeu."
		end
		local room = Logic.shortRoom(S, M)
		if gross > room + EPS then
			return "Limite atteinte : tu peux encore parier à la baisse pour " .. Util.eur(room) .. " (au total, pas plus que la valeur de ton portefeuille)."
		end
		local sp = S.shorts[sym] or { qty = 0, proceeds = 0, since = os.time() }
		sp.qty += qty
		sp.proceeds += gross - fee
		S.shorts[sym] = sp
		S.cash += gross - fee
	elseif side == "cover" then
		local sp = S.shorts[sym]
		if not sp or sp.qty < qty - EPS then
			return "Tu n'as pas autant d'actions à racheter."
		end
		local per = sp.proceeds / sp.qty
		pnl = per * qty - gross - fee
		S.cash -= gross + fee
		S.realized += pnl :: number
		sp.qty -= qty
		sp.proceeds -= per * qty
		if sp.qty < EPS then
			S.shorts[sym] = nil
		end
	elseif side == "buy" then
		if gross + fee > S.cash + EPS then
			return "Pas assez d'argent disponible (il te faut " .. Util.eur(gross + fee) .. ")."
		end
		S.cash = math.max(0, S.cash - gross - fee)
		local p = S.positions[sym] or { qty = 0, cost = 0, since = os.time() }
		p.qty += qty
		p.cost += gross + fee
		S.positions[sym] = p
	elseif side == "sell" then
		local p = S.positions[sym]
		if not p or p.qty < qty - EPS then
			return "Tu ne possèdes pas assez de cet actif."
		end
		local pru = p.cost / p.qty
		pnl = gross - fee - pru * qty
		S.cash += gross - fee
		S.realized += pnl :: number
		p.qty -= qty
		p.cost -= pru * qty
		if p.qty < EPS then
			S.positions[sym] = nil
		end
	else
		return "Opération inconnue."
	end
	S.fees += fee
	addHistory(S, { t = os.time(), sym = sym, side = side, qty = qty, px = px, native = a.price, fee = fee, pnl = pnl, reason = reason or "Ordre au marché" })
	return nil
end

-- Un stop suiveur se déclenche sous le plus haut atteint depuis la pose de l'ordre
function Logic.trailTrigger(o: any): number
	return o.peak * (1 - o.trail)
end

function Logic.processOrders(S: State, M: Market, emit: Emit)
	local keep = {}
	for _, o in S.orders do
		local a = M.BY[o.sym]
		local go = false
		if a and Logic.isOpen(a) then
			local wantsLow = o.side == "buy" or o.side == "cover"
			if o.type == "market" then
				go = a.time > o.created or a.type == "crypto"
			elseif o.type == "limit" then
				go = if wantsLow then a.price <= o.limit else a.price >= o.limit
			elseif o.type == "stop" then
				go = if o.side == "cover" then a.price >= o.limit else a.price <= o.limit
			elseif o.type == "trail" then
				o.peak = math.max(o.peak or a.price, a.price)
				go = a.price <= Logic.trailTrigger(o)
			end
		end
		if not go then
			table.insert(keep, o)
			continue
		end
		local label = Logic.ORDER_LABEL[o.type]
		local held = if o.side == "sell" then S.positions[o.sym] elseif o.side == "cover" then S.shorts[o.sym] else nil
		local qty = if held then math.min(o.qty, held.qty) else o.qty
		local err = Logic.execute(S, M, o.sym, o.side, qty, label)
		if err then
			emit("❌ " .. label .. " sur " .. a.name .. " annulé : " .. err, "err")
		else
			emit("✅ " .. label .. " exécuté : " .. Logic.SIDE[o.side]:lower() .. " de " .. Util.qty(qty) .. " " .. a.name .. " à " .. Util.price(a), "ok")
		end
	end
	S.orders = keep

	-- Appel de marge : le courtier rachète d'office si le prix a monté de 50 %
	for _, sym in Util.sortedKeys(S.shorts) do
		local sp, a = S.shorts[sym], M.BY[sym]
		if a and Logic.isOpen(a) and sp.qty * Logic.priceEUR(M, a) >= sp.proceeds * 1.5 then
			if not Logic.execute(S, M, sym, "cover", sp.qty, "Appel de marge (rachat forcé)") then
				emit("⚠️ Appel de marge : " .. a.name .. " a trop monté, ta vente à découvert a été rachetée d'office pour limiter la casse.", "err")
			end
		end
	end
end

---------- Dividendes ----------
-- Quantité détenue (positive) ou vendue à découvert (négative) à un instant donné
local function qtyAt(S: State, sym: string, t: number): number
	local q = S.histBase[sym] or 0
	for _, h in S.history do
		if h.sym == sym and h.t < t then
			q += signed(h)
		end
	end
	return if math.abs(q) < EPS then 0 else q
end

function Logic.payDividends(S: State, M: Market, emit: Emit)
	local now = os.time()
	if not S.divFrom then
		S.divFrom = math.max(S.created, now - 7 * DAY)
	end
	local traded = {}
	for sym in S.histBase do
		traded[sym] = true
	end
	for _, h in S.history do
		traded[h.sym] = true
	end
	for sym in traded do
		local a = M.BY[sym]
		for _, d in a and a.divs or {} do
			local t, amount = d[1], d[2]
			local key = sym .. ":" .. t
			if t > now or t < S.divFrom or S.divPaid[key] then
				continue
			end
			local q = qtyAt(S, sym, t - DAY / 2) -- il fallait avoir l'action avant le jour du détachement
			if q == 0 then
				continue
			end
			local per = Logic.toEUR(M, amount, a.currency)
			local total = q * per
			S.cash += total
			S.divTotal += total
			S.divPaid[key] = t
			local day = Util.date(t, "dmon")
			addHistory(S, {
				t = now, sym = sym, side = "div", qty = math.abs(q), px = per, native = amount, fee = 0, pnl = total,
				reason = if q > 0
					then "Dividende de " .. Util.num(amount, amount < 1 and 3 or 2) .. " " .. Util.symbol(a.currency) .. " par action (détaché le " .. day .. ")"
					else "Dividende payé au prêteur des actions (vente à découvert, détaché le " .. day .. ")",
			})
			if q > 0 then
				emit("💶 Dividende reçu : " .. a.name .. " t'a versé " .. Util.eur(total) .. " !", "ok")
			else
				emit("💸 Tu as payé " .. Util.eur(-total) .. " de dividende sur ta vente à découvert de " .. a.name .. ".", "err")
			end
		end
	end
	for k, t in S.divPaid do
		if now - t > 400 * DAY then
			S.divPaid[k] = nil
		end
	end
end

---------- Alertes ----------
local function notify(S: State, emit: Emit, text: string, sym: string)
	table.insert(S.alertLog, 1, { t = os.time(), sym = sym, text = text })
	while #S.alertLog > 40 do
		table.remove(S.alertLog)
	end
	S.alertUnread += 1
	emit("🔔 " .. text, "gold")
end

function Logic.checkAlerts(S: State, M: Market, emit: Emit)
	local now = os.time()
	if S.alertCfg.on then
		local watch = {}
		for sym in S.positions do
			watch[sym] = "que tu possèdes"
		end
		for sym in S.shorts do
			watch[sym] = watch[sym] or "que tu as vendue à découvert"
		end
		if S.alertCfg.favs then
			for _, sym in S.favs do
				watch[sym] = watch[sym] or "de tes favoris"
			end
		end
		for _, sym in Util.sortedKeys(watch) do
			local a = M.BY[sym]
			local ch = if a then Logic.dayChg(a) else 0
			if math.abs(ch) * 100 < S.alertCfg.pct then
				continue
			end
			local key = sym .. ":" .. os.date("!%Y-%m-%d", a.time) .. (ch > 0 and ":u" or ":d")
			if not S.alertSeen[key] then
				S.alertSeen[key] = now
				notify(S, emit, a.name .. " (" .. watch[sym] .. ") " .. (ch > 0 and "📈 monte" or "📉 baisse") .. " de " .. Util.pct(math.abs(ch)):sub(2) .. " aujourd'hui (" .. Util.price(a) .. ").", sym)
			end
		end
	end
	local keep = {}
	for _, pa in S.priceAlerts do
		local a = M.BY[pa.sym]
		local above = pa.dir == "above"
		if a and (if above then a.price >= pa.px else a.price <= pa.px) then
			notify(S, emit, a.name .. " est passé " .. (above and "au-dessus" or "en dessous") .. " de " .. Util.price(a, pa.px) .. " : il est à " .. Util.price(a) .. ".", pa.sym)
		else
			table.insert(keep, pa)
		end
	end
	S.priceAlerts = keep
	for k, t in S.alertSeen do
		if now - t > 5 * DAY then
			S.alertSeen[k] = nil
		end
	end
end

---------- Suivi du portefeuille ----------
function Logic.setRefs(S: State, M: Market)
	for _, r in REFS do
		if not S.refs[r] and M.BY[r] then
			S.refs[r] = M.BY[r].price
		end
	end
end

function Logic.snapshot(S: State, M: Market)
	local v = math.floor(Logic.totalValue(S, M) * 100 + 0.5) / 100
	local now = os.time()
	local last = S.snaps[#S.snaps]
	if not last then
		table.insert(S.snaps, { S.created, S.start })
	end
	if not last or now - last[1] > 600 or math.abs(last[2] - v) > 0.01 then
		table.insert(S.snaps, { now, v })
	end
	if #S.snaps > Config.MAX_SNAPS then
		-- On allège la partie ancienne (un point sur deux) au lieu de l'effacer
		local lighter = {}
		for i, p in S.snaps do
			if i == 1 or i > Config.MAX_SNAPS / 2 or i % 2 == 0 then
				table.insert(lighter, p)
			end
		end
		S.snaps = lighter
	end
end

---------- Question du jour ----------
function Logic.qdayIndex(day: string): number
	local y, m, d = day:match("(%d+)-(%d+)-(%d+)")
	return ((tonumber(y) :: number) * 400 + ((tonumber(m) :: number) - 1) * 31 + (tonumber(d) :: number)) % #Content.quiz + 1
end

function Logic.answerQday(S: State, pick: number): boolean
	local now = os.time()
	local today = Util.parisDay(now)
	if S.qday and S.qday.date == today then
		return false
	end
	local ok = pick == Content.quiz[Logic.qdayIndex(today)].c
	local kept = S.qday and S.qday.ok and S.qday.date == Util.parisDay(now - DAY)
	S.qstreak = if not ok then 0 elseif kept then S.qstreak + 1 else 1
	S.qday = { date = today, pick = pick, ok = ok }
	return true
end

---------- Trophées ----------
function Logic.checkTrophies(S: State, M: Market?, scenarioIds: { string }, emit: Emit)
	local function got(id: string, condition: any)
		if condition and not S.trophies[id] then
			S.trophies[id] = os.time()
			local t = Trophies.BY[id]
			emit("🏆 Trophée débloqué : " .. t.ic .. " " .. t.t, "trophy")
		end
	end
	local trades = 0
	for _, h in S.history do
		local win = (h.pnl or 0) > 0
		if h.side ~= "div" then
			trades += 1
		end
		got("first_buy", h.side == "buy")
		got("first_sell", h.side == "sell")
		got("profit_sale", h.side == "sell" and win)
		got("short", h.side == "short")
		got("short_win", h.side == "cover" and win)
		got("dividend", h.side == "div" and win)
		local a = M and M.BY[h.sym]
		if a and h.side == "buy" then
			got("index", a.type == "index")
			got("crypto", a.type == "crypto")
		end
	end
	got("active", trades >= 10)
	got("diversified", Util.count(S.positions) >= 5)
	got("limit", S.everLimit)
	got("stop", S.everStop)
	got("trail", S.everTrail)

	local done, beaten = 0, false
	for _, r in S.retroBest do
		done += 1
		beaten = beaten or r.perf > r.ref
	end
	got("retro", done > 0)
	got("retro_beat", beaten)
	local all = #scenarioIds > 0
	for _, id in scenarioIds do
		all = all and S.retroBest[id] ~= nil
	end
	got("retro_all", all)

	if M then
		local france, usa, other = false, false, false
		for sym, p in S.positions do
			local region = M.BY[sym] and M.BY[sym].region
			if region == "France" then
				france = true
			elseif region == "USA" then
				usa = true
			elseif region then
				other = true
			end
			got("patient", os.time() - p.since > 7 * DAY)
		end
		got("world", france and usa and other)
		local perf = Logic.totalValue(S, M) / S.start - 1
		got("plus5", perf >= 0.05)
		got("plus10", perf >= 0.10)
		got("plus25", perf >= 0.25)
		if #S.history > 0 and os.time() - S.created > 3 * DAY then
			local beat = true
			for _, r in REFS do
				beat = beat and S.refs[r] ~= nil and M.BY[r] ~= nil and perf > M.BY[r].price / S.refs[r] - 1
			end
			got("beat", beat)
		end
	end
	got("student", #S.lessons >= 5)
	got("graduate", #S.lessons >= #Content.lessons)
	got("streak3", S.qstreak >= 3)
	got("quiz80", S.quizBest >= math.ceil(#Content.quiz * 0.8))
	got("quiz100", S.quizBest >= #Content.quiz)
	got("news5", S.newsRead >= 5)
end

-- Tout ce qui se passe quand de nouveaux prix arrivent
function Logic.tick(S: State, M: Market, scenarioIds: { string }, emit: Emit)
	Logic.setRefs(S, M)
	Logic.processOrders(S, M, emit)
	Logic.payDividends(S, M, emit)
	Logic.checkAlerts(S, M, emit)
	Logic.snapshot(S, M)
	Logic.checkTrophies(S, M, scenarioIds, emit)
end

return Logic

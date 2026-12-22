-- Mode « Remonter le temps » : calculs partagés. Le client rejoue la partie à l'écran, le serveur refait
-- les mêmes calculs de son côté : c'est sa version qui compte pour les records et les trophées.
local Config = require(script.Parent.Config)
local Util = require(script.Parent.Util)

local Retro = {}

-- Prépare un scénario reçu du site. Les jours vont de 1 à #days.
function Retro.prepare(R: any): any
	R.by = {}
	for _, a in R.assets do
		R.by[a.s] = a
	end
	for _, e in R.evs do
		e.day = #R.days + 1
		for i, t in R.days do
			if e.t <= t then
				e.day = i
				break
			end
		end
	end
	return R
end

function Retro.newGame(id: string): any
	local s = Config.RETRO_START
	return { id = id, day = 1, cash = s, start = s, pos = {}, vals = { s }, ev = 0, amt = "1000", trades = 0, done = false }
end

function Retro.price(R: any, a: any, day: number): number
	local fx = if a.cur == "USD" and R.fx then R.fx[day] else 1
	return a.c[day] / fx
end

function Retro.value(g: any, R: any): number
	local v = g.cash
	for sym, p in g.pos do
		local a = R.by[sym]
		if a then
			v += p.qty * Retro.price(R, a, g.day)
		end
	end
	return v
end

local function round2(v: number): number
	return math.floor(v * 100 + 0.5) / 100
end

-- Avance d'un jour. Renvoie true si une grande nouvelle tombe ce jour-là.
function Retro.step(g: any, R: any): boolean
	if g.done or g.day >= #R.days then
		return false
	end
	g.day += 1
	g.vals[g.day] = round2(Retro.value(g, R))
	local before = g.ev
	for i = g.ev + 1, #R.evs do
		if R.evs[i].day <= g.day then
			g.ev = i
		end
	end
	g.done = g.day >= #R.days
	return g.ev > before
end

function Retro.refPerf(R: any, day: number): number
	local ref = R.by[R.ref]
	return if ref then ref.c[day] / ref.c[1] - 1 else 0
end

-- Achète ou vend au cours de clôture du jour. Renvoie un message d'erreur, ou nil.
function Retro.trade(g: any, R: any, sym: string, side: string, amt: string): string?
	local a = R.by[sym]
	if g.done or not a then
		return "Ce scénario est terminé."
	end
	local px = Retro.price(R, a, g.day)
	local want = if amt == "max" then math.huge else tonumber(amt) or 0
	local p = g.pos[sym]
	if side == "buy" then
		local spend = math.min(want, g.cash)
		if spend < 1 then
			return "Plus assez d'argent disponible : vends quelque chose d'abord."
		end
		p = p or { qty = 0, cost = 0 }
		p.qty += spend / px
		p.cost += spend
		g.pos[sym] = p
		g.cash -= spend
	else
		if not p then
			return "Tu n'as pas de " .. a.name .. " à vendre."
		end
		local q = math.min(p.qty, want / px)
		p.cost -= p.cost / p.qty * q
		p.qty -= q
		g.cash += q * px
		if p.qty < 1e-6 then
			g.pos[sym] = nil
		end
	end
	g.trades += 1
	g.vals[g.day] = round2(Retro.value(g, R))
	return nil
end

function Retro.native(a: any, v: number): string
	return if a.type == "index" then Util.num(v, 0) .. " pts" else Util.money(v, a.cur)
end

return Retro

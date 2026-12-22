-- Actualités du site, filtrées pour Roblox (sans liens : ils sont interdits dans les jeux).
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared").Config)
local Market = require(script.Parent.Market)
local Moderation = require(script.Parent.Moderation)

local News = {}

local PARALLEL = 10

local function clean(list: { any }, userId: number): { any }
	local out: { any } = table.create(#list, false)
	local running, nextIndex = 0, 1
	local function worker()
		while nextIndex <= #list do
			local i = nextIndex
			nextIndex += 1
			local x = list[i].x
			local title = Moderation.filter(x.t, userId)
			local source = title and Moderation.filter(Moderation.source(x.s or ""), userId)
			if title then
				out[i] = { t = title, s = source or "", d = x.d, tags = x.tags or {}, sym = list[i].sym }
			end
		end
		running -= 1
	end
	for _ = 1, PARALLEL do
		running += 1
		task.spawn(worker)
	end
	while running > 0 do
		task.wait()
	end
	local kept = {}
	for _, x in out do
		if x then
			table.insert(kept, x)
		end
	end
	return kept
end

local function pick(list: { any }?, sym: string?, max: number, into: { any })
	local n = 0
	for _, x in list or {} do
		if n >= max then
			break
		end
		if type(x.t) == "string" and Moderation.allowed(x.t) then
			n += 1
			table.insert(into, { x = x, sym = sym })
		end
	end
end

local function latest(list: { any }, max: number): { any }
	table.sort(list, function(a, b)
		return a.x.d > b.x.d
	end)
	return table.move(list, 1, math.min(max, #list), 1, {})
end

-- Toutes les infos de l'onglet Actus
function News.overview(userId: number, mine: { string }): any
	local n = Market.fetch("news.json", Config.NEWS_REFRESH)
	if not n or not Market.data then
		return { err = true, market = {}, companies = {}, mine = {}, earnings = {} }
	end
	local market, companies, own = {}, {}, {}
	pick(n.market, nil, 15, market)
	for sym, list in n.bySym do
		local a = Market.data.BY[sym]
		if a and a.type == "stock" then
			pick(list, sym, 2, companies)
		end
	end
	for _, sym in mine do
		pick(n.bySym[sym], sym, 6, own)
	end
	return {
		updated = n.updated,
		earnings = n.earnings or {},
		market = clean(market, userId),
		companies = clean(latest(companies, 25), userId),
		mine = clean(latest(own, 12), userId),
	}
end

-- Infos d'un seul actif, pour sa fiche
function News.asset(userId: number, sym: string): any
	local n = Market.fetch("news.json", Config.NEWS_REFRESH)
	if not n then
		return { err = true, list = {} }
	end
	local list = {}
	pick(n.bySym[sym], nil, 6, list)
	return { list = clean(list, userId), earnings = n.earnings and n.earnings[sym] }
end

return News

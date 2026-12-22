-- Lit les fichiers publiés par le site BourseLab : prix, historiques et scénarios « Remonter le temps ».
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local RetroLogic = require(Shared.RetroLogic)
local Util = require(Shared.Util)
local Moderation = require(script.Parent.Moderation)

local Market = { data = nil :: any, error = nil :: string?, scenarios = nil :: any }

local cache: { [string]: { at: number, value: any } } = {}
local loading: { [string]: boolean } = {}

-- Télécharge un fichier JSON. Le résultat est partagé entre tous les joueurs pendant maxAge secondes.
-- Si le site ne répond pas, on garde la dernière version connue.
function Market.fetch(path: string, maxAge: number): (any, string?)
	while loading[path] do
		task.wait(0.1)
	end
	local hit = cache[path]
	if hit and os.clock() - hit.at < maxAge then
		return hit.value, nil
	end
	loading[path] = true
	local ok, res = pcall(function()
		return HttpService:JSONDecode(HttpService:GetAsync(Config.SITE .. path .. "?t=" .. os.time() // 30, true))
	end)
	loading[path] = nil
	if ok then
		cache[path] = { at = os.clock(), value = res }
		return res, nil
	end
	local message = tostring(res)
	warn("[BourseLab] " .. path .. " : " .. message)
	if message:lower():find("http requests are not enabled", 1, true) then
		message = "active « Allow HTTP Requests » dans Roblox Studio"
	end
	return hit and hit.value, message
end

-- Relit les prix. Renvoie true s'ils ont changé.
function Market.refresh(): boolean
	local D, err = Market.fetch("prices.json", Config.PRICE_REFRESH - 5)
	Market.error = err
	if not D or type(D.assets) ~= "table" or (Market.data and Market.data.D.updated == D.updated) then
		return false
	end
	local BY = {}
	for _, a in D.assets do
		BY[a.symbol] = a
	end
	Market.data = { D = D, BY = BY }
	return true
end

function Market.history(sym: string): any
	local a = Market.data and Market.data.BY[sym]
	if not a then
		return nil
	end
	local h = Market.fetch("history/" .. a.file .. ".json", Config.HISTORY_REFRESH)
	return h and { intraday = h.intraday or {}, daily = h.daily or {} }
end

function Market.scenarioList(): { any }
	if not Market.scenarios then
		local list = Market.fetch("scenarios/index.json", 60)
		if list then
			for _, x in list do
				Moderation.scenarioInfo(x)
			end
			Market.scenarios = list
		end
	end
	return Market.scenarios or {}
end

function Market.scenarioIds(): { string }
	local ids = {}
	for _, x in Market.scenarios or {} do
		table.insert(ids, x.id)
	end
	return ids
end

local prepared: { [string]: any } = {}
function Market.scenario(id: string): any
	if prepared[id] then
		return prepared[id]
	end
	local info = nil
	for _, x in Market.scenarioList() do
		if x.id == id then
			info = x
		end
	end
	local raw = info and Market.fetch("scenarios/" .. id .. ".json", 3600)
	if not raw then
		return nil
	end
	local evs = {}
	for _, e in raw.events or {} do
		local text = Moderation.scenarioEvent(e[1], e[3])
		if text then
			table.insert(evs, { t = Util.isoNoon(e[1]), ic = e[2], text = text })
		end
	end
	prepared[id] = RetroLogic.prepare({ id = id, ref = raw.ref, days = raw.days, fx = raw.fx, assets = raw.assets, evs = evs, info = info })
	return prepared[id]
end

return Market

-- Sauvegarde des parties, liée au compte Roblox. Une partie n'est ouverte que par un serveur à la fois (verrou).
local DataStoreService = game:GetService("DataStoreService")
local RunService = game:GetService("RunService")

local Store = {}

local VERSION = 1
local LOCK_STALE = 240 -- un verrou plus vieux vient d'un serveur qui a planté
local ATTEMPTS = 4

local store: any = nil
local ready, storeError = pcall(function()
	store = DataStoreService:GetDataStore("BourseLab_v1")
end)
if not ready then
	warn("[BourseLab] Sauvegarde indisponible : " .. tostring(storeError))
end

local function key(userId: number): string
	return "p_" .. userId
end

local function withRetry(fn: () -> ()): (boolean, any)
	local delaySeconds, err = 1, nil
	for attempt = 1, ATTEMPTS do
		local ok, res = pcall(fn)
		if ok then
			return true, nil
		end
		err = res
		if attempt < ATTEMPTS then
			task.wait(delaySeconds)
			delaySeconds *= 2
		end
	end
	return false, err
end

export type LoadResult = { ok: boolean, state: any?, persistent: boolean, message: string? }

function Store.load(userId: number): LoadResult
	-- Dans Studio, tant que le jeu n'est pas publié, on peut jouer mais rien n'est sauvegardé
	local studioFallback: LoadResult = { ok = true, persistent = false }
	if not store then
		return if RunService:IsStudio() then studioFallback else { ok = false, persistent = false, message = "La sauvegarde ne répond pas. Reviens dans une minute." }
	end
	for attempt = 1, 6 do
		local saved, busy = nil, false
		local ok, err = withRetry(function()
			store:UpdateAsync(key(userId), function(old: any)
				saved, busy = nil, false
				local data = old or { version = VERSION }
				local lock = data.lock
				if lock and lock.job ~= game.JobId and os.time() - lock.t < LOCK_STALE then
					busy = true
					return nil
				end
				data.lock = { job = game.JobId, t = os.time() }
				saved = data
				return data
			end)
		end)
		if not ok then
			warn("[BourseLab] Chargement impossible : " .. tostring(err))
			return if RunService:IsStudio() then studioFallback else { ok = false, persistent = false, message = "Ta partie n'a pas pu être chargée. Elle n'est pas perdue : reviens dans une minute." }
		end
		if not busy then
			return { ok = true, persistent = true, state = saved and saved.state }
		end
		if attempt < 6 then
			task.wait(5)
		end
	end
	return { ok = false, persistent = false, message = "Ta partie est encore en train de se sauvegarder sur un autre serveur. Reviens dans quelques minutes." }
end

-- Renvoie false seulement si un autre serveur a pris la main : il ne faut alors plus rien écrire.
function Store.save(userId: number, state: any, release: boolean): boolean
	local lost = false
	local ok, err = withRetry(function()
		store:UpdateAsync(key(userId), function(old: any)
			lost = old ~= nil and (old.lock == nil or old.lock.job ~= game.JobId)
			if lost then
				return nil
			end
			return { version = VERSION, state = state, lock = if release then nil else { job = game.JobId, t = os.time() } }
		end)
	end)
	if not ok then
		warn("[BourseLab] Sauvegarde ratée, nouvel essai plus tard : " .. tostring(err))
	end
	return not lost
end

return Store

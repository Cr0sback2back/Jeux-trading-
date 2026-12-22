-- Classement de tous les joueurs, selon le % gagné depuis le début de la partie (comme sur le site).
local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Shared").Config)

local Leaderboard = {}

-- Un classement Roblox ne garde qu'un nombre entier par joueur. On y range la performance,
-- et dans le dernier chiffre la somme de départ, pour retrouver la valeur du portefeuille.
local SCALE = 1e6

local board: any = nil
pcall(function()
	board = DataStoreService:GetOrderedDataStore("BourseLab_Classement_v1")
end)

local names: { [number]: string } = {}
local cached: { any } = {}
local cachedAt = -math.huge
local refreshing = false

function Leaderboard.encode(value: number, start: number): number
	local index = table.find(Config.START_CHOICES, start) or 3
	return math.floor(math.clamp(value / start, 0, 1e8) * SCALE + 0.5) * 10 + index
end

function Leaderboard.decode(score: number): (number, number)
	local ratio = score // 10 / SCALE
	return ratio - 1, ratio * (Config.START_CHOICES[score % 10] or Config.START_CASH)
end

function Leaderboard.submit(userId: number, value: number, start: number)
	if board then
		local ok, err = pcall(function()
			board:SetAsync(tostring(userId), Leaderboard.encode(value, start))
		end)
		if not ok then
			warn("[BourseLab] Classement non mis à jour : " .. tostring(err))
		end
	end
end

local function nameOf(userId: number): string
	if not names[userId] then
		local ok, name = pcall(function()
			return Players:GetNameFromUserIdAsync(userId)
		end)
		if not ok then
			return "Joueur"
		end
		names[userId] = name
	end
	return names[userId]
end

function Leaderboard.top(): ({ any }, boolean)
	if not board then
		return {}, false
	end
	if os.clock() - cachedAt > Config.LEADERBOARD_REFRESH and not refreshing then
		refreshing = true
		local ok, err = pcall(function()
			local rows = {}
			for _, entry in board:GetSortedAsync(false, 30):GetCurrentPage() do
				local id = tonumber(entry.key) :: number
				local perf, value = Leaderboard.decode(entry.value)
				table.insert(rows, { id = id, name = nameOf(id), perf = perf, value = value })
			end
			cached, cachedAt = rows, os.clock()
		end)
		refreshing = false
		if not ok then
			warn("[BourseLab] Classement illisible : " .. tostring(err))
			return cached, false
		end
	end
	return cached, true
end

return Leaderboard

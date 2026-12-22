-- BourseLab sur Roblox : serveur. Garde les parties, lit les vrais prix et répond aux joueurs.
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Logic = require(Shared.Logic)
local Actions = require(script.Parent.Actions)
local Leaderboard = require(script.Parent.Leaderboard)
local Market = require(script.Parent.Market)
local Store = require(script.Parent.Store)

local remotes = Instance.new("Folder")
remotes.Name = "Remotes"
local request = Instance.new("RemoteFunction")
request.Name = "Request"
request.Parent = remotes
local push = Instance.new("RemoteEvent")
push.Name = "Push"
push.Parent = remotes

type Session = {
	player: Player,
	S: any,
	emit: (string, string?) -> (),
	persistent: boolean,
	sent: { [string]: string },
	buckets: { [string]: { tokens: number, last: number } },
	closed: boolean,
}
local sessions: { [Player]: Session } = {}

-- La partie rétro n'est envoyée qu'au début : ensuite le client et le serveur la font avancer chacun de leur côté
local NOT_SYNCED = { retroGame = true, divPaid = true, alertSeen = true, histBase = true }

-- N'envoie que ce qui a changé dans la partie
local function sync(session: Session)
	local changed, any = {}, false
	for k, v in session.S do
		if not NOT_SYNCED[k] then
			local json = HttpService:JSONEncode({ v })
			if session.sent[k] ~= json then
				session.sent[k] = json
				changed[k] = v
				any = true
			end
		end
	end
	if any then
		push:FireClient(session.player, "state", changed)
	end
end

local function status()
	return { error = Market.error }
end

local function allowed(session: Session, name: string, rate: number, burst: number): boolean
	local now = os.clock()
	local b = session.buckets[name]
	if not b then
		b = { tokens = burst, last = now }
		session.buckets[name] = b
	end
	b.tokens = math.min(burst, b.tokens + (now - b.last) * rate)
	b.last = now
	if b.tokens < 1 then
		return false
	end
	b.tokens -= 1
	return true
end

local function submitScore(session: Session)
	if session.persistent and Market.data then
		Leaderboard.submit(session.player.UserId, Logic.totalValue(session.S, Market.data), session.S.start)
	end
end

local function join(player: Player)
	if sessions[player] then
		return
	end
	local res = Store.load(player.UserId)
	if not res.ok then
		player:Kick(res.message)
		return
	end
	local session: Session = {
		player = player,
		S = if res.state then Logic.fill(res.state) else Logic.newState(Config.START_CASH),
		emit = function(text: string, kind: string?)
			push:FireClient(player, "toast", text, kind)
		end,
		persistent = res.persistent,
		sent = {},
		buckets = {},
		closed = false,
	}
	if player.Parent ~= Players then
		-- Le joueur est parti pendant le chargement : on rend la partie
		if session.persistent then
			Store.save(player.UserId, session.S, true)
		end
		return
	end
	sessions[player] = session
end

local function leave(player: Player)
	local session = sessions[player]
	if not session or session.closed then
		return
	end
	session.closed = true
	sessions[player] = nil
	if session.persistent then
		Store.save(player.UserId, session.S, true)
		submitScore(session)
	end
end

-- Le client appelle « hello » quand il est prêt : il reçoit alors toute sa partie et les prix
request.OnServerInvoke = function(player: Player, name: any, ...: any): any
	if type(name) ~= "string" then
		return nil
	end
	if name == "hello" then
		local waited = 0
		while not sessions[player] and player.Parent == Players and waited < 60 do
			waited += task.wait(0.1)
		end
		local session = sessions[player]
		if not session or not allowed(session, "hello", 0.2, 3) then
			return nil
		end
		if Market.data then
			Logic.tick(session.S, Market.data, Market.scenarioIds(), session.emit)
		end
		session.sent = {}
		task.defer(sync, session)
		return { market = Market.data and Market.data.D, status = status(), persistent = session.persistent, state = session.S }
	end
	local session, action = sessions[player], Actions[name]
	if not session or session.closed or not action or not allowed(session, name, action.rate, action.burst) then
		return nil
	end
	local ok, res = pcall(action.run, session, ...)
	if not ok then
		warn("[BourseLab] " .. name .. " : " .. tostring(res))
		return nil
	end
	sync(session)
	return res
end

local function refreshMarket()
	local before = Market.error
	if Market.refresh() then
		for player, session in sessions do
			Logic.tick(session.S, Market.data, Market.scenarioIds(), session.emit)
			push:FireClient(player, "market", (Market.data :: any).D, status())
			sync(session)
		end
	else
		if Market.data then
			-- Prix inchangés, mais un marché a pu ouvrir entre-temps
			for _, session in sessions do
				Logic.processOrders(session.S, Market.data, session.emit)
				sync(session)
			end
		end
		if Market.error ~= before then
			push:FireAllClients("status", status())
		end
	end
end

remotes.Parent = ReplicatedStorage

Players.PlayerAdded:Connect(join)
Players.PlayerRemoving:Connect(leave)
for _, player in Players:GetPlayers() do
	task.spawn(join, player)
end

task.spawn(function()
	task.spawn(Market.scenarioList)
	while true do
		local ok, err = pcall(refreshMarket)
		if not ok then
			warn("[BourseLab] Mise à jour des prix : " .. tostring(err))
		end
		task.wait(if Market.data then Config.PRICE_REFRESH else 15)
	end
end)

-- Sauvegarde automatique, un joueur après l'autre
task.spawn(function()
	local round = 0
	while true do
		task.wait(Config.AUTOSAVE)
		round += 1
		for player, session in table.clone(sessions) do
			if session.persistent and not session.closed then
				if not Store.save(player.UserId, session.S, false) and not session.closed then
					session.closed = true
					sessions[player] = nil
					player:Kick("Ta partie a été ouverte sur un autre serveur.")
				elseif round % 5 == 0 then
					submitScore(session)
				end
			end
		end
	end
end)

game:BindToClose(function()
	local pending = 0
	for player in table.clone(sessions) do
		pending += 1
		task.spawn(function()
			leave(player)
			pending -= 1
		end)
	end
	local start = os.clock()
	while pending > 0 and os.clock() - start < 25 do
		task.wait(0.1)
	end
end)

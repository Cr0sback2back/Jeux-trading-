-- Faux Roblox pour les tests : charge le vrai fichier de jeu et imite les services dont il a besoin.
-- Les propriétés inconnues d'un élément provoquent une erreur, comme dans Studio (base de données de Lune).
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")
local task = require("@lune/task")

local Fake = { errors = {} :: { string }, warnings = {} :: { string }, paths = {} :: any, httpDown = false, blockFilter = false, clock = 0, screen = roblox.Vector2.new(1280, 800), topbar = 58 }

function Fake.trace(err: any): string
	return tostring(err) .. "\n" .. debug.traceback()
end
function Fake.fail(message: any)
	table.insert(Fake.errors, tostring(message))
end

---------- Signaux ----------
local signals: { [string]: any } = {}
local function newSignal(): any
	local s = { list = {} }
	function s:Connect(fn)
		table.insert(self.list, fn)
		return { Disconnect = function()
			table.remove(self.list, table.find(self.list, fn))
		end }
	end
	function s:Fire(...)
		for _, fn in table.clone(self.list) do
			local args = table.pack(...)
			task.spawn(function()
				local ok, err = xpcall(function()
					fn(table.unpack(args, 1, args.n))
				end, Fake.trace)
				if not ok then
					Fake.fail(err)
				end
			end)
		end
	end
	return s
end
function Fake.signal(inst: any, name: string): any
	local key = inst:GetDebugId() .. "/" .. name
	signals[key] = signals[key] or newSignal()
	return signals[key]
end
for class, names in {
	GuiButton = { "Activated" }, GuiObject = { "MouseEnter", "MouseLeave", "InputBegan", "InputChanged", "InputEnded" },
	RemoteEvent = { "OnClientEvent" },
} do
	for _, name in names do
		roblox.implementProperty(class, name, function(inst)
			return Fake.signal(inst, name)
		end)
	end
end
roblox.implementMethod("Instance", "GetPropertyChangedSignal", function(inst, name)
	return Fake.signal(inst, "changed:" .. name)
end)
roblox.implementMethod("Instance", "WaitForChild", function(inst, name)
	for _ = 1, 200 do
		local child = inst:FindFirstChild(name)
		if child then
			return child
		end
		task.wait(0.01)
	end
	error("WaitForChild : " .. name)
end)

---------- Services ----------
-- Lune refuse de remplacer deux fois la même chose : au deuxième démarrage, on garde la première version
local done: { [string]: boolean } = {}
local function method(class: string, name: string, fn: any)
	if not done[class .. name] then
		done[class .. name] = true
		roblox.implementMethod(class, name, fn)
	end
end
local function property(class: string, name: string, get: any, set: any?)
	if not done[class .. name] then
		done[class .. name] = true
		roblox.implementProperty(class, name, get, set)
	end
end

-- Ce qui passe par un Remote est copié ; Roblox refuse ou abîme les tableaux à clés mélangées
local function copy(v: any): any
	if type(v) ~= "table" then
		return v
	end
	local out, numbers, strings = {}, 0, 0
	for k, x in v do
		if type(k) == "number" then
			numbers += 1
		else
			strings += 1
		end
		out[k] = copy(x)
	end
	if numbers > 0 and (strings > 0 or numbers ~= #v) then
		error("tableau mélangé ou troué envoyé au serveur ou sauvegardé")
	end
	return out
end
Fake.copy = copy

function Fake.start(file: string, dataDir: string, userId: number): any
	local game = roblox.deserializePlace(fs.readFile(file))
	local player: any = { UserId = userId, Name = "Testeur", DisplayName = "Testeur", kicked = nil }
	local playerGui = roblox.Instance.new("Folder")
	function player:WaitForChild()
		return playerGui
	end
	function player:Kick(message)
		player.kicked = message
	end
	Fake.player, Fake.gui, Fake.game = player, playerGui, game
	-- Services dont Lune ne sait pas remplacer les propriétés : de simples tableaux
	local Players: any = { LocalPlayer = player, PlayerAdded = newSignal(), PlayerRemoving = newSignal() }
	player.Parent = Players
	local present = { player }
	function Players:GetPlayers()
		return table.clone(present)
	end
	function Players:GetNameFromUserIdAsync(id)
		return "Joueur" .. id
	end
	Fake.players = Players

	method("HttpService", "GetAsync", function(_, url)
		local path = url:match("/data/(.-)%?")
		Fake.requests = (Fake.requests or 0) + 1
		if Fake.httpDown then
			error("Http requests are not enabled. Enable via game settings")
		end
		return fs.readFile(dataDir .. "/" .. path)
	end)
	method("HttpService", "JSONDecode", function(_, s)
		return serde.decode("json", s)
	end)
	method("HttpService", "JSONEncode", function(_, v)
		return serde.encode("json", v)
	end)
	method("TextService", "FilterStringAsync", function(_, text)
		return { GetNonChatStringForBroadcastAsync = function()
			return Fake.blockFilter and "####" or text
		end }
	end)
	method("RunService", "IsStudio", function()
		return Fake.studio or false
	end)
	method("TweenService", "Create", function()
		return { Play = function() end, Cancel = function() end }
	end)
	method("StarterGui", "SetCoreGuiEnabled", function() end)
	Fake.stores = Fake.stores or {}
	local function dataStore(name: string): any
		Fake.stores[name] = Fake.stores[name] or {}
		local data = Fake.stores[name]
		return {
			UpdateAsync = function(_, key, fn)
				if Fake.storeDown then
					error("DataStore en panne")
				end
				local new = fn(data[key] and serde.decode("json", data[key]))
				if new ~= nil then
					data[key] = serde.encode("json", copy(new))
				end
			end,
			SetAsync = function(_, key, v)
				assert(v == math.floor(v) and v >= 0, "le classement n'accepte que des entiers positifs")
				data[key] = v
			end,
			GetSortedAsync = function()
				local rows = {}
				for k, v in data do
					table.insert(rows, { key = k, value = v })
				end
				table.sort(rows, function(a, b)
					return a.value > b.value
				end)
				return { GetCurrentPage = function()
					return rows
				end }
			end,
		}
	end
	method("DataStoreService", "GetDataStore", function(_, name)
		if Fake.studio then
			error("You must publish this place to the web to access DataStore.")
		end
		return dataStore(name)
	end)
	method("DataStoreService", "GetOrderedDataStore", function(_, name)
		if Fake.studio then
			error("You must publish this place to the web to access DataStore.")
		end
		return dataStore(name)
	end)
	property("RemoteFunction", "OnServerInvoke", function()
		return nil
	end, function(_, fn)
		Fake.invoke = fn
	end)
	method("RemoteFunction", "InvokeServer", function(_, ...)
		local args = copy({ n = select("#", ...), list = { ... } })
		return copy(Fake.invoke(Fake.player, table.unpack(args.list, 1, args.n)))
	end)
	method("RemoteEvent", "FireClient", function(inst, _, ...)
		Fake.signal(inst, "OnClientEvent"):Fire(copy((select(1, ...))), copy((select(2, ...))), copy((select(3, ...))))
	end)
	method("RemoteEvent", "FireAllClients", function(inst, ...)
		Fake.signal(inst, "OnClientEvent"):Fire(...)
	end)
	local camera = { ViewportSize = Fake.screen }
	function camera:GetPropertyChangedSignal(name)
		return Fake.signal(playerGui, "camera:" .. name)
	end
	Fake.camera = camera
	local inset = math.min(170, Fake.screen.X * 0.25)
	local fakeGame: any = { JobId = Fake.jobId or "job-1" }
	local fakeServices: any = {
		Players = Players,
		GuiService = {
			TopbarInset = { Min = roblox.Vector2.new(inset, 0), Max = roblox.Vector2.new(Fake.screen.X, Fake.topbar), Width = Fake.screen.X - inset, Height = Fake.topbar },
			GetPropertyChangedSignal = function()
				return newSignal()
			end,
		},
	}
	function fakeGame:GetService(name)
		return fakeServices[name] or game:GetService(name)
	end
	function fakeGame:BindToClose(fn)
		Fake.close = fn
	end
	property("GuiBase2d", "AbsoluteSizeTest", function()
		return roblox.Vector2.new(400, 300)
	end)
	property("GuiBase2d", "AbsolutePositionTest", function()
		return roblox.Vector2.new(100, 100)
	end)
	method("Path2D", "SetControlPoints", function(inst, points)
		assert(#points <= 250, "trop de points pour un Path2D")
		Fake.paths[inst:GetDebugId()] = points
	end)

	---------- Exécution des scripts ----------
	local safeTask = table.clone(task)
	local function guard(fn: any): any
		return function(...)
			local args = table.pack(...)
			local ok, err = xpcall(function()
				fn(table.unpack(args, 1, args.n))
			end, Fake.trace)
			if not ok then
				Fake.fail(err)
			end
		end
	end
	safeTask.spawn = function(fn, ...)
		return task.spawn(guard(fn), ...)
	end
	safeTask.defer = function(fn, ...)
		return task.defer(guard(fn), ...)
	end
	safeTask.delay = function(t, fn, ...)
		return task.delay(t, guard(fn), ...)
	end
	local function side(): any
		local cache = {}
		local run
		local env: any = {
			game = fakeGame, workspace = { CurrentCamera = camera }, task = safeTask, Enum = roblox.Enum, Instance = roblox.Instance,
			Path2DControlPoint = { new = function(p)
				return p
			end },
			os = { time = os.time, date = os.date, clock = function()
				return os.clock() + Fake.clock
			end },
			TweenInfo = { new = function() end },
			Random = { new = function()
				return { Shuffle = function(_, t)
					for i = #t, 2, -1 do
						local j = math.random(i)
						t[i], t[j] = t[j], t[i]
					end
				end }
			end },
			warn = function(...)
				table.insert(Fake.warnings, table.concat({ ... }, " "))
			end,
		}
		for _, name in { "Color3", "UDim", "UDim2", "Vector2", "Font", "ColorSequence", "NumberSequence", "Rect" } do
			env[name] = (roblox :: any)[name]
		end
		function run(module: any): any
			local id = module:GetFullName()
			if cache[id] == nil then
				local e = table.clone(env)
				e.script = module
				e.require = run
				cache[id] = { luau.load(module.Source:gsub("%.AbsoluteSize", ".AbsoluteSizeTest"):gsub("%.AbsolutePosition", ".AbsolutePositionTest"), { debugName = id, environment = e, injectGlobals = true })() }
			end
			return cache[id][1]
		end
		return run
	end
	Fake.server, Fake.client = side(), side()
	safeTask.spawn(Fake.server, game:GetService("ServerScriptService").Server.Main)
	task.wait(0.3)
	return game
end

function Fake.startClient()
	task.spawn(function()
		local ok, err = xpcall(function()
			Fake.client(Fake.game:GetService("StarterPlayer").StarterPlayerScripts.Client.Main)
		end, Fake.trace)
		if not ok then
			Fake.fail(err)
		end
	end)
	task.wait(0.5)
end

---------- Pour cliquer et regarder ----------
function Fake.plain(text: string): string
	return (text:gsub("<[^>]+>", ""):gsub("&amp;", "&"):gsub("&apos;", "'"):gsub("&lt;", "<"):gsub("&gt;", ">"):gsub("\u{00A0}", " "))
end
-- Texte complet d'un élément et de ses enfants
function Fake.textOf(inst: any): string
	local out = {}
	local function walk(x: any)
		if (x:IsA("TextLabel") or x:IsA("TextButton") or x:IsA("TextBox")) and x.Text ~= "" then
			table.insert(out, Fake.plain(x.Text))
		end
		for _, c in x:GetChildren() do
			walk(c)
		end
	end
	walk(inst)
	return table.concat(out, "\n")
end
function Fake.buttons(from: any?): { any }
	local out = {}
	for _, d in (from or Fake.gui):GetDescendants() do
		if d:IsA("TextButton") and d.Name ~= "Plot" then
			table.insert(out, d)
		end
	end
	return out
end
function Fake.press(b: any)
	Fake.signal(b, "Activated"):Fire()
	task.wait(0.03)
end
function Fake.click(text: string, from: any?): any
	for _, b in Fake.buttons(from) do
		if b.Name == text or Fake.textOf(b):find(text, 1, true) then
			if b.Name ~= "Window" and b:FindFirstChild("Window") == nil then
				Fake.press(b)
				return b
			end
		end
	end
	error("bouton introuvable : " .. text)
end
function Fake.write(box: any, text: string)
	box.Text = text
	Fake.signal(box, "changed:Text"):Fire()
	task.wait(0.02)
end

-- Décrit l'écran pour le dessiner dans un navigateur (tests/render.mjs)
function Fake.dump(): any
	local function color(c)
		return "#" .. c:ToHex()
	end
	local function walk(x: any): any
		local n: any = { c = x.ClassName, name = x.Name, kids = {} }
		if x:IsA("GuiObject") then
			if not x.Visible then
				return nil
			end
			n.size = { x.Size.X.Scale, x.Size.X.Offset, x.Size.Y.Scale, x.Size.Y.Offset }
			n.pos = { x.Position.X.Scale, x.Position.X.Offset, x.Position.Y.Scale, x.Position.Y.Offset }
			n.anchor = { x.AnchorPoint.X, x.AnchorPoint.Y }
			n.auto = x.AutomaticSize.Name
			n.order, n.z = x.LayoutOrder, x.ZIndex
			n.bg, n.bgt = color(x.BackgroundColor3), x.BackgroundTransparency
		end
		if x:IsA("TextLabel") or x:IsA("TextButton") or x:IsA("TextBox") then
			n.text, n.ts, n.tc = x.Text, x.TextSize, color(x.TextColor3)
			n.rich, n.wrap, n.tt = not x:IsA("TextBox") and x.RichText, x.TextWrapped, x.TextTransparency
			n.ax, n.ay, n.weight = x.TextXAlignment.Name, x.TextYAlignment.Name, x.FontFace.Weight.Name
			if x:IsA("TextBox") and x.Text == "" then
				n.text, n.tc = x.PlaceholderText, color(x.PlaceholderColor3)
			end
		end
		if x:IsA("ScrollingFrame") then
			n.scroll = true
		end
		if x:IsA("UIListLayout") then
			n.gap, n.dir, n.wraps = x.Padding.Offset, x.FillDirection.Name, x.Wraps
			n.ha, n.va, n.line = x.HorizontalAlignment.Name, x.VerticalAlignment.Name, x.ItemLineAlignment.Name
		elseif x:IsA("UIPadding") then
			n.pad = { x.PaddingTop.Offset, x.PaddingRight.Offset, x.PaddingBottom.Offset, x.PaddingLeft.Offset }
		elseif x:IsA("UICorner") then
			n.r = x.CornerRadius.Offset
		elseif x:IsA("UIStroke") then
			n.stroke, n.w = color(x.Color), x.Thickness
		elseif x:IsA("UIScale") then
			n.scale = x.Scale
		elseif x:IsA("UISizeConstraint") then
			n.max = math.min(x.MaxSize.X, 1e5)
		elseif x:IsA("UIGradient") then
			n.rot = x.Rotation
			n.stops = {}
			for _, k in x.Color.Keypoints do
				table.insert(n.stops, { k.Time, color(k.Value) })
			end
			n.alpha = { x.Transparency.Keypoints[1].Value, x.Transparency.Keypoints[#x.Transparency.Keypoints].Value }
		elseif x:IsA("Path2D") then
			n.color, n.w, n.pts = color(x.Color3), x.Thickness, {}
			for _, p in Fake.paths[x:GetDebugId()] do
				table.insert(n.pts, { p.X.Scale, p.Y.Scale })
			end
		end
		for _, c in x:GetChildren() do
			local k = walk(c)
			if k then
				table.insert(n.kids, k)
			end
		end
		return n
	end
	return { w = Fake.screen.X, h = Fake.screen.Y, root = walk(Fake.gui:FindFirstChild("BourseLab")) }
end

return Fake

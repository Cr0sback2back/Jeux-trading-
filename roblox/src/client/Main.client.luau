-- BourseLab sur Roblox : démarrage du client, barre du haut, onglets et mise à l'échelle.
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Logic = require(Shared.Logic)
local Util = require(Shared.Util)
local Folder = script.Parent
local App = require(Folder.App)
local Asset = require(Folder.Asset)
local UI = require(Folder.UI)

local C = UI.C
local player = Players.LocalPlayer :: Player
local camera = workspace.CurrentCamera :: Camera

local TABS = {
	{ "marche", "🌍", "Marchés", require(Folder.Views.Market) },
	{ "portefeuille", "💼", "Portefeuille", require(Folder.Views.Portfolio) },
	{ "ordres", "📝", "Ordres", require(Folder.Views.Orders) },
	{ "actus", "📰", "Actus", require(Folder.Views.News) },
	{ "retro", "⏳", "Rétro", require(Folder.Views.Retro) },
	{ "apprendre", "🎓", "Apprendre", require(Folder.Views.Learn) },
	{ "trophees", "🏆", "Trophées", require(Folder.Views.Trophies) },
}
for _, t in TABS do
	App.views[t[1]] = t[4]
end

local playerGui = player:WaitForChild("PlayerGui")
local gui: any = nil
local buildId = 0
local scaler: any, root: any, body: any
local top: any = {}

---------- Barre du haut ----------
local function account()
	App.modal("Account", 520, function(b, close)
		UI.fill(b, {
			UI.h1("👤 " .. Util.escape(player.DisplayName)),
			UI.text("Sur Roblox, pas besoin de créer un compte ni un mot de passe : ta partie est liée à ton compte Roblox. Chaque joueur a la sienne, avec son argent, ses trophées et ses leçons."),
			UI.muted(App.persistent and "☁️ Partie sauvegardée automatiquement." or "⚠️ Mode test : le jeu n'est pas encore publié, ta partie ne sera pas sauvegardée."),
			UI.button("🏅 Voir le classement", function()
				close()
				App.go("trophees")
			end, { Style = "primary" }),
		})
	end)
end

local function renderTop()
	local S = App.S
	if not S or not top.right then
		return
	end
	local unread = S.alertUnread
	local bell = UI.button("🔔" .. (unread > 0 and ' <font color="' .. UI.HEX.down .. '"><b>' .. (unread > 9 and "9+" or unread) .. "</b></font>" or ""), function()
		App.go("ordres")
	end, { Style = "chip", Small = true })
	bell.Name = "Bell"
	local chip = UI.button("👤" .. (App.mobile() and "" or " " .. Util.escape(player.DisplayName)), account, { Style = "chip", Small = true })
	chip.Name = "AccountChip"
	local cash = nil
	if App.M then
		local v = Logic.totalValue(S, App.M)
		local perf = v / S.start - 1
		cash = UI.inline("<b>" .. Util.eur(v) .. "</b>\n" .. UI.tint(Util.pct(perf), perf), { TextSize = 14, TextXAlignment = Enum.TextXAlignment.Right })
	end
	UI.set(top.right, { bell, chip, cash })
end

local function statusText(): string
	if not App.M then
		return App.error and "⚠️ Prix indisponibles : " .. Util.escape(App.error) or "⏳ Chargement des prix…"
	end
	local age = math.max(0, math.floor((os.time() - App.M.D.updated) / 60 + 0.5))
	local text = "🔄 Prix mis à jour " .. (if age < 1 then "à l'instant" elseif age < 60 then "il y a " .. age .. " min" else "il y a " .. math.floor(age / 60 + 0.5) .. " h")
	for _, m in { { "Paris", "^FCHI" }, { "New York", "^GSPC" }, { "Tokyo", "^N225" } } do
		local a = App.M.BY[m[2]]
		if a then
			local open = Logic.isOpen(a)
			text ..= "    " .. (open and "🟢 " or "⚪ ") .. m[1] .. (open and " ouvert" or " fermé")
		end
	end
	return text
end

local function renderStatus()
	if top.status then
		top.status.Text = statusText()
	end
end

local function renderTabs()
	if not top.tabs then
		return
	end
	local mobile = App.mobile()
	local cells = {}
	for _, t in TABS do
		local on = App.view == t[1]
		local b = UI.new("TextButton", {
			Name = "Tab_" .. t[1], RichText = true, Text = if mobile then '<font size="19">' .. t[2] .. "</font>\n" .. t[3] else t[2] .. "  " .. t[3],
			TextSize = if mobile then 9 else 16, FontFace = UI.bold, TextColor3 = on and C.text or C.muted, Size = UDim2.new(0, 0, 1, 0),
			BackgroundColor3 = on and Color3.fromHex("2f2c66") or C.bg2,
		}, { UI.corner(10) })
		b.Activated:Connect(function()
			App.go(t[1])
		end)
		table.insert(cells, b)
	end
	UI.clear(top.tabs)
	local row = UI.cols(table.create(#cells, 1), if mobile then 1 else 4, cells)
	row.AutomaticSize = Enum.AutomaticSize.None
	row.Size = UDim2.fromScale(1, 1)
	row.Parent = top.tabs
	UI.settle(top.tabs)
end

---------- Navigation ----------
local function showView()
	body.CanvasPosition = Vector2.zero
	App.views[App.view].mount(body)
end

function App.go(view: string)
	local leaving = App.views[App.view]
	if App.view ~= view and leaving.leave then
		leaving.leave()
	end
	App.hideTip()
	App.view = view
	renderTabs()
	showView()
end
App.openAsset = Asset.open

table.insert(App.onChange, function()
	renderTop()
	renderStatus()
	if App.S and body then
		App.views[App.view].update(body)
		Asset.update()
	end
end)

---------- Construction de l'écran ----------
local function build()
	local screen = camera.ViewportSize
	-- Petits téléphones : on réduit un peu. Très grands écrans : on agrandit.
	App.scale = if screen.Y < 620 then math.max(0.72, screen.Y / 620) elseif screen.Y > 1300 then screen.Y / 1080 else 1
	App.width = screen.X / App.scale
	-- Un ScreenGui tout neuf à chaque fois : si on remplit à nouveau l'ancien, Roblox dessine les boutons mais ignore les clics
	if gui then
		gui:Destroy()
	end
	gui = UI.new("ScreenGui", { Name = "BourseLab", IgnoreGuiInset = true, ResetOnSpawn = false, ZIndexBehavior = Enum.ZIndexBehavior.Sibling, Parent = playerGui })
	buildId += 1
	local id = buildId
	root = UI.new("Frame", { Name = "Root", Size = UDim2.fromScale(1 / App.scale, 1 / App.scale), BackgroundColor3 = C.bg, Parent = gui })
	scaler = UI.new("UIScale", { Scale = App.scale, Parent = root })
	UI.new("Frame", { Name = "Glow", Size = UDim2.new(1, 0, 0, 420), BackgroundColor3 = C.accent, Parent = root }, {
		UI.new("UIGradient", { Rotation = 90, Transparency = NumberSequence.new(0.86, 1) }),
	})

	-- Roblox garde un coin de l'écran pour ses propres boutons : on se place dans l'espace libre
	local inset = GuiService.TopbarInset
	local barHeight = math.max(48, inset.Max.Y / App.scale)
	local barX = inset.Min.X / App.scale
	App.safeLeft, App.safeTop = barX, barHeight
	local barWidth = if inset.Width > 0 then inset.Width / App.scale else App.width
	local bar = UI.new("Frame", { Name = "TopBar", Position = UDim2.fromOffset(barX, 0), Size = UDim2.fromOffset(barWidth, barHeight), Parent = root })
	UI.new("TextLabel", {
		Name = "Brand", Text = App.mobile() and "📈" or '📈 Bourse<b><font color="#7c5cff">Lab</font></b>', RichText = true, TextSize = 22, FontFace = UI.bold, TextColor3 = C.text,
		TextXAlignment = Enum.TextXAlignment.Left, Position = UDim2.fromOffset(10, 0), Size = UDim2.new(0, 170, 1, 0), Parent = bar,
	})
	top.right = UI.new("Frame", { Name = "Right", Position = UDim2.fromOffset(0, 0), Size = UDim2.new(1, -10, 1, 0), Parent = bar }, { UI.list(8, true) })
	top.right.UIListLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right

	local mobile = App.mobile()
	local tabsHeight = mobile and 54 or 42
	top.tabs = UI.new("Frame", {
		Name = "Tabs", BackgroundColor3 = C.bg2, AnchorPoint = Vector2.new(0.5, mobile and 1 or 0),
		Position = if mobile then UDim2.new(0.5, 0, 1, 0) else UDim2.new(0.5, 0, 0, barHeight + 2),
		Size = UDim2.new(1, mobile and 0 or -28, 0, tabsHeight), Parent = root,
	}, { UI.pad(4), UI.corner(mobile and 0 or 12), UI.new("UISizeConstraint", { MaxSize = Vector2.new(1200, math.huge) }) })

	local y = barHeight + (mobile and 0 or tabsHeight + 6)
	top.status = UI.new("TextLabel", {
		Name = "Status", TextSize = mobile and 12 or 14, FontFace = UI.regular, TextColor3 = C.muted, TextXAlignment = Enum.TextXAlignment.Left, RichText = true,
		TextTruncate = Enum.TextTruncate.AtEnd, AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, y), Size = UDim2.new(1, -28, 0, 22), Parent = root,
	}, { UI.new("UISizeConstraint", { MaxSize = Vector2.new(1200, math.huge) }) })
	y += 24
	body = App.scroller(root, 12)
	body.Name = "View"
	body.Position = UDim2.fromOffset(0, y)
	body.Size = UDim2.new(1, 0, 1, -y - (mobile and tabsHeight or 0))
	-- Colonne centrale de 1200 pixels au plus
	local side = math.max(14, (App.width - 1200) / 2)
	body.UIPadding.PaddingLeft, body.UIPadding.PaddingRight = UDim.new(0, side), UDim.new(0, side)

	App.root = root
	App.overlay = UI.new("Frame", { Name = "Overlay", Size = UDim2.fromScale(1, 1), ZIndex = 100, Parent = root })
	renderTabs()
	renderTop()
	renderStatus()
	if App.S then
		task.wait() -- la zone qui défile doit avoir sa taille avant d'être remplie
		if id == buildId then
			showView()
		end
	else
		UI.set(body, { UI.empty("📈", "Ouverture de ta partie…") })
	end
end

---------- Démarrage ----------
task.spawn(function()
	-- On masque les fenêtres de Roblox inutiles ici (au démarrage, l'appel peut échouer quelques fois)
	for _ = 1, 10 do
		if pcall(function()
			StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.All, false)
		end) then
			break
		end
		task.wait(0.5)
	end
end)

build()

local resizeId = 0
local function resized()
	resizeId += 1
	local id = resizeId
	task.delay(0.3, function()
		if id == resizeId then
			build()
		end
	end)
end
camera:GetPropertyChangedSignal("ViewportSize"):Connect(resized)
GuiService:GetPropertyChangedSignal("TopbarInset"):Connect(resized)

App.push.OnClientEvent:Connect(function(kind: string, a: any, b: any)
	if kind == "toast" then
		App.toast(a, b)
	elseif kind == "state" then
		if App.S then
			for k, v in a do
				App.S[k] = v
			end
			App.refresh()
		end
	elseif kind == "market" then
		App.setMarket(a)
		App.error = b.error
		App.refresh()
	elseif kind == "status" then
		App.error = a.error
		App.refresh()
	end
end)

local hello = nil
while not hello do
	hello = App.ask("hello")
	if not hello then
		task.wait(3)
	end
end
App.S = hello.state
App.error = hello.status.error
App.persistent = hello.persistent
if hello.market then
	App.setMarket(hello.market)
end
showView()
App.refresh()

-- L'heure tourne : « il y a 3 min », marchés qui ouvrent ou ferment
while true do
	task.wait(20)
	renderStatus()
end

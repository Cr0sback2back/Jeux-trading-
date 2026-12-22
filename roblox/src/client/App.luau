-- État du client et outils partagés par tous les écrans : liaison avec le serveur, navigation,
-- fenêtres, menus, infobulles, messages et confettis.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Content = require(Shared.Content)
local Util = require(Shared.Util)
local UI = require(script.Parent.UI)

local C = UI.C

local App = {
	S = nil :: any, -- la partie (copie en lecture seule de celle du serveur)
	M = nil :: any, -- les prix { D, BY }
	error = nil :: string?,
	persistent = true,
	view = "marche",
	width = 1200, -- largeur utile, après mise à l'échelle
	scale = 1,
	safeLeft = 0, -- place prise en haut à gauche par les boutons de Roblox
	safeTop = 0,
	root = nil :: any,
	overlay = nil :: any,
	views = {} :: { [string]: any },
	onChange = {} :: { () -> () },
}

function App.setMarket(D: any)
	local BY = {}
	for _, a in D.assets do
		BY[a.symbol] = a
	end
	App.M = { D = D, BY = BY }
end

function App.mobile(): boolean
	return App.width < 760
end

function App.wide(): boolean
	return App.width >= 900
end

-- Largeur de la colonne centrale (1200 au plus, comme sur le site)
function App.contentWidth(): number
	return math.min(1200, App.width - 28)
end

---------- Serveur ----------
local remotes = ReplicatedStorage:WaitForChild("Remotes")
App.push = remotes:WaitForChild("Push")

function App.ask(name: string, ...: any): any
	local args = table.pack(...)
	local ok, res = pcall(function()
		return remotes.Request:InvokeServer(name, table.unpack(args, 1, args.n))
	end)
	if not ok then
		warn("[BourseLab] " .. name .. " : " .. tostring(res))
		return nil
	end
	return res
end

-- Envoie une action sans attendre la réponse
function App.act(name: string, ...: any)
	task.spawn(App.ask, name, ...)
end

function App.refresh()
	for _, fn in App.onChange do
		fn()
	end
end

---------- Superpositions ----------
local function layer(z: number, props: { [string]: any }?): any
	local p: any = props or {}
	p.Size = p.Size or UDim2.fromScale(1, 1)
	p.ZIndex = z
	p.Parent = App.overlay
	return UI.new("Frame", p)
end

-- Fenêtre au-dessus du jeu. build(corps, fermer) la remplit.
function App.modal(name: string, maxWidth: number, build: (any, () -> ()) -> (), onClose: (() -> ())?): () -> ()
	local shade = UI.new("TextButton", { Name = name, Text = "", Size = UDim2.fromScale(1, 1), BackgroundColor3 = C.bg, BackgroundTransparency = 0.25, ZIndex = 10, Parent = App.overlay })
	local closed = false
	local function close()
		if not closed then
			closed = true
			shade:Destroy()
			App.hideTip()
			if onClose then
				onClose()
			end
		end
	end
	local width = math.min(maxWidth, App.width - 16)
	-- Sur petit écran, la fenêtre passe sous les boutons de Roblox, qui cacheraient son titre
	local top = if (App.width - width) / 2 < App.safeLeft then App.safeTop else 0
	-- Le bouton intercepte les clics pour ne pas fermer la fenêtre en cliquant dedans
	local card = UI.new("TextButton", {
		Name = "Window", Text = "", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.5, top / 2),
		Size = if top > 0 then UDim2.new(0, width, 1, -top - 12) else UDim2.new(0, width, 0.94, 0),
		BackgroundColor3 = C.bg2, Parent = shade,
	}, { UI.corner(20), UI.stroke() })
	local body = App.scroller(card, 14)
	body.Name = "Body"
	UI.new("TextButton", {
		Name = "Close", Text = "×", TextSize = 18, FontFace = UI.bold, TextColor3 = C.text, BackgroundColor3 = C.card2, AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -12, 0, 12), Size = UDim2.fromOffset(38, 38), ZIndex = 5, Parent = card,
	}, { UI.corner(10), UI.stroke() }).Activated:Connect(close)
	shade.Activated:Connect(close)
	build(body, close)
	UI.settle(body)
	return close
end

-- Zone qui défile verticalement et s'adapte à son contenu
function App.scroller(parent: any, padding: number): any
	local s = UI.new("ScrollingFrame", {
		Size = UDim2.fromScale(1, 1), CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollingDirection = Enum.ScrollingDirection.Y,
		ScrollBarThickness = 6, ScrollBarImageColor3 = C.muted, Parent = parent,
	}, { UI.pad(padding + 2, padding) })
	UI.list(14).Parent = s
	return s
end

function App.confirm(question: string, yes: string, run: () -> ())
	App.modal("Confirm", 460, function(body, close)
		body.Parent.Size = UDim2.new(body.Parent.Size.X.Scale, body.Parent.Size.X.Offset, 0, 230)
		UI.fill(body, {
			UI.h2("Es-tu sûr(e) ?"),
			UI.text(question),
			UI.row(10, {
				UI.button(yes, function()
					close()
					run()
				end, { Style = "danger" }),
				UI.button("Annuler", close, { Style = "ghost" }),
			}),
		})
	end)
end

-- Position d'un élément dans la couche du dessus
local function place(anchor: any, item: any, width: number)
	local rootPos, size = App.overlay.AbsolutePosition, App.overlay.AbsoluteSize
	local x = (anchor.AbsolutePosition.X - rootPos.X) / App.scale
	local top = (anchor.AbsolutePosition.Y - rootPos.Y) / App.scale
	local bottom = top + anchor.AbsoluteSize.Y / App.scale + 6
	local h = size.Y / App.scale
	x = math.clamp(x, 8, math.max(8, App.width - width - 8))
	if bottom > h * 0.6 then
		item.AnchorPoint = Vector2.new(0, 1)
		item.Position = UDim2.fromOffset(x, top - 6)
	else
		item.Position = UDim2.fromOffset(x, bottom)
	end
end

local tip: any = nil
local tipId = 0
function App.hideTip()
	tipId += 1
	if tip then
		tip:Destroy()
		tip = nil
	end
end

function App.showTip(anchor: any, title: string?, text: string)
	App.hideTip()
	local id = tipId
	tip = UI.box({ title and UI.text("<b>" .. title .. "</b>", { TextColor3 = C.accent2, TextSize = UI.S.small }), UI.text(text, { TextSize = UI.S.small }) }, C.bg, { Name = "Tip", Size = UDim2.fromOffset(300, 0), Stroke = C.accent, ZIndex = 60 })
	place(anchor, tip, 300)
	tip.Parent = App.overlay
	task.delay(8, function()
		if id == tipId then
			App.hideTip()
		end
	end)
end

-- Bouton qui explique un mot du lexique
function App.term(word: string, label: string?): any
	local b
	b = UI.button(label or "?", function()
		App.showTip(b, word, Content.glossary[word])
	end, { Style = if label then "link" else "chip", Small = true })
	b.Name = "Term"
	if not label then
		b.UIPadding.PaddingTop, b.UIPadding.PaddingBottom = UDim.new(0, 1), UDim.new(0, 1)
	end
	return b
end

function App.tag(id: string): any
	local t = Content.tags[id]
	if not t then
		return nil
	end
	local b
	b = UI.button(t.ic .. " " .. t.n, function()
		App.showTip(b, t.ic .. " " .. t.n, t.e)
	end, { Style = "chip", Small = true })
	b.Name = "Tag"
	b.TextSize = UI.S.tiny
	b.TextColor3 = C.lilac
	b.UIPadding.PaddingTop, b.UIPadding.PaddingBottom = UDim.new(0, 2), UDim.new(0, 2)
	return b
end

-- Liste déroulante. options : { { valeur, texte } }
function App.select(options: { any }, current: any, onPick: (any) -> ()): any
	local label = "?"
	for _, o in options do
		if o[1] == current then
			label = o[2]
		end
	end
	local b
	b = UI.button(label .. "  ▼", function()
		local shade = UI.new("TextButton", { Name = "Menu", Text = "", Size = UDim2.fromScale(1, 1), ZIndex = 50, Parent = App.overlay })
		shade.Activated:Connect(function()
			shade:Destroy()
		end)
		local items = {}
		for _, o in options do
			table.insert(items, UI.button(o[2], function()
				shade:Destroy()
				onPick(o[1])
			end, { Style = if o[1] == current then "segOn" else "seg", Full = true, Small = true, Align = Enum.TextXAlignment.Left }))
		end
		local menu = UI.box(items, C.bg, { Size = UDim2.fromOffset(230, 0), Stroke = C.accent })
		place(b, menu, 230)
		menu.Parent = shade
	end, { Style = "ghost", Small = true })
	b.Name = "Select"
	return b
end

---------- Messages ----------
local TOAST = { ok = C.up, err = C.down, gold = C.warn, trophy = C.warn }
local toasts: any = nil

function App.toast(text: string, kind: string?)
	if not App.overlay then
		return
	end
	if not toasts or not toasts.Parent then
		toasts = UI.new("Frame", {
			Name = "Toasts", AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -12, 1, App.mobile() and -76 or -16),
			Size = UDim2.new(0, math.min(360, App.width - 24), 0, 0), AutomaticSize = Enum.AutomaticSize.Y, ZIndex = 80, Parent = App.overlay,
		}, { UI.list(8) })
	end
	local color = TOAST[kind or ""] or C.accent
	local t = UI.box({ UI.text(Util.escape(text), { TextSize = UI.S.small }) }, C.card2, { Name = "Toast", Stroke = color })
	t.LayoutOrder = math.floor(os.clock() * 1000)
	t.Parent = toasts
	local all = {}
	for _, x in toasts:GetChildren() do
		if x:IsA("GuiObject") then
			table.insert(all, x)
		end
	end
	if #all > 3 then
		table.sort(all, function(a, b)
			return a.LayoutOrder < b.LayoutOrder
		end)
		all[1]:Destroy()
	end
	task.delay(5, function()
		t:Destroy()
	end)
	if kind == "trophy" then
		App.confetti()
	end
end

function App.confetti()
	local box = layer(90, { Name = "Confetti", ClipsDescendants = true })
	for i = 1, 60 do
		local seconds = 1.6 + math.random() * 1.2
		local p = UI.new("Frame", {
			BackgroundColor3 = UI.PALETTE[i % #UI.PALETTE + 1], Size = UDim2.fromOffset(8, 14), Rotation = math.random(0, 360),
			Position = UDim2.new(math.random(), 0, 0, -20), Parent = box,
		}, { UI.corner(2) })
		TweenService:Create(p, TweenInfo.new(seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Position = UDim2.new(p.Position.X.Scale, 0, 1.05, 0), Rotation = p.Rotation + 720 }):Play()
	end
	task.delay(3, function()
		box:Destroy()
	end)
end

---------- Historiques (chargés à la demande) ----------
local hist: { [string]: any } = {}

function App.hist(sym: string): any
	return hist[sym]
end

function App.loadHist(sym: string)
	local h = hist[sym]
	if h and os.clock() - h.at < 120 then
		return
	end
	local res = App.ask("history", sym)
	if res then
		res.at = os.clock()
		hist[sym] = res
	elseif not h then
		hist[sym] = { intraday = {}, daily = {}, at = -1000, err = true }
	end
end

-- Dernière séance d'un actif
function App.session(a: any): { any }
	local pts = hist[a.symbol] and hist[a.symbol].intraday
	if not pts or #pts == 0 then
		return a.spark or {}
	end
	local last, out = pts[#pts][1], {}
	local day = (os.date("*t", last) :: any).yday
	for _, p in pts do
		if if a.type == "crypto" then p[1] >= last - 86400 else (os.date("*t", p[1]) :: any).yday == day then
			table.insert(out, p)
		end
	end
	return out
end

-- Remplies par Main et Asset, pour éviter les dépendances en rond
App.go = nil :: any -- (view: string) -> ()
App.openAsset = nil :: any -- (sym: string) -> ()

return App

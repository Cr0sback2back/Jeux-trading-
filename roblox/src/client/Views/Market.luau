-- Onglet Marchés : bandeau des indices, filtres, hausses et baisses, question du jour, liste des actifs.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Client = script.Parent.Parent
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Content = require(Shared.Content)
local Logic = require(Shared.Logic)
local Util = require(Shared.Util)
local App = require(Client.App)
local Chart = require(Client.Chart)
local Common = require(Client.Common)
local UI = require(Client.UI)

local C = UI.C
local View = {}

local PAGE = 24 -- on affiche les actifs par paquets : 174 cartes d'un coup, ce serait lourd sur téléphone
local filter, query, sortBy, shown = "all", "", "default", PAGE
local tipText = Content.tips[math.random(#Content.tips)]
local parts: any = {}

local FILTERS = {
	{ "all", "Tout" }, { "index", "Indices" }, { "CAC 40", "🇫🇷 CAC 40" }, { "Dow Jones", "🇺🇸 Dow Jones" },
	{ "NASDAQ 100", "💻 NASDAQ 100" }, { "crypto", "🔶 Crypto" }, { "fav", "⭐ Favoris" },
}
local SORTS = { { "default", "Tri : par défaut" }, { "up", "Plus fortes hausses" }, { "down", "Plus fortes baisses" }, { "name", "Nom A→Z" } }

local function welcome(): any
	if App.S.welcomeClosed then
		return nil
	end
	return UI.card({
		UI.h1("Bienvenue sur BourseLab 👋"),
		UI.text("Tu as <b>10 000 € virtuels</b> pour investir avec les <b>vrais prix</b> des marchés (CAC 40, NASDAQ, Dow Jones…). Aucun vrai argent n'est en jeu : c'est le meilleur endroit pour apprendre !"),
		UI.text("1. Choisis une action ou un indice dans la liste ci-dessous.\n2. Clique dessus pour voir son graphique, lis sa description, puis <b>achète</b>.\n3. Reviens plus tard voir si tu as gagné ou perdu dans <b>Portefeuille</b>."),
		UI.muted("Tu débutes ? Commence par l'onglet <b>🎓 Apprendre</b>."),
		UI.row(10, {
			UI.button("🎓 Apprendre les bases", function()
				App.act("welcome")
				App.go("apprendre")
			end, { Style = "primary" }),
			UI.button("Je commence à jouer", function()
				App.S.welcomeClosed = true
				App.act("welcome")
				App.refresh()
			end),
		}),
	}, { From = Color3.fromHex("33307a"), To = Color3.fromHex("173a5c") })
end

local function strip(): any
	local cards = {}
	for _, sym in { "^FCHI", "^GSPC", "^IXIC", "^DJI", "^GDAXI", "BTC-EUR" } do
		local a = App.M.BY[sym]
		if a then
			local spark = Chart.spark(App.session(a), 60, 26, a.prevClose)
			spark.AnchorPoint, spark.Position = Vector2.new(1, 1), UDim2.fromScale(1, 1)
			table.insert(cards, UI.clickCard({
				UI.muted(Util.escape(a.name), { FontFace = UI.bold }),
				UI.text(Util.price(a), { FontFace = UI.heavy, TextSize = 18 }),
				UI.new("Frame", { Size = UDim2.new(1, 0, 0, 26) }, { UI.text(UI.tint("<b>" .. Util.pct(Logic.dayChg(a)) .. "</b>", Logic.dayChg(a)), { TextSize = UI.S.small }), spark }),
			}, function()
				App.openAsset(sym)
			end, { Gap = 2, Pad = 12, PadY = 10 }))
		end
	end
	return UI.grid(App.width >= 1100 and 6 or App.width >= 560 and 3 or 2, 10, cards)
end

local function movers(): any
	local stocks = {}
	for _, a in App.M.D.assets do
		if a.type == "stock" and a.prevClose then
			table.insert(stocks, a)
		end
	end
	table.sort(stocks, function(a, b)
		return Logic.dayChg(a) > Logic.dayChg(b)
	end)
	local ups, downs = { UI.h2("🚀 Plus fortes hausses du jour") }, { UI.h2("📉 Plus fortes baisses du jour") }
	for i = 1, math.min(5, #stocks) do
		table.insert(ups, Common.member(stocks[i]))
		table.insert(downs, Common.member(stocks[#stocks + 1 - i]))
	end
	local up, down, q = UI.card(ups, { Gap = 6 }), UI.card(downs, { Gap = 6 }), View.question()
	if App.wide() then
		return UI.cols({ 1, 1, 1.2 }, 12, { up, down, q })
	elseif App.width >= 560 then
		return UI.col(12, { UI.cols({ 1, 1 }, 12, { up, down }), q })
	end
	return UI.col(12, { up, down, q })
end

function View.question(): any
	local S = App.S
	local today = Util.parisDay(os.time())
	local q = Content.quiz[Logic.qdayIndex(today)]
	local done = S.qday and S.qday.date == today
	local list = {
		UI.h2("❓ Question du jour"),
		S.qstreak > 0 and UI.muted("🔥 " .. S.qstreak .. " jour" .. (S.qstreak > 1 and "s" or "") .. " de suite"),
		UI.text("<b>" .. q.q .. "</b>"),
	}
	for i, text in q.a do
		local state = if not done then nil elseif i == q.c then "ok" elseif i == S.qday.pick then "ko" else "off"
		table.insert(list, Common.answer(text, state, function()
			if App.ask("qday", i) and i == q.c then
				App.confetti()
			end
		end, true))
	end
	if done then
		table.insert(list, UI.muted((S.qday.ok and "✅ Bravo ! " or "❌ Raté. ") .. q.e .. " Reviens demain pour une nouvelle question."))
	end
	return UI.card(list, { Gap = 6 })
end

local function matches(a: any): boolean
	if filter == "index" or filter == "crypto" then
		if a.type ~= filter then
			return false
		end
	elseif filter == "fav" then
		if not table.find(App.S.favs, a.symbol) then
			return false
		end
	elseif filter ~= "all" and not table.find(a.idx or {}, filter) then
		return false
	end
	return query == "" or Util.fold(a.name .. " " .. a.symbol):find(Util.fold(query), 1, true) ~= nil
end

local function assetCard(a: any): any
	local ch, open = Logic.dayChg(a), Logic.isOpen(a)
	local fav = table.find(App.S.favs, a.symbol) ~= nil
	local kind = if a.type == "index" then "Indice" elseif a.type == "crypto" then "Crypto" elseif a.idx and #a.idx > 0 then table.concat(a.idx, " · ") else a.region
	local star = UI.button(fav and "⭐" or "☆", function()
		App.act("fav", a.symbol)
	end, { Style = "link" })
	star.Name = "Star"
	star.AnchorPoint, star.Position = Vector2.new(1, 0), UDim2.fromScale(1, 0)
	local spark = Chart.spark(App.session(a), 90, 36, a.prevClose)
	spark.AnchorPoint, spark.Position = Vector2.new(1, 1), UDim2.fromScale(1, 1)
	local card = UI.clickCard({
		UI.new("Frame", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y }, {
			UI.col(0, { UI.text(Util.escape(a.name), { FontFace = UI.bold }), UI.muted(Util.escape(a.symbol) .. " · " .. kind, { TextSize = UI.S.tiny }) }, { Size = UDim2.new(1, -36, 0, 0) }),
			star,
		}),
		App.S.positions[a.symbol] and UI.badge("En portefeuille", C.lilac, Color3.fromHex("2f2a66")),
		UI.new("Frame", { Size = UDim2.new(1, 0, 0, 48) }, {
			UI.col(2, { UI.text(Util.price(a), { FontFace = UI.heavy, TextSize = 21 }), UI.text(UI.tint("<b>" .. Util.pct(ch) .. "</b>", ch) .. " " .. UI.grey("aujourd'hui"), { TextSize = UI.S.small }) }, { Size = UDim2.new(1, -96, 0, 0) }),
			spark,
		}),
		UI.muted((open and "🟢 " or "⚪ ") .. Common.openText(a), { TextSize = UI.S.tiny }),
	}, function()
		App.openAsset(a.symbol)
	end)
	card.Name = "Asset"
	card:SetAttribute("Symbol", a.symbol)
	return card
end

local function renderGrid()
	local list = {}
	for _, a in App.M.D.assets do
		if matches(a) then
			table.insert(list, a)
		end
	end
	if sortBy == "up" or sortBy == "down" then
		table.sort(list, function(a, b)
			local x, y = Logic.dayChg(a), Logic.dayChg(b)
			if x == y then
				return a.symbol < b.symbol
			end
			return if sortBy == "up" then x > y else x < y
		end)
	elseif sortBy == "name" then
		table.sort(list, function(a, b)
			return Util.fold(a.name) < Util.fold(b.name)
		end)
	end
	if #list == 0 then
		UI.set(parts.grid, { UI.empty("🔎", filter == "fav" and "Aucun favori. Clique sur ☆ pour en ajouter." or "Aucun résultat.") })
		return
	end
	local cards = {}
	for i = 1, math.min(shown, #list) do
		cards[i] = assetCard(list[i])
	end
	UI.set(parts.grid, {
		UI.grid(math.max(1, App.contentWidth() // 262), 12, cards),
		#list > shown and UI.row(0, {
			UI.button("Afficher plus (" .. (#list - shown) .. " autres)", function()
				shown += PAGE
				renderGrid()
			end),
		}, { Align = Enum.HorizontalAlignment.Center }),
	})
end

local function renderTools()
	local chips = {}
	for _, f in FILTERS do
		table.insert(chips, UI.button(f[2], function()
			filter, shown = f[1], PAGE
			renderTools()
			renderGrid()
		end, { Style = filter == f[1] and "chipOn" or "chip", Small = true }))
	end
	table.insert(chips, App.select(SORTS, sortBy, function(v)
		sortBy, shown = v, PAGE
		renderTools()
		renderGrid()
	end))
	UI.set(parts.chips, chips)
end

local function renderTop()
	UI.set(parts.top, { welcome(), strip() })
	UI.set(parts.movers, { movers() })
end

function View.mount(body: any)
	if not App.M then
		UI.set(body, { UI.empty("⏳", App.error and "Impossible de charger les prix pour l'instant (" .. Util.escape(App.error) .. "). Nouvel essai dans une minute…" or "Chargement des prix…") })
		parts = {}
		return
	end
	-- La case de recherche n'est créée qu'une fois : la redessiner ferait perdre ce qu'on est en train d'écrire
	parts = { top = UI.col(14, {}), movers = UI.col(0, {}), chips = UI.row(6, {}), grid = UI.col(12, {}) }
	local search = UI.input(query, "🔎 Rechercher (ex : Apple, LVMH)", function(text)
		query, shown = text:match("^%s*(.-)%s*$") :: string, PAGE
		renderGrid()
	end)
	search.Name = "Search"
	renderTop()
	renderTools()
	renderGrid()
	UI.set(body, {
		parts.top, parts.chips, search,
		UI.box({ UI.text("💡 <b>Conseil :</b> " .. tipText, { TextSize = UI.S.small }) }, C.card, { Stroke = C.line }),
		parts.movers, parts.grid,
	})
end

function View.update(body: any)
	if not parts.top or not App.M then
		View.mount(body)
		return
	end
	renderTop()
	renderGrid()
end

return View

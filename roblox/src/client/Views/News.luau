-- Onglet Actus : sujets du moment, actualités et calendrier des grands rendez-vous.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Client = script.Parent.Parent
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Content = require(Shared.Content)
local Util = require(Shared.Util)
local App = require(Client.App)
local Common = require(Client.Common)
local UI = require(Client.UI)

local C = UI.C
local View = {}

local data: any, loadedAt = nil, -math.huge
local loading = false
local opened: { [string]: boolean } = {}

local function events(): { any }
	local today = Util.dayKey(os.time())
	local limit = Util.dayKey(os.time() + 21 * 86400)
	local list = table.clone(Content.events)
	-- Emploi américain : en général le 1er vendredi du mois à 14h30
	local now = os.date("*t") :: any
	for k = 0, 1 do
		local month = now.month + k
		local t = os.time({ year = now.year + (month - 1) // 12, month = (month - 1) % 12 + 1, day = 1, hour = 12 })
		while (os.date("!*t", t) :: any).wday ~= 6 do
			t += 86400
		end
		if (os.date("!*t", t) :: any).day <= 2 then
			t += 7 * 86400
		end
		table.insert(list, { d = os.date("!%Y-%m-%d", t), h = "14:30", type = "emploi", t = "Chiffres de l'emploi aux États-Unis (date habituelle)", ic = "👷" })
	end
	for sym, d in data and data.earnings or {} do
		local a = App.M and App.M.BY[sym]
		if a then
			table.insert(list, { d = d, type = "resultats", t = "Résultats de " .. Util.escape(a.name), ic = "📊", sym = sym })
		end
	end
	local out = {}
	for _, e in list do
		if e.d >= today and e.d <= limit then
			table.insert(out, e)
		end
	end
	table.sort(out, function(a, b)
		if a.d ~= b.d then
			return a.d < b.d
		elseif (a.sym == nil) ~= (b.sym == nil) then
			return a.sym == nil
		end
		return a.t < b.t
	end)
	return out
end

local function calendar(): any
	local list: { any } = { UI.head("📅 À venir", "3 prochaines semaines · clique pour comprendre") }
	local last = ""
	for _, e in events() do
		if e.d ~= last then
			last = e.d
			table.insert(list, UI.text(Util.date(Util.isoNoon(e.d), "wdmon"), { FontFace = UI.heavy, TextColor3 = C.accent2, TextSize = UI.S.small }))
		end
		local own = e.sym and App.S.positions[e.sym] ~= nil
		local key = e.d .. e.t
		local parts = {
			UI.text(e.ic .. "  <b>" .. e.t .. "</b>" .. (e.h and "  " .. UI.grey(e.h) or ""), { TextSize = UI.S.small }),
			own and UI.badge("dans ton portefeuille", C.lilac, Color3.fromHex("2f2a66")),
		}
		if opened[key] then
			table.insert(parts, UI.muted(Content.eventHelp[e.type]))
			if e.sym then
				table.insert(parts, UI.button("Voir la fiche →", function()
					App.openAsset(e.sym)
				end, { Style = "link", Small = true }))
			end
		end
		local card = UI.clickCard(parts, function()
			opened[key] = not opened[key]
			App.refresh()
		end, { Color = C.bg, Corner = 10, Pad = 10, PadY = 8, Stroke = own and C.accent or nil })
		card.Name = "Event"
		table.insert(list, card)
	end
	if #list == 1 then
		table.insert(list, UI.empty(nil, "Pas de grand rendez-vous prévu dans les 3 prochaines semaines."))
	end
	return UI.card(list, { Gap = 6 })
end

local function hot(): any
	local count = {}
	for _, list in { data.market, data.companies } do
		for _, x in list do
			for _, t in x.tags do
				if Content.tags[t] then
					count[t] = (count[t] or 0) + 1
				end
			end
		end
	end
	local ids = Util.sortedKeys(count)
	table.sort(ids, function(a, b)
		if count[a] == count[b] then
			return a < b
		end
		return count[a] > count[b]
	end)
	if #ids == 0 then
		return nil
	end
	local cards = {}
	for i = 1, math.min(4, #ids) do
		local t, n = Content.tags[ids[i]], count[ids[i]]
		table.insert(cards, UI.box({ UI.text(t.ic .. " <b>" .. t.n .. "</b> " .. UI.grey(n .. " info" .. (n > 1 and "s" or ""))), UI.text(t.e, { TextSize = UI.S.small }) }))
	end
	return UI.card({ UI.head("🔥 Les sujets du moment"), UI.grid(App.wide() and 4 or App.width >= 560 and 2 or 1, 10, cards) })
end

local function section(title: string, side: string?, list: { any }, empty: string, showAsset: boolean): any
	local out: { any } = { UI.head(title, side) }
	for _, x in list do
		table.insert(out, Common.news(x, showAsset))
	end
	if #list == 0 then
		table.insert(out, UI.empty(nil, empty))
	end
	return UI.card(out, { Gap = 8 })
end

local function load()
	if loading then
		return
	end
	loading = true
	task.spawn(function()
		local res = App.ask("news")
		loading = false
		if res then
			data, loadedAt = res, os.clock()
		else
			loadedAt = os.clock() - 280 -- nouvel essai dans 20 secondes
		end
		if App.view == "actus" then
			App.refresh()
		end
	end)
end

function View.mount(body: any)
	if App.M and os.clock() - loadedAt > 300 then
		load()
	end
	local head = UI.card({
		UI.h1("📰 Les infos qui font bouger les cours"),
		UI.text("Le calendrier des grands rendez-vous et les dernières actualités, en français. Chaque info a une <b>étiquette</b> : clique dessus pour savoir comment ce genre de nouvelle fait souvent bouger les prix."),
		UI.muted("Rappel : le marché réagit à la <b>surprise</b>. Une bonne nouvelle déjà attendue peut faire baisser un cours !"),
		UI.button("Lire la leçon →", function()
			App.views.apprendre.openLesson("infos")
			App.go("apprendre")
		end, { Style = "link", Small = true }),
	})
	if not data then
		UI.set(body, { head, UI.empty("⏳", "Chargement des actualités…"), calendar() })
		return
	end
	local left = UI.col(14, {
		data.hasMine and section("💼 Infos sur tes actions et favoris", nil, data.mine, "Pas d'info récente sur tes actions.", true),
		section("🗞️ Le marché en ce moment", data.updated and "mis à jour " .. Util.ago(data.updated), data.market, "Aucune actualité pour l'instant.", false),
		section("🏢 Dernières infos des entreprises", nil, data.companies, "Aucune actualité pour l'instant.", true),
	})
	UI.set(body, {
		head,
		data.err and UI.warnbox("Les actualités ne sont pas disponibles pour l'instant. Reviens dans quelques minutes."),
		hot(),
		if App.wide() then UI.cols({ 3, 2 }, 16, { left, calendar() }) else UI.col(14, { calendar(), left }),
		UI.muted("Titres : Google Actualités, passés par le filtre de Roblox. Dates des résultats : Yahoo Finance. Dates BCE et Fed : sites officiels.", { TextXAlignment = Enum.TextXAlignment.Center }),
	})
end

View.update = View.mount

return View

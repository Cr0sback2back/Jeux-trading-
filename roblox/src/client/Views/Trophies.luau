-- Onglet Trophées : trophées, classement des joueurs et réglages.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local Client = script.Parent.Parent
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Trophies = require(Shared.Trophies)
local Util = require(Shared.Util)
local App = require(Client.App)
local UI = require(Client.UI)

local C = UI.C
local View = {}

local board: any, loadedAt = nil, -math.huge
local amount = Config.START_CASH
local MEDALS = { "🥇", "🥈", "🥉" }

local function trophies(): any
	local cards, n = {}, 0
	for _, t in Trophies.LIST do
		local got = App.S.trophies[t.id] ~= nil
		if got then
			n += 1
		end
		local fade = got and 0 or 0.55
		local card = UI.box({ UI.cols({ 1, 4.5 }, 8, {
			UI.text(t.ic, { TextSize = 28, TextTransparency = fade }),
			UI.col(2, { UI.text(t.t, { FontFace = UI.bold, TextTransparency = fade }), UI.muted(t.d, { TextTransparency = fade }) }),
		}, Enum.ItemLineAlignment.Center) }, got and Color3.fromHex("33303d") or C.card, { Stroke = got and C.warn or C.line })
		table.insert(cards, card)
	end
	return UI.card({ UI.head("🏆 Trophées", n .. " / " .. #Trophies.LIST .. " débloqués"), UI.grid(math.max(1, App.contentWidth() // 250), 10, cards) })
end

local function leaderboard(): any
	local list: { any } = { UI.head("🏅 Classement des joueurs") }
	if not board then
		table.insert(list, UI.muted("Chargement…"))
	elseif #board.rows == 0 then
		table.insert(list, UI.empty(nil, board.ok and "Personne n'est encore classé. Le classement se met à jour quelques minutes après le début d'une partie." or "Classement indisponible pour l'instant. Il fonctionne une fois le jeu publié sur Roblox."))
	else
		local rows = {}
		for i, r in board.rows do
			table.insert(rows, {
				cells = { "<b>" .. (MEDALS[i] or tostring(i)) .. "</b>", "<b>" .. Util.escape(r.name) .. "</b>", "<b>" .. UI.tint(Util.pct(r.perf), r.perf) .. "</b>", Util.eur(r.value) },
				color = r.id == (Players.LocalPlayer :: Player).UserId and Color3.fromHex("2c2a5c") or nil,
			})
		end
		table.insert(list, UI.table({ { "#", 0.5 }, { "Joueur", 2 }, { "Performance", 1.3, "right" }, { "Portefeuille", 1.4, "right" } }, rows, false))
		table.insert(list, UI.muted("Classé selon le % gagné depuis le début de la partie (pour être juste, peu importe la somme de départ). Mis à jour toutes les quelques minutes."))
	end
	return UI.card(list)
end

local function settings(): any
	local choices = {}
	for _, v in Config.START_CHOICES do
		table.insert(choices, { v, Util.eur(v, 0) })
	end
	return UI.card({
		UI.head("⚙️ Réglages"),
		UI.toggle(App.S.settings.fees, "Frais de courtage réalistes (0,1 %, minimum 1 €)", function(v)
			App.act("fees", v)
		end),
		UI.row(8, {
			UI.inline("Recommencer une partie avec"),
			App.select(choices, amount, function(v)
				amount = v
				App.refresh()
			end),
			UI.button("Recommencer à zéro", function()
				App.confirm("Tout effacer et recommencer avec " .. Util.eur(amount, 0) .. " ? (tes leçons et ton quiz sont conservés)", "Recommencer", function()
					App.act("reset", amount)
				end)
			end, { Style = "danger" }),
		}),
		UI.muted(App.persistent and "☁️ Ta partie est sauvegardée automatiquement avec ton compte Roblox : tu la retrouves sur ton téléphone, ton ordinateur ou ta console."
			or "⚠️ Mode test : le jeu n'est pas encore publié, ta partie ne sera pas sauvegardée."),
	})
end

function View.mount(body: any)
	if os.clock() - loadedAt > 60 then
		loadedAt = os.clock()
		task.spawn(function()
			board = App.ask("leaderboard") or board or { rows = {}, ok = false }
			if App.view == "trophees" then
				App.refresh()
			end
		end)
	end
	UI.set(body, {
		trophies(), leaderboard(), settings(),
		UI.muted("BourseLab est un jeu éducatif. Aucun argent réel n'est utilisé et rien ici n'est un conseil en investissement. Prix fournis par Yahoo Finance, avec un léger retard.", { TextXAlignment = Enum.TextXAlignment.Center }),
	})
end

View.update = View.mount

return View

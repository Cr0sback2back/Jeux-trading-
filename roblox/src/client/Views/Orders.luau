-- Onglet Ordres : alertes, ordres en attente et historique.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Client = script.Parent.Parent
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Logic = require(Shared.Logic)
local Util = require(Shared.Util)
local App = require(Client.App)
local UI = require(Client.UI)

local C = UI.C
local View = {}

local TYPE_NAME = { market = "Au marché (attend l'ouverture)", limit = "À cours limité", stop = "Stop-loss", trail = "Stop suiveur" }
local PAGE = 30
local shown = PAGE

local function nameOf(sym: string): string
	local a = App.M and App.M.BY[sym]
	return Util.escape(a and a.name or sym)
end

local function sideColor(side: string): number
	return if side == "buy" or side == "cover" or side == "div" then 1 else -1
end

local function alerts(): any
	local S, BY = App.S, App.M and App.M.BY or {}
	local cfg = S.alertCfg
	local list = {
		UI.head("🔔 Alertes", "pour ne rien rater quand ça bouge"),
		UI.toggle(cfg.on, "M'alerter quand une action que je possède bouge beaucoup dans la journée", function(v)
			App.act("alertCfg", "on", v)
		end),
		UI.row(8, {
			UI.inline("Seuil : plus de", { TextSize = UI.S.small }),
			App.select({ { 3, "3 %" }, { 5, "5 %" }, { 10, "10 %" } }, cfg.pct, function(v)
				App.act("alertCfg", "pct", v)
			end),
		}),
		UI.toggle(cfg.favs, "Aussi pour mes ⭐ favoris", function(v)
			App.act("alertCfg", "favs", v)
		end),
		UI.muted("Le jeu vérifie les prix toutes les minutes tant qu'il est ouvert. Quand tu reviens après une absence, les alertes du jour s'affichent aussitôt."),
	}
	if #S.priceAlerts > 0 then
		table.insert(list, UI.text("<b>🎯 Mes alertes de prix</b>", { TextSize = UI.S.small }))
		for _, x in S.priceAlerts do
			local a = BY[x.sym]
			table.insert(list, UI.cols({ 0.75, 0.25 }, 8, {
				UI.text("<b>" .. nameOf(x.sym) .. "</b> " .. (x.dir == "above" and "au-dessus de " or "en dessous de ") .. (a and Util.price(a, x.px) .. " " .. UI.grey("(actuellement " .. Util.price(a) .. ")") or tostring(x.px)), { TextSize = UI.S.small }),
				UI.button(if App.mobile() then "×" else "Supprimer", function()
					App.act("delAlert", x.id)
				end, { Style = "danger", Small = true, Full = true }),
			}))
		end
	else
		table.insert(list, UI.muted("💡 Pour être prévenu à un prix précis, ouvre la fiche d'une action : en bas de la case d'achat, « M'alerter si le prix passe ».") )
	end
	table.insert(list, UI.text("<b>Dernières alertes</b>", { TextSize = UI.S.small }))
	for i = 1, math.min(15, #S.alertLog) do
		local x = S.alertLog[i]
		table.insert(list, UI.clickCard({ UI.text(Util.escape(x.text), { TextSize = UI.S.small }), UI.muted(Util.date(x.t, "short"), { TextSize = UI.S.tiny }) }, function()
			if BY[x.sym] then
				App.openAsset(x.sym)
			end
		end, { Color = C.bg, Corner = 10, Pad = 10, Gap = 2 }))
	end
	if #S.alertLog == 0 then
		table.insert(list, UI.muted("Aucune alerte pour l'instant."))
	end
	return UI.card(list)
end

local function pending(): any
	local rows = {}
	for _, o in App.S.orders do
		local a = App.M and App.M.BY[o.sym]
		local trigger = "—"
		if a and o.type == "trail" then
			trigger = Util.price(a, Logic.trailTrigger(o)) .. "\n" .. UI.grey("−" .. Util.num(o.trail * 100, 1) .. " % sous le plus haut")
		elseif a and o.limit then
			trigger = Util.price(a, o.limit)
		end
		table.insert(rows, { cells = {
			Util.date(o.created, "short"),
			"<b>" .. nameOf(o.sym) .. "</b>\n" .. UI.tint(Logic.SIDE[o.side], sideColor(o.side)),
			TYPE_NAME[o.type],
			Util.qty(o.qty),
			trigger,
			a and Util.price(a) or "—",
			UI.button("Annuler", function()
				App.act("cancelOrder", o.id)
			end, { Style = "danger", Small = true, Full = true }),
		} })
	end
	return UI.card({
		UI.head("Ordres en attente", "exécutés automatiquement quand le prix est atteint"),
		if #rows == 0
			then UI.empty(nil, "Aucun ordre en attente.\nAstuce : dans la fiche d'un actif, choisis « Limite », « Stop » ou « Suiveur » pour programmer un ordre.")
			else UI.table({ { "Date", 1.2, nil, true }, { "Actif", 1.5 }, { "Type", 1.4, nil, true }, { "Quantité", 0.9, "right", true }, { "Déclencheur", 1.4, "right" }, { "Cours", 1.1, "right", true }, { "", 1 } }, rows, App.mobile()),
	})
end

local function history(): any
	local rows = {}
	local all = App.S.history
	for i = 1, math.min(shown, #all) do
		local h = all[i]
		local a = App.M and App.M.BY[h.sym]
		local div = h.side == "div"
		local label = if div then (h.pnl >= 0 and "💶 Dividende reçu" or "💸 Dividende payé") else Logic.SIDE[h.side]
		table.insert(rows, { cells = {
			Util.date(h.t, "short"),
			"<b>" .. nameOf(h.sym) .. "</b>",
			UI.tint(label, sideColor(h.side)) .. "\n" .. UI.grey(Util.escape(h.reason)),
			Util.qty(h.qty),
			if div then Util.eur(h.px) .. "/action" elseif a then Util.price(a, h.native) else Util.eur(h.px),
			Util.eur(div and math.abs(h.pnl) or h.qty * h.px),
			Util.eur(h.fee),
			if h.pnl then UI.tint(Util.plus(h.pnl), h.pnl) else "—",
		} })
	end
	return UI.card({
		UI.head("Historique des opérations"),
		if #rows == 0
			then UI.empty("📜", "Aucune opération pour l'instant.")
			else UI.table({ { "Date", 1.2, nil, true }, { "Actif", 1.3 }, { "Opération", 1.9 }, { "Quantité", 0.8, "right", true }, { "Prix", 1.1, "right", true }, { "Montant", 1.1, "right" }, { "Frais", 0.8, "right", true }, { "Gain réalisé", 1.1, "right", true } }, rows, App.mobile()),
		#all > shown and UI.button("Afficher plus", function()
			shown += PAGE
			App.refresh()
		end),
	})
end

function View.mount(body: any)
	UI.set(body, { alerts(), pending(), history() })
	if App.S.alertUnread > 0 then
		App.act("alertsSeen")
	end
end

View.update = View.mount

return View

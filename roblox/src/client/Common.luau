-- Morceaux d'interface utilisés par plusieurs écrans.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Content = require(Shared.Content)
local Logic = require(Shared.Logic)
local Util = require(Shared.Util)
local App = require(script.Parent.App)
local UI = require(script.Parent.UI)

local C = UI.C
local Common = {}

function Common.openText(a: any): string
	if a.type == "crypto" then
		return "Ouvert 24h/24, 7j/7"
	elseif Logic.isOpen(a) then
		return "Ouvert · ferme à " .. Util.date(a.open["end"], "hm")
	end
	local n = Logic.nextOpen(a)
	if not n then
		return "Fermé"
	end
	local today = Util.dayKey(n) == Util.dayKey(os.time())
	return "Fermé · rouvre " .. (today and "aujourd'hui" or Util.date(n, "wd")) .. " à " .. Util.date(n, "hm")
end

-- Petite ligne « nom … variation » qui ouvre la fiche
function Common.member(a: any): any
	local ch = Logic.dayChg(a)
	local b = UI.clickCard({ UI.kv(Util.escape(a.name), UI.tint(Util.pct(ch), ch), { Share = 0.62 }) }, function()
		App.openAsset(a.symbol)
	end, { Color = C.bg, Corner = 10, Pad = 10, PadY = 7 })
	b.Name = "Member"
	return b
end

-- Réponse de quiz. state : nil (à choisir), "ok", "ko" ou "off"
function Common.answer(text: string, state: string?, onClick: () -> (), small: boolean?): any
	local color = if state == "ok" then Color3.fromHex("17383f") elseif state == "ko" then Color3.fromHex("3a1f44") else C.card
	local border = if state == "ok" then C.up elseif state == "ko" then C.down else C.line
	local card = UI.clickCard({ UI.text(text, { TextSize = small and UI.S.small or UI.S.base }) }, function()
		if not state then
			onClick()
		end
	end, { Color = color, Stroke = border, Corner = 12, Pad = 12, PadY = small and 8 or 12 })
	card.Name = "Answer"
	return card
end

function Common.kpi(label: string, value: string, sub: any?, main: boolean?, color: Color3?): any
	return UI.card({
		UI.muted(label, { FontFace = UI.bold }),
		UI.text(value, { FontFace = UI.heavy, TextSize = UI.S.big, TextColor3 = color }),
		if type(sub) == "string" then UI.text(sub, { TextSize = UI.S.small }) else sub,
	}, { Gap = 2, From = main and Color3.fromHex("3b3585") or nil, To = main and Color3.fromHex("174562") or nil })
end

-- Les liens vers les médias sont interdits dans Roblox : cliquer sur un titre explique ce qu'il change pour la bourse
local read: { [string]: boolean } = {}

function Common.news(x: any, showAsset: boolean?): any
	local a = showAsset and x.sym and App.M.BY[x.sym]
	local meta = {}
	if a then
		local chip = UI.button(Util.escape(a.name), function()
			App.openAsset(a.symbol)
		end, { Style = "ghost", Small = true })
		chip.TextSize = UI.S.tiny
		chip.UIPadding.PaddingTop, chip.UIPadding.PaddingBottom = UDim.new(0, 2), UDim.new(0, 2)
		table.insert(meta, chip)
	end
	table.insert(meta, UI.inline(Util.escape(x.s) .. " · " .. Util.ago(x.d), { TextSize = UI.S.tiny, TextColor3 = C.muted }))
	for _, t in x.tags do
		table.insert(meta, App.tag(t))
	end
	local card
	card = UI.clickCard({ UI.text(Util.escape(x.t), { FontFace = UI.bold, TextSize = 16 }), UI.row(6, meta) }, function()
		local t = Content.tags[x.tags[1] or ""]
		App.showTip(card, "Pourquoi ça compte ?", if t then t.ic .. " " .. t.e else "Le marché réagit à la surprise : demande-toi si cette info change vraiment l'avenir de l'entreprise, ou si elle était déjà attendue.")
		if not read[x.t] then
			read[x.t] = true
			App.act("newsRead")
		end
	end, { Color = C.bg, Corner = 10, Pad = 10, PadY = 8 })
	card.Name = "News"
	return card
end

return Common

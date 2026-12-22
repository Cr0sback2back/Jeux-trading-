-- Onglet Portefeuille : valeur totale, comparaison au marché, évolution, répartition, positions.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Client = script.Parent.Parent
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Logic = require(Shared.Logic)
local Util = require(Shared.Util)
local App = require(Client.App)
local Chart = require(Client.Chart)
local Common = require(Client.Common)
local UI = require(Client.UI)

local C = UI.C
local View = {}

local function benchRow(name: string, p: number, max: number, mine: boolean): any
	local half = math.abs(p) / max * 0.5
	local bar = UI.new("Frame", { Size = UDim2.new(1, 0, 0, 10), BackgroundColor3 = C.bg }, {
		UI.corner(5),
		UI.new("Frame", { Position = UDim2.fromScale(p >= 0 and 0.5 or 0.5 - half, 0), Size = UDim2.fromScale(half, 1), BackgroundColor3 = p >= 0 and C.up or C.down }, { UI.corner(5) }),
		UI.new("Frame", { Position = UDim2.new(0.5, 0, 0, -3), Size = UDim2.new(0, 1, 1, 6), BackgroundColor3 = C.muted }),
	})
	return UI.cols({ 1, 4, 1 }, 10, {
		UI.text(name, { FontFace = mine and UI.heavy or UI.regular }),
		bar,
		UI.text(UI.tint(Util.pct(p), p), { FontFace = UI.bold, TextXAlignment = Enum.TextXAlignment.Right }),
	}, Enum.ItemLineAlignment.Center)
end

local function bench(perf: number): any
	local S, M = App.S, App.M
	local rows, beat = { { "Toi", perf } }, true
	for _, r in { { "^FCHI", "CAC 40" }, { "^GSPC", "S&amp;P 500" } } do
		if S.refs[r[1]] and M.BY[r[1]] then
			local p = M.BY[r[1]].price / S.refs[r[1]] - 1
			table.insert(rows, { r[2], p })
			beat = beat and perf > p
		end
	end
	beat = beat and #rows > 1
	local max = 0.02
	for _, r in rows do
		max = math.max(max, math.abs(r[2]))
	end
	local days = (os.time() - S.created) // 86400
	local list = { UI.head("🏁 Est-ce que tu bats le marché ?", "depuis le début de ta partie (" .. (days > 0 and days .. " jour" .. (days > 1 and "s" or "") or "aujourd'hui") .. ")") }
	for i, r in rows do
		table.insert(list, benchRow(r[1], r[2], max, i == 1))
	end
	table.insert(list, UI.muted(
		if #S.history == 0
			then "Achète tes premiers actifs pour entrer dans la course !"
			elseif beat then "🎉 Pour l'instant, tu fais mieux que le marché. Sur la durée, même la plupart des professionnels n'y arrivent pas !"
			else "Le marché fait mieux que toi pour l'instant. Normal : battre un indice est très difficile, c'est pour ça que beaucoup d'investisseurs achètent simplement l'indice."
	))
	return UI.card(list)
end

-- Positions triées de la plus grosse à la plus petite
local function held(list: any): { any }
	local out = {}
	for sym, p in list do
		local a = App.M.BY[sym]
		if a then
			table.insert(out, { a = a, p = p, val = p.qty * Logic.priceEUR(App.M, a) })
		end
	end
	table.sort(out, function(x, y)
		if x.val == y.val then
			return x.a.symbol < y.a.symbol
		end
		return x.val > y.val
	end)
	return out
end

local function allocation(pos: { any }, total: number): any
	local list, parts = {}, {}
	for i, x in pos do
		table.insert(parts, { label = Util.escape(x.a.name), v = x.val, color = UI.PALETTE[(i - 1) % #UI.PALETTE + 1] })
	end
	local biggest = parts[1] and parts[1].v / total or 0
	table.insert(parts, { label = "Argent disponible", v = App.S.cash, color = C.cash })
	table.insert(list, UI.row(8, { UI.inline("Répartition", { TextSize = UI.S.h2, FontFace = UI.bold }), App.term("Diversification") }))
	table.insert(list, Chart.donut(parts, Util.eur(total, 0)))
	for _, p in parts do
		table.insert(list, UI.cols({ 0.07, 0.65, 0.28 }, 6, {
			UI.new("Frame", { Size = UDim2.fromOffset(0, 11), BackgroundColor3 = p.color }, { UI.corner(3) }),
			UI.text(p.label, { TextSize = UI.S.small }),
			UI.text(Util.num(p.v / total * 100, 1) .. " %", { TextSize = UI.S.small, FontFace = UI.bold, TextXAlignment = Enum.TextXAlignment.Right }),
		}, Enum.ItemLineAlignment.Center))
	end
	if #pos == 0 then
		table.insert(list, UI.warnbox("Tu n'as encore rien acheté. Va dans <b>Marchés</b> pour investir !"))
	elseif biggest > 0.5 then
		table.insert(list, UI.warnbox("⚠️ Plus de la moitié de ton argent est sur un seul actif. C'est risqué : pense à diversifier."))
	elseif #pos >= 5 then
		table.insert(list, UI.box({ UI.text("👍 Bien joué, ton portefeuille est diversifié.", { TextSize = UI.S.small, TextColor3 = C.green }) }, Color3.fromHex("16303c")))
	else
		table.insert(list, UI.warnbox("💡 Avec " .. #pos .. " actif(s), tu es encore peu diversifié. Les pros répartissent sur plusieurs entreprises et pays."))
	end
	return UI.card(list, { Gap = 8 })
end

local function positions(pos: { any }, shorts: { any }): any
	local rows = {}
	local function push(x: any, short: boolean)
		local cost = if short then x.p.proceeds else x.p.cost
		local pnl = if short then cost - x.val else x.val - cost
		local minus = short and "−" or ""
		local ch = Logic.dayChg(x.a)
		table.insert(rows, {
			onClick = function()
				App.openAsset(x.a.symbol)
			end,
			cells = {
				"<b>" .. Util.escape(x.a.name) .. "</b>" .. (short and " 📉" or "") .. "\n" .. UI.grey(short and "à découvert" or Util.escape(x.a.symbol)),
				minus .. Util.qty(x.p.qty),
				Util.eur(cost / x.p.qty) .. (short and "\n" .. UI.grey("vendu à") or ""),
				Util.price(x.a),
				"<b>" .. minus .. Util.eur(x.val) .. "</b>",
				UI.tint("<b>" .. Util.plus(pnl) .. "</b>\n" .. Util.pct(pnl / cost), pnl),
				UI.tint(Util.pct(ch), ch),
			},
		})
	end
	for _, x in pos do
		push(x, false)
	end
	for _, x in shorts do
		push(x, true)
	end
	local head = UI.row(8, { UI.inline("Mes positions", { TextSize = UI.S.h2, FontFace = UI.bold }), App.term("Position"), App.term("PRU", "PRU ?") })
	if #rows == 0 then
		return UI.card({ head, UI.empty("💼", "Aucune position pour l'instant.", UI.button("Explorer les marchés", function()
			App.go("marche")
		end, { Style = "primary" })) })
	end
	return UI.card({
		head,
		UI.table({ { "Actif", 2.2 }, { "Quantité", 1, "right", true }, { "PRU", 1.2, "right", true }, { "Cours", 1.3, "right", true }, { "Valeur", 1.4, "right" }, { "+/- value", 1.4, "right" }, { "Jour", 1, "right", true } }, rows, App.mobile()),
		UI.muted("Clique sur une ligne pour acheter plus, vendre, racheter ou poser un stop-loss. Les valeurs des actifs étrangers sont converties en euros."
			.. (#shorts > 0 and " Une vente à découvert est une dette : tu devras racheter les actions, donc sa valeur compte en négatif." or "")),
	})
end

function View.mount(body: any)
	local S, M = App.S, App.M
	if not M then
		UI.set(body, { UI.empty("⏳", "Chargement des prix…") })
		return
	end
	local hv, sv = Logic.holdingsValue(S, M), Logic.shortsValue(S, M)
	local v = S.cash + hv - sv
	local gain = v - S.start
	local pos, shorts = held(S.positions), held(S.shorts)
	local latent = 0
	for _, x in pos do
		latent += x.val - x.p.cost
	end
	for _, x in shorts do
		latent += x.p.proceeds - x.val
	end
	local kpis = {
		Common.kpi("Valeur totale", Util.eur(v), UI.tint("<b>" .. Util.plus(gain) .. " (" .. Util.pct(gain / S.start) .. ")</b>", gain) .. " depuis le début", true),
		Common.kpi("💵 Argent disponible", Util.eur(S.cash), UI.grey("pour acheter")),
		Common.kpi("📦 Investi (valeur actuelle)", Util.eur(hv), UI.grey(#pos .. " position(s)" .. (sv > 0 and " · à découvert : −" .. Util.eur(sv) or ""))),
		Common.kpi("Gains latents · réalisés", Util.plus(latent),
			"Réalisés : <b>" .. UI.tint(Util.plus(S.realized), S.realized) .. "</b> · Frais payés : " .. Util.eur(S.fees)
				.. (S.divTotal ~= 0 and " · Dividendes : <b>" .. UI.tint(Util.plus(S.divTotal), S.divTotal) .. "</b>" or ""), false, UI.sign(latent)),
	}
	local snaps = table.clone(S.snaps)
	table.insert(snaps, { os.time(), v })
	local chart = UI.card({
		UI.head("Évolution de ton portefeuille", "enregistrée à chaque visite"),
		Chart.line(#S.snaps > 1 and snaps or nil, { base = S.start, fmt = function(x)
			return Util.eur(x, 0)
		end }),
	})
	local alloc = allocation(pos, v)
	UI.set(body, {
		UI.grid(App.wide() and 4 or App.width >= 480 and 2 or 1, 12, kpis),
		bench(gain / S.start),
		if App.wide() then UI.cols({ 2, 1 }, 16, { chart, alloc }) else UI.col(14, { chart, alloc }),
		positions(pos, shorts),
	})
end

View.update = View.mount

return View

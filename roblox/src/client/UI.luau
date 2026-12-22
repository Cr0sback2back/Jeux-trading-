-- Boîte à outils d'interface : couleurs du site, textes, cartes, boutons, tableaux.
-- Tout est rangé par des UIListLayout, donc rien ne se chevauche quand la taille de l'écran change.
local UI = {}

local function hex(h: string): Color3
	return Color3.fromHex(h)
end

UI.C = {
	bg = hex("0b1020"), bg2 = hex("111832"), card = hex("151d3b"), card2 = hex("1b2550"), line = hex("26315f"),
	text = hex("e9edff"), muted = hex("93a0cf"), accent = hex("7c5cff"), accent2 = hex("22d3ee"),
	up = hex("22c55e"), down = hex("f43f5e"), warn = hex("f59e0b"), white = hex("ffffff"), dark = hex("04210f"),
	short = hex("b45309"), yellow = hex("fcd34d"), green = hex("86efac"), lilac = hex("cbbdff"), cash = hex("3a4577"),
}
UI.HEX = { up = "#22c55e", down = "#f43f5e", muted = "#93a0cf", accent2 = "#22d3ee" }
UI.PALETTE = { hex("7c5cff"), hex("22d3ee"), hex("22c55e"), hex("f59e0b"), hex("f43f5e"), hex("a855f7"), hex("14b8a6"), hex("eab308"), hex("3b82f6"), hex("ec4899") }
local C = UI.C

-- Tailles de texte
UI.S = { tiny = 13, small = 15, base = 17, h2 = 20, big = 26, h1 = 28, icon = 36 }

local FONT = "rbxasset://fonts/families/BuilderSans.json"
UI.regular = Font.new(FONT, Enum.FontWeight.Medium)
UI.bold = Font.new(FONT, Enum.FontWeight.Bold)
UI.heavy = Font.new(FONT, Enum.FontWeight.ExtraBold)

---------- Base ----------
-- Crée un élément. Les enfants sont affichés dans l'ordre de la liste ; « false » et nil sont ignorés.
function UI.new(class: string, props: { [string]: any }, children: { any }?): any
	local inst = Instance.new(class) :: any
	if inst:IsA("GuiObject") then
		inst.BorderSizePixel = 0
		inst.BackgroundTransparency = if props.BackgroundColor3 then 0 else 1
	end
	if inst:IsA("GuiButton") then
		inst.AutoButtonColor = false
	end
	for k, v in props do
		if k ~= "Parent" then
			inst[k] = v
		end
	end
	UI.fill(inst, children)
	if props.Parent then
		inst.Parent = props.Parent
	end
	return inst
end

function UI.fill(parent: Instance, children: { any }?)
	local order = 0
	for _, child in children or {} do
		if child then
			order += 1
			if child:IsA("GuiObject") and child.LayoutOrder == 0 then
				child.LayoutOrder = order
			end
			child.Parent = parent
		end
	end
end

-- Vide un conteneur en gardant ses décorations (marges, disposition…)
function UI.clear(parent: Instance)
	for _, child in parent:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
end

-- Quand on redessine un morceau d'écran, Roblox affiche les nouveaux boutons mais ignore les clics sur une partie d'entre eux.
-- Les retirer puis les remettre une image plus tard, quand ils ont leur taille, règle le problème.
function UI.settle(parent: Instance)
	if not (parent:FindFirstChildWhichIsA("GuiButton", true) or parent:FindFirstChildWhichIsA("TextBox", true)) then
		return
	end
	task.spawn(function()
		task.wait()
		if not parent.Parent then
			return -- page fermée entre-temps
		end
		for _, child in parent:GetChildren() do
			if child:IsA("GuiObject") then
				child.Parent = nil
				child.Parent = parent
			end
		end
	end)
end

function UI.set(parent: Instance, children: { any })
	UI.clear(parent)
	UI.fill(parent, children)
	UI.settle(parent)
end

function UI.corner(r: number): UICorner
	return UI.new("UICorner", { CornerRadius = UDim.new(0, r) })
end

function UI.stroke(color: Color3?, thickness: number?): UIStroke
	return UI.new("UIStroke", { Color = color or C.line, Thickness = thickness or 1, ApplyStrokeMode = Enum.ApplyStrokeMode.Border })
end

function UI.pad(x: number, y: number?): UIPadding
	local px, py = UDim.new(0, x), UDim.new(0, y or x)
	return UI.new("UIPadding", { PaddingLeft = px, PaddingRight = px, PaddingTop = py, PaddingBottom = py })
end

function UI.gradient(a: Color3, b: Color3, rotation: number?): UIGradient
	return UI.new("UIGradient", { Color = ColorSequence.new(a, b), Rotation = rotation or 90 })
end

function UI.list(gap: number?, horizontal: boolean?): UIListLayout
	return UI.new("UIListLayout", {
		Padding = UDim.new(0, gap or 0),
		SortOrder = Enum.SortOrder.LayoutOrder,
		FillDirection = if horizontal then Enum.FillDirection.Horizontal else Enum.FillDirection.Vertical,
		VerticalAlignment = if horizontal then Enum.VerticalAlignment.Center else Enum.VerticalAlignment.Top,
	})
end

---------- Texte ----------
-- Paragraphe sur toute la largeur, qui prend la hauteur qu'il lui faut. Accepte <b>, <font color>…
function UI.text(text: string, props: { [string]: any }?): any
	local p = props or {}
	local size = p.TextSize or UI.S.base
	local out: { [string]: any } = {
		Text = text, RichText = true, TextWrapped = true, TextSize = size, FontFace = UI.regular, TextColor3 = C.text, LineHeight = 1.1,
		TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top,
		AutomaticSize = Enum.AutomaticSize.Y, Size = UDim2.new(1, 0, 0, 0),
	}
	for k, v in p do
		out[k] = v
	end
	return UI.new("TextLabel", out)
end

function UI.muted(text: string, props: { [string]: any }?): any
	local p = table.clone(props or {})
	p.TextColor3 = p.TextColor3 or C.muted
	p.TextSize = p.TextSize or UI.S.small
	return UI.text(text, p)
end

function UI.h1(text: string): any
	return UI.text(text, { TextSize = UI.S.h1, FontFace = UI.heavy })
end

function UI.h2(text: string): any
	return UI.text(text, { TextSize = UI.S.h2, FontFace = UI.bold })
end

-- Texte qui prend juste sa place (pour les lignes)
function UI.inline(text: string, props: { [string]: any }?): any
	local p = table.clone(props or {})
	p.TextWrapped = false
	p.AutomaticSize = Enum.AutomaticSize.XY
	p.Size = UDim2.new()
	return UI.text(text, p)
end

function UI.tint(text: string, v: number): string
	if v == 0 then
		return text
	end
	return '<font color="' .. (v > 0 and UI.HEX.up or UI.HEX.down) .. '">' .. text .. "</font>"
end

function UI.grey(text: string): string
	return '<font color="' .. UI.HEX.muted .. '" size="' .. UI.S.small .. '">' .. text .. "</font>"
end

function UI.sign(v: number): Color3
	return if v > 0 then C.up elseif v < 0 then C.down else C.text
end

---------- Blocs ----------
function UI.col(gap: number, children: { any }, props: { [string]: any }?): any
	local p = table.clone(props or {})
	p.Size = p.Size or UDim2.new(1, 0, 0, 0)
	p.AutomaticSize = p.AutomaticSize or Enum.AutomaticSize.Y
	local f = UI.new("Frame", p, children)
	UI.list(gap).Parent = f
	return f
end

-- Ligne d'éléments qui passent à la ligne s'il n'y a plus de place
function UI.row(gap: number, children: { any }, props: { [string]: any }?): any
	local p = table.clone(props or {})
	local align = p.Align
	p.Align = nil
	p.Size = p.Size or UDim2.new(1, 0, 0, 0)
	p.AutomaticSize = p.AutomaticSize or Enum.AutomaticSize.Y
	local f = UI.new("Frame", p, children)
	local l = UI.list(gap, true)
	l.Wraps = true
	l.HorizontalAlignment = align or Enum.HorizontalAlignment.Left
	l.Parent = f
	return f
end

-- Colonnes de largeurs proportionnelles, ex : UI.cols({ 2, 1 }, 16, { gauche, droite })
function UI.cols(weights: { number }, gap: number, children: { any }, align: Enum.ItemLineAlignment?): any
	local total = 0
	for _, w in weights do
		total += w
	end
	for i, child in children do
		local share = weights[i] / total
		child.Size = UDim2.new(share, -gap * (#weights - 1) * share, child.Size.Y.Scale, child.Size.Y.Offset)
	end
	local f = UI.new("Frame", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y }, children)
	local l = UI.list(gap, true)
	l.VerticalAlignment = Enum.VerticalAlignment.Top
	l.ItemLineAlignment = align or Enum.ItemLineAlignment.Start
	l.Parent = f
	return f
end

-- Grille de n colonnes égales ; les cases d'une même ligne ont la même hauteur
function UI.grid(n: number, gap: number, children: { any }): any
	local rows, weights = {}, table.create(n, 1)
	for i = 1, #children, n do
		local cells = {}
		for k = i, i + n - 1 do
			table.insert(cells, children[k] or UI.new("Frame", { Size = UDim2.new() }))
		end
		table.insert(rows, UI.cols(weights, gap, cells, Enum.ItemLineAlignment.Stretch))
	end
	return UI.col(gap, rows)
end

-- Texte à gauche, valeur à droite
function UI.kv(left: string, right: string, props: { [string]: any }?): any
	local p = props or {}
	local share = p.Share or 0.55
	return UI.cols({ share, 1 - share }, 8, {
		UI.text(left, { TextSize = p.TextSize or UI.S.small, TextColor3 = p.LeftColor or C.text, FontFace = p.FontFace }),
		UI.text(right, { TextSize = p.TextSize or UI.S.small, TextXAlignment = Enum.TextXAlignment.Right, FontFace = p.FontFace or UI.bold }),
	})
end

function UI.line(): any
	return UI.new("Frame", { Size = UDim2.new(1, 0, 0, 1), BackgroundColor3 = C.line })
end

function UI.card(children: { any }, props: { [string]: any }?): any
	local p = table.clone(props or {})
	local gap, from, to, stroke, padding = p.Gap or 10, p.From or C.card, p.To or C.bg2, p.Stroke, p.Pad or 16
	p.Gap, p.From, p.To, p.Stroke, p.Pad = nil, nil, nil, nil, nil
	p.BackgroundColor3 = C.white
	local f = UI.col(gap, children, p)
	UI.gradient(from, to, 60).Parent = f
	UI.corner(16).Parent = f
	UI.stroke(stroke).Parent = f
	UI.pad(padding).Parent = f
	return f
end

-- Petit bloc de couleur unie (statistiques, conseils, avertissements…)
function UI.box(children: { any }, color: Color3?, props: { [string]: any }?): any
	local p = table.clone(props or {})
	local gap, stroke = p.Gap or 4, p.Stroke
	p.Gap, p.Stroke = nil, nil
	p.BackgroundColor3 = color or C.bg
	local f = UI.col(gap, children, p)
	UI.corner(10).Parent = f
	UI.pad(10, 8).Parent = f
	if stroke then
		UI.stroke(stroke).Parent = f
	end
	return f
end

function UI.warnbox(text: string): any
	return UI.box({ UI.text(text, { TextSize = UI.S.small, TextColor3 = C.yellow }) }, hex("2b2628"))
end

function UI.empty(icon: string?, text: string, extra: any?): any
	return UI.col(8, {
		icon and UI.text(icon, { TextSize = UI.S.icon, TextXAlignment = Enum.TextXAlignment.Center }),
		UI.muted(text, { TextXAlignment = Enum.TextXAlignment.Center, TextSize = UI.S.base }),
		extra and UI.row(8, { extra }, { Align = Enum.HorizontalAlignment.Center }),
	}, { Name = "Empty" })
end

function UI.head(title: string, side: any?): any
	return UI.row(10, {
		UI.inline(title, { TextSize = UI.S.h2, FontFace = UI.bold }),
		if type(side) == "string" then UI.inline(side, { TextSize = UI.S.small, TextColor3 = C.muted }) else side,
	})
end

function UI.progress(share: number): any
	local bar = UI.new("Frame", { BackgroundColor3 = C.white, Size = UDim2.fromScale(math.clamp(share, 0, 1), 1) }, { UI.corner(8), UI.gradient(C.accent, C.accent2, 0) })
	return UI.new("Frame", { Name = "Progress", BackgroundColor3 = C.bg, Size = UDim2.new(1, 0, 0, 8) }, { UI.corner(8), bar })
end

---------- Boutons ----------
local STYLES = {
	primary = { bg = C.accent, text = C.white },
	ghost = { bg = C.bg2, text = C.text, stroke = C.line },
	buy = { bg = C.up, text = C.dark },
	sell = { bg = C.down, text = C.white },
	danger = { bg = hex("341d3a"), text = C.down, stroke = hex("7a2a4c") },
	chip = { bg = C.card, text = C.muted, stroke = C.line, round = true },
	chipOn = { bg = C.accent, text = C.white, stroke = C.accent, round = true },
	seg = { bg = C.bg, text = C.muted },
	segOn = { bg = C.card2, text = C.text },
	shortOn = { bg = C.short, text = C.white },
	coverOn = { bg = C.accent, text = C.white },
	link = { bg = C.bg2, text = C.accent2, plain = true },
}

-- options : Style, Small, Full (toute la largeur), Soft (semi-transparent)
function UI.button(text: string, onClick: () -> (), options: { [string]: any }?): any
	local o = options or {}
	local st = STYLES[o.Style or "ghost"]
	local small = o.Small
	local b = UI.new("TextButton", {
		Name = "Button", Text = text, RichText = true, TextSize = small and UI.S.small or UI.S.base, FontFace = UI.bold, TextColor3 = st.text,
		BackgroundColor3 = st.bg, BackgroundTransparency = st.plain and 1 or 0,
		AutomaticSize = if o.Full then Enum.AutomaticSize.Y else Enum.AutomaticSize.XY,
		Size = if o.Full then UDim2.new(1, 0, 0, 0) else UDim2.new(), TextWrapped = o.Full or false,
		TextXAlignment = o.Align or Enum.TextXAlignment.Center,
	}, { UI.corner(st.round and 18 or 10), UI.pad(st.plain and 0 or (small and 11 or 16), st.plain and 2 or (small and 7 or 10)) })
	if st.stroke then
		UI.stroke(st.stroke).Parent = b
	end
	if o.Soft then
		b.TextTransparency = 0.45
		b.BackgroundTransparency = 0.45
	end
	local normal = b.BackgroundColor3
	b.MouseEnter:Connect(function()
		b.BackgroundColor3 = normal:Lerp(C.white, 0.1)
	end)
	b.MouseLeave:Connect(function()
		b.BackgroundColor3 = normal
	end)
	b.Activated:Connect(onClick)
	return b
end

function UI.segmented(items: { any }): any
	-- items : { { texte, actif, action, style actif, semi-transparent } }
	local cells = {}
	for _, it in items do
		table.insert(cells, UI.button(it[1], it[3], { Style = if it[2] then it[4] or "segOn" else "seg", Small = true, Full = true, Soft = it[5] }))
	end
	local f = UI.new("Frame", { BackgroundColor3 = C.bg, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y }, {
		UI.cols(table.create(#cells, 1), 2, cells),
		UI.corner(12),
		UI.pad(4),
	})
	return f
end

-- Carte sur laquelle on peut cliquer n'importe où
function UI.clickCard(children: { any }, onClick: () -> (), props: { [string]: any }?): any
	local p = props or {}
	local border = UI.stroke(p.Stroke)
	local f = UI.new("TextButton", {
		Name = "ClickCard", Text = "", BackgroundColor3 = p.Color or C.card, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
	}, children)
	UI.list(p.Gap or 6).Parent = f
	UI.corner(p.Corner or 14).Parent = f
	UI.pad(p.Pad or 14, p.PadY).Parent = f
	border.Parent = f
	f.MouseEnter:Connect(function()
		border.Color = C.accent
	end)
	f.MouseLeave:Connect(function()
		border.Color = p.Stroke or C.line
	end)
	f.Activated:Connect(onClick)
	return f
end

function UI.badge(text: string, color: Color3?, bg: Color3?): any
	local b = UI.inline(text, { TextSize = UI.S.tiny, TextColor3 = color or C.muted, BackgroundColor3 = bg or C.card2 })
	UI.corner(10).Parent = b
	UI.pad(8, 2).Parent = b
	return b
end

function UI.toggle(on: boolean, text: string, onChange: (boolean) -> ()): any
	return UI.button((on and "✅  " or "⬜  ") .. text, function()
		onChange(not on)
	end, { Full = true, Align = Enum.TextXAlignment.Left })
end

function UI.input(value: string, placeholder: string, onChange: ((string) -> ())?): any
	local box = UI.new("TextBox", {
		Text = value, PlaceholderText = placeholder, PlaceholderColor3 = C.muted, TextColor3 = C.text, TextSize = UI.S.base, FontFace = UI.regular,
		ClearTextOnFocus = false, BackgroundColor3 = C.bg, Size = UDim2.new(1, 0, 0, 38), TextXAlignment = Enum.TextXAlignment.Left, ClipsDescendants = true,
	}, { UI.corner(10), UI.pad(12, 0), UI.stroke() })
	if onChange then
		box:GetPropertyChangedSignal("Text"):Connect(function()
			onChange(box.Text)
		end)
	end
	return box
end

function UI.field(label: string, input: any, extra: any?): any
	return UI.col(4, { UI.muted(label, { FontFace = UI.bold }), input, extra })
end

---------- Tableaux ----------
-- columns : { { titre, largeur, "right" ?, masquéSurTéléphone ? } }   rows : { { cells = {...}, onClick ?, color ? } }
function UI.table(columns: { any }, rows: { any }, compact: boolean): any
	local shown, weights = {}, {}
	for i, c in columns do
		if not (compact and c[4]) then
			table.insert(shown, i)
			table.insert(weights, c[2])
		end
	end
	local function line(cells: { any }, header: boolean): any
		local out = {}
		for _, i in shown do
			local cell = cells[i]
			if type(cell) == "string" then
				cell = UI.text(cell, {
					TextSize = if header then UI.S.tiny else UI.S.small, TextColor3 = if header then C.muted else C.text,
					FontFace = if header then UI.bold else UI.regular,
					TextXAlignment = if columns[i][3] == "right" then Enum.TextXAlignment.Right else Enum.TextXAlignment.Left,
				})
			end
			table.insert(out, cell or UI.new("Frame", { Size = UDim2.new() }))
		end
		return UI.cols(weights, 8, out, Enum.ItemLineAlignment.Center)
	end
	local titles = {}
	for _, c in columns do
		table.insert(titles, (c[1]:upper():gsub("é", "É")))
	end
	local body = { line(titles, true), UI.line() }
	for _, r in rows do
		if r.onClick then
			table.insert(body, UI.clickCard({ line(r.cells, false) }, r.onClick, { Pad = 8, Corner = 8, Color = r.color or C.bg2, Stroke = r.color or C.bg2 }))
		else
			table.insert(body, UI.col(0, { line(r.cells, false), UI.pad(8) }, { BackgroundColor3 = r.color }))
			table.insert(body, UI.line())
		end
	end
	return UI.col(4, body, { Name = "Table" })
end

return UI

-- Graphiques dessinés avec Path2D : courbes, mini-courbes et camembert.
local UI = require(script.Parent.UI)
local Util = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared").Util)

local C = UI.C
local Chart = {}

local MAX_POINTS = 200 -- Path2D accepte au plus 250 points
local FILL_COLUMNS = 60

local function thin(pts: { any }): { any }
	if #pts <= MAX_POINTS then
		return pts
	end
	local out = {}
	for i = 1, MAX_POINTS do
		out[i] = pts[math.floor((i - 1) / (MAX_POINTS - 1) * (#pts - 1) + 0.5) + 1]
	end
	return out
end

local function bounds(pts: { any }, base: number?): (number, number)
	local lo, hi = base or math.huge, base or -math.huge
	for _, p in pts do
		lo, hi = math.min(lo, p[2]), math.max(hi, p[2])
	end
	if lo == hi then
		lo, hi = lo - 1, hi + 1
	end
	return lo, hi
end

local function path(points: { Vector2 }, color: Color3, thickness: number): Path2D
	local controls = {}
	for _, p in points do
		table.insert(controls, Path2DControlPoint.new(UDim2.fromScale(p.X, p.Y)))
	end
	local line = Instance.new("Path2D")
	line.Color3 = color
	line.Thickness = thickness
	line.ZIndex = 3
	line:SetControlPoints(controls)
	return line
end

-- pts : { { temps, valeur } }   opts : base, height, color, fmt, time, hoverTime
function Chart.line(raw: { any }?, opts: any): any
	local height = opts.height or 260
	if not raw or #raw < 2 then
		return UI.empty("📉", "Pas encore assez de données pour tracer un graphique.")
	end
	local pts = thin(raw)
	local lo, hi = bounds(pts, opts.base)
	local margin = (hi - lo) * 0.08
	lo, hi = lo - margin, hi + margin
	local ref = opts.base or pts[1][2]
	local color = opts.color or (if pts[#pts][2] >= ref then C.up else C.down)
	local fmt = opts.fmt or Util.num
	local time = opts.time or function(t)
		return Util.date(t, "dm")
	end
	local hoverTime = opts.hoverTime or function(t)
		return Util.date(t, "dmhm")
	end
	-- Axe horizontal par numéro de point : évite les trous des nuits et des week-ends
	local function X(i: number): number
		return (i - 1) / (#pts - 1)
	end
	local function Y(v: number): number
		return 1 - (v - lo) / (hi - lo)
	end

	local box = UI.new("Frame", { Name = "Chart", Size = UDim2.new(1, 0, 0, height) })
	local plot = UI.new("TextButton", { Name = "Plot", Text = "", Position = UDim2.fromOffset(4, 10), Size = UDim2.new(1, -78, 1, -36), Parent = box })
	for k = 0, 4 do
		local v = lo + (hi - lo) * k / 4
		UI.new("Frame", { Position = UDim2.fromScale(0, Y(v)), Size = UDim2.new(1, 0, 0, 1), BackgroundColor3 = C.line, BackgroundTransparency = 0.4, Parent = plot })
		UI.new("TextLabel", {
			Text = fmt(v), TextSize = 12, FontFace = UI.regular, TextColor3 = C.muted, TextXAlignment = Enum.TextXAlignment.Left,
			AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(1, 6, Y(v), 0), Size = UDim2.fromOffset(70, 14), Parent = plot,
		})
	end
	for k = 0, 3 do
		local i = math.floor(k / 3 * (#pts - 1) + 0.5) + 1
		UI.new("TextLabel", {
			Text = time(pts[i][1]), TextSize = 12, FontFace = UI.regular, TextColor3 = C.muted,
			TextXAlignment = if k == 0 then Enum.TextXAlignment.Left elseif k == 3 then Enum.TextXAlignment.Right else Enum.TextXAlignment.Center,
			AnchorPoint = Vector2.new(k / 3, 0), Position = UDim2.new(X(i), 0, 1, 6), Size = UDim2.fromOffset(90, 14), Parent = plot,
		})
	end
	if opts.base then
		UI.new("Frame", { Position = UDim2.fromScale(0, Y(opts.base)), Size = UDim2.new(1, 0, 0, 1), BackgroundColor3 = C.muted, BackgroundTransparency = 0.4, Parent = plot })
	end
	-- Remplissage léger sous la courbe
	local n = math.min(FILL_COLUMNS, #pts - 1)
	for k = 1, n do
		local i = math.floor((k - 0.5) / n * (#pts - 1) + 0.5) + 1
		local top = Y(pts[i][2])
		local fill = UI.new("Frame", { Position = UDim2.fromScale((k - 1) / n, top), Size = UDim2.fromScale(1 / n, 1 - top), BackgroundColor3 = color, Parent = plot })
		UI.new("UIGradient", { Rotation = 90, Transparency = NumberSequence.new(0.75, 1), Parent = fill })
	end
	local points = {}
	for i, p in pts do
		points[i] = Vector2.new(X(i), Y(p[2]))
	end
	path(points, color, 2.5).Parent = plot

	-- Valeur sous la souris ou le doigt
	local cursor = UI.new("Frame", { Name = "Cursor", Visible = false, Size = UDim2.new(0, 1, 1, 0), BackgroundColor3 = C.muted, ZIndex = 4, Parent = plot })
	local dot = UI.new("Frame", { Name = "Dot", Visible = false, AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(9, 9), BackgroundColor3 = color, ZIndex = 5, Parent = plot }, { UI.corner(5) })
	local bubble = UI.inline("", { Name = "Bubble", Visible = false, TextSize = 14, BackgroundColor3 = C.bg, BackgroundTransparency = 0, ZIndex = 6, Parent = plot })
	UI.corner(8).Parent = bubble
	UI.pad(8, 4).Parent = bubble
	UI.stroke().Parent = bubble
	local function show(px: number)
		local width = plot.AbsoluteSize.X
		if width <= 0 then
			return
		end
		local i = math.clamp(math.floor((px - plot.AbsolutePosition.X) / width * (#pts - 1) + 0.5) + 1, 1, #pts)
		local x, y = X(i), Y(pts[i][2])
		local ch = if ref ~= 0 then (pts[i][2] - ref) / math.abs(ref) else 0
		cursor.Position = UDim2.fromScale(x, 0)
		dot.Position = UDim2.fromScale(x, y)
		bubble.AnchorPoint = Vector2.new(x, if y < 0.35 then 0 else 1)
		bubble.Position = UDim2.new(x, 0, y, if y < 0.35 then 14 else -12)
		bubble.Text = "<b>" .. fmt(pts[i][2]) .. "</b> " .. UI.tint(Util.pct(ch), ch) .. "\n" .. UI.grey(hoverTime(pts[i][1]))
		cursor.Visible, dot.Visible, bubble.Visible = true, true, true
	end
	local function hide()
		cursor.Visible, dot.Visible, bubble.Visible = false, false, false
	end
	local function onInput(input: InputObject)
		if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then
			show(input.Position.X)
		end
	end
	plot.InputBegan:Connect(onInput)
	plot.InputChanged:Connect(onInput)
	plot.InputEnded:Connect(hide)
	return box
end

function Chart.spark(raw: { any }?, width: number, height: number, base: number?): any
	local frame = UI.new("Frame", { Name = "Spark", Size = UDim2.fromOffset(width, height) })
	if not raw or #raw < 2 then
		return frame
	end
	local lo, hi = bounds(raw, base)
	local points = {}
	for i, p in raw do
		points[i] = Vector2.new((i - 1) / (#raw - 1), 0.05 + 0.9 * (1 - (p[2] - lo) / (hi - lo)))
	end
	path(points, if raw[#raw][2] >= (base or raw[1][2]) then C.up else C.down, 1.6).Parent = frame
	return frame
end

-- parts : { { label, v, color } }
function Chart.donut(parts: { any }, center: string): any
	local total = 0
	for _, p in parts do
		total += p.v
	end
	local frame = UI.new("Frame", { Name = "Donut", Size = UDim2.fromOffset(180, 180) })
	local angle = -math.pi / 2
	for _, p in parts do
		local sweep = if total > 0 then p.v / total * 2 * math.pi else 0
		if sweep > 0.005 then
			local steps = math.max(2, math.ceil(sweep / math.rad(5)))
			local points = {}
			for k = 0, steps do
				local a = angle + sweep * k / steps
				points[k + 1] = Vector2.new(0.5 + 0.39 * math.cos(a), 0.5 + 0.39 * math.sin(a))
			end
			path(points, p.color, 26).Parent = frame
		end
		angle += sweep
	end
	UI.new("TextLabel", {
		Text = UI.grey("Total") .. "\n<b>" .. center .. "</b>", RichText = true, TextSize = 17, FontFace = UI.regular, TextColor3 = C.text,
		Size = UDim2.fromScale(1, 1), ZIndex = 4, Parent = frame,
	})
	return UI.row(0, { frame }, { Align = Enum.HorizontalAlignment.Center })
end

return Chart

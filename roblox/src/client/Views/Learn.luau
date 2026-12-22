-- Onglet Apprendre : leçons, quiz, lexique et simulateur d'intérêts composés.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Client = script.Parent.Parent
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Content = require(Shared.Content)
local Util = require(Shared.Util)
local App = require(Client.App)
local Chart = require(Client.Chart)
local Common = require(Client.Common)
local UI = require(Client.UI)

local C = UI.C
local View = {}

local TABS = { { "lessons", "📚 Leçons" }, { "quiz", "❓ Quiz" }, { "glossary", "📖 Lexique" }, { "sim", "🧮 Simulateur d'intérêts composés" } }
local tab = "lessons"
local lesson: number? = nil
local quiz: any = nil -- { i, score, order, answers, pick }
local sim = { start = "1000", month = "50", rate = "7", years = "20" }
local container: any = nil

function View.openLesson(id: string)
	tab = "lessons"
	for i, l in Content.lessons do
		if l.id == id then
			lesson = i
		end
	end
end

local function redraw(top: boolean?)
	if container then
		View.mount(container)
		if top then
			container.CanvasPosition = Vector2.zero
		end
	end
end

local function keybox(text: string): any
	return UI.box({ UI.text(text) }, Color3.fromHex("272a5e"), { Stroke = C.line })
end

local function lessonList(): any
	local cards = {}
	for i, l in Content.lessons do
		local done = table.find(App.S.lessons, l.id) ~= nil
		local card = UI.clickCard({
			UI.kv(l.icon, done and UI.tint("✓ Lu", 1) or "", { TextSize = 26, Share = 0.6 }),
			UI.muted("Leçon " .. i),
			UI.text(l.title, { FontFace = UI.bold }),
		}, function()
			lesson = i
			redraw(true)
		end)
		card.Name = "Lesson"
		table.insert(cards, card)
	end
	return UI.grid(math.max(1, App.contentWidth() // 270), 12, cards)
end

local function lessonPage(i: number): any
	local l, total = Content.lessons[i], #Content.lessons
	local list = {
		UI.button("← Toutes les leçons", function()
			lesson = nil
			redraw(true)
		end, { Small = true }),
		UI.muted("Leçon " .. i .. " / " .. total),
		UI.h1(l.icon .. " " .. l.title),
	}
	for _, b in l.blocks do
		if b.kind == "li" then
			local bullet = UI.text(b.bullet, { TextColor3 = C.accent2, FontFace = UI.bold })
			local text = UI.text(b.text, { Position = UDim2.fromOffset(24, 0), Size = UDim2.new(1, -24, 0, 0) })
			table.insert(list, UI.new("Frame", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y }, { bullet, text }))
		else
			table.insert(list, UI.text(b.text))
		end
	end
	if #l.terms > 0 then
		local words = { UI.inline("Mots à connaître :", { TextSize = UI.S.small, TextColor3 = C.muted }) }
		for _, w in l.terms do
			local chip = App.term(w)
			chip.Text = w
			table.insert(words, chip)
		end
		table.insert(list, UI.row(8, words))
	end
	table.insert(list, keybox("💡 <b>À retenir :</b> " .. l.key))
	table.insert(list, UI.row(10, {
		i > 1 and UI.button("← Précédente", function()
			lesson = i - 1
			redraw(true)
		end),
		UI.button(i < total and "J'ai compris ✓ Leçon suivante →" or "J'ai compris ✓ Terminer", function()
			App.act("lesson", l.id)
			lesson = if i < total then i + 1 else nil
			redraw(true)
		end, { Style = "primary" }),
	}))
	return UI.card(list, { Gap = 12 })
end

local function startQuiz()
	local order = {}
	for i = 1, #Content.quiz do
		order[i] = i
	end
	Random.new():Shuffle(order)
	quiz = { i = 1, score = 0, order = order, answers = table.create(#order, 0), pick = nil }
	redraw(true)
end

local function quizPage(): any
	local total = #Content.quiz
	if not quiz then
		return UI.card({
			UI.empty("❓", "<b>Quiz de la bourse</b>\n" .. total .. " questions pour tester tes connaissances. Meilleur score : <b>" .. App.S.quizBest .. "/" .. total .. "</b>", UI.button("Commencer le quiz", startQuiz, { Style = "primary" })),
		})
	end
	if quiz.i > total then
		local sc, good = quiz.score, math.ceil(total * 0.8)
		local msg = if sc == total then "Parfait ! Tu es prêt(e) à investir 🧠" elseif sc >= good then "Très bien ! Tu as compris l'essentiel 👏" elseif sc >= 8 then "Pas mal ! Relis quelques leçons pour progresser 📚" else "Courage ! Les leçons vont t'aider 💪"
		return UI.card({ UI.empty(sc >= good and "🏆" or "📚", "<b>" .. sc .. " / " .. total .. "</b>\n" .. msg, UI.button("Recommencer", startQuiz, { Style = "primary" })) })
	end
	local index = quiz.order[quiz.i]
	local q = Content.quiz[index]
	local list = {
		UI.progress((quiz.i - 1) / total),
		UI.muted("Question " .. quiz.i .. " / " .. total .. " · Score : " .. quiz.score),
		UI.text(q.q, { FontFace = UI.bold, TextSize = 20 }),
	}
	for k, text in q.a do
		local state = if not quiz.pick then nil elseif k == q.c then "ok" elseif k == quiz.pick then "ko" else "off"
		table.insert(list, Common.answer(text, state, function()
			quiz.pick = k
			quiz.answers[index] = k
			if k == q.c then
				quiz.score += 1
			end
			redraw()
		end))
	end
	if quiz.pick then
		table.insert(list, keybox((quiz.pick == q.c and "✅ Bonne réponse ! " or "❌ Raté. ") .. q.e))
		table.insert(list, UI.button(quiz.i < total and "Question suivante →" or "Voir mon score", function()
			quiz.i += 1
			quiz.pick = nil
			if quiz.i > total then
				App.act("quiz", quiz.answers)
			end
			redraw()
		end, { Style = "primary" }))
	end
	return UI.card(list)
end

local function glossary(): any
	local words = Util.sortedKeys(Content.glossary)
	table.sort(words, function(a, b)
		return Util.fold(a) < Util.fold(b)
	end)
	local cards = {}
	for _, w in words do
		table.insert(cards, UI.box({ UI.text(w, { FontFace = UI.bold, TextColor3 = C.accent2 }), UI.text(Content.glossary[w], { TextSize = UI.S.small }) }, C.card, { Stroke = C.line }))
	end
	return UI.grid(math.max(1, App.contentWidth() // 300), 10, cards)
end

local function simulator(): any
	local out, chart = UI.box({}, C.bg, { Gap = 6 }), UI.col(0, {})
	local function update()
		local start = math.clamp(Util.parse(sim.start) or 0, 0, 1e9)
		local month = math.clamp(Util.parse(sim.month) or 0, 0, 1e9)
		local rate = math.clamp(Util.parse(sim.rate) or 0, -99, 100) / 100
		local years = math.clamp(math.floor(Util.parse(sim.years) or 1), 1, 60)
		local v, paid, pts = start, start, { { 0, start } }
		for k = 1, years * 12 do
			v = v * (1 + rate / 12) + month
			paid += month
			if k % 12 == 0 then
				table.insert(pts, { k // 12, v })
			end
		end
		UI.set(out, {
			UI.kv("Total versé", Util.eur(paid)),
			UI.kv("Gains des intérêts", UI.tint(Util.plus(v - paid), v - paid)),
			UI.line(),
			UI.kv("<b>Capital final</b>", Util.eur(v), { TextSize = UI.S.base }),
		})
		UI.set(chart, { Chart.line(pts, {
			height = 300, color = C.accent2,
			fmt = function(x)
				return Util.eur(x, 0)
			end,
			time = function(t)
				return t .. " an" .. (t > 1 and "s" or "")
			end,
			hoverTime = function(t)
				return "Après " .. t .. " an" .. (t > 1 and "s" or "")
			end,
		}) })
	end
	local function field(label: string, k: string): any
		return UI.field(label, UI.input((sim :: any)[k], "", function(text)
			(sim :: any)[k] = text
			update()
		end))
	end
	local left = UI.col(10, {
		field("Somme de départ (€)", "start"), field("Ajout chaque mois (€)", "month"), field("Rendement moyen par an (%)", "rate"), field("Durée (années)", "years"), out,
		UI.muted("7 %/an ≈ moyenne historique des grands indices d'actions sur très longue période, mais ce n'est jamais garanti : certaines années sont fortement négatives."),
	})
	update()
	return UI.card({
		UI.h2("🧮 La magie des intérêts composés"),
		UI.muted("Combien deviendrait ton argent si tu l'investissais régulièrement pendant des années ? Change les chiffres pour voir."),
		if App.wide() then UI.cols({ 1, 2 }, 16, { left, chart }) else UI.col(14, { left, chart }),
	})
end

function View.mount(body: any)
	container = body
	local done, total = #App.S.lessons, #Content.lessons
	local chips = {}
	for _, t in TABS do
		table.insert(chips, UI.button(t[2], function()
			tab, lesson = t[1], nil
			redraw(true)
		end, { Style = tab == t[1] and "chipOn" or "chip", Small = true }))
	end
	UI.set(body, {
		UI.card({
			UI.h1("🎓 Apprendre la bourse"),
			UI.text(total .. " petites leçons de 2 minutes, un quiz pour te tester et un lexique. Les mots importants s'expliquent quand tu cliques dessus."),
			UI.muted("<b>" .. done .. "/" .. total .. "</b> leçons terminées"),
			UI.progress(done / total),
		}),
		UI.row(6, chips),
		if tab == "quiz" then quizPage() elseif tab == "glossary" then glossary() elseif tab == "sim" then simulator() elseif lesson then lessonPage(lesson) else lessonList(),
	})
end

-- Les nouveaux prix ne changent rien ici : on ne redessine que si la progression a changé
local seen = ""
function View.update(body: any)
	local now = #App.S.lessons .. "/" .. App.S.quizBest
	if now ~= seen and tab ~= "sim" then
		seen = now
		View.mount(body)
	end
end

return View

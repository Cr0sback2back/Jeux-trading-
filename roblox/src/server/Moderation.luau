-- Adapte les textes venus d'internet aux règles de Roblox :
--   * pas d'adresses de sites, pas de politique ni de conflits actuels ;
--   * tout texte extérieur passe par le filtre officiel de Roblox avant d'être affiché.
local TextService = game:GetService("TextService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Util = require(ReplicatedStorage:WaitForChild("Shared").Util)

local Moderation = {}

-- Débuts de mots (sans accents) qui font écarter un titre d'actualité
local BLOCKED = {
	"trump", "biden", "harris", "vance", "macron", "bayrou", "lecornu", "bardella", "le pen", "melenchon", "poutine", "zelensky", "netanyahou",
	"xi jinping", "merz", "starmer", "meloni", "musk", "maison[ -]blanche", "elysee", "matignon", "president", "premier ministre", "ministre", "gouvernement",
	"election", "electoral", "parlement", "assemblee nationale", "senat", "congres", "depute", "politique", "republicain", "democrate",
	"guerre", "ukrain", "russ", "israel", "gaza", "iran", "palestin", "hamas", "hezbollah", "taiwan", "venezuela", "missile", "frappe", "armee", "militaire",
	"attentat", "terror", "mort", "tue", "tues", "meurtre", "suicide", "viol", "sexuel", "drogue", "casino", "pari sportif", "paris sportifs",
	"http", "www",
}

function Moderation.allowed(title: string): boolean
	local t = Util.fold(title)
	for _, word in BLOCKED do
		if t:find("%f[%w]" .. word) then
			return false
		end
	end
	return true
end

-- « Boursorama.com » -> « Boursorama » : Roblox interdit d'afficher des adresses de sites
function Moderation.source(s: string): string
	return (s:gsub("^www%.", ""):gsub("%.%a%a%a?%a?%f[%W].*$", ""):gsub("%.%a%a%a?%a?$", ""))
end

local filtered: { [string]: string | boolean } = {}
local filteredCount = 0

-- Renvoie le texte accepté par le filtre de Roblox, ou nil (texte refusé ou filtre indisponible)
function Moderation.filter(text: string, userId: number): string?
	local known = filtered[text]
	if known ~= nil then
		return if known then known :: string else nil
	end
	local ok, res = pcall(function()
		return TextService:FilterStringAsync(text, userId):GetNonChatStringForBroadcastAsync()
	end)
	if not ok then
		return nil -- on réessaiera plus tard
	end
	if filteredCount > 4000 then
		filtered, filteredCount = {}, 0
	end
	filteredCount += 1
	filtered[text] = if res:find("##", 1, true) then false else res
	return if filtered[text] then res else nil
end

---------- Mode « Remonter le temps » ----------
local SCENARIO_INFO = {
	inflation2022 = {
		title = "2022 : l'année de l'inflation",
		pitch = "Les prix flambent, l'énergie devient hors de prix et les banques centrales montent leurs taux à toute vitesse. Une année où presque tout baisse… sauf quelques secteurs. Lesquels ?",
	},
}
-- Date de l'événement -> nouveau texte (false = événement retiré)
local SCENARIO_EVENTS: { [string]: string | boolean } = {
	["2020-03-09"] = "« Lundi noir » : en plus du virus, une guerre des prix du pétrole éclate entre grands pays producteurs. Le CAC 40 perd plus de 8 %.",
	["2020-03-12"] = "Pire journée de l'histoire du CAC 40 : −12 % en une séance ! La BCE déçoit les marchés et les voyages entre l'Europe et l'Amérique s'arrêtent.",
	["2020-03-16"] = "La France annonce un confinement à partir du lendemain. Les avions restent au sol, les magasins ferment.",
	["2008-09-29"] = "Surprise : le plan de sauvetage des banques américaines est rejeté. Le Dow Jones perd 778 points, sa pire chute en points de l'époque.",
	["2008-11-04"] = false,
	["2001-09-11"] = "Wall Street ferme ses portes pendant quatre jours : un événement rarissime, dans un climat de grande inquiétude.",
	["2022-02-24"] = "Choc en Europe : les bourses chutent, le prix du gaz et du pétrole s'envole.",
	["2024-06-10"] = "L'incertitude gagne la Bourse de Paris. Le CAC 40 recule de plus de 6 % dans la semaine, les banques françaises chutent.",
}

function Moderation.scenarioInfo(x: any)
	for k, v in SCENARIO_INFO[x.id] or {} do
		x[k] = v
	end
end

function Moderation.scenarioEvent(date: string, text: string): string?
	local change = SCENARIO_EVENTS[date]
	if change == nil then
		return text
	end
	return if change then change :: string else nil
end

return Moderation

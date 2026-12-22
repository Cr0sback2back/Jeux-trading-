-- Nombres, dates et petits outils, écrits à la française comme sur le site.
local Util = {}

local NBSP = "\u{00A0}"
local SYMBOLS = { EUR = "€", USD = "$", GBP = "£", JPY = "¥" }

local DAYS = { "dimanche", "lundi", "mardi", "mercredi", "jeudi", "vendredi", "samedi" }
local MONTHS = { "janvier", "février", "mars", "avril", "mai", "juin", "juillet", "août", "septembre", "octobre", "novembre", "décembre" }
local SHORT = { "janv.", "févr.", "mars", "avr.", "mai", "juin", "juil.", "août", "sept.", "oct.", "nov.", "déc." }

function Util.isFinite(x: any): boolean
	return type(x) == "number" and x == x and x > -math.huge and x < math.huge
end

local function groupThousands(digits: string): string
	local out = digits:reverse():gsub("(%d%d%d)", "%1 "):reverse()
	return (out:gsub("^ ", ""):gsub(" ", NBSP))
end

function Util.num(v: number?, decimals: number?): string
	local d = decimals or 2
	local s = string.format("%." .. d .. "f", math.abs(v or 0))
	local int, frac = s:match("^(%d+)%.?(%d*)$")
	local negative = (v or 0) < 0 and tonumber(s) ~= 0
	return (negative and "-" or "") .. groupThousands(int :: string) .. (frac ~= "" and "," .. (frac :: string) or "")
end

function Util.eur(v: number?, decimals: number?): string
	return Util.num(v, decimals) .. NBSP .. "€"
end

function Util.plus(v: number): string
	return (v > 0 and "+" or "") .. Util.eur(v)
end

function Util.pct(v: number): string
	return (v > 0 and "+" or "") .. Util.num(v * 100) .. NBSP .. "%"
end

-- Quantité : 4 décimales au plus, sans zéros inutiles
function Util.qty(q: number): string
	local s = Util.num(q, 4):gsub("0+$", ""):gsub(",$", "")
	return s
end

function Util.symbol(cur: string): string
	return SYMBOLS[cur] or cur
end

function Util.money(v: number, cur: string): string
	return Util.num(v, v < 10 and 3 or 2) .. NBSP .. Util.symbol(cur)
end

-- Prix d'un actif dans sa monnaie d'origine
function Util.price(a: any, v: number?): string
	local x = v or a.price
	if a.type == "index" then
		return Util.num(x) .. " pts"
	end
	return Util.money(x, a.currency)
end

function Util.parse(text: string): number?
	local v = tonumber((text:gsub(NBSP, ""):gsub("%s", ""):gsub(",", ".")))
	return if Util.isFinite(v) then v else nil
end

-- Nombre écrit pour une case de saisie
function Util.input(v: number, decimals: number): string
	local s = string.format("%." .. decimals .. "f", v)
	if s:find("%.") then
		s = s:gsub("0+$", ""):gsub("%.$", "")
	end
	return s
end

function Util.escape(s: any): string
	return (tostring(s):gsub("&", "&amp;"):gsub("<", "&lt;"):gsub(">", "&gt;"):gsub('"', "&quot;"):gsub("'", "&apos;"))
end

-- Compare et cherche sans tenir compte des accents ni des majuscules
local ACCENTS = {
	["à"] = "a", ["â"] = "a", ["ä"] = "a", ["ç"] = "c", ["é"] = "e", ["è"] = "e", ["ê"] = "e", ["ë"] = "e", ["î"] = "i",
	["ï"] = "i", ["ô"] = "o", ["ö"] = "o", ["ù"] = "u", ["û"] = "u", ["ü"] = "u", ["É"] = "e", ["È"] = "e", ["Ê"] = "e",
	["À"] = "a", ["Ç"] = "c", ["Î"] = "i", ["Ô"] = "o", ["œ"] = "oe", ["’"] = "'",
}
function Util.fold(s: string): string
	return (s:gsub("[\194-\244][\128-\191]*", ACCENTS):lower())
end

---------- Dates (heure de l'appareil) ----------
function Util.date(t: number, style: string): string
	local d = os.date("*t", t) :: any
	if style == "hm" then
		return string.format("%02d:%02d", d.hour, d.min)
	elseif style == "short" then
		return string.format("%02d/%02d/%04d %02d:%02d", d.day, d.month, d.year, d.hour, d.min)
	elseif style == "num" then
		return string.format("%02d/%02d/%04d", d.day, d.month, d.year)
	elseif style == "dm" then
		return d.day .. " " .. SHORT[d.month]
	elseif style == "dmhm" then
		return string.format("%d %s à %02d:%02d", d.day, SHORT[d.month], d.hour, d.min)
	elseif style == "wd" then
		return DAYS[d.wday]
	elseif style == "wd3" then
		return DAYS[d.wday]:sub(1, 3) .. "."
	elseif style == "my" then
		return MONTHS[d.month] .. " " .. d.year
	elseif style == "my2" then
		return SHORT[d.month] .. " " .. string.format("%02d", d.year % 100)
	elseif style == "dmony" then
		return d.day .. " " .. MONTHS[d.month] .. " " .. d.year
	elseif style == "dmon" then
		return d.day .. " " .. MONTHS[d.month]
	elseif style == "wdmon" then
		return DAYS[d.wday] .. " " .. d.day .. " " .. MONTHS[d.month]
	elseif style == "full" then
		return DAYS[d.wday] .. " " .. d.day .. " " .. MONTHS[d.month] .. " " .. d.year
	end
	error("style de date inconnu : " .. style)
end

-- « 2027-02-04 » -> midi UTC de ce jour
function Util.isoNoon(iso: string): number
	local y, m, d = iso:match("^(%d+)-(%d+)-(%d+)")
	return os.time({ year = tonumber(y) :: number, month = tonumber(m) :: number, day = tonumber(d) :: number, hour = 12 })
end

function Util.dayKey(t: number): string
	local d = os.date("*t", t) :: any
	return string.format("%04d-%02d-%02d", d.year, d.month, d.day)
end

-- Jour à Paris (« 2026-12-22 ») : sert à la question du jour, identique pour tous les serveurs
function Util.parisDay(t: number): string
	local u = os.date("!*t", t) :: any
	local function lastSunday(month: number): number
		local eom = os.time({ year = u.year, month = month, day = 31, hour = 1 })
		return eom - ((os.date("!*t", eom) :: any).wday - 1) * 86400
	end
	local summer = t >= lastSunday(3) and t < lastSunday(10)
	return os.date("!%Y-%m-%d", t + (summer and 7200 or 3600)) :: string
end

function Util.ago(t: number): string
	local m = math.floor((os.time() - t) / 60 + 0.5)
	if m < 60 then
		return "il y a " .. math.max(1, m) .. " min"
	elseif m < 1440 then
		return "il y a " .. math.floor(m / 60 + 0.5) .. " h"
	end
	local j = math.floor(m / 1440 + 0.5)
	return "il y a " .. j .. " jour" .. (j > 1 and "s" or "")
end

function Util.count(t: any): number
	local n = 0
	for _ in t do
		n += 1
	end
	return n
end

-- Clés triées : l'affichage ne change pas d'ordre d'une fois à l'autre
function Util.sortedKeys(t: any): { any }
	local keys = {}
	for k in t do
		table.insert(keys, k)
	end
	table.sort(keys)
	return keys
end

return Util

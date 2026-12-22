-- Les trophées du jeu (mêmes que sur le site).
local LIST = {
	{ id = "first_buy", ic = "🚀", t = "Premier pas", d = "Faire ton premier achat" },
	{ id = "first_sell", ic = "💰", t = "Encaisser", d = "Faire ta première vente" },
	{ id = "profit_sale", ic = "🤑", t = "Bonne affaire", d = "Revendre avec un gain" },
	{ id = "index", ic = "📊", t = "Investisseur malin", d = "Acheter un indice" },
	{ id = "crypto", ic = "🔶", t = "Crypto-curieux", d = "Acheter une crypto-monnaie" },
	{ id = "diversified", ic = "🧺", t = "Bien diversifié", d = "Détenir 5 actifs différents" },
	{ id = "world", ic = "🌍", t = "Tour du monde", d = "Détenir des actifs français, américains et d'ailleurs" },
	{ id = "limit", ic = "🎯", t = "Stratège", d = "Placer un ordre à cours limité" },
	{ id = "stop", ic = "🛡️", t = "Prudent", d = "Placer un stop-loss" },
	{ id = "trail", ic = "🔗", t = "Stop suiveur", d = "Placer un stop suiveur qui protège tes gains" },
	{ id = "short", ic = "🐻", t = "L'ours", d = "Parier à la baisse avec une vente à découvert" },
	{ id = "short_win", ic = "🎯", t = "Bien vu !", d = "Racheter une vente à découvert avec un gain" },
	{ id = "dividend", ic = "💶", t = "Rentier", d = "Toucher ton premier dividende" },
	{ id = "retro", ic = "⏳", t = "Voyageur du temps", d = "Terminer un scénario « Remonter le temps »" },
	{ id = "retro_beat", ic = "🦸", t = "Plus fort que l'histoire", d = "Faire mieux que l'indice dans un scénario rétro" },
	{ id = "retro_all", ic = "🕰️", t = "Historien de la bourse", d = "Terminer tous les scénarios rétro" },
	{ id = "active", ic = "⚡", t = "Trader actif", d = "Réaliser 10 opérations" },
	{ id = "plus5", ic = "📈", t = "+5 %", d = "Portefeuille en hausse de 5 %" },
	{ id = "plus10", ic = "🔥", t = "+10 %", d = "Portefeuille en hausse de 10 %" },
	{ id = "plus25", ic = "👑", t = "+25 %", d = "Portefeuille en hausse de 25 %" },
	{ id = "beat", ic = "🏁", t = "Plus fort que le marché", d = "Faire mieux que le CAC 40 et le S&P 500 après 3 jours de jeu" },
	{ id = "patient", ic = "🌱", t = "Patient", d = "Garder une position 7 jours" },
	{ id = "student", ic = "📚", t = "Bon élève", d = "Terminer 5 leçons" },
	{ id = "graduate", ic = "🎓", t = "Diplômé", d = "Terminer toutes les leçons" },
	{ id = "streak3", ic = "🔥", t = "Régulier", d = "Réussir la question du jour 3 jours de suite" },
	{ id = "quiz80", ic = "✅", t = "Quiz réussi", d = "Avoir au moins 80 % de bonnes réponses au quiz" },
	{ id = "quiz100", ic = "🧠", t = "Sans faute", d = "Faire un sans-faute au quiz" },
	{ id = "news5", ic = "📰", t = "Bien informé", d = "Lire 5 actualités" },
}
local BY = {}
for _, t in LIST do
	BY[t.id] = t
end
return { LIST = LIST, BY = BY }

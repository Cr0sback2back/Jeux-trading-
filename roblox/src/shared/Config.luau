-- Réglages du jeu, au même endroit pour les changer facilement.
return {
	SITE = "https://cr0sback2back.github.io/Jeux-trading-/data/", -- les vrais prix viennent du site BourseLab
	START_CASH = 10000,
	START_CHOICES = { 1000, 5000, 10000, 50000, 100000 }, -- l'ordre compte : il est utilisé par le classement
	PRICE_REFRESH = 60, -- secondes entre deux lectures des prix
	NEWS_REFRESH = 300,
	HISTORY_REFRESH = 120,
	AUTOSAVE = 60,
	LEADERBOARD_REFRESH = 120,
	RETRO_START = 10000,
	RETRO_AMOUNTS = { "250", "500", "1000", "2500", "max" },
	MAX_ORDERS = 100,
	MAX_PRICE_ALERTS = 50,
	MAX_HISTORY = 1000,
	MAX_SNAPS = 1000,
}

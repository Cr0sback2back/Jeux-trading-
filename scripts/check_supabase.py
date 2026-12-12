"""Vérifie (sans rien modifier) que la base Supabase est bien prête pour les comptes en ligne."""
import json, re, sys, urllib.request

src = open("site/config.js", encoding="utf-8").read()
url = re.search(r'supabaseUrl:\s*"([^"]*)"', src).group(1).rstrip("/")
key = re.search(r'supabaseKey:\s*"([^"]*)"', src).group(1)
if not url or not key:
    print("Comptes en ligne désactivés (config.js vide)."); sys.exit(0)

def get(path):
    req = urllib.request.Request(url + path, headers={"apikey": key, "Authorization": "Bearer " + key} if key.startswith("eyJ") else {"apikey": key})
    try:
        with urllib.request.urlopen(req, timeout=20) as r:
            return r.status, json.loads(r.read() or "null")
    except urllib.error.HTTPError as e:
        return e.code, e.read().decode()[:300]

ok = True
st, body = get("/auth/v1/settings")
print("Réglages connexion :", st)
if st == 200:
    print("  inscription par e-mail :", body.get("external", {}).get("email"), "| inscriptions ouvertes :", not body.get("disable_signup"), "| confirmation e-mail désactivée :", body.get("mailer_autoconfirm"))
    if not body.get("mailer_autoconfirm"):
        print("::error::Dans Supabase, « Confirm email » est encore coché : décoche-le (Authentication > Sign In / Providers > Email)."); ok = False
    if body.get("disable_signup") or not body.get("external", {}).get("email"):
        print("::error::Les inscriptions par e-mail sont fermées dans Supabase."); ok = False
else:
    print("::error::Impossible de lire les réglages :", body); ok = False

st, body = get("/rest/v1/leaderboard?select=pseudo,perf&limit=5")
print("Classement :", st, body)
if st != 200:
    print("::error::La vue « leaderboard » n'existe pas : le fichier supabase/setup.sql n'a pas été lancé."); ok = False
st, body = get("/rest/v1/games?select=pseudo&limit=1")
print("Table games :", st, body)
if st != 200:
    print("::error::La table « games » n'existe pas : le fichier supabase/setup.sql n'a pas été lancé."); ok = False

print("✅ Base Supabase prête." if ok else "❌ Base Supabase pas encore prête.")
sys.exit(0 if ok else 1)

"""Décide s'il faut relancer la mise à jour des prix (utilisé par .github/workflows/prix.yml).

GitHub ne lance les tâches planifiées que toutes les 3 à 9 heures : prix.yml se relance donc
lui-même après une pause, et ce script choisit à chaque passage s'il faut continuer et publier.
"""
import json
import os
import subprocess
import sys
from datetime import datetime, timedelta, timezone

PAUSE_MIN = 15  # minutes : en dessous, on refuse de se relancer
NUIT = timedelta(hours=2)  # la nuit, une publication toutes les 2 heures suffit


def semaine_de_bourse(now):
    """De l'ouverture de Tokyo (dimanche soir) à la fermeture de New York (vendredi), heure UTC."""
    jour = now.weekday()
    if jour == 4:
        return now.hour < 22
    if jour == 5:
        return False
    if jour == 6:
        return now.hour >= 22
    return True


def faut_publier(now, derniere):
    """Paris ou New York ouvert (7 h - 22 h UTC, en semaine) : à chaque passage. Sinon : toutes les 2 heures."""
    if not semaine_de_bourse(now):
        return False
    if now.weekday() < 5 and 7 <= now.hour < 22:
        return True
    return derniere is None or now - derniere >= NUIT


def pause(env):
    """Durée du minuteur réglé sur l'environnement GitHub, en minutes (0 s'il n'y en a pas)."""
    return max([r.get("wait_timer", 0) for r in (env or {}).get("protection_rules", [])], default=0)


def api(chemin):
    r = subprocess.run(["gh", "api", f"repos/{os.environ['GITHUB_REPOSITORY']}/{chemin}"], capture_output=True, text=True)
    if r.returncode:
        if "HTTP 404" in r.stderr:
            return None
        sys.exit(r.stderr)
    return json.loads(r.stdout)


def main():
    now = datetime.now(timezone.utc)
    minutes = pause(api("environments/pause-prix"))
    actif = minutes >= PAUSE_MIN and semaine_de_bourse(now)
    runs = (api("actions/workflows/site.yml/runs?branch=main&status=success&per_page=1") or {}).get("workflow_runs", [])
    derniere = datetime.fromisoformat(runs[0]["run_started_at"].replace("Z", "+00:00")) if runs else None
    publier = actif and faut_publier(now, derniere)
    if minutes < PAUSE_MIN:
        print(f"::notice::Relance arrêtée : l'environnement « pause-prix » doit avoir un minuteur d'au moins {PAUSE_MIN} minutes.")
    print(f"minuteur={minutes} actif={actif} publier={publier} dernière={derniere}")
    with open(os.environ["GITHUB_OUTPUT"], "a") as f:
        f.write(f"actif={str(actif).lower()}\npublier={str(publier).lower()}\n")


if __name__ == "__main__":
    main()

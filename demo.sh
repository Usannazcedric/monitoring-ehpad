#!/usr/bin/env bash
# Démo du Projet 1 (cas A, chute) en une commande :
#   ./demo.sh        lance la stack, puis ouvre le tableau de bord et la carte Wokwi
#   ./demo.sh stop   arrête la stack
#
# Il reste un seul geste à la main : cliquer sur ▶ dans Wokwi, qui ne démarre pas
# la simulation tout seul, et garder son onglet visible (masqué, il ralentit).
set -euo pipefail
cd "$(dirname "$0")"

# Projet Wokwi du Projet 1 (firmware/p1_wokwi), sauvegardé sur le compte de l'équipe.
WOKWI_URL="${WOKWI_URL:-https://wokwi.com/projects/481781122754380801}"

# Sans Ollama : son image pèse 2,7 Go et il ne sert qu'aux résumés quotidiens.
SERVICES="mosquitto redis influxdb simulator backend ws-gateway frontend"

if [ "${1:-}" = "stop" ]; then
  # Sans .env, docker compose refuse de lire le fichier : des valeurs factices
  # suffisent pour arrêter (rien n'est créé).
  if [ -f .env ]; then
    docker compose down
  else
    factice="arret-$(date +%s)"
    INFLUX_PASSWORD="$factice" INFLUX_ADMIN_TOKEN="$factice" docker compose down
  fi
  exit 0
fi

if ! docker info >/dev/null 2>&1; then
  echo "Démarrage de Docker..."
  open -a OrbStack 2>/dev/null || open -a Docker
  until docker info >/dev/null 2>&1; do sleep 2; done
fi

# Identifiants InfluxDB : jamais dans le dépôt (règle du Projet 1, −5 points).
# Créés au premier lancement dans .env, ignoré par Git.
if [ ! -f .env ]; then
  gen() { openssl rand -hex 24 2>/dev/null || LC_ALL=C tr -dc 'a-f0-9' </dev/urandom | head -c 48; }
  (umask 077
   {
     echo "# Généré par ./demo.sh le $(date +%d/%m/%Y). Ne jamais versionner (.gitignore)."
     echo "INFLUX_PASSWORD=$(gen)"
     echo "INFLUX_ADMIN_TOKEN=$(gen)"
   } > .env)
  echo "Identifiants InfluxDB générés dans .env (non versionné)."
  # Une base InfluxDB créée avant ne connaît pas ces nouveaux identifiants :
  # on la recrée. Elle ne contient que des données fictives.
  project="${COMPOSE_PROJECT_NAME:-$(basename "$PWD" | tr '[:upper:]' '[:lower:]')}"
  vol=$(docker volume ls -q --filter "label=com.docker.compose.project=$project" \
                            --filter "label=com.docker.compose.volume=influx-data")
  if [ -n "$vol" ]; then
    echo "Base InfluxDB créée avec d'anciens identifiants : recréée (données fictives)."
    docker compose rm -sf influxdb >/dev/null 2>&1 || true
    docker volume rm "$vol" >/dev/null
  fi
fi

# --build : après un git pull, sans lui, on lancerait l'ancien code (rapide si rien n'a changé).
docker compose up -d --build $SERVICES
# nginx (le tableau de bord) garde l'adresse des conteneurs qu'il a vus au démarrage :
# si le serveur ou le simulateur viennent d'être recréés, il répond 502. On le relance.
docker compose restart frontend >/dev/null

printf "Attente du tableau de bord"
until curl -sf http://localhost:8000/health >/dev/null && curl -sf http://localhost:3000 >/dev/null; do
  printf "."
  sleep 2
done
echo " OK"

open http://localhost:3000
if [[ "$WOKWI_URL" == *A_REMPLIR* ]]; then
  echo "Lien Wokwi pas encore renseigné : voir firmware/p1_wokwi/README.md pour charger la carte à la main."
  open https://wokwi.com/projects/new/esp32
else
  open "$WOKWI_URL"
fi

echo
echo "Dans Wokwi : cliquer sur ▶ et garder l'onglet visible."
echo "Tableau de bord : http://localhost:3000, résident R021 (chambre 121) = la carte."
echo "Arrêt : ./demo.sh stop"

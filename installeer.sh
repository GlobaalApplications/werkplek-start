#!/bin/bash
# AI-werkplek: start op de Mac. Dit bestand mag openbaar staan: er staat geen geheim in.
# Gebruik (in Terminal):
#   curl -fsSL https://raw.githubusercontent.com/GlobaalApplications/werkplek-start/main/installeer.sh | bash
# of, als je het bestand hebt gekregen:
#   bash installeer.sh [--check | --verwijder]
#
# Wat het doet: installeert git, Node en GitHub als die ontbreken (na een vraag), logt in bij GitHub, haalt
# GlobaalApplications/claude-plugins op (altijd die repository, altijd de tak main) en start daar werkplek/installeer.mjs.
# De naam van de repository en de tak staan hieronder vast; niets wat je meegeeft kan ze veranderen.
set -euo pipefail
trap 'echo "Er ging iets mis; vraag een collega om hulp." >&2' ERR

readonly URL='https://github.com/GlobaalApplications/claude-plugins.git'
readonly REF='main'
readonly MAP="$HOME/.globaal/claude-plugins"
readonly MIN_NODE=26

stop() { trap - ERR; echo "$1"; exit 1; }

# Alleen deze opties gaan door naar de installatie.
OPTIES=()
for a in "$@"; do
  case "$a" in --check|--verwijder) OPTIES+=("$a") ;; esac
done

heeft() { command -v "$1" >/dev/null 2>&1; }
node_versie() {
  if heeft node; then node --version | sed -E 's/^v([0-9]+).*/\1/'; else echo 0; fi
}

ONTBREEKT=()
NAMEN=()
heeft git || { ONTBREEKT+=(git); NAMEN+=("git"); }
if [ "$(node_versie)" -lt "$MIN_NODE" ]; then ONTBREEKT+=(node); NAMEN+=("Node $MIN_NODE of nieuwer"); fi
heeft gh || { ONTBREEKT+=(gh); NAMEN+=("GitHub"); }

if [ "${#ONTBREEKT[@]}" -gt 0 ]; then
  heeft brew || stop "Op deze Mac mist een hulpprogramma om dingen te installeren; vraag een collega om hulp."
  LIJST=$(IFS=', '; echo "${NAMEN[*]}")
  # Lees het antwoord van het toetsenbord, ook als dit script via curl | bash binnenkomt.
  read -r -p "Ik moet nog ${LIJST} installeren op je computer. Mag dat? (ja/nee) " ANTWOORD </dev/tty
  case "$ANTWOORD" in j|ja|y|yes|J|Ja|JA) ;; *) stop "Dan stop ik hier." ;; esac
  brew install "${ONTBREEKT[@]}" || stop "Het installeren is niet gelukt; vraag een collega om hulp."
fi

if ! gh auth status >/dev/null 2>&1; then
  echo "Ik open nu GitHub in je browser; log daar in en klik op toestaan."
  gh auth login --web --git-protocol https --hostname github.com </dev/tty || stop "Inloggen bij GitHub is niet gelukt; probeer het opnieuw."
fi
gh auth setup-git --hostname github.com || stop "Inloggen bij GitHub is niet gelukt; probeer het opnieuw."

# Omgevingsvariabelen die git naar een andere map of instelling kunnen sturen: leeg voor het ophalen.
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_COMMON_DIR \
  GIT_CONFIG GIT_CONFIG_GLOBAL GIT_CONFIG_SYSTEM GIT_CONFIG_PARAMETERS GIT_CONFIG_COUNT GIT_SSH GIT_SSH_COMMAND \
  GIT_PROXY_COMMAND GIT_TEMPLATE_DIR GIT_EXEC_PATH

FOUT="Het ophalen van de installatie is niet gelukt; vraag een collega om hulp."
if [ -e "$MAP" ]; then
  # Een map die er al staat, moet onze eigen kopie zijn; anders blijf ik eraf.
  BRON=$(git -C "$MAP" remote get-url origin 2>/dev/null) || stop "In $MAP staat iets anders dan de installatie; vraag een collega om hulp."
  [ "$BRON" = "$URL" ] || stop "In $MAP staat iets anders dan de installatie; vraag een collega om hulp."
  git -C "$MAP" fetch --quiet origin "$REF" || stop "$FOUT"
  git -C "$MAP" checkout --quiet --force -B "$REF" "origin/$REF" || stop "$FOUT"
  git -C "$MAP" reset --quiet --hard "origin/$REF" || stop "$FOUT"
  git -C "$MAP" clean --quiet -fdx || stop "$FOUT"
else
  mkdir -p "$(dirname "$MAP")" || stop "$FOUT"
  git clone --quiet --branch "$REF" "$URL" "$MAP" || stop "$FOUT"
fi

trap - ERR
exec node "$MAP/werkplek/installeer.mjs" "${OPTIES[@]+"${OPTIES[@]}"}" </dev/tty

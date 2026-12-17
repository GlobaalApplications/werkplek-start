#!/bin/bash
# AI-werkplek: start op de Mac. Dit bestand mag openbaar staan: er staat geen geheim in.
# Gebruik (in Terminal):
#   curl -fsSL https://raw.githubusercontent.com/GlobaalApplications/werkplek-start/main/installeer.sh | bash
# of, als je het bestand hebt gekregen:
#   bash installeer.sh [--check | --verwijder]
#
# Wat het doet: installeert git, Node en GitHub als die ontbreken (na een vraag), logt in bij GitHub, haalt
# GlobaalApplications/claude-plugins op (altijd die repository, altijd de uitgebrachte versie: de tag stabiel, nooit de nieuwste
# stand van main) en start daar werkplek/installeer.mjs. De naam van de repository en de tag staan hieronder vast; niets wat je
# meegeeft kan ze veranderen. Een uitgebrachte versie die ouder is dan wat er al staat, of er niets mee te maken heeft, wordt geweigerd.
set -euo pipefail
trap 'echo "Er ging iets mis; vraag een collega om hulp." >&2' ERR

readonly URL='https://github.com/GlobaalApplications/claude-plugins.git'
readonly REF='stabiel'   # de tag die alleen de beheerder verplaatst, na controle van wat erin zit
readonly TAK='main'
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

# U190: --verwijder and --check need no network, no GitHub login and no installs: with the clone already on this computer they
# run its installeer.mjs straight away. Without a clone there is nothing to check or remove.
OFFLINE=""
VERWIJDER=""
for a in "${OPTIES[@]+"${OPTIES[@]}"}"; do
  OFFLINE=1
  [ "$a" = "--verwijder" ] && VERWIJDER=1
done
if [ -n "$OFFLINE" ]; then
  if [ ! -f "$MAP/werkplek/installeer.mjs" ]; then
    trap - ERR
    if [ -n "$VERWIJDER" ]; then echo "Er stond niets van de AI-werkplek op deze computer."; else echo "De AI-werkplek is nog niet geinstalleerd op deze computer."; fi
    exit 0
  fi
  heeft node || stop "Hiervoor heb ik Node nodig en dat staat niet op deze computer; vraag een collega om hulp."
  trap - ERR
  exec node "$MAP/werkplek/installeer.mjs" "${OPTIES[@]}"
fi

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

# U183: kijk na het inloggen of je alles kunt zien wat je nodig hebt, en zeg anders precies wat er mist (met een bericht voor Shaniel).
# Alleen een 404 betekent "geen toegang"; elke andere fout (netwerk, limiet) is "GitHub was even niet bereikbaar". Er wordt niets geheims getoond.
toegang_stop() {  # $1 = zin, $2 = bericht voor Shaniel (mag leeg)
  trap - ERR
  echo "$1"
  if [ -n "${2:-}" ]; then echo; echo "Stuur Shaniel dit bericht:"; echo "$2"; fi
  exit 1
}
BEREIKBAAR="GitHub was even niet bereikbaar. Probeer het over een minuut opnieuw."
gh_vraag() {  # zet de uitvoer in $UIT en geeft 0 (gelukt), 4 (404) of 1 (iets anders)
  if UIT=$(gh api "$@" 2>&1); then return 0; fi
  case "$UIT" in *"HTTP 404"*) return 4 ;; esac
  return 1
}
gh auth status >/dev/null 2>&1 || toegang_stop "Je bent nog niet ingelogd bij GitHub. Log in met: gh auth login --web"
gh_vraag user --jq .login || toegang_stop "$BEREIKBAAR"
NAAM="$UIT"
STAND=0
gh_vraag user/memberships/orgs/GlobaalApplications --jq .state || STAND=$?
if [ "$STAND" = 4 ]; then
  toegang_stop "Je bent nog geen lid van GlobaalApplications op GitHub." "Shaniel, kun je mij ($NAAM) uitnodigen voor GlobaalApplications op GitHub en toevoegen aan het team app-bouwers?"
elif [ "$STAND" != 0 ]; then
  toegang_stop "$BEREIKBAAR"
fi
[ "$UIT" = "pending" ] && toegang_stop "Je uitnodiging voor GlobaalApplications staat nog open. Open de mail van GitHub en klik op Accepteren, of ga naar https://github.com/orgs/GlobaalApplications/invitation"
STAND=0
gh_vraag repos/GlobaalApplications/app-sjabloon --jq .name || STAND=$?
if [ "$STAND" = 4 ]; then
  toegang_stop "Je bent lid van GlobaalApplications, maar je kunt het sjabloon (app-sjabloon) nog niet zien." "Shaniel, kun je mij ($NAAM) toevoegen aan het team app-bouwers? Ik kan app-sjabloon nog niet zien."
elif [ "$STAND" != 0 ]; then
  toegang_stop "$BEREIKBAAR"
fi
STAND=0
gh_vraag repos/GlobaalApplications/claude-plugins --jq .name || STAND=$?
if [ "$STAND" = 4 ]; then
  toegang_stop "Je bent lid van GlobaalApplications, maar je kunt de plugins (claude-plugins) nog niet zien." "Shaniel, kun je mij ($NAAM) toevoegen aan het team app-bouwers? Ik kan claude-plugins nog niet zien."
elif [ "$STAND" != 0 ]; then
  toegang_stop "$BEREIKBAAR"
fi
echo "Je hebt toegang tot alles wat je nodig hebt."

# Omgevingsvariabelen die git naar een andere map of instelling kunnen sturen: leeg voor het ophalen.
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_COMMON_DIR \
  GIT_CONFIG GIT_CONFIG_GLOBAL GIT_CONFIG_SYSTEM GIT_CONFIG_PARAMETERS GIT_CONFIG_COUNT GIT_SSH GIT_SSH_COMMAND \
  GIT_PROXY_COMMAND GIT_TEMPLATE_DIR GIT_EXEC_PATH

FOUT="Het ophalen van de installatie is niet gelukt; vraag een collega om hulp."
# Haalt alleen de tag stabiel op (nooit main), eist dat het een tag met een naam en datum is, en zet de commit in $SHA.
haal_release() {  # werkt in $MAP
  git -C "$MAP" fetch --quiet --no-tags origin "+refs/tags/$REF:refs/werkplek/$REF" || stop "$FOUT"
  [ "$(git -C "$MAP" cat-file -t "refs/werkplek/$REF" 2>/dev/null)" = "tag" ] || stop "Er is nog geen uitgebrachte versie; vraag een collega om hulp."
  SHA=$(git -C "$MAP" rev-parse --verify --quiet "refs/werkplek/$REF^{commit}") || stop "$FOUT"
}
if [ -e "$MAP" ]; then
  # Een map die er al staat, moet onze eigen kopie zijn; anders blijf ik eraf.
  BRON=$(git -C "$MAP" remote get-url origin 2>/dev/null) || stop "In $MAP staat iets anders dan de installatie; vraag een collega om hulp."
  [ "$BRON" = "$URL" ] || stop "In $MAP staat iets anders dan de installatie; vraag een collega om hulp."
  haal_release
  # Nooit terug in de tijd: wat er staat moet een voorganger zijn van de uitgebrachte versie.
  git -C "$MAP" merge-base --is-ancestor HEAD "$SHA" 2>/dev/null || stop "Deze uitgebrachte versie past niet bij wat er al staat; vraag een collega om hulp."
  git -C "$MAP" checkout --quiet --force -B "$TAK" "$SHA" || stop "$FOUT"
  git -C "$MAP" reset --quiet --hard "$SHA" || stop "$FOUT"
  git -C "$MAP" clean --quiet -fdx || stop "$FOUT"
else
  mkdir -p "$(dirname "$MAP")" || stop "$FOUT"
  git clone --quiet --no-checkout "$URL" "$MAP" || stop "$FOUT"
  haal_release
  git -C "$MAP" checkout --quiet --force -B "$TAK" "$SHA" || stop "$FOUT"
fi

trap - ERR
exec node "$MAP/werkplek/installeer.mjs" "${OPTIES[@]+"${OPTIES[@]}"}" </dev/tty

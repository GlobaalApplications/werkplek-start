# werkplek-start

De twee startbestanden van de AI-werkplek. Ze bevatten geen geheim: ze installeren wat ontbreekt (na een vraag), laten je inloggen bij GitHub, halen de installatie op uit GlobaalApplications/claude-plugins (altijd die repository, altijd de uitgebrachte versie: de tag `stabiel`, nooit de nieuwste stand van main) en starten die.

**Windows** (PowerShell):

    irm https://raw.githubusercontent.com/GlobaalApplications/werkplek-start/main/installeer.ps1 | iex

**Mac** (Terminal):

    curl -fsSL https://raw.githubusercontent.com/GlobaalApplications/werkplek-start/main/installeer.sh | bash

Controleren of alles in orde is: voeg `--check` toe als je het bestand zelf draait (`bash installeer.sh --check`, of `powershell -ExecutionPolicy Bypass -File installeer.ps1 --check`).

Deze bestanden zijn een kopie van `werkplek/start/` in GlobaalApplications/claude-plugins; wijzigingen gaan eerst daar, via een pull request.

# AI-werkplek: start op Windows. Dit bestand mag openbaar staan: er staat geen geheim in.
# Gebruik (in PowerShell):
#   irm https://raw.githubusercontent.com/GlobaalApplications/werkplek-start/main/installeer.ps1 | iex
# of, als je het bestand hebt gekregen:
#   powershell -ExecutionPolicy Bypass -File installeer.ps1 [--check | --verwijder]
#
# Wat het doet: installeert git, Node en GitHub als die ontbreken (na een vraag), logt in bij GitHub, haalt
# GlobaalApplications/claude-plugins op (altijd die repository, altijd de uitgebrachte versie: de tag stabiel, nooit de nieuwste
# stand van main) en start daar werkplek/installeer.mjs. Een uitgebrachte versie die ouder is dan wat er al staat, of er niets
# mee te maken heeft, wordt geweigerd.
# De naam van de repository en de tak staan hieronder vast; niets wat je meegeeft kan ze veranderen.
#
# Alles staat in een eigen blok (& { ... }): er blijft geen variabele of functie achter in het venster, en exit wordt
# alleen gebruikt als dit bestand met -File draait (met irm | iex zou exit het venster sluiten).
& {
  # Continue: Windows PowerShell 5.1 maakt van stderr van git en gh een fout onder Stop. Elke exit-code wordt hieronder
  # zelf gecontroleerd.
  $ErrorActionPreference = 'Continue'
  $Url = 'https://github.com/GlobaalApplications/claude-plugins.git'
  $Ref = 'stabiel'   # de tag die alleen de beheerder verplaatst, na controle van wat erin zit
  $Tak = 'main'
  $Map = Join-Path $env:USERPROFILE '.globaal\claude-plugins'
  $MinNode = 26
  # Omgevingsvariabelen die git naar een andere map of instelling kunnen sturen; leeg tijdens het ophalen.
  $GitVars = @('GIT_DIR', 'GIT_WORK_TREE', 'GIT_INDEX_FILE', 'GIT_OBJECT_DIRECTORY', 'GIT_ALTERNATE_OBJECT_DIRECTORIES',
    'GIT_COMMON_DIR', 'GIT_CONFIG', 'GIT_CONFIG_GLOBAL', 'GIT_CONFIG_SYSTEM', 'GIT_CONFIG_PARAMETERS', 'GIT_CONFIG_COUNT',
    'GIT_SSH', 'GIT_SSH_COMMAND', 'GIT_PROXY_COMMAND', 'GIT_TEMPLATE_DIR', 'GIT_EXEC_PATH')

  # Alleen deze opties gaan door naar de installatie.
  $Opties = @()
  foreach ($a in @($args)) {
    if ($a -eq '--check' -or $a -eq '--verwijder') { $Opties += $a }
  }

  function Heeft($cmd) { return [bool](Get-Command $cmd -ErrorAction SilentlyContinue) }
  function NodeVersie {
    if (-not (Heeft 'node')) { return 0 }
    $v = (& node --version) -replace '^v', ''
    return [int]($v.Split('.')[0])
  }
  function Klaar($code) { if ($PSCommandPath) { exit $code } }

  # U190: --verwijder and --check need no network, no GitHub login and no installs: with the clone already on this computer they
  # run its installeer.mjs straight away. Without a clone there is nothing to check or remove.
  if ($Opties.Count -gt 0) {
    if (-not (Test-Path (Join-Path $Map 'werkplek\installeer.mjs'))) {
      if ($Opties -contains '--verwijder') { Write-Host 'Er stond niets van de AI-werkplek op deze computer.' } else { Write-Host 'De AI-werkplek is nog niet geinstalleerd op deze computer.' }
      Klaar 0; return
    }
    if (-not (Heeft 'node')) { Write-Host 'Hiervoor heb ik Node nodig en dat staat niet op deze computer; vraag een collega om hulp.'; Klaar 1; return }
    node (Join-Path $Map 'werkplek\installeer.mjs') @Opties
    Klaar $LASTEXITCODE; return
  }

  $Ontbreekt = @()
  if (-not (Heeft 'git')) { $Ontbreekt += @{ Naam = 'git'; Id = 'Git.Git' } }
  if ((NodeVersie) -lt $MinNode) { $Ontbreekt += @{ Naam = "Node $MinNode of nieuwer"; Id = 'OpenJS.NodeJS' } }
  if (-not (Heeft 'gh')) { $Ontbreekt += @{ Naam = 'GitHub'; Id = 'GitHub.cli' } }

  if ($Ontbreekt.Count -gt 0) {
    if (-not (Heeft 'winget')) {
      Write-Host 'Op deze computer kan ik niets zelf installeren; vraag een collega om hulp.'
      Klaar 1; return
    }
    $Lijst = ($Ontbreekt | ForEach-Object { $_.Naam }) -join ', '
    $Antwoord = Read-Host "Ik moet nog $Lijst installeren op je computer. Mag dat? (ja/nee)"
    if ($Antwoord -notmatch '^(j|ja|y|yes)$') { Write-Host 'Dan stop ik hier.'; Klaar 1; return }
    foreach ($o in $Ontbreekt) {
      winget install --id $o.Id -e --accept-source-agreements --accept-package-agreements
      if ($LASTEXITCODE -ne 0) { Write-Host 'Het installeren is niet gelukt; vraag een collega om hulp.'; Klaar 1; return }
    }
    Write-Host 'Alles is geinstalleerd. Sluit dit venster, open een nieuw PowerShell-venster en start dit nog een keer.'
    Klaar 0; return
  }

  gh auth status *> $null
  if ($LASTEXITCODE -ne 0) {
    Write-Host 'Ik open nu GitHub in je browser; log daar in en klik op toestaan.'
    gh auth login --web --git-protocol https --hostname github.com
    if ($LASTEXITCODE -ne 0) { Write-Host 'Inloggen bij GitHub is niet gelukt; probeer het opnieuw.'; Klaar 1; return }
  }
  gh auth setup-git --hostname github.com
  if ($LASTEXITCODE -ne 0) { Write-Host 'Inloggen bij GitHub is niet gelukt; probeer het opnieuw.'; Klaar 1; return }

  # U183: kijk na het inloggen of je alles kunt zien wat je nodig hebt, en zeg anders precies wat er mist (met een bericht voor Shaniel).
  # Alleen een 404 betekent "geen toegang"; elke andere fout (netwerk, limiet) is "GitHub was even niet bereikbaar". Er wordt niets geheims getoond.
  $Bereikbaar = 'GitHub was even niet bereikbaar. Probeer het over een minuut opnieuw.'
  function Toegang-Stop($Zin, $Bericht) {
    Write-Host $Zin
    if ($Bericht) { Write-Host ''; Write-Host 'Stuur Shaniel dit bericht:'; Write-Host $Bericht }
  }
  # Geeft @{ Code = 0 (gelukt) / 4 (404) / 1 (iets anders); Uit = tekst }.
  function Gh-Vraag([string[]]$Vraag) {
    $Uit = (& gh api @Vraag 2>&1 | Out-String).Trim()
    $Code = 1
    if ($LASTEXITCODE -eq 0) { $Code = 0 } elseif ($Uit -match 'HTTP 404') { $Code = 4 }
    return @{ Code = $Code; Uit = $Uit }
  }
  gh auth status *> $null
  if ($LASTEXITCODE -ne 0) { Toegang-Stop 'Je bent nog niet ingelogd bij GitHub. Log in met: gh auth login --web' ''; Klaar 1; return }
  $R = Gh-Vraag @('user', '--jq', '.login')
  if ($R.Code -ne 0) { Toegang-Stop $Bereikbaar ''; Klaar 1; return }
  $Naam = $R.Uit
  $R = Gh-Vraag @('user/memberships/orgs/GlobaalApplications', '--jq', '.state')
  if ($R.Code -eq 4) { Toegang-Stop 'Je bent nog geen lid van GlobaalApplications op GitHub.' "Shaniel, kun je mij ($Naam) uitnodigen voor GlobaalApplications op GitHub en toevoegen aan het team app-bouwers?"; Klaar 1; return }
  if ($R.Code -ne 0) { Toegang-Stop $Bereikbaar ''; Klaar 1; return }
  if ($R.Uit -eq 'pending') { Toegang-Stop 'Je uitnodiging voor GlobaalApplications staat nog open. Open de mail van GitHub en klik op Accepteren, of ga naar https://github.com/orgs/GlobaalApplications/invitation' ''; Klaar 1; return }
  $R = Gh-Vraag @('repos/GlobaalApplications/app-sjabloon', '--jq', '.name')
  if ($R.Code -eq 4) { Toegang-Stop 'Je bent lid van GlobaalApplications, maar je kunt het sjabloon (app-sjabloon) nog niet zien.' "Shaniel, kun je mij ($Naam) toevoegen aan het team app-bouwers? Ik kan app-sjabloon nog niet zien."; Klaar 1; return }
  if ($R.Code -ne 0) { Toegang-Stop $Bereikbaar ''; Klaar 1; return }
  $R = Gh-Vraag @('repos/GlobaalApplications/claude-plugins', '--jq', '.name')
  if ($R.Code -eq 4) { Toegang-Stop 'Je bent lid van GlobaalApplications, maar je kunt de plugins (claude-plugins) nog niet zien.' "Shaniel, kun je mij ($Naam) toevoegen aan het team app-bouwers? Ik kan claude-plugins nog niet zien."; Klaar 1; return }
  if ($R.Code -ne 0) { Toegang-Stop $Bereikbaar ''; Klaar 1; return }
  Write-Host 'Je hebt toegang tot alles wat je nodig hebt.'

  $Fout = 'Het ophalen van de installatie is niet gelukt; vraag een collega om hulp.'
  # Haalt alleen de tag stabiel op (nooit main), eist dat het een tag met een naam en datum is, en geeft de commit terug (anders $null).
  function Haal-Release($Dir) {
    git -C $Dir fetch --quiet --no-tags origin "+refs/tags/${Ref}:refs/werkplek/$Ref"
    if ($LASTEXITCODE -ne 0) { Write-Host $Fout; return $null }
    $Soort = git -C $Dir cat-file -t "refs/werkplek/$Ref" 2> $null
    if ($LASTEXITCODE -ne 0 -or $Soort -ne 'tag') { Write-Host 'Er is nog geen uitgebrachte versie; vraag een collega om hulp.'; return $null }
    $Commit = git -C $Dir rev-parse --verify --quiet "refs/werkplek/$Ref^{commit}"
    if ($LASTEXITCODE -ne 0 -or -not $Commit) { Write-Host $Fout; return $null }
    return $Commit
  }
  $Bewaard = @{}
  foreach ($n in $GitVars) {
    $v = [Environment]::GetEnvironmentVariable($n, 'Process')
    if ($null -ne $v) { $Bewaard[$n] = $v; [Environment]::SetEnvironmentVariable($n, $null, 'Process') }
  }
  $Gelukt = $false
  try {
    if (Test-Path $Map) {
      # Een map die er al staat, moet onze eigen kopie zijn; anders blijf ik eraf.
      $Bron = git -C $Map remote get-url origin 2> $null
      if ($LASTEXITCODE -ne 0 -or $Bron -ne $Url) {
        Write-Host "In $Map staat iets anders dan de installatie; vraag een collega om hulp."
        Klaar 1; return
      }
      $Sha = Haal-Release $Map
      if (-not $Sha) { Klaar 1; return }
      # Nooit terug in de tijd: wat er staat moet een voorganger zijn van de uitgebrachte versie.
      git -C $Map merge-base --is-ancestor HEAD $Sha 2> $null
      if ($LASTEXITCODE -ne 0) { Write-Host "Deze uitgebrachte versie past niet bij wat er al staat; vraag een collega om hulp."; Klaar 1; return }
      git -C $Map checkout --quiet --force -B $Tak $Sha
      if ($LASTEXITCODE -ne 0) { Write-Host $Fout; Klaar 1; return }
      git -C $Map reset --quiet --hard $Sha
      if ($LASTEXITCODE -ne 0) { Write-Host $Fout; Klaar 1; return }
      git -C $Map clean --quiet -fdx
      if ($LASTEXITCODE -ne 0) { Write-Host $Fout; Klaar 1; return }
    } else {
      New-Item -ItemType Directory -Force -Path (Split-Path $Map) | Out-Null
      git clone --quiet --no-checkout $Url $Map
      if ($LASTEXITCODE -ne 0) { Write-Host $Fout; Klaar 1; return }
      $Sha = Haal-Release $Map
      if (-not $Sha) { Klaar 1; return }
      git -C $Map checkout --quiet --force -B $Tak $Sha
      if ($LASTEXITCODE -ne 0) { Write-Host $Fout; Klaar 1; return }
    }
    $Gelukt = $true
  } finally {
    foreach ($n in $Bewaard.Keys) { [Environment]::SetEnvironmentVariable($n, $Bewaard[$n], 'Process') }
  }
  if (-not $Gelukt) { return }

  node (Join-Path $Map 'werkplek\installeer.mjs') @Opties
  Klaar $LASTEXITCODE
} @args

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

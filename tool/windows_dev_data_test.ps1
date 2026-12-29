# Lance Notium dev sur une machine Windows de GitHub et vérifie qu'il écrit dans
# son propre dossier, jamais dans celui de Notium (bug du 29/12/2026).
param([Parameter(Mandatory)][string]$Folder)
$ErrorActionPreference = 'Stop'
if (-not $env:GITHUB_ACTIONS) { throw 'à lancer seulement sur une machine jetable de GitHub Actions' }

$stable = Join-Path $env:APPDATA 'Notium\Notium'
$dev = Join-Path $env:APPDATA 'Notium\Notium dev'
foreach ($path in $stable, $dev) {
  if (Test-Path $path) { throw "$path existe déjà : l'essai ne prouverait rien" }
}

$process = Start-Process (Join-Path (Resolve-Path $Folder) 'notium.exe') -PassThru
$null = $process.Handle # garde le code de sortie
Start-Sleep 20
$process.Refresh()
if ($process.HasExited) { throw ('Notium dev s''est arrêté, code 0x{0:X8}' -f $process.ExitCode) }
$title = $process.MainWindowTitle
Stop-Process $process
$process.WaitForExit()

Get-ChildItem (Join-Path $env:APPDATA 'Notium') -Recurse -Depth 1 | ForEach-Object { Write-Host "  $($_.FullName)" }
if ($title -ne 'Notium dev') { throw "titre de la fenêtre : « $title »" }
if (-not (Test-Path $dev)) { throw "$dev n'a pas été créé" }
if (Test-Path $stable) { throw "Notium dev a écrit dans $stable" }
Write-Host 'Essai réussi.'
exit 0

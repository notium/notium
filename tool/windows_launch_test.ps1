# Lance Notium depuis son zip sur une machine Windows de GitHub, après en avoir
# retiré les bibliothèques qui manquent sur certains PC (bug du 24/12/2026) :
# celles de Visual C++ et de Media Foundation (éditions « N » de Windows).
param([Parameter(Mandatory)][string]$Zip)
$ErrorActionPreference = 'Stop'
if (-not $env:GITHUB_ACTIONS) { throw 'à lancer seulement sur une machine jetable de GitHub Actions' }

$folder = Join-Path $env:RUNNER_TEMP 'notium-essai'
Expand-Archive $Zip $folder

$absent = 'msvcp140.dll', 'vcruntime140.dll', 'vcruntime140_1.dll',
  'mf.dll', 'mfplat.dll', 'mfreadwrite.dll'
foreach ($dll in $absent) {
  $path = Join-Path $env:SystemRoot "System32\$dll"
  if (-not (Test-Path $path)) { continue }
  takeown /F $path /A | Out-Null
  icacls $path /grant '*S-1-5-32-544:F' | Out-Null
  Rename-Item $path "$dll.absent"
}

# Java, Python et d'autres outils de la machine ont leurs propres copies de
# vcruntime140.dll, que Windows trouverait par le PATH.
$env:PATH = "$env:SystemRoot\System32;$env:SystemRoot"

# Une bibliothèque manquante arrête le programme au lieu d'ouvrir une fenêtre
# d'erreur que personne ne fermerait ; les programmes lancés en héritent.
Add-Type -Namespace Essai -Name Systeme -MemberDefinition @'
[DllImport("kernel32.dll")] public static extern uint SetErrorMode(uint mode);
[DllImport("kernel32.dll", CharSet = CharSet.Unicode)] public static extern IntPtr LoadLibraryExW(string name, IntPtr file, uint flags);
'@
[Essai.Systeme]::SetErrorMode(0x8003) | Out-Null
foreach ($dll in $absent) {
  # 0x800 : dossier système seulement.
  if ([Essai.Systeme]::LoadLibraryExW($dll, [IntPtr]::Zero, 0x800) -ne [IntPtr]::Zero) {
    throw "$dll est encore dans Windows : l'essai ne prouverait rien"
  }
  # La même, par le PATH.
  if (where.exe $dll 2>$null) { throw "$dll est encore dans le PATH" }
}

function Test-Launch {
  $process = Start-Process (Join-Path $folder 'notium.exe') -WorkingDirectory $folder -PassThru
  $null = $process.Handle # garde le code de sortie
  Start-Sleep 20
  $process.Refresh()
  if ($process.HasExited) {
    Write-Host ('  arrêté, code 0x{0:X8}' -f $process.ExitCode)
    return $false
  }
  $title = $process.MainWindowTitle
  Write-Host "  en marche, fenêtre « $title »"
  $process.Modules | Where-Object ModuleName -In $absent | ForEach-Object { Write-Host "  $($_.FileName)" }
  Stop-Process $process
  $process.WaitForExit()
  return $title -eq 'Notium'
}

Write-Host 'Notium, tel que livré :'
if (-not (Test-Launch)) { throw 'Notium ne se lance pas' }

# Contre-épreuve : sans une bibliothèque du zip, l'essai doit échouer.
Write-Host 'Notium, sans vcruntime140.dll dans son dossier :'
Rename-Item (Join-Path $folder 'vcruntime140.dll') 'vcruntime140.dll.absent'
if (Test-Launch) { throw 'cet essai ne voit pas une bibliothèque manquante' }
Write-Host 'Essai réussi.'
exit 0

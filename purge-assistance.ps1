# Purge d'« Assistance E-IMTS » et de son Supremo, pour refaire une installation propre sur un PC de TEST.
#
# À lancer dans PowerShell ouvert en administrateur :
#   Invoke-WebRequest https://raw.githubusercontent.com/E-IMTS/Assistance_E-IMTS/main/purge-assistance.ps1 -OutFile "$env:TEMP\purge.ps1" -UseBasicParsing
#   powershell -ExecutionPolicy Bypass -File "$env:TEMP\purge.ps1"
# Le script montre ce qu'il va supprimer et demande de taper OUI. Rien n'est récupérable ensuite.
#
# Supprimé, pour toutes les sessions Windows du PC : le logiciel, helpdesk.ini, l'état du poste, les raccourcis, le Supremo
# installé avec Assistance (son service et ses tâches Windows compris) et les réglages de Supremo (licence acceptée, accord du client, identifiant).
# Jamais touché : E-IMTS BACKUP, Duplicati, et un Supremo installé à part. Dans ce dernier cas les réglages de Supremo, qui sont
# communs, sont gardés : le premier lancement ne sera pas tout à fait celui d'un PC neuf.
param([switch]$Oui)   # -Oui : sans question, pour les essais automatiques
$ErrorActionPreference = 'Stop'
$nom = 'Assistance E-IMTS'
$cle = '{6F1C2B7E-3D9A-4E52-9B0C-8A47E1D2C3F5}_is1'   # AppId de installateur.iss
$desinstaller = 'Software\Microsoft\Windows\CurrentVersion\Uninstall'

$moi = [Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
if (-not $moi.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    Write-Host 'Ouvrez PowerShell en administrateur, puis relancez ce script.' -ForegroundColor Red
    exit 1
}

# --- Le service de Supremo est-il celui d'Assistance ? Elle pose ces deux tâches avec lui (1.17 et après)
$taches = @("$nom - ouvrir Supremo", "$nom - fermer Supremo" | Where-Object { Get-ScheduledTask -TaskName $_ -ErrorAction SilentlyContinue })
$dossierService = Join-Path $(if (${env:ProgramFiles(x86)}) { ${env:ProgramFiles(x86)} } else { $env:ProgramFiles }) 'Supremo'

# --- Un autre Supremo sur ce PC ? (service, ou installé dans Program Files)
$autre = @()
if (-not $taches) { $autre += @(Get-Service 'SupremoService' -ErrorAction SilentlyContinue | ForEach-Object { 'service ' + $_.Name }) }
$autre += @($env:ProgramFiles, ${env:ProgramFiles(x86)} | Where-Object { $_ } | ForEach-Object { Join-Path $_ 'Supremo\Supremo.exe' } |
    Where-Object { (Test-Path -LiteralPath $_) -and -not ($taches -and $_ -like "$dossierService\*") })

# --- Ce qu'il y a à supprimer
$profils = @(Get-CimInstance Win32_UserProfile | Where-Object { -not $_.Special -and $_.LocalPath } | ForEach-Object { $_.LocalPath })
$chemins = @()
foreach ($p in $profils) {
    $chemins += "$p\AppData\Local\Programs\$nom", "$p\AppData\Roaming\$nom", "$p\AppData\Local\Temp\$nom mise a jour"
    $chemins += "$p\AppData\Roaming\Microsoft\Windows\Start Menu\Programs\$nom.lnk"
    $chemins += "$p\AppData\Roaming\Microsoft\Windows\Start Menu\Programs\Startup\$nom.lnk", "$p\Desktop\$nom.lnk"
    $chemins += @(Get-ChildItem -Path "$p\OneDrive*\*\$nom.lnk" -ErrorAction SilentlyContinue | ForEach-Object { $_.FullName })
}
if (-not $autre) {
    $chemins += "$env:ProgramData\SupremoRemoteDesktop", "$env:SystemRoot\Temp\SupremoRemoteDesktop"
    foreach ($p in $profils) { $chemins += "$p\AppData\Local\SupremoRemoteDesktop", "$p\AppData\Local\Temp\SupremoRemoteDesktop" }
}
if ($taches) { $chemins += $dossierService }
$chemins = @($chemins | Where-Object { Test-Path -LiteralPath $_ })
$cles = @(Get-ChildItem 'Registry::HKEY_USERS' -ErrorAction SilentlyContinue | ForEach-Object { "Registry::$($_.Name)\$desinstaller\$cle" } |
    Where-Object { Test-Path -LiteralPath $_ })
# Ancienne installation « pour tous » (1.8 et avant) : elle a son propre désinstallateur
$anciens = @($env:ProgramFiles, ${env:ProgramFiles(x86)} | Where-Object { $_ } | ForEach-Object { Join-Path $_ "$nom\unins000.exe" } |
    Where-Object { Test-Path -LiteralPath $_ } | Select-Object -Unique)

function Programmes {
    # Assistance, et le Supremo de son dossier. Un Supremo au chemin illisible (lancé par le système) n'est pris que s'il n'y en a pas d'autre
    Get-CimInstance Win32_Process | Where-Object {
        $_.Name -eq "$nom.exe" -or ($_.Name -like 'Supremo*' -and $_.Name -notlike 'SupremoService*' -and (
            $_.ExecutablePath -like "*\Programs\$nom\Supremo\*" -or ($taches -and $_.ExecutablePath -like "$dossierService\*") -or
            (-not $autre -and (-not $_.ExecutablePath -or $_.ExecutablePath -like '*\SupremoRemoteDesktop\*'))))
    }
}

$enCours = @(Programmes)
if (-not ($chemins + $cles + $anciens + $enCours + $taches)) { Write-Host "Rien à supprimer : $nom n'est pas sur ce PC."; exit 0 }
Write-Host "`nCe script va fermer :" -ForegroundColor Yellow
$enCours | ForEach-Object { Write-Host "  $($_.Name) ($($_.ProcessId))" }
Write-Host 'et supprimer définitivement :' -ForegroundColor Yellow
$chemins + $cles + $anciens | ForEach-Object { Write-Host "  $_" }
$taches | ForEach-Object { Write-Host "  tâche Windows « $_ »" }
if ($taches) { Write-Host '  service SupremoService' }
if ($autre) { Write-Host "`nAutre Supremo trouvé ($($autre -join ', ')) : il est gardé, avec les réglages de Supremo." -ForegroundColor Cyan }
if (-not $Oui -and (Read-Host "`nTapez OUI pour continuer") -cne 'OUI') { Write-Host 'Annulé, rien de supprimé.'; exit 0 }

# --- Fermer, puis supprimer
$ErrorActionPreference = 'Continue'
if ($taches) {   # le service d'abord : il relancerait Supremo
    Stop-Service 'SupremoService' -Force -ErrorAction SilentlyContinue
    & "$env:SystemRoot\System32\sc.exe" delete SupremoService | Out-Null
    Remove-Item 'HKLM:\SYSTEM\CurrentControlSet\Control\SafeBoot\Network\SupremoService' -Recurse -Force -ErrorAction SilentlyContinue
}
foreach ($essai in 1..3) {
    foreach ($p in @(Programmes)) { & "$env:SystemRoot\System32\taskkill.exe" /F /PID $p.ProcessId 2>&1 | Out-Null }
    Start-Sleep 1
}
$restent = @(Programmes)
if ($restent) {
    Write-Host "Windows refuse de fermer : $(($restent | ForEach-Object { $_.Name }) -join ', ')." -ForegroundColor Red
    Write-Host "Redémarrez le PC, n'ouvrez pas Assistance, puis relancez ce script. Rien n'a été supprimé."
    exit 1
}
foreach ($a in $anciens) { Start-Process $a '/VERYSILENT /SUPPRESSMSGBOXES /NORESTART' -Wait }
$taches | ForEach-Object { Unregister-ScheduledTask -TaskName $_ -Confirm:$false }
foreach ($c in $chemins + $cles) { Remove-Item -LiteralPath $c -Recurse -Force -ErrorAction SilentlyContinue }

$reste = @($chemins + $cles + $anciens | Where-Object { Test-Path -LiteralPath $_ })
if ($reste) {
    Write-Host "`nPas supprimé (redémarrez, puis relancez ce script) :" -ForegroundColor Red
    $reste | ForEach-Object { Write-Host "  $_" }
    exit 1
}
Write-Host "`nTout est supprimé. Redémarrez le PC, puis lancez le setup." -ForegroundColor Green
Write-Host "Le PC devra être autorisé de nouveau dans l'intranet. Avec le même client, il retrouvera sa fiche et ses demandes."
exit 0

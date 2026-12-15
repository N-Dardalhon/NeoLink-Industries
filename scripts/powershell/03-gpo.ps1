# Partie GPO : GPO_Lab, raccourci www.cesi.fr, blocage CMD, blocage USB, Windows Update + Defender
$ProgressPreference = 'SilentlyContinue'
$ErrorActionPreference = 'Continue'
Import-Module GroupPolicy, ActiveDirectory
$dom  = Get-ADDomain; $base = $dom.DistinguishedName; $fqdn = $dom.DNSRoot
$ouAdm = "OU=Administratif,$base"; $ouIT = "OU=IT,$base"

function Get-OrNewGPO($name, $target) {
  $g = Get-GPO -Name $name -ErrorAction SilentlyContinue
  if (-not $g) { $g = New-GPO -Name $name; $g | New-GPLink -Target $target | Out-Null; "GPO $name créée et liée à $target" }
  $g
}

# GPO vide liée à Administratif (démarche du workshop)
Get-OrNewGPO 'GPO_Lab' $ouAdm | Out-Null

# 1) Raccourci www.cesi.fr sur le bureau (Configuration utilisateur > Préférences > Paramètres Windows > Raccourcis)
$g = Get-OrNewGPO 'GPO_IT_Raccourci_CESI' $ouIT
$dir = "\\$fqdn\SYSVOL\$fqdn\Policies\{$($g.Id)}\User\Preferences\Shortcuts"
New-Item -ItemType Directory -Path $dir -Force | Out-Null
$uid = [guid]::NewGuid().ToString('B').ToUpper()
@"
<?xml version="1.0" encoding="utf-8"?>
<Shortcuts clsid="{872ECB34-B2EC-401b-A585-D32574AA90EE}"><Shortcut clsid="{4F2F7C55-2790-433e-8127-0739D1CFA327}" name="CESI" status="CESI" image="0" changed="$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')" uid="$uid"><Properties pidl="" targetType="URL" action="U" comment="Site CESI" shortcutKey="0" startIn="" arguments="" iconIndex="0" targetPath="https://www.cesi.fr" iconPath="" window="" shortcutPath="%DesktopDir%\CESI"/></Shortcut></Shortcuts>
"@ | Set-Content "$dir\Shortcuts.xml" -Encoding UTF8
# Déclarer l'extension "Raccourcis" côté utilisateur + incrémenter la version utilisateur de la GPO
$gpoDN = "CN={$($g.Id)},CN=Policies,CN=System,$base"
Set-ADObject $gpoDN -Replace @{
  gPCUserExtensionNames = '[{00000000-0000-0000-0000-000000000000}{CEFFA6E2-E3BD-421B-852C-6F6A79A59BC1}][{C418DD9D-0D14-4EFB-8FBF-CFE535C8FAC7}{CEFFA6E2-E3BD-421B-852C-6F6A79A59BC1}]'
  versionNumber = 131072 }
Set-Content "\\$fqdn\SYSVOL\$fqdn\Policies\{$($g.Id)}\GPT.INI" "[General]`r`nVersion=131072" -Encoding ASCII

# 2) Bloquer l'invite de commandes (Config. utilisateur > Modèles d'admin > Système)
#    valeur 2 = CMD bloqué mais scripts .bat de connexion autorisés
$g = Get-OrNewGPO 'GPO_IT_Bloquer_CMD' $ouIT
Set-GPRegistryValue -Guid $g.Id -Key 'HKCU\Software\Policies\Microsoft\Windows\System' -ValueName DisableCMD -Type DWord -Value 2 | Out-Null

# 3) Bloquer les périphériques de stockage amovibles / USB (Config. ordinateur > Modèles d'admin > Système > Accès au stockage amovible)
$g = Get-OrNewGPO 'GPO_IT_Bloquer_USB' $ouIT
Set-GPRegistryValue -Guid $g.Id -Key 'HKLM\Software\Policies\Microsoft\Windows\RemovableStorageDevices' -ValueName Deny_All -Type DWord -Value 1 | Out-Null

# 4) Windows Update + Microsoft Defender (Config. ordinateur > Modèles d'admin > Composants Windows)
$g = Get-OrNewGPO 'GPO_IT_WU_Defender' $ouIT
$wu = 'HKLM\Software\Policies\Microsoft\Windows\WindowsUpdate\AU'
Set-GPRegistryValue -Guid $g.Id -Key $wu -ValueName NoAutoUpdate        -Type DWord -Value 0 | Out-Null
Set-GPRegistryValue -Guid $g.Id -Key $wu -ValueName AUOptions           -Type DWord -Value 4 | Out-Null   # téléchargement + installation planifiée
Set-GPRegistryValue -Guid $g.Id -Key $wu -ValueName ScheduledInstallDay -Type DWord -Value 0 | Out-Null   # tous les jours
Set-GPRegistryValue -Guid $g.Id -Key $wu -ValueName ScheduledInstallTime -Type DWord -Value 12 | Out-Null # 12h
$def = 'HKLM\Software\Policies\Microsoft\Windows Defender'
Set-GPRegistryValue -Guid $g.Id -Key "$def\Real-Time Protection" -ValueName DisableRealtimeMonitoring -Type DWord -Value 0 | Out-Null
Set-GPRegistryValue -Guid $g.Id -Key "$def\Spynet"               -ValueName SpynetReporting -Type DWord -Value 2 | Out-Null       # protection cloud avancée
Set-GPRegistryValue -Guid $g.Id -Key "$def\Scan"                 -ValueName DisableRemovableDriveScanning -Type DWord -Value 0 | Out-Null
Set-GPRegistryValue -Guid $g.Id -Key $def -ValueName PUAProtection -Type DWord -Value 1 | Out-Null               # bloquer applis potentiellement indésirables

"===== GPO liées à l'OU IT ====="; (Get-GPInheritance -Target $ouIT).GpoLinks | Format-Table DisplayName, Enabled, Order -AutoSize
"===== Default Domain Policy (rapport HTML) ====="
Get-GPOReport -Name 'Default Domain Policy' -ReportType Html -Path C:\Rapport-DefaultDomainPolicy.html
Get-GPOReport -All -ReportType Html -Path C:\Rapport-Toutes-GPO.html
"Rapports écrits dans C:\"

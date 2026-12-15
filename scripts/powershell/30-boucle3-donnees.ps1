# Boucle 3 : organisation des données NeoLink
#   OU/groupes par service, dossiers par service (AGDLP), ABE, dossiers personnels + quota,
#   espace de noms DFS \\neolink.intra\Partages, lecteurs réseau par GPO
param([Parameter(Mandatory)][string]$UserPassword)
$ProgressPreference = 'SilentlyContinue'
$ErrorActionPreference = 'Continue'
Import-Module ActiveDirectory, GroupPolicy
$dom  = Get-ADDomain; $base = $dom.DistinguishedName; $fqdn = $dom.DNSRoot; $nb = $dom.NetBIOSName
$srv  = "$env:COMPUTERNAME.$fqdn"
$pw   = ConvertTo-SecureString $UserPassword -AsPlainText -Force
function Sid($s) { (New-Object Security.Principal.SecurityIdentifier $s).Translate([Security.Principal.NTAccount]).Value }
$admins = Sid 'S-1-5-32-544'; $auth = Sid 'S-1-5-11'; $everyone = Sid 'S-1-1-0'   # noms localisés (FR)

"===== 1. Rôles DFS ====="
Install-WindowsFeature FS-DFS-Namespace, RSAT-DFS-Mgmt-Con | Format-Table Success, RestartNeeded, FeatureResult -AutoSize

"===== 2. OU et groupes globaux par service ====="
function Get-OrNewOU($name, $path) {
  if (-not (Get-ADOrganizationalUnit -Filter "Name -eq '$name'" -SearchBase $path -SearchScope OneLevel)) { New-ADOrganizationalUnit -Name $name -Path $path }
  "OU=$name,$path"
}
$ouRoot  = Get-OrNewOU 'NEOLINK' $base
$ouUsers = Get-OrNewOU 'Utilisateurs' $ouRoot
$ouGrp   = Get-OrNewOU 'Groupes' $ouRoot

# Service -> utilisateurs de test (prenom.nom)
$services = [ordered]@{
  Direction    = @('claire.martin')
  RH           = @('sophie.bernard')
  Comptabilite = @('julie.petit', 'marc.durand')
  Commerce     = @('lucas.moreau')
  BureauEtudes = @('thomas.laurent')
  Support      = @('emma.simon')
  Atelier      = @('hugo.michel')
  Informatique = @('nadia.lefevre')
}
$ti = (Get-Culture).TextInfo
New-ADGroup -Name GG_NeoLink_Tous -GroupScope Global -GroupCategory Security -Path $ouGrp -ErrorAction SilentlyContinue
foreach ($svc in $services.Keys) {
  $ouSvc = Get-OrNewOU $svc $ouUsers
  New-ADGroup -Name "GG_$svc" -GroupScope Global -GroupCategory Security -Path $ouGrp -ErrorAction SilentlyContinue
  foreach ($sam in $services[$svc]) {
    if (-not (Get-ADUser -Filter "SamAccountName -eq '$sam'")) {
      $g, $s = $sam.Split('.') | ForEach-Object { $ti.ToTitleCase($_) }
      New-ADUser -Name "$g $s" -GivenName $g -Surname $s -SamAccountName $sam -UserPrincipalName "$sam@$fqdn" `
        -Path $ouSvc -AccountPassword $pw -Enabled $true -ChangePasswordAtLogon $false -Department $svc `
        -HomeDrive 'H:' -HomeDirectory "\\$fqdn\Partages\Personnels\$sam"
      "Utilisateur $g $s ($svc) créé"
    }
    Add-ADGroupMember "GG_$svc" -Members $sam
  }
  Add-ADGroupMember GG_NeoLink_Tous -Members "GG_$svc"
}

"===== 3. Groupes domaine local (AGDLP) ====="
function New-DL($name, [string[]]$members) {
  New-ADGroup -Name $name -GroupScope DomainLocal -GroupCategory Security -Path $ouGrp -ErrorAction SilentlyContinue
  Add-ADGroupMember $name -Members $members
}
foreach ($svc in $services.Keys) {
  New-DL "GDL_SVC_${svc}_RW" "GG_$svc"
  if ($svc -ne 'Direction') { New-DL "GDL_SVC_${svc}_R" 'GG_Direction' }   # la Direction lit tous les services
}
New-DL GDL_COMMUN_Echanges_RW   GG_NeoLink_Tous
New-DL GDL_COMMUN_Diffusion_RW  GG_Direction
New-DL GDL_COMMUN_Diffusion_R   GG_NeoLink_Tous

"===== 4. Dossiers et droits NTFS ====="
# Racine : seuls Admins/SYSTEM ont tout ; les utilisateurs peuvent seulement ouvrir la racine (ce dossier seulement)
function Set-RootAcl($p) {
  New-Item -ItemType Directory $p -Force | Out-Null
  icacls $p /inheritance:r /grant "${admins}:(OI)(CI)F" '*S-1-5-18:(OI)(CI)F' "${auth}:(RX)" | Out-Null
}
# Dossier métier : RW = modifier le CONTENU mais pas supprimer/renommer le dossier lui-même ; R = lecture seule
function Set-DataAcl($p, $rw, $r) {
  New-Item -ItemType Directory $p -Force | Out-Null
  $g = @("${admins}:(OI)(CI)F", '*S-1-5-18:(OI)(CI)F', "${nb}\${rw}:(RX,W)", "${nb}\${rw}:(OI)(CI)(IO)M")
  if ($r) { $g += "${nb}\${r}:(OI)(CI)RX" }
  icacls $p /inheritance:r /grant $g | Out-Null
}
Set-RootAcl C:\Partages\Services
foreach ($svc in $services.Keys) {
  $r = if ($svc -ne 'Direction') { "GDL_SVC_${svc}_R" }
  Set-DataAcl "C:\Partages\Services\$svc" "GDL_SVC_${svc}_RW" $r
}
New-Item -ItemType Directory C:\Partages\Services\BureauEtudes\Projets -Force | Out-Null   # un seul emplacement pour les projets du BE

Set-RootAcl C:\Partages\Commun
Set-DataAcl C:\Partages\Commun\Echanges            GDL_COMMUN_Echanges_RW  $null
Set-DataAcl C:\Partages\Commun\Diffusion-Direction GDL_COMMUN_Diffusion_RW GDL_COMMUN_Diffusion_R
Set-Content C:\Partages\Commun\Diffusion-Direction\LISEZMOI.txt 'Documents publiés par la Direction (lecture pour tous)'

# Dossiers personnels : un dossier par utilisateur, lui seul (+ admins) y a accès
Set-RootAcl C:\Partages\Personnels
foreach ($sam in $services.Values | ForEach-Object { $_ }) {
  $p = "C:\Partages\Personnels\$sam"
  New-Item -ItemType Directory $p -Force | Out-Null
  icacls $p /inheritance:r /grant "${admins}:(OI)(CI)F" '*S-1-5-18:(OI)(CI)F' "${nb}\${sam}:(OI)(CI)M" | Out-Null
}
icacls C:\Partages\Services\Comptabilite

"===== 5. Partages SMB avec ABE (on ne voit que ce à quoi on a accès) ====="
foreach ($s in @(@{N='Services'; P='C:\Partages\Services'}, @{N='Commun'; P='C:\Partages\Commun'}, @{N='Personnels$'; P='C:\Partages\Personnels'})) {
  if (-not (Get-SmbShare $s.N -ErrorAction SilentlyContinue)) {
    New-SmbShare -Name $s.N -Path $s.P -FullAccess $everyone -FolderEnumerationMode AccessBased | Out-Null   # sécurité gérée en NTFS
  }
  Set-SmbShare $s.N -FolderEnumerationMode AccessBased -Force
}
Get-SmbShare Services, Commun, 'Personnels$' | Format-Table Name, Path, FolderEnumerationMode -AutoSize

"===== 6. FSRM : quota 2 Go par dossier personnel + filtrage ransomware ====="
if (-not (Get-FsrmQuotaTemplate -Name 'NeoLink-Perso-2Go' -ErrorAction SilentlyContinue)) {
  New-FsrmQuotaTemplate -Name 'NeoLink-Perso-2Go' -Size 2GB | Out-Null
}
if (-not (Get-FsrmAutoQuota -Path C:\Partages\Personnels -ErrorAction SilentlyContinue)) {
  New-FsrmAutoQuota -Path C:\Partages\Personnels -Template 'NeoLink-Perso-2Go' | Out-Null   # appliqué à chaque sous-dossier, y compris futurs
}
if (Get-FsrmFileGroup -Name Ransomware -ErrorAction SilentlyContinue) {
  foreach ($p in 'C:\Partages\Services', 'C:\Partages\Commun') {
    if (-not (Get-FsrmFileScreen -Path $p -ErrorAction SilentlyContinue)) { New-FsrmFileScreen -Path $p -IncludeGroup Ransomware -Active | Out-Null }
  }
}
Get-FsrmQuota -Path 'C:\Partages\Personnels\*' | Format-Table Path, @{n='Limite';e={"{0} Go" -f ($_.Size/1GB)}} -AutoSize

"===== 7. Espace de noms DFS \\$fqdn\Partages ====="
New-Item -ItemType Directory C:\DFSRoots\Partages -Force | Out-Null
if (-not (Get-SmbShare Partages -ErrorAction SilentlyContinue)) { New-SmbShare -Name Partages -Path C:\DFSRoots\Partages -ReadAccess $everyone | Out-Null }
if (-not (Get-DfsnRoot -Path "\\$fqdn\Partages" -ErrorAction SilentlyContinue)) {
  New-DfsnRoot -Path "\\$fqdn\Partages" -TargetPath "\\$srv\Partages" -Type DomainV2 -EnableAccessBasedEnumeration $true | Out-Null
}
foreach ($l in @(@{N='Services'; T='Services'}, @{N='Commun'; T='Commun'}, @{N='Personnels'; T='Personnels$'})) {
  if (-not (Get-DfsnFolder -Path "\\$fqdn\Partages\$($l.N)" -ErrorAction SilentlyContinue)) {
    New-DfsnFolder -Path "\\$fqdn\Partages\$($l.N)" -TargetPath "\\$srv\$($l.T)" | Out-Null
  }
}
Get-DfsnFolder -Path "\\$fqdn\Partages\*" | ForEach-Object { Get-DfsnFolderTarget -Path $_.Path } | Format-Table Path, TargetPath, State -AutoSize

"===== 8. GPO : lecteurs réseau S: (Services) et P: (Commun) ====="
# Configuration utilisateur > Préférences > Paramètres Windows > Mappages de lecteurs (H: vient de l'attribut homeDirectory)
$gpo = Get-GPO -Name GPO_NEOLINK_Lecteurs -ErrorAction SilentlyContinue
if (-not $gpo) { $gpo = New-GPO -Name GPO_NEOLINK_Lecteurs; $gpo | New-GPLink -Target $ouUsers | Out-Null }
$dir = "\\$fqdn\SYSVOL\$fqdn\Policies\{$($gpo.Id)}\User\Preferences\Drives"
New-Item -ItemType Directory -Path $dir -Force | Out-Null
$now = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
function Drive($letter, $path, $label) {
  $uid = [guid]::NewGuid().ToString('B').ToUpper()
  "<Drive clsid=`"{935D1B74-9CB8-4e3c-9914-7DD559B7A417}`" name=`"${letter}:`" status=`"${letter}:`" image=`"2`" changed=`"$now`" uid=`"$uid`"><Properties action=`"U`" thisDrive=`"NOCHANGE`" allDrives=`"NOCHANGE`" userName=`"`" path=`"$path`" label=`"$label`" persistent=`"0`" useLetter=`"1`" letter=`"$letter`"/></Drive>"
}
@"
<?xml version="1.0" encoding="utf-8"?>
<Drives clsid="{8FDDCC1A-0C3C-43cd-A6B4-71A6DF20DA8C}">$(Drive 'S' "\\$fqdn\Partages\Services" 'Services')$(Drive 'P' "\\$fqdn\Partages\Commun" 'Commun')</Drives>
"@ | Set-Content "$dir\Drives.xml" -Encoding UTF8
Set-ADObject "CN={$($gpo.Id)},CN=Policies,CN=System,$base" -Replace @{
  gPCUserExtensionNames = '[{00000000-0000-0000-0000-000000000000}{2EA1A81B-48E5-45E9-8BB7-A6E3AC170006}][{5794DAFD-BE60-433F-88A2-1A31939AC01F}{2EA1A81B-48E5-45E9-8BB7-A6E3AC170006}]'
  versionNumber = 131072 }
Set-Content "\\$fqdn\SYSVOL\$fqdn\Policies\{$($gpo.Id)}\GPT.INI" "[General]`r`nVersion=131072" -Encoding ASCII
"GPO_NEOLINK_Lecteurs liée à $ouUsers"

"===== Récapitulatif AGDLP ====="
Get-ADGroup -Filter "Name -like 'GDL_*'" -SearchBase $ouGrp | Sort-Object Name | ForEach-Object {
  [pscustomobject]@{ GroupeDL = $_.Name; Membres = (Get-ADGroupMember $_ | Select-Object -ExpandProperty Name) -join ', ' }
} | Format-Table -AutoSize

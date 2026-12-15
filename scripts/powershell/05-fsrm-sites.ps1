# Parties FSRM (quota + filtrage ransomware) et Sites AD (Pau / Toulouse)
$ProgressPreference = 'SilentlyContinue'
$ErrorActionPreference = 'Continue'

# ---------- FSRM ----------
Install-WindowsFeature FS-Resource-Manager -IncludeManagementTools | Out-Null
Import-Module FileServerResourceManager
# Quota strict de 1 Go sur DATA-IT (au-delà : écriture refusée "espace disque insuffisant")
if (-not (Get-FsrmQuota -Path C:\Partages\DATA-IT -ErrorAction SilentlyContinue)) {
  New-FsrmQuota -Path C:\Partages\DATA-IT -Size 1GB -Description 'Quota 1 Go (lab)' | Out-Null
}
# Groupe de fichiers + filtre actif (bloquant) sur les dossiers partagés
if (-not (Get-FsrmFileGroup -Name 'Ransomware' -ErrorAction SilentlyContinue)) {
  New-FsrmFileGroup -Name 'Ransomware' -IncludePattern @('*.locky','*.odin','*.vvv','*.cryptolocker') | Out-Null
}
foreach ($p in 'C:\Partages\DATA-IT','C:\Partages\DATA-Administratif') {
  if (-not (Get-FsrmFileScreen -Path $p -ErrorAction SilentlyContinue)) {
    New-FsrmFileScreen -Path $p -IncludeGroup 'Ransomware' -Active | Out-Null
  }
}
"===== Quotas ====="; Get-FsrmQuota | Format-Table Path, @{n='Taille(Mo)';e={$_.Size/1MB}}, SoftLimit -AutoSize
"===== Filtres ====="; Get-FsrmFileScreen | Format-Table Path, IncludeGroup, Active -AutoSize
"===== Test : création d'un .locky ====="
try { Set-Content C:\Partages\DATA-IT\test.locky 'x' -ErrorAction Stop; 'ÉCHEC : fichier créé' } catch { "Bloqué : $($_.Exception.Message)" }

# ---------- Sites AD ----------
Import-Module ActiveDirectory
$site = Get-ADReplicationSite -Filter * | Where-Object Name -eq 'Default-First-Site-Name'
if ($site) { Rename-ADObject $site.DistinguishedName -NewName 'Pau' }
if (-not (Get-ADReplicationSite -Filter "Name -eq 'Toulouse'")) { New-ADReplicationSite -Name Toulouse }
foreach ($s in '192.168.74.0/24','192.168.75.0/24','192.168.174.0/24') {
  if (-not (Get-ADReplicationSubnet -Filter "Name -eq '$s'")) { New-ADReplicationSubnet -Name $s -Site Pau }
}
if (-not (Get-ADReplicationSubnet -Filter "Name -eq '192.168.76.0/24'")) { New-ADReplicationSubnet -Name '192.168.76.0/24' -Site Toulouse }
$link = Get-ADReplicationSiteLink -Filter * | Select-Object -First 1
if ($link.Name -ne 'Pau-Toulouse') { Rename-ADObject $link.DistinguishedName -NewName 'Pau-Toulouse' }
Set-ADReplicationSiteLink 'Pau-Toulouse' -SitesIncluded @{Add='Toulouse'}
"===== Sites ====="; Get-ADReplicationSite -Filter * | Format-Table Name -AutoSize
"===== Sous-réseaux ====="; Get-ADReplicationSubnet -Filter * | Format-Table Name, Site -AutoSize
"===== Lien de site ====="; Get-ADReplicationSiteLink 'Pau-Toulouse' | Format-List Name, Cost, ReplicationFrequencyInMinutes, SitesIncluded

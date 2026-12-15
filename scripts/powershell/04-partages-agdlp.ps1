# Partie partages + NTFS + démonstration SID orphelin + AGDLP
param([Parameter(Mandatory)][string]$UserPassword)
$ProgressPreference = 'SilentlyContinue'
$ErrorActionPreference = 'Continue'
Import-Module ActiveDirectory
$base = (Get-ADDomain).DistinguishedName
$ouRes = "OU=Groupes-Ressources,$base"
$everyone = (New-Object Security.Principal.SecurityIdentifier 'S-1-1-0').Translate([Security.Principal.NTAccount]).Value   # "Tout le monde"
$admins   = (New-Object Security.Principal.SecurityIdentifier 'S-1-5-32-544').Translate([Security.Principal.NTAccount]).Value # "BUILTIN\Administrateurs"

# ---------- 1. Exercice "naïf" : droits donnés directement à un utilisateur ----------
New-Item -ItemType Directory C:\Partages\IT -Force | Out-Null
if (-not (Get-SmbShare IT -ErrorAction SilentlyContinue)) {
  New-SmbShare -Name IT -Path C:\Partages\IT -FullAccess $admins -ChangeAccess 'NEOLINK\GG-IT','NEOLINK\michel' | Out-Null
}
icacls C:\Partages\IT /grant 'NEOLINK\GG-IT:(OI)(CI)M' 'NEOLINK\michel:(OI)(CI)M' | Out-Null
"===== Droits de partage AVANT suppression de Michel ====="; Get-SmbShareAccess IT | Format-Table AccountName, AccessRight -AutoSize
$oldSid = (Get-ADUser michel).SID.Value
Remove-ADUser michel -Confirm:$false
"===== Droits APRÈS suppression de Michel (SID orphelin) ====="
Get-SmbShareAccess IT | Format-Table AccountName, AccessRight -AutoSize
icacls C:\Partages\IT
# Recréation d'un "Michel" : nouveau SID => aucun accès
New-ADUser -Name Michel -SamAccountName michel -UserPrincipalName "michel@$((Get-ADDomain).DNSRoot)" -Path "OU=Administratif,$base" `
  -AccountPassword (ConvertTo-SecureString $UserPassword -AsPlainText -Force) -Enabled $true
Add-ADGroupMember GG_Administratif -Members michel
"Ancien SID de Michel : $oldSid"
"Nouveau SID de Michel : $((Get-ADUser michel).SID.Value)  => différent, le nouveau Michel n'a PAS accès"

# ---------- 2. AGDLP ----------
# A (comptes) -> G (GG-IT / GG_Administratif) -> DL (GDL_...) -> P (NTFS)
$gdl = @{
  'GDL_DATA-IT_RW'    = 'GG-IT'
  'GDL_DATA-IT_R'     = 'GG_Administratif'
  'GDL_DATA-Admin_RW' = 'GG_Administratif'
  'GDL_DATA-Admin_R'  = 'GG-IT'
}
foreach ($k in $gdl.Keys) {
  New-ADGroup -Name $k -GroupScope DomainLocal -GroupCategory Security -Path $ouRes -ErrorAction SilentlyContinue
  Add-ADGroupMember $k -Members $gdl[$k]
}

foreach ($d in @(@{Dir='DATA-IT'; RW='GDL_DATA-IT_RW'; R='GDL_DATA-IT_R'},
                 @{Dir='DATA-Administratif'; RW='GDL_DATA-Admin_RW'; R='GDL_DATA-Admin_R'})) {
  $p = "C:\Partages\$($d.Dir)"
  New-Item -ItemType Directory $p -Force | Out-Null
  # Partage : Tout le monde Contrôle total, la sécurité est gérée en NTFS (bonne pratique)
  if (-not (Get-SmbShare $d.Dir -ErrorAction SilentlyContinue)) { New-SmbShare -Name $d.Dir -Path $p -FullAccess $everyone | Out-Null }
  # NTFS : on casse l'héritage, on garde Administrateurs + SYSTEM, puis groupes domaine local
  icacls $p /inheritance:r /grant "${admins}:(OI)(CI)F" '*S-1-5-18:(OI)(CI)F' `
    "NEOLINK\$($d.RW):(OI)(CI)M" "NEOLINK\$($d.R):(OI)(CI)RX" | Out-Null
  Set-Content "$p\LISEZMOI.txt" "Dossier $($d.Dir) - NeoLink Industries"
  "===== NTFS $p ====="; icacls $p
}
"===== Partages ====="; Get-SmbShare | Format-Table Name, Path -AutoSize

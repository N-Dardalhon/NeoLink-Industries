# PC01 après jonction : groupes locaux, Anna admin locale, RSAT, application des GPO
$ProgressPreference = 'SilentlyContinue'
$ErrorActionPreference = 'Continue'
"===== Groupe local Administrateurs ====="; Get-LocalGroupMember -SID S-1-5-32-544 | Format-Table Name, PrincipalSource -AutoSize
"===== Groupe local Utilisateurs ====="; Get-LocalGroupMember -SID S-1-5-32-545 | Format-Table Name, PrincipalSource -AutoSize

# Anna devient administratrice de SON poste (pas du domaine)
Add-LocalGroupMember -SID S-1-5-32-544 -Member 'NEOLINK\anna' -ErrorAction SilentlyContinue
"Anna ajoutée aux Administrateurs locaux de PC01"

# RSAT : outils AD DS (console Utilisateurs et ordinateurs AD + module PowerShell) pour la délégation
Add-WindowsCapability -Online -Name Rsat.ActiveDirectory.DS-LDS.Tools~~~~0.0.1.0 | Format-List RestartNeeded
Get-WindowsCapability -Online -Name Rsat.ActiveDirectory* | Format-Table Name, State -AutoSize

gpupdate /force
"===== GPO appliquées à l'ordinateur ====="; gpresult /scope computer /r

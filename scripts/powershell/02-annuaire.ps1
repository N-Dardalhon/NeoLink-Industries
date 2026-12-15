# Partie 2-3 : constats après promotion, DNS, OU, groupes, utilisateurs, délégation, corbeille, PSO
param([Parameter(Mandatory)][string]$UserPassword)
$ProgressPreference = 'SilentlyContinue'
$ErrorActionPreference = 'Continue'
Import-Module ActiveDirectory
$dom  = Get-ADDomain
$base = $dom.DistinguishedName          # DC=neolink,DC=intra
$upn  = $dom.DNSRoot                    # neolink.intra
$pw   = ConvertTo-SecureString $UserPassword -AsPlainText -Force

"===== Partages d'un DC ====="; net share
"===== Niveaux fonctionnels ====="
"Domaine : $($dom.DomainMode)"; "Forêt   : $((Get-ADForest).ForestMode)"
"===== Base NTDS / SYSVOL ====="; Get-ChildItem C:\Windows\NTDS\ntds.dit; Get-ChildItem C:\Windows\SYSVOL\sysvol\$upn
"===== Rôles FSMO ====="; netdom query fsmo
"===== Base de comptes locale ? ====="; try { Get-LocalUser -ErrorAction Stop } catch { "Get-LocalUser : $($_.Exception.Message)" }
"===== Zones DNS ====="; Get-DnsServerZone | Format-Table ZoneName, ZoneType, IsDsIntegrated -AutoSize
Get-DnsServerResourceRecord -ZoneName "_msdcs.$upn" -RRType Srv | Select-Object -First 5 | Format-Table HostName, RecordType -AutoSize

# Redirecteur DNS vers la passerelle du lab pour résoudre Internet plus vite (les indications de racine marchent aussi)
Set-DnsServerForwarder -IPAddress 192.168.174.2
"Résolution Internet : $((Resolve-DnsName www.cesi.fr -Type A -ErrorAction SilentlyContinue | Select-Object -First 1).IPAddress)"
# Zone inverse pour le lab
Add-DnsServerPrimaryZone -NetworkId "192.168.174.0/24" -ReplicationScope Forest -ErrorAction SilentlyContinue

# Corbeille AD (irréversible)
Enable-ADOptionalFeature 'Recycle Bin Feature' -Scope ForestOrConfigurationSet -Target $upn -Confirm:$false

# OU + groupes globaux
foreach ($ou in 'Administratif','IT','Groupes-Ressources') {
  if (-not (Get-ADOrganizationalUnit -Filter "Name -eq '$ou'")) { New-ADOrganizationalUnit -Name $ou -Path $base }
}
$ouAdm = "OU=Administratif,$base"; $ouIT = "OU=IT,$base"
New-ADGroup -Name GG_Administratif        -GroupScope Global -GroupCategory Security -Path $ouAdm -ErrorAction SilentlyContinue
New-ADGroup -Name GG-Support-Administratif -GroupScope Global -GroupCategory Security -Path $ouAdm -ErrorAction SilentlyContinue
New-ADGroup -Name GG-IT                   -GroupScope Global -GroupCategory Security -Path $ouIT  -ErrorAction SilentlyContinue

function New-LabUser($given, $sur, $sam, $path) {
  if (-not (Get-ADUser -Filter "SamAccountName -eq '$sam'")) {
    $name = if ($sur) { "$given $sur" } else { $given }
    New-ADUser -Name $name -GivenName $given -Surname $sur -SamAccountName $sam -UserPrincipalName "$sam@$upn" `
      -Path $path -AccountPassword $pw -Enabled $true -ChangePasswordAtLogon $false
    "Utilisateur $name créé"
  }
}
New-LabUser 'Anna'   $null 'anna'   $ouAdm
New-LabUser 'Michel' $null 'michel' $ouAdm
Add-ADGroupMember GG_Administratif -Members anna, michel
Add-ADGroupMember GG-Support-Administratif -Members anna

# Script fourni par le workshop (OU IT), adapté au domaine
foreach ($u in @(
  @{G='Ada';S='Lovelace';Sam='ada.lovelace'}, @{G='James';S='Gosling';Sam='james.gosling'},
  @{G='Margaret';S='Hamilton';Sam='margaret.hamilton'}, @{G='Alan';S='Turing';Sam='alan.turing'})) {
  New-LabUser $u.G $u.S $u.Sam $ouIT
}
Add-ADGroupMember GG-IT -Members ada.lovelace, james.gosling, margaret.hamilton, alan.turing

"===== Groupes d'Anna ====="; Get-ADPrincipalGroupMembership anna | Select-Object -ExpandProperty Name

# Délégation de contrôle sur l'OU Administratif à GG-Support-Administratif
#  = assistant "Délégation de contrôle" : réinitialiser mdp, créer/gérer utilisateurs, modifier l'appartenance aux groupes
$g = "NEOLINK\GG-Support-Administratif"
dsacls $ouAdm /I:T /G "${g}:CCDC;user"                       # créer / supprimer des objets utilisateur
dsacls $ouAdm /I:S /G "${g}:GA;;user"                        # contrôle total sur les utilisateurs de l'OU
dsacls $ouAdm /I:S /G "${g}:CA;Reset Password;user"          # réinitialiser le mot de passe
dsacls $ouAdm /I:S /G "${g}:RPWP;member;group"               # modifier l'appartenance aux groupes de l'OU
"DN de l'OU Administratif : $ouAdm"
"DN d'Anna : $((Get-ADUser anna).DistinguishedName)"

# Stratégie de mot de passe par défaut du domaine
"===== Default Domain Policy : mots de passe ====="; Get-ADDefaultDomainPasswordPolicy

# PSO (Fine-Grained Password Policy) : 12 caractères min (reco ANSSI) pour le support (s'applique à un groupe, pas à une OU)
if (-not (Get-ADFineGrainedPasswordPolicy -Filter "Name -eq 'PSO-Support'")) {
  New-ADFineGrainedPasswordPolicy -Name PSO-Support -Precedence 10 -MinPasswordLength 12 -ComplexityEnabled $true `
    -PasswordHistoryCount 24 -MaxPasswordAge 365.00:00:00 -MinPasswordAge 1.00:00:00 `
    -LockoutThreshold 5 -LockoutDuration 00:15:00 -LockoutObservationWindow 00:15:00 -ReversibleEncryptionEnabled $false
  Add-ADFineGrainedPasswordPolicySubject PSO-Support -Subjects GG-Support-Administratif
}
"PSO effective pour anna : $((Get-ADUserResultantPasswordPolicy anna).Name)"

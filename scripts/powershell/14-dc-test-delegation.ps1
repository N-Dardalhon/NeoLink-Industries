# SRVDC1 : ce qu'Anna (GG-Support-Administratif) peut faire ou non grâce à la délégation
param([Parameter(Mandatory)][string]$UserPassword)
$ProgressPreference = 'SilentlyContinue'
$base = (Get-ADDomain).DistinguishedName
$cred = New-Object PSCredential('NEOLINK\anna', (ConvertTo-SecureString $UserPassword -AsPlainText -Force))
function Try-Action($label, [scriptblock]$sb) { try { & $sb; "[AUTORISÉ] $label" } catch { "[REFUSÉ]   $label -> $($_.Exception.Message)" } }
Try-Action "Anna réinitialise le mot de passe de Michel (OU Administratif)" {
  Set-ADAccountPassword michel -Reset -NewPassword (ConvertTo-SecureString $UserPassword -AsPlainText -Force) -Credential $cred -ErrorAction Stop }
Try-Action "Anna crée le stagiaire 'Stagiaire Admin' dans l'OU Administratif" {
  New-ADUser -Name 'Stagiaire Admin' -SamAccountName stagiaire.admin -Path "OU=Administratif,$base" -Credential $cred -ErrorAction Stop }
Try-Action "Anna ajoute le stagiaire au groupe GG_Administratif" {
  Add-ADGroupMember GG_Administratif -Members stagiaire.admin -Credential $cred -ErrorAction Stop }
Try-Action "Anna crée un utilisateur dans l'OU IT (hors délégation)" {
  New-ADUser -Name 'Pirate IT' -SamAccountName pirate.it -Path "OU=IT,$base" -Credential $cred -ErrorAction Stop }
Try-Action "Anna réinitialise le mot de passe d'Ada (OU IT, hors délégation)" {
  Set-ADAccountPassword ada.lovelace -Reset -NewPassword (ConvertTo-SecureString $UserPassword -AsPlainText -Force) -Credential $cred -ErrorAction Stop }

# Lab : tous les comptes du domaine + DSRM avec un mot de passe simple (conforme à la complexité)
param([Parameter(Mandatory)][string]$Pw)
$ProgressPreference = 'SilentlyContinue'
$s = ConvertTo-SecureString $Pw -AsPlainText -Force
Set-ADFineGrainedPasswordPolicy PSO-Support -MinPasswordLength 8
$base = (Get-ADDomain).DistinguishedName
$users = @(Get-ADUser Administrateur) + @(Get-ADUser -Filter * -SearchBase "OU=Administratif,$base") + @(Get-ADUser -Filter * -SearchBase "OU=IT,$base")
foreach ($u in $users) {
  try { Set-ADAccountPassword $u -Reset -NewPassword $s -ErrorAction Stop; Enable-ADAccount $u; "OK  $($u.SamAccountName)" } catch { "ERR $($u.SamAccountName) : $($_.Exception.Message)" }
}
# DSRM = même mot de passe que le compte Administrateur
ntdsutil "set dsrm password" "sync from domain account Administrateur" q q | Select-String -Pattern 'réussi|succès|erreur|error'

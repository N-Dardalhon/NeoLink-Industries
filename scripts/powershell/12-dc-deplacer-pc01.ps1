# Sur SRVDC1 : emplacement par défaut du compte ordinateur, puis déplacement dans l'OU IT
$ProgressPreference = 'SilentlyContinue'
"Emplacement par défaut : $((Get-ADComputer PC01).DistinguishedName)"
"ms-DS-MachineAccountQuota : $((Get-ADObject (Get-ADDomain).DistinguishedName -Properties ms-DS-MachineAccountQuota).'ms-DS-MachineAccountQuota')"
Get-ADComputer PC01 | Move-ADObject -TargetPath "OU=IT,$((Get-ADDomain).DistinguishedName)"
"Après déplacement : $((Get-ADComputer PC01).DistinguishedName)"

# Vérification du 2e DC et de la réplication (à lancer sur SRVDC1)
$ProgressPreference = 'SilentlyContinue'
Import-Module ActiveDirectory
"===== Contrôleurs du domaine ====="; Get-ADDomainController -Filter * | Format-Table Name, IPv4Address, Site, IsGlobalCatalog, IsReadOnly -AutoSize
"===== Test de réplication : création d'un utilisateur sur SRVDC1 ====="
New-ADUser -Name 'Test Replication' -SamAccountName test.repli -Path "OU=IT,$((Get-ADDomain).DistinguishedName)" -Server SRVDC1 -ErrorAction SilentlyContinue
repadmin /syncall /AdeP | Select-Object -Last 3
Start-Sleep 10
"Vu depuis SRVDC2 : $((Get-ADUser test.repli -Server SRVDC2).DistinguishedName)"
"===== repadmin /replsummary ====="; repadmin /replsummary
"===== repadmin /showrepl ====="; repadmin /showrepl SRVDC2
"===== dcdiag (résumé) ====="; dcdiag /s:SRVDC2 /q
"===== SYSVOL répliqué (DFSR) ====="; Get-ChildItem \\SRVDC2\SYSVOL\neolink.intra\Policies | Select-Object Name

# PC01 : jonction au domaine neolink.intra
param([Parameter(Mandatory)][string]$DomainAdminPassword)
$ProgressPreference = 'SilentlyContinue'
$ErrorActionPreference = 'Continue'
$nic = Get-NetAdapter | Where-Object Status -eq Up | Select-Object -First 1

"===== Avant : DNS = passerelle du lab ====="
Get-DnsClientServerAddress -InterfaceIndex $nic.ifIndex -AddressFamily IPv4 | Format-Table ServerAddresses
"Recherche du DC (doit échouer : le DNS ne connaît pas neolink.intra) :"
nltest /dsgetdc:neolink.intra 2>&1 | Select-Object -First 2

# Correction : le poste doit utiliser le DNS du contrôleur de domaine
Set-DnsClientServerAddress -InterfaceIndex $nic.ifIndex -ServerAddresses 192.168.174.11
Clear-DnsClientCache
"===== Après : DNS = SRVDC1 ====="
Resolve-DnsName -Type SRV _ldap._tcp.dc._msdcs.neolink.intra | Format-Table Name, NameTarget, Port -AutoSize
nltest /dsgetdc:neolink.intra

$cred = New-Object PSCredential('NEOLINK\Administrateur', (ConvertTo-SecureString $DomainAdminPassword -AsPlainText -Force))
Add-Computer -DomainName neolink.intra -Credential $cred -Force
"Jonction faite, redémarrage..."
Restart-Computer -Force

# Remplace l'étendue DHCP de départ (192.168.1.0/24, inutilisée) par celle du LAN de la maquette.
# SRVDC1 devient le seul serveur DHCP du LAN (celui de pfSense est coupé sur le LAN par 84-pfsense-dhcp-lan-off.php).
$ErrorActionPreference = 'Stop'
if (-not (Get-DhcpServerInDC | Where-Object DnsName -like 'SRVDC1*')) { Add-DhcpServerInDC -DnsName SRVDC1.neolink.intra -IPAddress 192.168.174.11 }
if (Get-DhcpServerv4Scope -ScopeId 192.168.1.0 -ErrorAction SilentlyContinue) { Remove-DhcpServerv4Scope -ScopeId 192.168.1.0 -Force; 'Ancienne étendue 192.168.1.0/24 supprimée' }
if (-not (Get-DhcpServerv4Scope -ScopeId 192.168.174.0 -ErrorAction SilentlyContinue)) {
  Add-DhcpServerv4Scope -Name 'LAN NeoLink (maquette)' -Description 'Postes du siège' -StartRange 192.168.174.100 -EndRange 192.168.174.200 `
    -SubnetMask 255.255.255.0 -LeaseDuration 8.00:00:00 -State Active }
Set-DhcpServerv4Scope -ScopeId 192.168.174.0 -Description 'Postes du siège'
Set-DhcpServerv4OptionValue -ScopeId 192.168.174.0 -Router 192.168.174.254 -DnsServer 192.168.174.11 -DnsDomain neolink.intra -Force
if (-not (Get-DhcpServerv4Reservation -ScopeId 192.168.174.0 -ErrorAction SilentlyContinue | Where-Object IPAddress -eq '192.168.174.20')) {
  Add-DhcpServerv4Reservation -ScopeId 192.168.174.0 -IPAddress 192.168.174.20 -ClientId '52-54-00-aa-74-20' -Name PC01 -Description 'Poste client de la maquette' }
"--- Étendues"; Get-DhcpServerv4Scope | Format-Table ScopeId, Name, StartRange, EndRange, State -AutoSize | Out-String
"--- Options"; Get-DhcpServerv4OptionValue -ScopeId 192.168.174.0 | Format-Table OptionId, Name, @{n='Valeur';e={$_.Value -join ', '}} -AutoSize | Out-String
"--- Réservations"; Get-DhcpServerv4Reservation -ScopeId 192.168.174.0 | Format-Table IPAddress, ClientId, Name -AutoSize | Out-String
"--- Autorisation AD"; Get-DhcpServerInDC | Format-Table DnsName, IPAddress -AutoSize | Out-String

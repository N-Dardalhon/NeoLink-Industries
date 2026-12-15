# Boucle 5 - Workshop étapes 13-14 : SRVDC1 sort par le pare-feu pfSense (192.168.174.254)
$ProgressPreference = 'SilentlyContinue'
$FW = '192.168.174.254'
$nic = Get-NetIPConfiguration | Where-Object { $_.IPv4Address.IPAddress -like '192.168.174.*' } | Select-Object -First 1
$if = $nic.InterfaceAlias
"== AVANT =="
"Carte : $if  IP : $($nic.IPv4Address.IPAddress)  Passerelle : $($nic.IPv4DefaultGateway.NextHop)  DNS : $($nic.DNSServer.ServerAddresses -join ', ')"
"Redirecteurs DNS : $((Get-DnsServerForwarder).IPAddress.IPAddressToString -join ', ')"

# Étape 13 : passerelle par défaut = pare-feu (le DNS préféré ne change pas)
Get-NetRoute -InterfaceAlias $if -DestinationPrefix '0.0.0.0/0' -ErrorAction SilentlyContinue | Remove-NetRoute -Confirm:$false
New-NetRoute -InterfaceAlias $if -DestinationPrefix '0.0.0.0/0' -NextHop $FW | Out-Null
# Étape 14 : redirecteurs DNS = pare-feu
Set-DnsServerForwarder -IPAddress $FW -PassThru | Out-Null
Clear-DnsServerCache -Force

$nic = Get-NetIPConfiguration -InterfaceAlias $if
"`n== APRES =="
"Passerelle : $($nic.IPv4DefaultGateway.NextHop)  DNS : $($nic.DNSServer.ServerAddresses -join ', ')"
"Redirecteurs DNS : $((Get-DnsServerForwarder).IPAddress.IPAddressToString -join ', ')"

"`n== TESTS depuis SRVDC1 =="
$r = Resolve-DnsName www.debian.org -Server 127.0.0.1 -Type A -ErrorAction SilentlyContinue | Where-Object IPAddress | Select-Object -First 1
"nslookup www.debian.org : $(if ($r) { 'OK ' + $r.IPAddress } else { 'ECHEC' })"
try { $w = Invoke-WebRequest https://www.debian.org -UseBasicParsing -TimeoutSec 10; "Site web debian.org : OK (HTTP $($w.StatusCode))" } catch { "Site web debian.org : ECHEC $($_.Exception.Message)" }
"Ping 9.9.9.9 (E4, autorise pour SRV-AD) : $(if (Test-Connection 9.9.9.9 -Count 2 -Quiet) { 'OK' } else { 'ECHEC' })"
"Ping pare-feu : $(if (Test-Connection $FW -Count 1 -Quiet) { 'OK' } else { 'ECHEC' })"

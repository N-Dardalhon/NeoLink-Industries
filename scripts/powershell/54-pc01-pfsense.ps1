# Boucle 5 - Workshop étapes 15-16 : PC01 sort par le pare-feu (sa carte LAN est en IP fixe)
$ProgressPreference = 'SilentlyContinue'
$FW = '192.168.174.254'
$nic = Get-NetIPConfiguration | Where-Object { $_.IPv4Address.IPAddress -like '192.168.174.*' } | Select-Object -First 1
$if = $nic.InterfaceAlias
"== AVANT ==  Carte : $if  Passerelle : $($nic.IPv4DefaultGateway.NextHop)  DNS : $($nic.DNSServer.ServerAddresses -join ', ')"
Get-NetRoute -InterfaceAlias $if -DestinationPrefix '0.0.0.0/0' -ErrorAction SilentlyContinue | Remove-NetRoute -Confirm:$false
New-NetRoute -InterfaceAlias $if -DestinationPrefix '0.0.0.0/0' -NextHop $FW | Out-Null
$nic = Get-NetIPConfiguration -InterfaceAlias $if
"== APRES ==  Passerelle : $($nic.IPv4DefaultGateway.NextHop)  DNS (inchangé, SRV-AD) : $($nic.DNSServer.ServerAddresses -join ', ')"
"`n== ipconfig /all (extrait) =="
ipconfig /all | Select-String 'Description|IPv4|Passerelle|DNS|Gateway' | ForEach-Object { $_.Line.Trim() }
"`n== tracert -d 9.9.9.9 =="
tracert -d -h 6 -w 1000 9.9.9.9
"`n== nltest /dsgetdc:neolink.intra =="
nltest /dsgetdc:neolink.intra

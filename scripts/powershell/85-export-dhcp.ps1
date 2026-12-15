$D='C:\Windows\Temp\export-dhcp'; Remove-Item $D -Recurse -Force -ErrorAction SilentlyContinue; New-Item -ItemType Directory $D | Out-Null
Export-DhcpServer -File "$D\dhcp-srvdc1.xml" -Force
Get-DhcpServerv4Scope | Select-Object ScopeId, SubnetMask, Name, Description, StartRange, EndRange, LeaseDuration, State | Export-Csv "$D\etendues.csv" -Delimiter ';' -Encoding UTF8 -NoTypeInformation
Get-DhcpServerv4OptionValue -ScopeId 192.168.174.0 | Select-Object OptionId, Name, @{n='Valeur';e={$_.Value -join ', '}} | Export-Csv "$D\options.csv" -Delimiter ';' -Encoding UTF8 -NoTypeInformation
Get-DhcpServerv4Reservation -ScopeId 192.168.174.0 | Select-Object IPAddress, ClientId, Name, Description | Export-Csv "$D\reservations.csv" -Delimiter ';' -Encoding UTF8 -NoTypeInformation
(Get-DhcpServerv4Scope).Description

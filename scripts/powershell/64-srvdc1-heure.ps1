# Boucle 6 - SRVDC1 : heure correcte et source de temps du domaine
# L'horloge matérielle des VM KVM est en UTC ; Windows la lisait comme heure locale (1 h de retard).
New-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\TimeZoneInformation' -Name RealTimeIsUniversal -PropertyType DWord -Value 1 -Force | Out-Null
Set-Date -Date ([DateTime]::Parse($args[0]).ToLocalTime()) | Out-Null
# SRVDC1 (PDC) se déclare source de temps fiable : les postes et SRV-SUP se synchronisent sur lui
w32tm /config /reliable:yes /update | Out-Null
Restart-Service w32time
"Heure de SRVDC1 : $(Get-Date -Format 'HH:mm:ss') (fuseau $((Get-TimeZone).Id))"
w32tm /query /configuration | Select-String 'AnnounceFlags'

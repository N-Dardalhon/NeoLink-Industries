# Boucle 6 - SRVDC1 : agent Zabbix 2 (7.0) + enregistrement DNS srv-sup
$ErrorActionPreference = 'Stop'
"===== 1. Agent Zabbix 2 ====="
if (-not (Get-Service 'Zabbix Agent 2' -ErrorAction SilentlyContinue)) {
  $msi = 'C:\Windows\Temp\zabbix_agent2-7.0.32-windows-amd64-openssl.msi'
  $p = Start-Process msiexec.exe -Wait -PassThru -ArgumentList "/i `"$msi`" /qn /l*v C:\Windows\Temp\zabbix-msi.log HOSTNAME=SRVDC1 SERVER=192.168.174.25 SERVERACTIVE=192.168.174.25 LISTENPORT=10050 ENABLEPATH=1"
  "msiexec code retour : $($p.ExitCode)"
}
Get-Service *zabbix* | Format-Table Name, Status, StartType -AutoSize
Get-NetFirewallRule -DisplayName '*Zabbix*' -ErrorAction SilentlyContinue | Format-Table DisplayName, Enabled, Direction -AutoSize
"Port actif 10051 vers SRV-SUP : $(Test-NetConnection 192.168.174.25 -Port 10051 -InformationLevel Quiet)"
"===== 2. DNS : srv-sup.neolink.intra ====="
if (-not (Get-DnsServerResourceRecord -ZoneName neolink.intra -Name srv-sup -ErrorAction SilentlyContinue)) {
  Add-DnsServerResourceRecordA -ZoneName neolink.intra -Name srv-sup -IPv4Address 192.168.174.25 -CreatePtr -ErrorAction SilentlyContinue
}
Resolve-DnsName srv-sup.neolink.intra -Server 127.0.0.1 | Format-Table Name, IPAddress -AutoSize
"===== 3. Audit des ouvertures de session refusées (4625) ====="
auditpol /get /subcategory:"Ouvrir la session" 2>$null
auditpol /get /subcategory:"Logon" 2>$null

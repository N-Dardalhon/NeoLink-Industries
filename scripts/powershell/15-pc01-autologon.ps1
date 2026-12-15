# PC01 : ouverture de session automatique d'Ada (OU IT) pour tester les GPO utilisateur
param([Parameter(Mandatory)][string]$UserPassword, [switch]$Off)
$k = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon'
if ($Off) {
  Set-ItemProperty $k AutoAdminLogon '0'; Remove-ItemProperty $k DefaultPassword -ErrorAction SilentlyContinue; 'Autologon désactivé'; return
}
Set-ItemProperty $k AutoAdminLogon '1'
Set-ItemProperty $k DefaultDomainName 'NEOLINK'
Set-ItemProperty $k DefaultUserName 'ada.lovelace'
Set-ItemProperty $k DefaultPassword $UserPassword
Restart-Computer -Force

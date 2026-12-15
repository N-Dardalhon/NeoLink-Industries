# SRVDC2 : contrôleur de domaine supplémentaire (DNS + catalogue global, pas RODC)
param([Parameter(Mandatory)][string]$DomainAdminPassword, [Parameter(Mandatory)][string]$DsrmPassword)
$ProgressPreference = 'SilentlyContinue'
Install-WindowsFeature AD-Domain-Services -IncludeManagementTools
Import-Module ADDSDeployment
$cred = New-Object PSCredential('NEOLINK\Administrateur', (ConvertTo-SecureString $DomainAdminPassword -AsPlainText -Force))
Install-ADDSDomainController `
  -DomainName "neolink.intra" `
  -Credential $cred `
  -InstallDns:$true `
  -NoGlobalCatalog:$false `
  -SiteName "Pau" `
  -DatabasePath "C:\Windows\NTDS" -LogPath "C:\Windows\NTDS" -SysvolPath "C:\Windows\SYSVOL" `
  -SafeModeAdministratorPassword (ConvertTo-SecureString $DsrmPassword -AsPlainText -Force) `
  -NoRebootOnCompletion:$false -Force:$true

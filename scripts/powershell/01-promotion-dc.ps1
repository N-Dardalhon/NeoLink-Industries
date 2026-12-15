# Partie 2 : installation du rôle AD DS + promotion de SRVDC1 en 1er DC d'une nouvelle forêt
param([Parameter(Mandatory)][string]$DsrmPassword)
$ProgressPreference = 'SilentlyContinue'

# Rappel partie 1 : partages présents AVANT AD DS
net share

# Installation du rôle (équivalent de l'assistant "Ajouter des rôles et fonctionnalités")
Install-WindowsFeature AD-Domain-Services -IncludeManagementTools

# Promotion : nouvelle forêt neolink.intra, DNS + catalogue global (script équivalent à celui exporté par l'assistant)
Import-Module ADDSDeployment
Install-ADDSForest `
  -CreateDnsDelegation:$false `
  -DatabasePath "C:\Windows\NTDS" `
  -DomainMode "WinThreshold" `
  -DomainName "neolink.intra" `
  -DomainNetbiosName "NEOLINK" `
  -ForestMode "WinThreshold" `
  -InstallDns:$true `
  -LogPath "C:\Windows\NTDS" `
  -SysvolPath "C:\Windows\SYSVOL" `
  -SafeModeAdministratorPassword (ConvertTo-SecureString $DsrmPassword -AsPlainText -Force) `
  -NoRebootOnCompletion:$false `
  -Force:$true

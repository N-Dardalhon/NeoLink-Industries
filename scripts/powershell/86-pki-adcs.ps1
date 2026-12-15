# Boucle 8 - PKI : autorité de certification d'entreprise NeoLink-CA (AD CS) sur SRVDC1,
# compte de service svc-vpn (liaison LDAP du VPN) et groupe GG_VPN (salariés autorisés au VPN).
# Usage : .\86-pki-adcs.ps1 -BindPassword <mdp svc-vpn>     (aucun mot de passe écrit dans le script)
param([Parameter(Mandatory)][string]$BindPassword)
$ErrorActionPreference = 'Stop'
"===== 1. Rôle AD CS"
Install-WindowsFeature ADCS-Cert-Authority -IncludeManagementTools | Format-Table Success, RestartNeeded -AutoSize | Out-String
if (-not (Get-Service CertSvc -ErrorAction SilentlyContinue) -or -not (Test-Path 'HKLM:\SYSTEM\CurrentControlSet\Services\CertSvc\Configuration\NeoLink-CA')) {
  Install-AdcsCertificationAuthority -CAType EnterpriseRootCA -CACommonName 'NeoLink-CA' `
    -CADistinguishedNameSuffix 'O=NeoLink Industries,C=FR' -CryptoProviderName 'RSA#Microsoft Software Key Storage Provider' `
    -KeyLength 4096 -HashAlgorithmName SHA256 -ValidityPeriod Years -ValidityPeriodUnits 10 -Force | Out-Null
  'Autorité NeoLink-CA installée'
}
Start-Sleep 10
certutil -ping | Select-String 'interface|ICertRequest' | ForEach-Object { $_.Line.Trim() }
"===== 2. Certificat du contrôleur de domaine (LDAPS)"
certutil -pulse | Out-Null; Start-Sleep 15
Get-ChildItem Cert:\LocalMachine\My | Where-Object { $_.Issuer -match 'NeoLink-CA' } | Format-Table Subject, NotAfter, @{n='Usage';e={($_.EnhancedKeyUsageList.FriendlyName) -join ', '}} -AutoSize | Out-String -Width 200
"===== 3. Compte de service et groupe VPN"
$base = 'OU=NEOLINK,DC=neolink,DC=intra'
if (-not (Get-ADOrganizationalUnit -Filter "Name -eq 'Comptes-Service'" -SearchBase $base -SearchScope OneLevel)) { New-ADOrganizationalUnit Comptes-Service -Path $base }
if (-not (Get-ADUser -Filter "SamAccountName -eq 'svc-vpn'")) {
  New-ADUser -Name 'svc-vpn' -SamAccountName 'svc-vpn' -UserPrincipalName 'svc-vpn@neolink.intra' -Description 'Liaison LDAP du VPN pfSense (lecture seule)' -Path "OU=Comptes-Service,$base" `
    -AccountPassword (ConvertTo-SecureString $BindPassword -AsPlainText -Force) -PasswordNeverExpires $true -CannotChangePassword $true -Enabled $true }
else { Set-ADAccountPassword svc-vpn -Reset -NewPassword (ConvertTo-SecureString $BindPassword -AsPlainText -Force) }
if (-not (Get-ADGroup -Filter "Name -eq 'GG_VPN'")) { New-ADGroup GG_VPN -GroupScope Global -GroupCategory Security -Path "OU=Groupes,$base" -Description 'Salariés autorisés à se connecter au VPN' }
Add-ADGroupMember GG_VPN -Members claire.martin
Get-ADGroupMember GG_VPN | Format-Table Name, SamAccountName -AutoSize | Out-String
"===== 4. Enregistrements DNS"
foreach ($n in 'intranet') { if (-not (Get-DnsServerResourceRecord -ZoneName neolink.intra -Name $n -ErrorAction SilentlyContinue)) { Add-DnsServerResourceRecordA -ZoneName neolink.intra -Name $n -IPv4Address 192.168.174.25 } }
Resolve-DnsName intranet.neolink.intra -Server 127.0.0.1 | Format-Table Name, IPAddress -AutoSize | Out-String
"===== 5. Certificat racine exporté (partie publique)"
$root = Get-ChildItem Cert:\LocalMachine\Root | Where-Object Subject -match 'CN=NeoLink-CA' | Select-Object -First 1
[IO.File]::WriteAllText('C:\Windows\Temp\NeoLink-CA.crt', "-----BEGIN CERTIFICATE-----`n" + [Convert]::ToBase64String($root.RawData, 'InsertLineBreaks') + "`n-----END CERTIFICATE-----`n")
"$($root.Subject) valable jusqu'au $($root.NotAfter.ToString('dd/MM/yyyy')) - empreinte $($root.Thumbprint)"

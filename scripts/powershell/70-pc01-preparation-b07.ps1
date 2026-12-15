# Boucle 7, « À faire avant la séance » sur PC01, journal dans C:\Windows\Temp\b07-prep.log
#   Lancé depuis SRVDC1 par un service temporaire (sc.exe \\PC01 create, à travers SMB) : sans sshd,
#   le pare-feu de PC01 n'ouvre que 135 et 445, et WMI (ports RPC dynamiques) est bloqué.
#   - réinstalle le serveur OpenSSH (le service sshd avait disparu de PC01 le 08/12/2026)
#   - installe les outils d'administration de l'annuaire (RSAT AD) et l'aide en anglais
#   - prépare C:\Scripts\B07
param([string]$CleLab = '')
$ProgressPreference = 'SilentlyContinue'
if (-not $CleLab -and (Test-Path C:\Windows\Temp\lab_key.pub)) { $CleLab = (Get-Content C:\Windows\Temp\lab_key.pub -Raw).Trim() }
Start-Transcript -Path C:\Windows\Temp\b07-prep.log -Force | Out-Null

"== Réseau"; Get-NetIPConfiguration | Format-Table InterfaceAlias, IPv4Address, IPv4DefaultGateway -AutoSize
"Internet (443) : $((Test-NetConnection 1.1.1.1 -Port 443 -WarningAction SilentlyContinue).TcpTestSucceeded)"

"== OpenSSH Server"
Add-WindowsCapability -Online -Name OpenSSH.Server~~~~0.0.1.0 | Format-List Online, RestartNeeded
# Constaté le 08/12 : fonctionnalité « Installed » mais service sshd absent -> désinstaller puis réinstaller
if (-not (Get-Service sshd -ErrorAction SilentlyContinue)) {
    "Service sshd absent malgré la fonctionnalité installée : réinstallation"
    Remove-WindowsCapability -Online -Name OpenSSH.Server~~~~0.0.1.0 | Format-List Online, RestartNeeded
    Add-WindowsCapability -Online -Name OpenSSH.Server~~~~0.0.1.0 | Format-List Online, RestartNeeded
}
Set-Service sshd -StartupType Automatic
Start-Service sshd
New-ItemProperty -Path HKLM:\SOFTWARE\OpenSSH -Name DefaultShell -Value 'C:\Windows\System32\WindowsPowerShell\v1.0\powershell.exe' -PropertyType String -Force | Out-Null
if (-not (Get-NetFirewallRule -Name OpenSSH-Server-In-TCP -ErrorAction SilentlyContinue)) {
    New-NetFirewallRule -Name OpenSSH-Server-In-TCP -DisplayName 'OpenSSH Server (sshd)' -Enabled True -Direction Inbound -Protocol TCP -LocalPort 22 -Action Allow | Out-Null
}
# Clé du lab pour le compte administrateur local (fichier réservé à Administrateurs et SYSTEM)
$ak = 'C:\ProgramData\ssh\administrators_authorized_keys'
if ($CleLab -and -not (Select-String -Path $ak -SimpleMatch $CleLab -Quiet -ErrorAction SilentlyContinue)) {
    Add-Content -Path $ak -Value $CleLab -Encoding ascii
}
icacls $ak /inheritance:r /grant '*S-1-5-32-544:F' '*S-1-5-18:F' | Out-Null
Get-Service sshd | Format-Table Name, Status, StartType -AutoSize

"== RSAT Active Directory"
Add-WindowsCapability -Online -Name Rsat.ActiveDirectory.DS-LDS.Tools~~~~0.0.1.0 | Format-List Online, RestartNeeded
Get-Module -ListAvailable ActiveDirectory | Format-Table Name, Version -AutoSize

"== Aide de PowerShell (en-US)"
Update-Help -UICulture en-US -ErrorAction SilentlyContinue
"Aide New-ADUser : $((Get-Help New-ADUser -Examples).examples.example.Count) exemple(s)"

"== Dossier des scripts"
New-Item -ItemType Directory -Path C:\Scripts\B07 -Force | Out-Null
"TERMINE"
Stop-Transcript | Out-Null

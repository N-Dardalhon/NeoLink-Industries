# Exécuté automatiquement à la première ouverture de session (FirstLogonCommands)
# Prépare la VM pour être pilotée depuis Ubuntu : ping, partage de fichiers, OpenSSH.
$ErrorActionPreference = 'Continue'
Start-Transcript -Path C:\firstlogon.log -Append

# Profil réseau privé + ICMP et partage de fichiers autorisés (noms de règles indépendants de la langue)
Get-NetConnectionProfile | Set-NetConnectionProfile -NetworkCategory Private -ErrorAction SilentlyContinue
Get-NetFirewallRule -Name 'FPS-ICMP4-ERQ-In*','FPS-SMB-In-TCP*' -ErrorAction SilentlyContinue | Enable-NetFirewallRule

# Serveur OpenSSH (Feature on Demand, sinon MSI officiel Win32-OpenSSH)
Add-WindowsCapability -Online -Name OpenSSH.Server~~~~0.0.1.0
if (-not (Get-Service sshd -ErrorAction SilentlyContinue)) {
    $msi = "$env:TEMP\OpenSSH.msi"
    Invoke-WebRequest 'https://github.com/PowerShell/Win32-OpenSSH/releases/download/v9.8.1.0p1-Preview/OpenSSH-Win64-v9.8.1.0.msi' -OutFile $msi -UseBasicParsing
    Start-Process msiexec.exe -ArgumentList "/i `"$msi`" /qn" -Wait
}
Set-Service sshd -StartupType Automatic
Start-Service sshd
New-NetFirewallRule -Name 'Lab-SSH' -DisplayName 'Lab SSH' -Direction Inbound -Protocol TCP -LocalPort 22 -Action Allow -ErrorAction SilentlyContinue | Out-Null
New-ItemProperty -Path 'HKLM:\SOFTWARE\OpenSSH' -Name DefaultShell -Value 'C:\Windows\System32\WindowsPowerShell\v1.0\powershell.exe' -PropertyType String -Force | Out-Null

# Clé publique du poste Ubuntu pour les comptes administrateurs
$src = Get-PSDrive -PSProvider FileSystem | ForEach-Object { Join-Path $_.Root 'lab_key.pub' } | Where-Object { Test-Path $_ } | Select-Object -First 1
$dst = 'C:\ProgramData\ssh\administrators_authorized_keys'
Copy-Item $src $dst -Force
icacls $dst /inheritance:r /grant '*S-1-5-32-544:F' /grant '*S-1-5-18:F' | Out-Null
Restart-Service sshd

Set-Content C:\firstlogon.done (Get-Date)
Stop-Transcript

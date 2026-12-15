# PC01 : vérifie les GPO utilisateur appliquées à Ada
$ProgressPreference = 'SilentlyContinue'
"===== Bureau d'Ada ====="; Get-ChildItem C:\Users\ada.lovelace\Desktop | Select-Object Name
Get-Content C:\Users\ada.lovelace\Desktop\CESI.url -ErrorAction SilentlyContinue
"===== GPO utilisateur appliquées à Ada ====="
gpresult /scope user /user NEOLINK\ada.lovelace /r | Select-String -Pattern 'GPO_|Default|Objets|appliqu' 
"===== Registre : blocage CMD (HKCU d'Ada) ====="
$sid = (New-Object Security.Principal.NTAccount 'NEOLINK\ada.lovelace').Translate([Security.Principal.SecurityIdentifier]).Value
Get-ItemProperty "Registry::HKEY_USERS\$sid\Software\Policies\Microsoft\Windows\System" -ErrorAction SilentlyContinue | Select-Object DisableCMD
"===== Registre : blocage USB (HKLM) ====="
Get-ItemProperty HKLM:\Software\Policies\Microsoft\Windows\RemovableStorageDevices | Select-Object Deny_All
"===== Registre : Windows Update / Defender ====="
Get-ItemProperty HKLM:\Software\Policies\Microsoft\Windows\WindowsUpdate\AU | Select-Object NoAutoUpdate, AUOptions, ScheduledInstallDay, ScheduledInstallTime
Get-ItemProperty 'HKLM:\Software\Policies\Microsoft\Windows Defender' | Select-Object PUAProtection

# Boucle 3/4 - Sauvegardes de SRVDC1 (plan de sauvegarde du livrable 1, partie 6)
#  - disque S: « NAS-SAUVEGARDES » (2e disque virtuel qui joue le NAS)
#  - clichés instantanés VSS de C: à 12 h et 17 h les jours ouvrés (« Versions précédentes » pour les utilisateurs)
#  - Sauvegarde Windows Server chaque soir à 22 h : état du système (AD, SYSVOL, registre) + C:\Partages, vers S:
$ErrorActionPreference = 'Stop'
"===== 1. Disque du NAS"
$d = Get-Disk | Where-Object { $_.Number -ne 0 -and [math]::Round($_.Size/1GB) -eq 40 } | Select-Object -First 1
if ($d.PartitionStyle -eq 'RAW') { Initialize-Disk -Number $d.Number -PartitionStyle GPT }
if (-not (Get-Volume -DriveLetter S -ErrorAction SilentlyContinue)) { New-Partition -DiskNumber $d.Number -UseMaximumSize -DriveLetter S | Format-Volume -FileSystem NTFS -NewFileSystemLabel 'NAS-SAUVEGARDES' -Confirm:$false | Out-Null }
Get-Volume S | Format-Table DriveLetter, FileSystemLabel, FileSystem, @{n='Taille (Go)';e={[math]::Round($_.Size/1GB)}} -AutoSize | Out-String
"===== 2. Fonctionnalité Sauvegarde Windows Server"
Install-WindowsFeature Windows-Server-Backup | Format-Table Success, RestartNeeded -AutoSize | Out-String
"===== 3. Clichés instantanés (VSS) de C:"
vssadmin add shadowstorage /for=C: /on=C: /maxsize=10% 2>$null | Out-Null
vssadmin resize shadowstorage /for=C: /on=C: /maxsize=10% | Out-Null
$act = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument '-NoProfile -Command "Invoke-CimMethod -ClassName Win32_ShadowCopy -MethodName Create -Arguments @{Volume=''C:\''; Context=''ClientAccessible''}"'
$trig = @((New-ScheduledTaskTrigger -Weekly -DaysOfWeek Monday,Tuesday,Wednesday,Thursday,Friday -At 12:00), (New-ScheduledTaskTrigger -Weekly -DaysOfWeek Monday,Tuesday,Wednesday,Thursday,Friday -At 17:00))
Register-ScheduledTask -TaskName 'NeoLink - Cliches instantanes C' -Action $act -Trigger $trig -User 'SYSTEM' -RunLevel Highest -Description 'Clichés VSS de C: (partages) à 12 h et 17 h, jours ouvrés' -Force | Out-Null
Get-ScheduledTask -TaskName 'NeoLink - Cliches instantanes C' | Get-ScheduledTaskInfo | Format-Table TaskName, NextRunTime -AutoSize | Out-String
"===== 4. Politique de Sauvegarde Windows Server (22 h)"
$p = New-WBPolicy
Add-WBSystemState -Policy $p
Add-WBFileSpec -Policy $p -FileSpec (New-WBFileSpec -FileSpec 'C:\Partages')
Add-WBBackupTarget -Policy $p -Target (New-WBBackupTarget -Volume (Get-WBVolume -VolumePath 'S:'))
Set-WBSchedule -Policy $p -Schedule 22:00 | Out-Null
Set-WBVssBackupOptions -Policy $p -VssFullBackup
Set-WBPolicy -Policy $p -Force
$q = Get-WBPolicy; "Planification : $($q.Schedule -join ', ') ; cible : $((Get-WBBackupTarget $q).Label) ; état du système : $($q.SystemState) ; fichiers : $((Get-WBFileSpec $q).FileSpec -join ', ')"

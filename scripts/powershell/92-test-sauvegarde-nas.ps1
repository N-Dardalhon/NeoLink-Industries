$ProgressPreference='SilentlyContinue'
Stop-Service wbengine -Force -ErrorAction SilentlyContinue; Get-Process wbengine -ErrorAction SilentlyContinue | Stop-Process -Force; Start-Sleep 3
"##SAUVE"
$t0=Get-Date
$o = wbadmin start backup -backupTarget:S: -include:C:\Partages -vssFull -quiet 2>&1
$o | Select-String 'réussi|succès|termin|Échec|erreur' | % { $_.Line.Trim() }
"Durée : $([int]((Get-Date)-$t0).TotalSeconds) s"
$v = (wbadmin get versions -backupTarget:S: | Select-String 'Identificateur de version|Version identifier' | Select -Last 1).Line -replace '.*:\s*',''
"Version : $v"
"##RESTAURE"
Remove-Item C:\Partages\Commun\Budget-2027.xlsx.txt -ErrorAction SilentlyContinue
"Présent après suppression : $(Test-Path C:\Partages\Commun\Budget-2027.xlsx.txt)"
New-Item -ItemType Directory C:\Restauration -Force | Out-Null
$r = wbadmin start recovery -version:$v -itemType:File -items:C:\Partages\Commun\Budget-2027.xlsx.txt -recoveryTarget:C:\Restauration -overwrite:Overwrite -quiet 2>&1
$r | Select-String 'réussi|succès|termin|Échec|erreur' | % { $_.Line.Trim() }
$f = Get-ChildItem C:\Restauration -Recurse -Filter Budget-2027.xlsx.txt | Select -First 1
Copy-Item $f.FullName C:\Partages\Commun\ ; Remove-Item C:\Restauration -Recurse -Force
"Restauré depuis le NAS : $(Test-Path C:\Partages\Commun\Budget-2027.xlsx.txt) ; contenu : $(Get-Content C:\Partages\Commun\Budget-2027.xlsx.txt)"
"##POLITIQUE"
$p=Get-WBPolicy; "Planifiée : $(($p.Schedule | % { $_.ToString('HH:mm') }) -join ', ') ; état du système : $($p.SystemState) ; cible : $((Get-WBBackupTarget $p).Label)"
(Get-WBFileSpec $p) | % { "Fichiers : $($_.FilePath)" }

$ProgressPreference='SilentlyContinue'
"##JEUX"
$sets = Get-WBBackupSet -BackupTarget (Get-WBBackupTarget (Get-WBPolicy))
$sets | % { "Sauvegarde du $($_.BackupTime.ToString('dd/MM/yyyy HH:mm')) · version $($_.VersionId) · éléments : $(($_.Volume | % MountPath) -join ', ') $(if($_.Application){'+ '+(($_.Application|%{$_.Identifier}) -join ',')})" }
$s = $sets | Select -Last 1
"##RESTAURE"
if (-not $s) { "AUCUNE SAUVEGARDE"; exit }
New-Item -ItemType Directory C:\Restauration -Force | Out-Null
Start-WBFileRecovery -BackupSet $s -SourcePath C:\Partages\Commun\Budget-2027.xlsx.txt -TargetPath C:\Restauration -Option OverwriteIfExists -Force
$f = Get-ChildItem C:\Restauration -Recurse -Filter Budget-2027.xlsx.txt | Select -First 1
if ($f) { Copy-Item $f.FullName C:\Partages\Commun\ -Force }
Remove-Item C:\Restauration -Recurse -Force
"Restauré depuis le NAS : $(Test-Path C:\Partages\Commun\Budget-2027.xlsx.txt) ; contenu : $(Get-Content C:\Partages\Commun\Budget-2027.xlsx.txt -ErrorAction SilentlyContinue)"

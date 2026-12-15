$ErrorActionPreference='Stop'
$dir = (Get-ChildItem C:\Partages -Directory | Where-Object Name -match 'Compta|Finance|Direction|Commun' | Select-Object -First 1).FullName
if (-not $dir) { $dir = (Get-ChildItem C:\Partages -Directory | Select-Object -First 1).FullName }
$f = Join-Path $dir 'Budget-2027.xlsx.txt'
"Budget NeoLink 2027 - document de test de la restauration ($(Get-Date -f 'dd/MM/yyyy HH:mm'))" | Set-Content $f -Encoding UTF8
"===== A. Clichés instantanés (VSS) : restauration d'un fichier supprimé"
"Fichier créé : $f"
$r = Invoke-CimMethod -ClassName Win32_ShadowCopy -MethodName Create -Arguments @{Volume='C:\'; Context='ClientAccessible'}
$sc = Get-CimInstance Win32_ShadowCopy | Where-Object ID -eq $r.ShadowID
"Cliché créé le $($sc.InstallDate) (ID $($sc.ID))"
Remove-Item $f; "Fichier supprimé  → présent ? $(Test-Path $f)"
$lien='C:\Windows\Temp\cliche'; if (Test-Path $lien) { cmd /c rmdir $lien }
cmd /c mklink /d $lien "$($sc.DeviceObject)\" | Out-Null
Copy-Item (Join-Path $lien ($f.Substring(3))) $f; cmd /c rmdir $lien
"Restauré depuis le cliché → présent ? $(Test-Path $f) ; contenu : $(Get-Content $f)"
"Clichés disponibles sur C: : $((Get-CimInstance Win32_ShadowCopy).Count)"

# Lance un script PowerShell sur PC01 en SYSTEM, sans sshd ni WinRM : copie par SMB + service temporaire (méthode de PsExec)
#   .\70-srvdc1-lancer-sur-pc01.ps1 -Pw <mdp Administrateur> -Script C:\Windows\Temp\x.ps1 [-Fichiers a,b]
param([Parameter(Mandatory)][string]$Pw, [Parameter(Mandatory)][string]$Script, [string[]]$Fichiers = @())
net use \\PC01\C$ /user:NEOLINK\Administrateur $Pw | Out-Null
foreach ($f in @($Script) + $Fichiers) { Copy-Item $f \\PC01\C$\Windows\Temp\ -Force }
$nom = 'B07Lanceur'
sc.exe \\PC01 delete $nom 2>&1 | Out-Null
$bin = "cmd.exe /c start /b powershell.exe -NoProfile -ExecutionPolicy Bypass -File C:\Windows\Temp\$(Split-Path $Script -Leaf)"
sc.exe \\PC01 create $nom binPath= $bin start= demand obj= LocalSystem | Out-Null
sc.exe \\PC01 start $nom 2>&1 | Out-Null       # erreur 1053 attendue : cmd n'est pas un vrai service, mais PowerShell est lancé
Start-Sleep 3
sc.exe \\PC01 delete $nom | Out-Null
"Lancé : $Script"
net use \\PC01\C$ /delete | Out-Null

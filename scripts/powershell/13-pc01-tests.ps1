# PC01 : tests d'accès aux partages AGDLP avec Anna (Administratif) et Ada (IT)
param([Parameter(Mandatory)][string]$UserPassword)
$ProgressPreference = 'SilentlyContinue'

# --- Tests de partages ---
function Test-Share($user, $share) {
  # Une seule connexion SMB par serveur et par identité : on coupe tout avant chaque test
  net use * /delete /y 2>&1 | Out-Null; Start-Sleep 3
  $unc = "\\SRVDC1\$share"
  net use $unc /user:NEOLINK\$user $UserPassword 2>&1 | Out-Null
  $lire = try { Get-ChildItem $unc -ErrorAction Stop | Out-Null; 'OK' } catch { 'REFUSÉ' }
  $ecrire = try { Set-Content "$unc\test-$user.txt" 'test' -ErrorAction Stop; Remove-Item "$unc\test-$user.txt"; 'OK' } catch { 'REFUSÉ' }
  net use * /delete /y 2>&1 | Out-Null
  [pscustomobject]@{ Utilisateur=$user; Partage=$share; Lecture=$lire; Ecriture=$ecrire }
}
"===== Tests AGDLP ====="
@( (Test-Share anna 'DATA-Administratif'), (Test-Share anna 'DATA-IT'),
   (Test-Share ada.lovelace 'DATA-IT'),     (Test-Share ada.lovelace 'DATA-Administratif') ) | Format-Table -AutoSize
"===== Nouveau Michel sur l'ancien partage IT ====="
Test-Share michel 'IT' | Format-Table -AutoSize
Remove-Item \\SRVDC1\DATA-Administratif\diag.txt -ErrorAction SilentlyContinue

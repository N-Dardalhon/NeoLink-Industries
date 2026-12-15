# Boucle 3 : tests depuis PC01 avec des comptes de chaque service (DFS, ABE, AGDLP, dossiers personnels)
# Chaque test ouvre une session SMB avec le compte de l'utilisateur (net use sur le nom DFS et sur le serveur cible)
# Attention : lancer un utilisateur par session SSH ; dans une même session, Windows réutilise la session SMB du compte précédent.
param([Parameter(Mandatory)][string]$UserPassword)
$ProgressPreference = 'SilentlyContinue'
[Console]::OutputEncoding = [Text.Encoding]::UTF8

$helpers = {
  $ns = '\\neolink.intra\Partages'
  function Show-Visible($path) { "  Visible dans $($path.Replace($ns,'')) : $((Get-ChildItem $path -ErrorAction SilentlyContinue).Name -join ', ')" }
  function Try-Write($path) {
    try { Set-Content "$path\test-$env:USERNAME.txt" 'test' -ErrorAction Stop; "  ÉCRITURE $($path.Replace($ns,'')) : autorisée" }
    catch { "  ÉCRITURE $($path.Replace($ns,'')) : REFUSÉE" }
  }
  function Try-Read($path) {
    try { Get-ChildItem $path -ErrorAction Stop | Out-Null; "  LECTURE  $($path.Replace($ns,'')) : autorisée" }
    catch { "  LECTURE  $($path.Replace($ns,'')) : REFUSÉE" }
  }
  function Try-Delete($path) {
    try { Remove-Item $path -Recurse -Force -ErrorAction Stop; "  SUPPRESSION $($path.Replace($ns,'')) : autorisée" }
    catch { "  SUPPRESSION $($path.Replace($ns,'')) : REFUSÉE" }
  }
}

function Test-As($sam, [string]$tests) {
  "`n========== Connecté en tant que $sam =========="
  net use * /delete /y 2>&1 | Out-Null
  # DFS renvoie vers SRVDC1.neolink.intra : on ouvre la session SMB avec le compte testé sur les deux noms
  foreach ($srv in '\\neolink.intra\IPC$', '\\SRVDC1.neolink.intra\IPC$') { net use $srv /user:NEOLINK\$sam $UserPassword 2>&1 | Out-Null }
  . ([scriptblock]::Create("$helpers`n$tests"))
  net use * /delete /y 2>&1 | Out-Null
}

"Résolution de neolink.intra : $((Resolve-DnsName neolink.intra -Type A | Select-Object -First 1).IPAddress)"

Test-As 'julie.petit' @'
Show-Visible "$ns\Services"
Try-Write  "$ns\Services\Comptabilite"
Try-Read   "$ns\Services\RH"
Try-Read   "$ns\Commun\Diffusion-Direction"
Try-Write  "$ns\Commun\Diffusion-Direction"
Try-Write  "$ns\Commun\Echanges"
Try-Delete "$ns\Services\Comptabilite"
Show-Visible "$ns\Personnels"
Try-Write  "$ns\Personnels\julie.petit"
Try-Read   "$ns\Personnels\marc.durand"
'@

Test-As 'claire.martin' @'
Show-Visible "$ns\Services"
Try-Read   "$ns\Services\RH"
Try-Write  "$ns\Services\RH"
Try-Write  "$ns\Commun\Diffusion-Direction"
'@

Test-As 'sophie.bernard' @'
Show-Visible "$ns\Services"
Try-Write  "$ns\Services\RH"
Try-Read   "$ns\Services\Comptabilite"
'@

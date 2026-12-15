<#
.SYNOPSIS
    Contrôle SRV-AD (SRVDC1) depuis PC-01 : services de l'annuaire et espace libre de C:.

.DESCRIPTION
    Affiche une ligne OK ou ALERTE par service, puis pour l'espace libre de C:, et termine avec le nombre
    d'alertes. Code de sortie : 1 s'il y a au moins une alerte (ou si le serveur est injoignable), 0 sinon.

.EXAMPLE
    .\Controle-SRVAD.ps1; $LASTEXITCODE
.EXAMPLE
    .\Controle-SRVAD.ps1 -Services NTDS, DNS, Netlogon, Kdc, Inexistant
.EXAMPLE
    .\Controle-SRVAD.ps1 -SeuilLibre 99
#>
param(
    [string]$Serveur = "SRVDC1",                                 # SRV-AD dans le sujet
    [string[]]$Services = @("NTDS", "DNS", "Netlogon", "Kdc"),
    [int]$SeuilLibre = 15                                        # % minimum d'espace libre sur C:
)

$NbAlertes = 0

# Affiche une ligne de résultat et compte les alertes.
# $script:NbAlertes : la fonction a sa propre portée ; « $NbAlertes++ » y créerait une copie locale
# et le compteur du script resterait à 0 (Get-Help about_Scopes).
function Write-Resultat {
    param([bool]$Ok, [string]$Element, [string]$Etat)
    if ($Ok) {
        $statut  = "OK"
        $couleur = "Green"
    }
    else {
        $statut  = "ALERTE"
        $couleur = "Red"
        $script:NbAlertes++
    }
    Write-Host ("{0,-7} {1,-20} {2}" -f $statut, $Element, $Etat) -ForegroundColor $couleur
}

try {
    # Une seule connexion WinRM : le serveur renvoie l'état de chaque service et la taille de C:.
    # $using: transmet au serveur la liste $Services, qui n'existe que sur PC-01.
    $mesures = Invoke-Command -ComputerName $Serveur -ErrorAction Stop -ScriptBlock {
        $etats = foreach ($nom in $using:Services) {
            $s = Get-Service -Name $nom -ErrorAction SilentlyContinue
            [pscustomobject]@{
                Nom  = $nom
                Etat = if ($s) { "$($s.Status)" } else { "introuvable" }
            }
        }
        $c = Get-CimInstance -ClassName Win32_LogicalDisk -Filter "DeviceID='C:'"
        [pscustomobject]@{ Services = $etats; Libre = $c.FreeSpace; Taille = $c.Size }
    }
}
catch {
    Write-Resultat -Ok $false -Element $Serveur -Etat "injoignable : $($_.Exception.Message)"
    Write-Host "$NbAlertes alerte(s)"
    exit 1
}

foreach ($s in $mesures.Services) {
    Write-Resultat -Ok ($s.Etat -eq "Running") -Element "Service $($s.Nom)" -Etat $s.Etat
}

$pctLibre = [math]::Round($mesures.Libre / $mesures.Taille * 100)
Write-Resultat -Ok ($pctLibre -ge $SeuilLibre) -Element "Espace libre C:" -Etat "$pctLibre % (minimum $SeuilLibre %)"

Write-Host "$NbAlertes alerte(s)"
if ($NbAlertes -gt 0) {
    exit 1
}
exit 0

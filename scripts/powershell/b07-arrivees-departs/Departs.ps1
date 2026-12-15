<#
.SYNOPSIS
    Traite les départs de collaborateurs NeoLink à partir d'un fichier CSV (question 14).

.DESCRIPTION
    Lit un CSV « Login;DateDepart » (date au format jj/mm/aaaa) et, pour chaque compte : le désactive, le retire
    de tous ses groupes (le groupe principal « Utilisateurs du domaine » reste), note la date de départ dans sa
    description et le déplace dans OU=Departs,OU=NEOLINK. Les groupes retirés sont notés dans le journal, pour
    pouvoir les rendre en cas d'erreur. Une ligne en erreur n'arrête pas les suivantes ; un compte déjà dans
    OU=Departs et désactivé est ignoré. Journal dans Logs\, rapport CSV lisible par Excel dans Rapports\.

.PARAMETER Fichier
    Chemin du fichier CSV des départs.

.PARAMETER Simulation
    Affiche ce qui serait fait, sans rien modifier dans l'annuaire.

.EXAMPLE
    .\Departs.ps1 -Fichier .\departs.csv -Simulation
#>
param(
    [Parameter(Mandatory)]
    [string]$Fichier,

    [switch]$Simulation
)

$Domaine   = "DC=neolink,DC=intra"
$OuDeparts = "OU=Departs,OU=NEOLINK,$Domaine"
$Journal   = "$PSScriptRoot\Logs\departs_$(Get-Date -Format 'yyyy-MM-dd').log"
$Rapport   = "$PSScriptRoot\Rapports\departs_$(Get-Date -Format 'yyyy-MM-dd_HHmmss').csv"

function Write-Journal {
    param([string]$Niveau, [string]$Message)
    $ligne = "{0} - {1} - {2}" -f (Get-Date -Format "yyyy-MM-dd HH:mm:ss"), $Niveau, $Message
    Add-Content -Path $Journal -Value $ligne -Encoding UTF8
    Write-Host $ligne
}

foreach ($d in (Split-Path $Journal), (Split-Path $Rapport)) {
    if (-not (Test-Path $d)) {
        New-Item -ItemType Directory -Path $d | Out-Null
    }
}

# Sans OU de destination, aucun départ ne peut aboutir : on s'arrête tout de suite (Prepare-Annuaire.ps1 la crée)
if (-not (Get-ADOrganizationalUnit -Filter "DistinguishedName -eq '$OuDeparts'")) {
    Write-Journal "ERREUR" "OU absente : $OuDeparts (lancer Prepare-Annuaire.ps1)"
    exit 1
}

$departs   = Import-Csv -Path $Fichier -Delimiter ';' -Encoding Default
$resultats = @()
Write-Journal "INFO" "Début : $Fichier, $(@($departs).Count) lignes, simulation : $Simulation"

foreach ($ligne in $departs) {
    $etat   = "OK"
    $detail = ""
    $login  = "$($ligne.Login)".Trim().ToLower()
    $date   = "$($ligne.DateDepart)".Trim()

    try {
        if (-not $login -or -not $date) {
            throw "ligne incomplète"
        }
        $jour = [datetime]::MinValue
        if (-not [datetime]::TryParseExact($date, 'dd/MM/yyyy', $null, 'None', [ref]$jour)) {
            throw "date invalide : '$date' (attendu jj/mm/aaaa)"
        }
        if ($login -notmatch '^[a-z0-9._-]+$') {
            throw "login invalide : '$login'"
        }

        $compte = Get-ADUser -Filter "SamAccountName -eq '$login'" -Properties MemberOf, Department
        if (-not $compte) {
            throw "compte introuvable"
        }

        if (-not $compte.Enabled -and $compte.DistinguishedName -like "*,$OuDeparts") {
            $etat   = "IGNORÉ"
            $detail = "départ déjà traité"
        }
        else {
            $groupes = @($compte.MemberOf | ForEach-Object { (Get-ADGroup -Identity $_).Name })
            $listeGroupes = if ($groupes) { $groupes -join ', ' } else { 'aucun' }
            $description  = "Départ le $date (service $($compte.Department))"

            if ($Simulation) {
                $detail = "désactivation, retrait de $($groupes.Count) groupe(s) ($listeGroupes), description « $description », déplacement vers OU=Departs"
            }
            else {
                Disable-ADAccount -Identity $compte -ErrorAction Stop
                foreach ($g in $compte.MemberOf) {
                    Remove-ADGroupMember -Identity $g -Members $compte -Confirm:$false -ErrorAction Stop
                }
                Set-ADUser -Identity $compte -Description $description -ErrorAction Stop
                # Le déplacement en dernier : le DN du compte change
                Move-ADObject -Identity $compte.DistinguishedName -TargetPath $OuDeparts -ErrorAction Stop
                $detail = "désactivé, retiré de $($groupes.Count) groupe(s) ($listeGroupes), déplacé vers OU=Departs"
            }
        }
    }
    catch {
        $etat   = "ERREUR"
        $detail = $_.Exception.Message
    }

    Write-Journal $etat "$login ($date) : $detail"
    $resultats += [pscustomobject]@{ Login = $login; DateDepart = $date; Etat = $etat; Detail = $detail }
}

$resultats | Export-Csv -Path $Rapport -Delimiter ';' -Encoding UTF8 -NoTypeInformation
Write-Journal "INFO" "Fin du traitement. Rapport : $Rapport"

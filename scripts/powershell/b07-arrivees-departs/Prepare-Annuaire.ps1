<#
.SYNOPSIS
    Prépare l'annuaire pour le script des arrivants (question 8).

.DESCRIPTION
    Crée, seulement s'ils manquent : l'OU de chaque service sous OU=Utilisateurs,OU=NEOLINK, son groupe global
    GG_<service> sous OU=Groupes,OU=NEOLINK, et l'OU OU=Departs,OU=NEOLINK utilisée par Departs.ps1.
    Relancé, il ne crée rien et n'affiche aucune erreur.
    Noms courts de la maquette (boucle 3) : Comptabilite, Commerce, BureauEtudes, Informatique au lieu de
    Compta, Commerciaux, BE, IT dans le sujet, pour ne pas créer une seconde arborescence.
#>

$Racine         = "OU=NEOLINK,$((Get-ADDomain).DistinguishedName)"
$OuUtilisateurs = "OU=Utilisateurs,$Racine"
$OuGroupes      = "OU=Groupes,$Racine"
$Services       = "Direction", "RH", "Comptabilite", "Commerce", "BureauEtudes", "Support", "Atelier", "Informatique"

$Crees    = 0
$Presents = 0

# Crée l'OU $Nom directement sous $Parent si elle n'y est pas
function New-OUSiAbsente {
    param([string]$Nom, [string]$Parent)
    if (Get-ADOrganizationalUnit -Filter "Name -eq '$Nom'" -SearchBase $Parent -SearchScope OneLevel) {
        $script:Presents++                      # $script: : sinon le compteur ne serait modifié que dans la fonction
    }
    else {
        New-ADOrganizationalUnit -Name $Nom -Path $Parent -ProtectedFromAccidentalDeletion $true
        Write-Host "OU créée     : OU=$Nom,$Parent" -ForegroundColor Green
        $script:Crees++
    }
}

# Crée le groupe global de sécurité $Nom dans $Ou s'il n'existe nulle part dans l'annuaire
function New-GroupeSiAbsent {
    param([string]$Nom, [string]$Ou)
    if (Get-ADGroup -Filter "Name -eq '$Nom'") {
        $script:Presents++
    }
    else {
        New-ADGroup -Name $Nom -GroupScope Global -GroupCategory Security -Path $Ou
        Write-Host "Groupe créé  : $Nom dans $Ou" -ForegroundColor Green
        $script:Crees++
    }
}

# Les OU parentes d'abord : une OU ne peut être créée que dans une OU qui existe
New-OUSiAbsente -Nom "NEOLINK" -Parent (Get-ADDomain).DistinguishedName
New-OUSiAbsente -Nom "Utilisateurs" -Parent $Racine
New-OUSiAbsente -Nom "Groupes" -Parent $Racine
New-OUSiAbsente -Nom "Departs" -Parent $Racine

foreach ($s in $Services) {
    New-OUSiAbsente -Nom $s -Parent $OuUtilisateurs
    New-GroupeSiAbsent -Nom "GG_$s" -Ou $OuGroupes
}

Write-Host "$Crees objet(s) créé(s), $Presents déjà présent(s)."

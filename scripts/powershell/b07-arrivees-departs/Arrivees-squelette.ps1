<#
.SYNOPSIS
    Crée les comptes des nouveaux arrivants de NeoLink à partir du fichier des RH.

.DESCRIPTION
    À compléter en fin de séance : ce que fait le script, en trois ou quatre phrases.

.PARAMETER Fichier
    Chemin du fichier CSV des arrivants.

.PARAMETER Simulation
    Affiche ce qui serait fait, sans rien modifier dans l'annuaire.

.EXAMPLE
    .\Arrivees.ps1 -Fichier .\arrivants.csv -Simulation
#>
param(
    [Parameter(Mandatory)]
    [string]$Fichier,

    [switch]$Simulation
)

# Configuration : à adapter à votre annuaire
$Domaine    = "DC=neolink,DC=local"
$Suffixe    = "neolink.local"
$OuServices = "OU=Utilisateurs,OU=NeoLink,$Domaine"    # une OU par service sous celle-ci
$Journal    = "$PSScriptRoot\Logs\arrivees_$(Get-Date -Format 'yyyy-MM-dd').log"
$Rapport    = "$PSScriptRoot\Rapports\arrivees_$(Get-Date -Format 'yyyy-MM-dd_HHmmss').csv"

# Service tel que l'écrivent les RH -> nom court, qui donne l'OU (OU=<court>) et le groupe (GG_<court>)
$Services = @{
    "Direction"           = "Direction"
    "Ressources Humaines" = "RH"
    "Comptabilité"        = "Compta"
    "Commerce"            = "Commerciaux"
    "Bureau d'Études"     = "BE"
    "Support Technique"   = "Support"
    "Atelier"             = "Atelier"
    "Informatique"        = "IT"
}

# Écrit une ligne horodatée dans le journal et à l'écran
function Write-Journal {
    param([string]$Niveau, [string]$Message)
    $ligne = "{0} - {1} - {2}" -f (Get-Date -Format "yyyy-MM-dd HH:mm:ss"), $Niveau, $Message
    Add-Content -Path $Journal -Value $ligne -Encoding UTF8
    Write-Host $ligne
}

# ÉTAPE 2 : construit le login à partir du prénom et du nom.
# Initiale du prénom, point, nom ; en minuscules ; sans accent ; seulement des lettres et le point.
# Exemple : Get-Login "Hélène" "Lefèvre" renvoie h.lefevre
function Get-Login {
    param([string]$Prenom, [string]$Nom)
    # À compléter
}

# ÉTAPE 3 : renvoie le premier login libre dans l'annuaire : la base, puis base2, base3...
# Exemple : si a.martin existe déjà, Get-LoginLibre "a.martin" renvoie a.martin2
function Get-LoginLibre {
    param([string]$Base)
    # À compléter
}

# Crée les dossiers du journal et du rapport s'ils n'existent pas
foreach ($d in (Split-Path $Journal), (Split-Path $Rapport)) {
    if (-not (Test-Path $d)) {
        New-Item -ItemType Directory -Path $d | Out-Null
    }
}

# Le mot de passe temporaire est demandé une fois, et jamais écrit dans un fichier
if (-not $Simulation) {
    $MotDePasse = Read-Host -AsSecureString "Mot de passe temporaire des nouveaux comptes"
}

# ÉTAPE 2 : lecture du fichier des RH
$arrivants = Import-Csv -Path $Fichier -Delimiter ';'
$resultats = @()
Write-Journal "INFO" "Début : $Fichier, $(@($arrivants).Count) lignes, simulation : $Simulation"

foreach ($a in $arrivants) {
    $etat   = "OK"
    $login  = ""
    $detail = ""

    # ÉTAPE 3 : à compléter, en suivant l'algorithme ci-dessous.
    #  1. Récupérer le matricule, le prénom, le nom et le service de la ligne, sans les espaces
    #     en trop, dans $matricule, $prenom, $nom et $service.
    #  2. Dans un bloc try :
    #     a. si le matricule, le prénom ou le nom est vide : lever l'erreur "ligne incomplète" ;
    #     b. si le service n'est pas dans $Services : lever l'erreur "service inconnu : ..." ;
    #     c. si un compte de l'annuaire porte déjà ce matricule (attribut EmployeeID) :
    #        état IGNORÉ, rien à créer ;
    #     d. sinon : calculer l'OU, le groupe et un login libre, puis
    #        - en simulation, seulement décrire dans $detail ce qui serait fait ;
    #        - sinon, créer le compte (New-ADUser) et l'ajouter au groupe de son service
    #          (Add-ADGroupMember), en s'arrêtant à la première erreur (-ErrorAction Stop).
    #  3. Dans le bloc catch : état ERREUR, et le message de l'erreur dans $detail.

    Write-Journal $etat "$matricule $prenom $nom : $detail"
    $resultats += [pscustomobject]@{
        Matricule = $matricule
        Prenom    = $prenom
        Nom       = $nom
        Service   = $service
        Login     = $login
        Etat      = $etat
        Detail    = $detail
    }
}

# ÉTAPE 4 : écrire $resultats dans le fichier $Rapport, lisible par Excel
# À compléter

Write-Journal "INFO" "Fin du traitement. Rapport : $Rapport"

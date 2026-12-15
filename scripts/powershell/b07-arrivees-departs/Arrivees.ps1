<#
.SYNOPSIS
    Crée les comptes des nouveaux arrivants de NeoLink à partir du fichier des RH.

.DESCRIPTION
    Lit le fichier CSV exporté d'Excel par les RH (Matricule;Prenom;Nom;Service;Fonction, encodage ANSI) et,
    pour chaque arrivant, crée un compte dans l'OU de son service et l'ajoute au groupe global GG_<service>.
    Le login est l'initiale du prénom, un point et le nom, sans accent ni caractère spécial (h.lefevre), suivi
    d'un chiffre s'il est déjà pris (a.martin2). Le matricule est stocké dans employeeID : un matricule déjà présent
    dans l'annuaire signifie que le compte existe, la ligne est alors ignorée. Le mot de passe temporaire est demandé
    une fois, n'est écrit nulle part et doit être changé à la première connexion. Une ligne en erreur n'arrête pas
    les suivantes ; tout est noté dans Logs\ et un rapport CSV lisible par Excel est écrit dans Rapports\.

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

# Configuration : à adapter à votre annuaire (maquette NeoLink : domaine neolink.intra, OU racine NEOLINK)
$Domaine    = "DC=neolink,DC=intra"
$Suffixe    = "neolink.intra"
$OuServices = "OU=Utilisateurs,OU=NEOLINK,$Domaine"    # une OU par service sous celle-ci
$Journal    = "$PSScriptRoot\Logs\arrivees_$(Get-Date -Format 'yyyy-MM-dd').log"
$Rapport    = "$PSScriptRoot\Rapports\arrivees_$(Get-Date -Format 'yyyy-MM-dd_HHmmss').csv"

# Service tel que l'écrivent les RH -> nom court, qui donne l'OU (OU=<court>) et le groupe (GG_<court>)
# Noms courts de la maquette (boucle 3) plutôt que ceux du sujet (Compta, Commerciaux, BE, IT) :
# l'annuaire a déjà OU=Comptabilite, GG_Comptabilite, etc., on ne crée pas une seconde arborescence.
$Services = @{
    "Direction"           = "Direction"
    "Ressources Humaines" = "RH"
    "Comptabilité"        = "Comptabilite"
    "Commerce"            = "Commerce"
    "Bureau d'Études"     = "BureauEtudes"
    "Support Technique"   = "Support"
    "Atelier"             = "Atelier"
    "Informatique"        = "Informatique"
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
    $login = $Prenom.Trim().Substring(0, 1) + "." + $Nom.Trim()
    # Forme décomposée : « é » devient « e » + accent combinant (catégorie Unicode Mn), que l'on retire
    $login = $login.Normalize([Text.NormalizationForm]::FormD) -replace '\p{Mn}', ''
    # Minuscules, puis tout ce qui n'est ni une lettre ni le point disparaît (espace, apostrophe, tiret)
    $login = $login.ToLower() -replace '[^a-z.]', ''
    # Un login Windows (sAMAccountName) compte 20 caractères au plus : on garde la place d'un chiffre
    if ($login.Length -gt 19) {
        $login = $login.Substring(0, 19)
    }
    return $login
}

# ÉTAPE 3 : renvoie le premier login libre dans l'annuaire : la base, puis base2, base3...
# Exemple : si a.martin existe déjà, Get-LoginLibre "a.martin" renvoie a.martin2
function Get-LoginLibre {
    param([string]$Base)
    $login = $Base
    $n = 1
    # Pris = présent dans l'annuaire, ou déjà attribué plus haut dans le fichier pendant ce passage
    # (indispensable en simulation, où rien n'est créé dans l'annuaire)
    while ((Get-ADUser -Filter "SamAccountName -eq '$login'") -or ($login -in $LoginsAttribues)) {
        $n++
        $login = "$Base$n"
    }
    return $login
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
# Excel enregistre un « CSV (séparateur : point-virgule) » en ANSI (Windows-1252), sans BOM.
# Sans -Encoding Default, Windows PowerShell 5.1 le lit comme de l'UTF-8 et les accents deviennent illisibles.
$arrivants = Import-Csv -Path $Fichier -Delimiter ';' -Encoding Default
$resultats = @()
$LoginsAttribues   = @()    # logins donnés pendant ce passage
$MatriculesTraites = @()    # matricules déjà vus pendant ce passage
$numeroLigne = 1            # la ligne 1 du fichier est celle des en-têtes
Write-Journal "INFO" "Début : $Fichier, $(@($arrivants).Count) lignes, simulation : $Simulation"

foreach ($a in $arrivants) {
    $etat   = "OK"
    $login  = ""
    $detail = ""
    $numeroLigne++

    # 1. Valeurs de la ligne sans les espaces en trop : « Atelier » est reconnu malgré l'espace qui le suit
    $matricule = "$($a.Matricule)".Trim()
    $prenom    = "$($a.Prenom)".Trim()
    $nom       = "$($a.Nom)".Trim()
    $service   = "$($a.Service)".Trim()
    $fonction  = "$($a.Fonction)".Trim()

    try {
        # 2a. Ligne incomplète (y compris la ligne vide « ;;;; » d'Excel)
        if (-not $matricule -or -not $prenom -or -not $nom) {
            throw "ligne incomplète"
        }
        # Le matricule entre dans un filtre de l'annuaire : seulement des chiffres
        if ($matricule -notmatch '^\d+$') {
            throw "matricule invalide : '$matricule'"
        }

        # 2b. Service absent de la table (la clé d'une table de hachage ne tient pas compte de la casse)
        if (-not $Services.ContainsKey($service)) {
            throw "service inconnu : '$service'"
        }

        # 2c. Matricule déjà dans l'annuaire, ou déjà traité plus haut dans le fichier : rien à créer
        $existant = Get-ADUser -Filter "EmployeeID -eq '$matricule'"
        if ($existant) {
            $etat   = "IGNORÉ"
            $login  = $existant.SamAccountName
            $detail = "matricule déjà présent dans l'annuaire (compte $login)"
        }
        elseif ($matricule -in $MatriculesTraites) {
            $etat   = "IGNORÉ"
            $detail = "matricule déjà traité plus haut dans le fichier"
        }
        else {
            # 2d. OU, groupe et login libre
            $court  = $Services[$service]
            $ou     = "OU=$court,$OuServices"
            $groupe = "GG_$court"
            $login  = Get-LoginLibre -Base (Get-Login -Prenom $prenom -Nom $nom)

            if ($Simulation) {
                $detail = "création prévue de $login dans OU=$court, ajout à $groupe"
            }
            else {
                # Paramètres de New-ADUser rangés dans une table, passée avec @ (splatting)
                $params = @{
                    Name                  = "$prenom $nom"
                    GivenName             = $prenom
                    Surname               = $nom
                    DisplayName           = "$prenom $nom"
                    SamAccountName        = $login
                    UserPrincipalName     = "$login@$Suffixe"
                    EmployeeID            = $matricule
                    Department            = $court
                    Path                  = $ou
                    AccountPassword       = $MotDePasse
                    ChangePasswordAtLogon = $true
                    Enabled               = $true
                }
                if ($fonction) {
                    $params.Title = $fonction
                }
                New-ADUser @params -ErrorAction Stop
                Add-ADGroupMember -Identity $groupe -Members $login -ErrorAction Stop
                $detail = "compte $login créé dans OU=$court, ajouté à $groupe"
            }
            $LoginsAttribues += $login
        }
        $MatriculesTraites += $matricule
    }
    catch {
        # 3. Une erreur sur cette ligne n'arrête pas la boucle : on la note et on passe à la suivante
        $etat   = "ERREUR"
        $detail = $_.Exception.Message
    }

    Write-Journal $etat "ligne $numeroLigne - $matricule $prenom $nom : $detail"
    $resultats += [pscustomobject]@{
        Ligne     = $numeroLigne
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
# Excel en français attend le point-virgule ; UTF8 écrit un BOM (accents corrects) ; pas de ligne #TYPE en tête
$resultats | Export-Csv -Path $Rapport -Delimiter ';' -Encoding UTF8 -NoTypeInformation

$bilan = ($resultats | Group-Object Etat | ForEach-Object { "$($_.Count) $($_.Name)" }) -join ', '
Write-Journal "INFO" "Bilan : $bilan"
Write-Journal "INFO" "Fin du traitement. Rapport : $Rapport"

# Boucle 7 – Workshop PowerShell et Bash (« ne plus tout faire à la main »)

> Fait sur la maquette le 08/12/2026, toutes les sorties ci-dessous sont réelles.
> Scripts : `scripts/70-b07/PC01/` (= `C:\Scripts\B07`) et `scripts/70-b07/SRV-SUP/` (= `/opt/scripts`).
> Journaux et rapports produits : `scripts/70-b07/PC01/Logs/` et `Rapports/`.

## Plan d'adressage et écarts
| Élément | Sujet | NeoLink (maquette) |
|---|---|---|
| Domaine | neolink.local | **neolink.intra** |
| SRV-AD | 192.168.1.10 | SRVDC1 192.168.174.11 |
| PC-01 | 192.168.1.100 | PC01 192.168.174.20 |
| SRV-SUP | 192.168.1.20, compte etudiant | 192.168.174.25, compte `supadmin` |
| OU des utilisateurs | OU=Utilisateurs,OU=NeoLink | OU=Utilisateurs,**OU=NEOLINK**,DC=neolink,DC=intra (boucle 3) |
| Noms courts des services | Compta, Commerciaux, BE, IT | **Comptabilite, Commerce, BureauEtudes, Informatique** (existants depuis la boucle 3, comme le sujet le demande en Q8) ; Direction, RH, Support, Atelier identiques |
| Conteneurs | – | `zabbix-postgres-server-1`, `zabbix-zabbix-server-1`, `zabbix-zabbix-web-1`, `intranet` |

**Écarts assumés :**
- **Poste d'administration.**
  - Le 08/12, le service `sshd` avait disparu de PC01 : la fonctionnalité était marquée « installée », mais le service n'existait plus.
  - Il a été réparé à distance depuis SRVDC1 (`scripts/70-pc01-preparation-b07.ps1`, lancé par un service temporaire à travers SMB, `scripts/70-srvdc1-lancer-sur-pc01.ps1`).
  - Les outils RSAT AD et l'aide en anglais sont installés sur PC01 (`Add-WindowsCapability`, `Update-Help`).
  - La réinstallation d'OpenSSH demande un redémarrage de PC01.
  - Faute de temps et de RAM sur l'hôte, **les scripts PowerShell ont été lancés depuis SRVDC1** avec `NEOLINK\Administrateur`. Ce sont les mêmes scripts.
  - `Controle-SRVAD.ps1` passe quand même par WinRM (`Invoke-Command -ComputerName SRVDC1`), comme depuis PC01.
- **RAM de l'hôte (14 Go).** Les 4 VM ne tiennent pas en même temps : PC01 a été suspendue (`virsh managedsave`) pendant les parties Bash. VS Code (interface graphique) et la clé SSH de PC01 vers SRV-SUP n'ont donc pas été faits.
- **Snapshots `avant-B07`.** Pris sur SRVDC1, FW02 et SRV-SUP avant de créer des comptes (`virsh snapshot-list SRVDC1`).
- **Mot de passe temporaire.**
  - Pour un test sans saisie, `Read-Host` a été remplacé, le temps du test, par une fonction qui renvoie le mot de passe des utilisateurs du lab (donné à part).
  - Le script lui-même le demande avec `Read-Host -AsSecureString` et ne l'écrit nulle part.

---

## Partie 1 – Se repérer seul

Environnement (SRVDC1) : PowerShell 5.1.20348, module ActiveDirectory 1.0.1.0, `DNSRoot neolink.intra`, `PDCEmulator SRVDC1.neolink.intra`, `Test-WSMan` répond (pile 3.0), stratégie d'exécution `LocalMachine RemoteSigned`.

**Q1.**
- a) `(Get-Command -Module ActiveDirectory | Measure-Object).Count` → **147 commandes**.
- b) `Get-Command -Noun ADUser` → `Get-ADUser` (lire), `New-ADUser` (créer), `Set-ADUser` (modifier), `Remove-ADUser` (supprimer).
- c) **`Disable-ADAccount`**, trouvée par `Get-Command *ADAccount*`. Exemple de `Get-Help Disable-ADAccount -Examples` : `Disable-ADAccount -Identity PattiFul`.
- d) **`Search-ADAccount -LockedOut`**.

**Q2.**
- a) **10 propriétés** affichées : DistinguishedName, Enabled, GivenName, Name, ObjectClass, ObjectGUID, SamAccountName, SID, Surname, UserPrincipalName (`Get-Member -MemberType Property` en compte 10).
- b) Type : **`Microsoft.ActiveDirectory.Management.ADUser`** (première ligne de `Get-Member`) : un objet, pas du texte.
- c) `Get-ADUser Administrateur -Properties LastLogonDate, whenCreated | Select-Object Name, LastLogonDate, whenCreated` → dernière connexion le 30/11/2026 13:20, création le 19/11/2026 11:09.

**Q3.** (relevé avant la partie 3)
```powershell
# a) comptes désactivés : Invité, krbtgt
Get-ADUser -Filter * | Where-Object { -not $_.Enabled } | Select-Object Name, SamAccountName
# b) jamais connectés : 12 comptes (Invité, krbtgt, james.gosling, margaret.hamilton, ...)
Get-ADUser -Filter * -Properties LastLogonDate | Where-Object { -not $_.LastLogonDate } | Select-Object Name, SamAccountName
# c) les cinq plus récents (comptes de la boucle 3, 22/11/2026)
Get-ADUser -Filter * -Properties whenCreated | Sort-Object whenCreated -Descending | Select-Object -First 5 Name, whenCreated
# d) comptes actifs : 17
(Get-ADUser -Filter * | Where-Object { $_.Enabled } | Measure-Object).Count
```

**Q4.** Fichiers comparés dans `C:\Scripts\B07`, sur la ligne du compte Invité :

| Commande | Début du fichier | Ligne d'Invité |
|---|---|---|
| `Export-Csv jamais-connectes.csv` | `#TYPE Selected.Microsoft.ActiveDirectory.Management.ADUser` puis `"Name","SamAccountName"` | `"Invit?","Invit?"` |
| `+ -NoTypeInformation` | plus de ligne `#TYPE` | `"Invit?","Invit?"` |
| `+ -Delimiter ';'` | `"Name";"SamAccountName"` | `"Invit?";"Invit?"` |
| `+ -Encoding UTF8` | octets `EF BB BF` (BOM) | `"Invité";"Invité"` |

- `-NoTypeInformation` retire la ligne `#TYPE` (nom du type .NET), qu'Excel prendrait pour une ligne de données.
- `-Delimiter ';'` : Excel en français attend le point-virgule (la virgule y est le séparateur décimal) ; sinon tout tient dans une seule colonne.
- **Par défaut, Export-Csv de PowerShell 5.1 écrit en ASCII** : le « é » est remplacé par `?`, il est **perdu** (pas seulement mal affiché). `-Encoding UTF8` garde les accents et ajoute le BOM, grâce auquel Excel reconnaît l'UTF-8.
- **Format-Table avant Export-Csv** : le fichier contient des objets de mise en forme, pas les données (`"ClassId2e4f51ef21dd47e99d3c952918aff9cd","pageHeaderEntry",…`, `Microsoft.PowerShell.Commands.Internal.Format.TableHeaderInfo`). Les commandes `Format-*` se placent toujours **en dernier**, pour l'écran uniquement.

## Partie 2 – La syntaxe PowerShell

**Q5.** Chaque extrait a été lancé dans un PowerShell neuf.

| | Prévu | Obtenu | Explication |
|---|---|---|---|
| A | 53 puis 8 | `53` puis `8` | L'opérande de **gauche** décide : chaîne + nombre = concaténation ; nombre + chaîne = addition (la chaîne « 5 » est convertie). |
| B | | `Compte de @{Nom=Martin; Service=BE}.Nom` / `Compte de Martin` / `Compte de $($user.Nom)` | Dans `"…$user.Nom"`, seul `$user` est remplacé (objet entier), `.Nom` reste du texte : il faut `$( )` pour une expression. Entre apostrophes, rien n'est remplacé. |
| C | « grand » | `petit`, et un fichier **`5`** contenant `10` | `>` n'est pas une comparaison mais une **redirection** : `$x` est écrit dans le fichier « 5 », la condition ne reçoit rien (faux). Il faut `-gt`. |
| D | False / False / é | `False` / `True` / `É` | L'espace compte ; `-eq` **ignore la casse** (`-ceq` pour la respecter) ; les **noms de variables ne tiennent pas compte de la casse** : `$e` et `$E` sont la même variable, la seconde affectation écrase la première. |
| E | True / True | `True` / `2 2` | `-contains` répond vrai ou faux ; `-eq` appliqué à un **tableau filtre** et renvoie les éléments égaux. |
| F | 16 / 16 25 | `16` puis erreur « Impossible de convertir la valeur System.Object[] … en type System.UInt32 » | Une fonction s'appelle comme une commande : `Get-Carre(4, 5)` passe **un seul argument**, le tableau `(4, 5)`, et tableau × tableau n'existe pas. Appel correct : `Get-Carre 4`, `Get-Carre -n 5`. |

**Q6.** `Controle-SRVAD.ps1` :
- les réglages sont en tête, en paramètres avec leurs valeurs par défaut : serveur, liste des services, seuil de 15 % ;
- une seule connexion `Invoke-Command`, avec `$using:Services` ;
- l'espace libre est lu par `Get-CimInstance Win32_LogicalDisk` ;
- les lignes sont affichées par `Write-Resultat`, puis le script quitte avec `exit 1` ou `exit 0`.

**Q7.**
| Cas | Résultat | `$LASTEXITCODE` |
|---|---|---|
| a) sans modification | 4 services `OK … Running`, `OK Espace libre C: 69 % (minimum 15 %)`, 0 alerte | **0** |
| b) `-Services NTDS, DNS, Netlogon, Kdc, ServiceInexistant` | `ALERTE Service ServiceInexistant introuvable`, 1 alerte | **1** |
| c) `-SeuilLibre 99` | `ALERTE Espace libre C: 69 % (minimum 99 %)`, 1 alerte | **1** |

**Piège de portée, vérifié.**
- Avec `$NbAlertes++` dans `Write-Resultat`, le cas c) affiche bien la ligne ALERTE mais « **0 alerte(s)** », et le code de sortie est **0**.
- Une fonction a sa propre portée : `$NbAlertes++` y crée une copie locale, détruite à la sortie de la fonction.
- Il faut écrire **`$script:NbAlertes++`** (`Get-Help about_Scopes`).

## Partie 3 – Le script des arrivants

**Q8.** `Prepare-Annuaire.ps1` crée uniquement ce qui manque (OU via `-SearchBase`/`-SearchScope OneLevel`, groupes via `Get-ADGroup -Filter`). Il crée aussi `OU=Departs,OU=NEOLINK` pour la Q14.
- 1er passage : `OU créée : OU=Departs,OU=NEOLINK,DC=neolink,DC=intra` → **1 objet créé, 19 déjà présents** (les 8 OU et 8 groupes de la boucle 3).
- 2e passage : **0 objet créé, 20 déjà présents**, aucune erreur.

**Encodage du squelette.** Le fichier téléchargé est en UTF-8 **sans BOM**. PowerShell 5.1 le lit en ANSI : `Get-Help .\Arrivees-squelette.ps1` affiche « CrÃ©e les comptes… Ã  partir… ». `Arrivees.ps1` est enregistré en UTF-8 **avec BOM**.

**Q9.**
- Avec la ligne du squelette (`-Delimiter ';'` seul), les accents deviennent `�` : `H�l�ne Lef�vre`, `Comptabilit�`, `Bureau d'�tudes`.
- Excel enregistre un « CSV (séparateur : point-virgule) » en **ANSI (Windows-1252)**, sans BOM, alors que PowerShell le lit en UTF-8.
- Avec les accents perdus, « Comptabilité » et « Bureau d'Études » ne seraient plus reconnus dans `$Services`.
- Correction : **`Import-Csv -Path $Fichier -Delimiter ';' -Encoding Default`** (Default = page de code ANSI du système).
- Le fichier contient **13 lignes** (plus l'en-tête). Lignes à problème (numéros de ligne du fichier) :
  - 4 et 10 : **Alice Martin deux fois** (même matricule 2027003) ;
  - 5 : **Antoine Martin**, même login de base qu'Alice (`a.martin`) ;
  - 6 : **`Atelier `** avec une espace finale (8 caractères) ;
  - 8 : **Marketing**, service inconnu ;
  - 12 : **Manon Faure sans service** ;
  - 13 : **`;;;;`**, ligne vide exportée par Excel ;
  - et des noms à nettoyer : accents (Hélène, Chloé, Inès, Zoé, Étienne avec un É majuscule), tiret et apostrophe (Jean-Baptiste N'Diaye), espaces (Le Gall, Da Silva).

**Q10.**
```powershell
function Get-Login {
    param([string]$Prenom, [string]$Nom)
    $login = $Prenom.Trim().Substring(0, 1) + "." + $Nom.Trim()
    $login = $login.Normalize([Text.NormalizationForm]::FormD) -replace '\p{Mn}', ''   # retire les accents
    $login = $login.ToLower() -replace '[^a-z.]', ''                                 # lettres et point seulement
    if ($login.Length -gt 19) { $login = $login.Substring(0, 19) }                   # sAMAccountName : 20 max.
    return $login
}
function Get-LoginLibre {
    param([string]$Base)
    $login = $Base; $n = 1
    while ((Get-ADUser -Filter "SamAccountName -eq '$login'") -or ($login -in $LoginsAttribues)) {
        $n++; $login = "$Base$n"
    }
    return $login
}
```
Tests : `h.lefevre`, `j.ndiaye` (avec ’ ou '), `y.legall`, `e.garnier`. `Get-LoginLibre a.martin` → `a.martin`, puis `a.martin2` une fois `a.martin` attribué ; `Get-LoginLibre anna` → `anna2` (compte existant).

**Q11. Simulation**, conforme au résultat attendu :
```
OK     ligne 2  - 2027001 Hélène Lefèvre : création prévue de h.lefevre dans OU=Comptabilite, ajout à GG_Comptabilite
OK     ligne 3  - 2027002 Jean-Baptiste N'Diaye : création prévue de j.ndiaye dans OU=BureauEtudes, ajout à GG_BureauEtudes
OK     ligne 4  - 2027003 Alice Martin : création prévue de a.martin dans OU=BureauEtudes, ajout à GG_BureauEtudes
OK     ligne 5  - 2027004 Antoine Martin : création prévue de a.martin2 dans OU=Commerce, ajout à GG_Commerce
OK     ligne 6  - 2027005 Yanis Le Gall : création prévue de y.legall dans OU=Atelier, ajout à GG_Atelier
OK     ligne 7  - 2027006 Chloé Da Silva : création prévue de c.dasilva dans OU=RH, ajout à GG_RH
ERREUR ligne 8  - 2027007 Lucas Bernard : service inconnu : 'Marketing'
OK     ligne 9  - 2027008 Inès Rousseau : création prévue de i.rousseau dans OU=Support, ajout à GG_Support
IGNORÉ ligne 10 - 2027003 Alice Martin : matricule déjà traité plus haut dans le fichier
OK     ligne 11 - 2027009 Étienne Garnier : création prévue de e.garnier dans OU=Informatique, ajout à GG_Informatique
ERREUR ligne 12 - 2027010 Manon Faure : service inconnu : ''
ERREUR ligne 13 -    : ligne incomplète
OK     ligne 14 - 2027011 Zoé Lambert : création prévue de z.lambert dans OU=Direction, ajout à GG_Direction
INFO   Bilan : 9 OK, 3 ERREUR, 1 IGNORÉ
```
- **Neuf créations**, avec deux logins distincts pour les Martin (`a.martin`, `a.martin2`).
- **Un IGNORÉ** (le second Alice Martin) et **trois ERREUR** (Marketing, service vide, ligne vide).
- **Atelier reconnu** grâce à `.Trim()`.

Points clés du corps de boucle :
- `throw` pour les erreurs, `$Services.ContainsKey()` pour le service ;
- `Get-ADUser -Filter "EmployeeID -eq '$matricule'"` pour l'existant ;
- deux tableaux `$LoginsAttribues` et `$MatriculesTraites`, testés avec `-in`, pour que la simulation tienne compte des lignes précédentes ;
- `New-ADUser @params` (splatting), puis `Add-ADGroupMember`, chacun avec `-ErrorAction Stop`.

**Q12.**
- 1er passage réel : même résultat que la simulation (`compte h.lefevre créé dans OU=Comptabilite, ajouté à GG_Comptabilite`, etc.), **9 OK, 3 ERREUR, 1 IGNORÉ**. Alice ligne 10 : « matricule déjà présent dans l'annuaire (compte a.martin) ».
- 2e passage : **aucune création, 10 IGNORÉ, 3 ERREUR**.

**Q13.**
- Le rapport (`Rapports\arrivees_2026-12-08_145507.csv`) commence par `EF BB BF`, utilise le séparateur `;` et n'a pas de ligne `#TYPE`. Il s'ouvre dans Excel avec une colonne par champ et des accents corrects : `"2";"2027001";"Hélène";"Lefèvre";"Comptabilité";"h.lefevre";"OK";…`.
- Commande : `$resultats | Export-Csv -Path $Rapport -Delimiter ';' -Encoding UTF8 -NoTypeInformation`.

Vérification dans l'annuaire :
```
Name                  SamAccountName EmployeeID Department   Title                    Enabled ChangeMdp
Hélène Lefèvre        h.lefevre      2027001    Comptabilite Comptable                   True      True
Jean-Baptiste N'Diaye j.ndiaye       2027002    BureauEtudes Ingénieur mécanique         True      True
Alice Martin          a.martin       2027003    BureauEtudes Dessinatrice projeteuse     True      True
Antoine Martin        a.martin2      2027004    Commerce     Commercial                  True      True
Yanis Le Gall         y.legall       2027005    Atelier      Technicien de production    True      True
Chloé Da Silva        c.dasilva      2027006    RH           Chargée de recrutement      True      True
Inès Rousseau         i.rousseau     2027008    Support      Technicienne support        True      True
Étienne Garnier       e.garnier      2027009    Informatique Administrateur systèmes     True      True
Zoé Lambert           z.lambert      2027011    Direction    Assistante de direction     True      True
```
- `ChangeMdp` = `pwdLastSet` à 0 : le mot de passe doit être changé à la première connexion.
- `Get-ADGroupMember GG_BureauEtudes` → `thomas.laurent` (boucle 3), **`j.ndiaye`, `a.martin`**.
- `Get-Help .\Arrivees.ps1 -Full` affiche la rubrique DESCRIPTION complétée et les deux paramètres, `-Fichier` (obligatoire, position 1) et `-Simulation`.

**Limite connue.** Si `New-ADUser` réussit mais que `Add-ADGroupMember` échoue, la ligne est en ERREUR. Au passage suivant, elle sera IGNORÉE (le matricule existe) sans que le groupe soit rattrapé : il faut alors corriger à la main, ou ajouter dans la branche IGNORÉ une vérification de l'appartenance au groupe.

**Q14. `Departs.ps1`**, avec `departs.csv` (`Login;DateDepart`) : deux comptes de test, `test.depart1` (Support, dans GG_Support et GG_NeoLink_Tous) et `test.depart2` (Commerce), plus un login inexistant.
- Simulation : `désactivation, retrait de 2 groupe(s) (GG_Support, GG_NeoLink_Tous), description « Départ le 31/12/2026 (service Support) », déplacement vers OU=Departs` ; `inconnu.x : compte introuvable` (ERREUR, sans arrêter le traitement).
- Réel : `désactivé, retiré de 2 groupe(s) (…), déplacé vers OU=Departs`. Les groupes retirés sont notés dans le journal pour pouvoir les rendre.
- Relance : `départ déjà traité` (IGNORÉ).
- Vérification : les deux comptes sont dans `OU=Departs`, `Enabled False`, description « Départ le 31/12/2026 (service Support) », 0 groupe.

## Partie 4 – Le même algorithme en Bash

**Q15.**
| | Prévu | Obtenu | Explication |
|---|---|---|---|
| A | erreur puis « x vaut 5 » | `x: command not found` puis `x vaut 5` | Avec des espaces, Bash lance la **commande** `x` avec les arguments `=` et `5`. Une affectation s'écrit sans espace. |
| B | 5+3 puis 8 | `5+3` puis `8` | `echo` affiche du texte ; le calcul se fait seulement dans `$(( ))`. |
| C | 1 fichier | **3 fichiers** : `rapport`, `du`, `jour.txt` | Variable **sans guillemets** : découpage aux espaces. Écrire `touch "$fichier"`. |
| D | petit | `grand`, et un fichier **`10`** | Dans `[ ]`, `>` est une **redirection** : le fichier « 10 » est créé, et le test devient `[ 5 ]` (chaîne non vide = vrai). Écrire `-gt`. |
| E | oui / oui | `non` / `oui` | Dans `[[ ]]`, `<` compare des **chaînes** dans l'ordre alphabétique : « 5 » vient après « 10 ». `-lt` compare des nombres. |
| F | 2 / 2 | `code : 2` puis `code : 0` | `$?` est le code de la **dernière** commande : le second vaut celui du premier `echo`. Il faut le ranger dans une variable tout de suite (`code=$?`). |
| G | Bonjour ! deux fois, fin | `Bonjour  !` puis `prenom: unbound variable`, **pas de « fin »** | Une variable non définie vaut la chaîne vide. Après `set -u`, l'utiliser est une erreur qui **arrête le script** : c'est ce qui protège des fautes de frappe dans les noms de variables. |

**Q16.** `/opt/scripts/controle-sup.sh` :
- tableau des 4 conteneurs, puis `docker inspect -f '{{.State.Status}}'` pour chacun ;
- `df --output=pcent /` pour le disque, `curl -w '%{http_code}'` pour la page ;
- une fonction `resultat` qui compte les alertes et écrit avec `tee -a` ;
- `exit 1` s'il y a au moins une alerte.
```
2026-12-08 14:56:43 OK     conteneur zabbix-postgres-server-1  running
2026-12-08 14:56:43 OK     conteneur zabbix-zabbix-server-1    running
2026-12-08 14:56:43 OK     conteneur zabbix-zabbix-web-1       running
2026-12-08 14:56:43 OK     conteneur intranet                  running
2026-12-08 14:56:43 OK     disque /                            86 % libre (minimum 15 %)
2026-12-08 14:56:43 OK     page intranet                       HTTP 200
0 alerte(s)                                   code : 0
--- après sudo docker stop intranet
2026-12-08 14:56:44 ALERTE conteneur intranet                  exited
2026-12-08 14:56:44 ALERTE page intranet                       HTTP 000
2 alerte(s)                                   code : 1
```
Comme attendu : 6 OK et code 0, puis 2 ALERTE (le conteneur et la page) et code 1. L'intranet a été redémarré ensuite.

**Q17.**
- `shellcheck controle-sup.sh sauve-zabbix.sh` **n'affiche rien** : variables entre guillemets, `local`, `read -r`, tests entre crochets.
- Sur les extraits de la Q15 (`shellcheck -s bash`), ShellCheck repère chacun des pièges :

| Code | Extrait | Ce qu'il signale |
|---|---|---|
| SC2283 | A | espaces autour du `=` : utiliser `x=5` (ou `[ ]` pour comparer) |
| SC2086 | C | variable sans guillemets : découpage aux espaces et jokers |
| SC2071 | D, E | `>` / `<` comparent des chaînes : utiliser `-gt` / `-lt` |
| SC2320 | F | ce `$?` est celui de `echo`, pas de la commande précédente |
| SC2154 | G | `prenom` est utilisé sans avoir été défini |
| SC2148 | (tous, sans `-s bash`) | pas de ligne `#!` : ShellCheck ne sait pas quel shell est visé |

**Q18.** Commandes sur `/var/log/neolink-controle.log` (résultats au moment des tests) :
```bash
grep -c ALERTE /var/log/neolink-controle.log                                         # a) 2
grep ALERTE /var/log/neolink-controle.log | tail -n 3                                # b) les 3 dernières
grep ALERTE /var/log/neolink-controle.log | awk '{print $4, $5}' | sort | uniq -c | sort -rn   # c) 1 conteneur intranet, 1 page intranet
grep -c "^$(date +%F)" /var/log/neolink-controle.log                                 # d) 12 lignes aujourd'hui
```
L'élément contrôlé tient en deux mots (« conteneur intranet », « disque / », « page intranet ») : ce sont les champs 4 et 5, après la date, l'heure et le statut.

## Partie 5 – Sauvegarder et planifier

**Q19.** `/opt/scripts/sauve-zabbix.sh` : `umask 077`, dossier en 700, fichier `zabbix_AAAA-MM-JJ_HHMMSS.sql.gz`, `if docker compose … pg_dump | gzip > "$FICHIER"; then … else …`, `du -h`, et la purge par `find … -mtime +7 -print -delete` notée PURGE.

| Situation | Journal | Dossier | Code |
|---|---|---|---|
| Base démarrée | `OK /var/backups/zabbix/zabbix_2026-12-08_145646.sql.gz (5.7M)` | 1 fichier de 5,9 Mo, `-rw------- root`, dossier `700 root` | 0 |
| Base arrêtée | `ERREUR échec de la sauvegarde, fichier incomplet supprimé : …145648.sql.gz` | aucun nouveau fichier | **1** |
| Base arrêtée, **sans `set -o pipefail`** | **`OK …145648.sql.gz (4.0K)`** | un fichier de **20 octets** (gzip d'un flux vide) | **0** |

- Le contenu est vérifié : `zcat … | head` montre `-- PostgreSQL database dump`, `-- Dumped from database version 16.16`, `SET statement_timeout = 0;`. Il y a 203 `CREATE TABLE` dans le dump.
- **Sans pipefail**, le code d'un tube est celui de sa **dernière** commande. Ici, c'est `gzip`, qui réussit en compressant un flux vide, même quand `pg_dump` échoue (« service "postgres-server" is not running »).
- Résultat : un **faux OK**, une sauvegarde vide gardée, et la purge continue de supprimer les vraies anciennes sauvegardes. C'est le pire cas : on croit être protégé.
- Ce fichier de 20 octets a été supprimé après le test. La ligne `set -o pipefail` n'a jamais été retirée du vrai script (essai sur une copie temporaire), puis la base a été redémarrée.

**Q20.** Après `touch -d '10 days ago' /var/backups/zabbix/zabbix_ancienne.sql.gz` et relance du script :
- le journal contient `2026-12-08 14:56:55 PURGE /var/backups/zabbix/zabbix_ancienne.sql.gz` ;
- le fichier a disparu ; il reste les deux vraies sauvegardes.

**Q21.** Les cinq champs : minute, heure, jour du mois, mois, jour de la semaine.
- `0 8 * * 1-5` : à **8 h 00 du lundi au vendredi**.
- `15 */2 * * *` : à la **15e minute, toutes les 2 heures** (0 h 15, 2 h 15, …, 22 h 15).
- `0 3 1 * *` : à **3 h 00 le 1er de chaque mois**.
- `30 23 * * 0` : à **23 h 30 chaque dimanche**.

Crontab de root (`sudo crontab -l`) :
```
*/5 * * * * /opt/scripts/controle-sup.sh > /dev/null 2>&1
30 2 * * * /opt/scripts/sauve-zabbix.sh
```
Vérifié : à 15:00:01, `CRON[3934]: (root) CMD (/opt/scripts/controle-sup.sh > /dev/null 2>&1)` et 6 nouvelles lignes OK dans le journal du contrôle.

**Avant de partir.**
- `docker ps` montre les quatre conteneurs démarrés : intranet, zabbix-web, zabbix-server, postgres-server.
- Les scripts sont copiés dans `scripts/70-b07/`.

**Recommandation.**
- `/opt/scripts` appartient à `supadmin` (comme le demande le sujet, pour éditer depuis VS Code), mais ses scripts tournent en **root** par cron.
- Quiconque obtient la session `supadmin` peut modifier un script et devenir root au passage suivant, sans connaître le mot de passe sudo.
- En production : `sudo chown -R root:root /opt/scripts` et `chmod 755`, puis édition avec sudo.

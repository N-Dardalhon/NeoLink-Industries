# Maquette NeoLink Industries – Compte-rendu des workshops

## Architecture actuelle (07/12/2026)

| VM | OS | Adresse | Rôle |
|---|---|---|---|
| FW02 (**fw01**) | pfSense CE 2.9.2 | WAN 192.168.122.x · LAN 192.168.174.254 · VISITEURS 192.168.99.1 · DMZ 172.16.0.254 | Pare-feu unique, DHCP VISITEURS, résolveur DNS, SNMP v2c |
| SRVDC1 | Windows Server 2022 | 192.168.174.11 | Contrôleur de neolink.intra, DNS, fichiers (DFS, FSRM), source de temps, agent Zabbix |
| SRV-SUP | Ubuntu 24.04 + Docker | 192.168.174.25 | Zabbix 7.0 (PostgreSQL, serveur, web :8080), intranet (:80), SNMP v3 |
| PC01 | Windows 11 Entreprise LTSC 2024 | 192.168.174.20 (+ 2e carte VISITEURS débranchée) | Poste client du domaine |
| WEB01 | Alpine Linux + nginx | 172.16.0.10 (DMZ) | Site HTTPS publié par redirection WAN:443 |

Schémas à jour : `schemas/NeoLink-schemas.pdf` (5 planches : réseau, règles du pare-feu, annuaire, fichiers et droits, supervision).
SRVDC2 (second contrôleur du workshop AD DS, §12) n'est plus dans la maquette faute de mémoire sur l'hôte : le domaine n'a qu'un contrôleur.

---

# Workshop AD DS (boucles 1 à 3)

## Environnement du lab

| VM | OS | IP | Rôle |
|---|---|---|---|
| SRVDC1 | Windows Server 2022 Standard (Expérience de bureau) | 192.168.174.11 | 1er DC, DNS, catalogue global, FSRM, serveur de fichiers |
| SRVDC2 | Windows Server 2022 Standard | 192.168.174.10 | DC supplémentaire, DNS, catalogue global |
| PC01 | Windows 11 Entreprise LTSC 2024 | 192.168.174.20 | Poste client membre du domaine |

- Réseau virtuel `neolink-lab` (KVM/libvirt) en NAT : 192.168.174.0/24, passerelle 192.168.174.2
- Domaine : **neolink.intra** – NetBIOS : **NEOLINK** – forêt et domaine au niveau fonctionnel **Windows Server 2016**
- Scripts : `scripts/` (tous les éléments ont été créés en PowerShell, l'équivalent graphique est indiqué)

> Les sorties réelles des commandes sont dans `resultats/`.

---

## 1. Rappel – Administration d'un poste Windows

**Partages existants après installation de l'OS ?**
Les partages administratifs cachés (le `$` les masque dans le voisinage réseau) :
- `C$` (et un par volume) : racine du disque, pour l'administration à distance
- `ADMIN$` : dossier `C:\Windows`, utilisé pour le déploiement/la gestion à distance
- `IPC$` : canal de communication inter-processus (canaux nommés, RPC), pas un dossier
Commande : `net share` ou `Get-SmbShare`.

**Accéder au disque dur du voisin ?**
Oui via `\\IP\C$`, **uniquement** avec un compte administrateur de sa machine (et SMB autorisé par le pare-feu, profil privé). Un utilisateur standard est refusé. Sur un poste en workgroup, l'UAC à distance (`LocalAccountTokenFilterPolicy`) bloque même un compte admin local autre que le compte Administrateur intégré.

---

## 2. Installation AD DS et promotion

**Rôle à installer pour créer une forêt ?** *Services AD DS* (Active Directory Domain Services).
**Sous Linux ? Windows 10 ?** Non. AD DS n'existe que sur Windows Server. Windows 10/11 peut seulement avoir les outils d'admin (RSAT). Sous Linux, **Samba 4** peut émuler un contrôleur de domaine compatible AD, mais ce n'est pas AD DS.

**Autre service nécessaire ?** **DNS**. Les clients et les DC trouvent les contrôleurs grâce aux enregistrements **SRV** (`_ldap._tcp.dc._msdcs.neolink.intra`, `_kerberos._tcp…`). Sans DNS, pas de jonction, pas d'authentification. Le DNS est installé avec le DC et la zone est intégrée à AD.

**Commande PowerShell pour installer le rôle ?**
```powershell
Install-WindowsFeature AD-Domain-Services -IncludeManagementTools
```
Puis promotion : `Install-ADDSForest -DomainName neolink.intra -DomainNetbiosName NEOLINK -InstallDns` (voir `scripts/01-promotion-dc.ps1`).

**Choix du nom de domaine, caractères interdits ?**
- Nom DNS en plusieurs parties (`neolink.intra`, `ad.neolink.fr`), jamais un nom à une seule étiquette.
- Bonne pratique Microsoft : un sous-domaine d'un domaine public qu'on possède (`ad.neolink.fr`). À éviter : `.local` (conflit mDNS/Bonjour) et un domaine public qu'on ne possède pas.
- Caractères autorisés : lettres, chiffres, tiret. Interdits : `, ~ : ! @ # $ % ^ & ' . ( ) { } _ espace` (dans une étiquette), et le nom ne peut pas commencer par un chiffre seul ou un tiret.
- NetBIOS : 15 caractères max, sans `\ / : * ? " < > |`.
- Le nom ne se change pas ensuite (en pratique), d'où l'importance de bien le choisir.

**Pourquoi au moins deux DC par domaine en production ?**
Haute disponibilité et tolérance de panne : si l'unique DC tombe (panne, mise à jour, corruption), plus d'authentification, plus de GPO, plus de DNS AD. Avec deux DC répliqués, le service continue et on peut restaurer un DC depuis l'autre. Cela permet aussi la répartition de charge.

**Le DC a-t-il encore une base de comptes locale ?**
Non. `lusrmgr.msc` affiche que l'outil n'est pas disponible sur un DC. La base SAM locale est remplacée par la base AD (`ntds.dit`). Seul le compte de restauration DSRM subsiste (utilisable en mode restauration des services d'annuaire).

**Partages administratifs créés sur le DC ?**
En plus de `C$`, `ADMIN$`, `IPC$` :
- `SYSVOL` → `C:\Windows\SYSVOL\sysvol` : GPO (fichiers) et scripts, répliqué entre DC (DFSR)
- `NETLOGON` → `SYSVOL\neolink.intra\scripts` : scripts d'ouverture de session

**Niveaux fonctionnels « 2016 » ?**
Ils définissent les fonctionnalités AD disponibles et la version minimale des DC autorisés. Niveau 2016 = tous les DC doivent être en 2016 ou plus. 2016 est le niveau maximal même sur Server 2022 (pas de niveau 2019/2022 ; le niveau 2025 arrive avec Server 2025). Il y a un niveau pour la **forêt** et un pour chaque **domaine**.

**Connaître le niveau fonctionnel ?**
```powershell
(Get-ADDomain).DomainMode
(Get-ADForest).ForestMode
```
Ou en graphique : *Domaines et approbations AD* → propriétés du domaine, ou *Utilisateurs et ordinateurs AD* → clic droit domaine → Augmenter le niveau fonctionnel.

**Base de données AD DS ?** `NTDS.DIT` dans `C:\Windows\NTDS\` (avec les journaux `edb*.log`).

**Contenu de SYSVOL ?** Les **modèles de stratégies de groupe** (dossier `Policies`, un dossier `{GUID}` par GPO avec `GPT.INI`, `Machine\`, `User\`), les **scripts** (`scripts` = partage NETLOGON) et éventuellement le magasin central des ADMX (`PolicyDefinitions`). Répliqué par DFSR entre tous les DC.

**Où sont les rôles FSMO ?**
```powershell
netdom query fsmo
```
5 rôles, tous sur SRVDC1 (premier DC) :
- Forêt : **Maître de schéma**, **Maître d'attribution des noms de domaine**
- Domaine : **Maître RID**, **Émulateur PDC**, **Maître d'infrastructure**
Graphique : Utilisateurs et ordinateurs AD → clic droit domaine → Maîtres d'opérations (RID/PDC/Infra) ; Domaines et approbations (attribution de noms) ; console Schéma AD (`regsvr32 schmmgmt.dll`).

---

## 3. DNS

**Zones installées ?**
- `neolink.intra` : enregistrements A des DC et machines, plus les sous-domaines `_tcp`, `_udp`, `_sites`, `DomainDnsZones`
- `_msdcs.neolink.intra` (zone de forêt) : enregistrements **SRV** de localisation des DC (`_ldap`, `_kerberos`, `_gc`) et CNAME `GUID._msdcs` utilisés pour la réplication
Zones **intégrées à Active Directory** (stockées dans l'annuaire, répliquées avec AD, mises à jour dynamiques sécurisées). Elles permettent aux clients de trouver un DC, un catalogue global ou un KDC Kerberos.

**Le serveur peut-il résoudre les noms Internet ?**
Oui : quand une zone n'est pas locale, le serveur DNS interroge les **serveurs racine** (indications de racine) en résolution récursive. On peut aussi (et c'est plus propre) configurer des **redirecteurs** vers le DNS du FAI/de la passerelle. Ici un redirecteur vers 192.168.174.2 a été ajouté.

---

## 4. Objets AD

**Groupe vs Unité d'organisation ?**
- **OU** : conteneur pour **organiser** les objets (utilisateurs, ordinateurs, groupes), **lier des GPO** et **déléguer** l'administration. Un objet est dans une seule OU. Une OU ne peut pas recevoir de droits sur un fichier.
- **Groupe** : ensemble de comptes servant à **attribuer des droits/permissions** (NTFS, partages) ou à la messagerie (distribution). Un compte peut être membre de plusieurs groupes. On ne lie pas de GPO à un groupe (on peut en revanche filtrer une GPO par groupe).

**Solution de secours si on supprime un objet ?**
- La **Corbeille Active Directory** (activable depuis le niveau 2008 R2, dans ADAC ou `Enable-ADOptionalFeature 'Recycle Bin Feature'`) : l'objet est restauré avec tous ses attributs et appartenances aux groupes (`Get-ADObject -IncludeDeletedObjects | Restore-ADObject`, ou ADAC → Deleted Objects → Restaurer). **Activation irréversible.** Activée dans ce lab.
- Sans corbeille : restauration faisant autorité depuis une sauvegarde de l'état système (mode DSRM + `ntdsutil`), ou réanimation d'objet tombstone (attributs perdus).
- Protection préventive : case « Protéger l'objet des suppressions accidentelles ».

**ADAC – historique PowerShell : que voit-on ?**
Chaque action faite dans l'interface génère la commande PowerShell équivalente (`New-ADOrganizationalUnit`, `New-ADGroup`, `New-ADUser`, `Add-ADGroupMember`…). ADAC est construit sur le module ActiveDirectory : on peut copier ces commandes pour scripter et automatiser.

**Anna et Michel sont-ils administrateurs ? Peuvent-ils ouvrir une session sur le serveur ? Groupes ?**
Non, ce sont des utilisateurs standards. Ils **ne peuvent pas ouvrir de session sur un DC** (le droit « Permettre l'ouverture d'une session locale » est réservé aux Administrateurs, Opérateurs de compte/serveur/sauvegarde/impression). En plus de GG_Administratif, ils sont membres de **Utilisateurs du domaine** (groupe principal), et donc implicitement de « Utilisateurs authentifiés » et « Tout le monde ».

**Types de groupes ?**
- **Type** : *Sécurité* (permissions + messagerie) ou *Distribution* (listes de diffusion uniquement, pas de permissions).
- **Étendue** : *Domaine local* (pour attribuer des permissions sur les ressources du domaine), *Globale* (regrouper les utilisateurs d'un même domaine par fonction/service), *Universelle* (regrouper des groupes de plusieurs domaines de la forêt, stockée dans le catalogue global).
On a créé des groupes globaux (GG_) pour les services et des domaines locaux (GDL_) pour les ressources → AGDLP.

---

## 5. Intégration du poste client

**« Impossible de contacter le contrôleur de domaine » ?**
Presque toujours le **DNS** : le poste utilise un DNS (box, passerelle 192.168.174.2) qui ne connaît pas la zone `neolink.intra`, donc il ne trouve pas les enregistrements SRV du DC. Solution : configurer le **DNS du poste = IP du DC** (192.168.174.11). Autres causes : pas de connectivité réseau, pare-feu, heure trop décalée (Kerberos tolère 5 min), nom de domaine mal saisi.
Diagnostic : `nslookup neolink.intra`, `nltest /dsgetdc:neolink.intra`, `Resolve-DnsName -Type SRV _ldap._tcp.dc._msdcs.neolink.intra`.

**Droit pour intégrer un PC ?**
Par défaut **tout utilisateur authentifié du domaine** peut joindre jusqu'à **10 machines** (attribut `ms-DS-MachineAccountQuota` = 10, droit « Ajouter des stations de travail au domaine »). Les **Admins du domaine** n'ont pas de limite. On peut aussi déléguer ce droit sur une OU à un groupe de techniciens (bonne pratique : mettre le quota à 0). Il faut aussi être **administrateur local** du PC pour changer son appartenance.

**Où apparaît le poste ?** Dans le conteneur par défaut **CN=Computers** (ce n'est pas une OU : on ne peut pas y lier de GPO). On le déplace ensuite dans une OU (ici OU=IT). `redircmp` permet de changer le conteneur par défaut.

**Pré-créer le compte ordinateur suffit-il ?**
Non. Le compte précréé réserve le nom et l'emplacement (OU), mais il faut quand même **faire la jonction depuis le poste** (avec un compte autorisé à joindre ce compte précréé), qui établit le mot de passe du compte machine et le canal sécurisé.

**Éditions de Windows qui ne peuvent pas joindre un domaine ?** Les éditions **Famille (Home)** (et les anciennes Starter/Home Premium, Windows 10 S en mode S). Il faut Pro, Entreprise ou Éducation.

**Un Linux peut-il être membre d'un domaine AD ?**
Oui, via **realmd + SSSD** (`realm join neolink.intra`), ou **Samba/winbind**. Le Linux s'authentifie en Kerberos/LDAP auprès des DC. (Les GPO Windows ne s'appliquent pas nativement.)

**Groupes locaux après jonction :**
- Administrateurs : Administrateur local, compte local créé à l'installation, **NEOLINK\Admins du domaine**
- Utilisateurs : **NEOLINK\Utilisateurs du domaine**, Utilisateurs authentifiés, INTERACTIF

**Droits d'Anna et Michel sur le PC ? Peuvent-ils le renommer ?**
Ce sont des **utilisateurs standards** (via Utilisateurs du domaine ⊂ Utilisateurs locaux) : ils peuvent ouvrir une session et utiliser le poste, mais **ne peuvent pas** installer de logiciel système, modifier la configuration ni **renommer** le poste (l'UAC demande des identifiants administrateur).

**Rendre Anna administratrice de son PC ?**
- Manuellement sur le poste : `compmgmt.msc` → Groupes → Administrateurs → ajouter `NEOLINK\anna` (ou `Add-LocalGroupMember -Group Administrateurs -Member NEOLINK\anna`). Fait dans ce lab.
- À grande échelle : GPO *Groupes restreints* ou *Préférences → Utilisateurs et groupes locaux*, ou mieux **LAPS** pour les comptes admin locaux.
Elle n'est **pas** administratrice du domaine.

---

## 6. Délégation de contrôle

**Graphique** : Utilisateurs et ordinateurs AD → clic droit sur l'OU *Administratif* → **Délégation de contrôle** → ajouter **GG-Support-Administratif** → cocher :
- Créer, supprimer et gérer les comptes d'utilisateurs
- Réinitialiser les mots de passe utilisateur et forcer le changement à la prochaine ouverture de session
- Modifier l'appartenance d'un groupe

**PowerShell** :
```powershell
New-ADGroup GG-Support-Administratif -GroupScope Global -Path "OU=Administratif,DC=neolink,DC=intra"
Add-ADGroupMember GG-Support-Administratif -Members anna
$ou = "OU=Administratif,DC=neolink,DC=intra"; $g = "NEOLINK\GG-Support-Administratif"
dsacls $ou /I:T /G "${g}:CCDC;user"
dsacls $ou /I:S /G "${g}:CA;Reset Password;user"
dsacls $ou /I:S /G "${g}:RPWP;member;group"
```
(On donne les droits à un groupe, pas à Anna : si elle change de poste, on change juste l'appartenance au groupe.)

**Anna peut-elle gérer l'OU Administratif ?**
Oui, après installation de **RSAT : outils AD DS** sur PC01 : elle peut réinitialiser les mots de passe et créer des utilisateurs dans l'OU Administratif et les ajouter à GG_Administratif. Elle **ne peut rien faire en dehors** de cette OU (ex. OU IT : accès refusé) → principe du moindre privilège.

**Trouver le DistinguishedName d'un objet ?**
- `Get-ADUser anna | Select DistinguishedName` → `CN=Anna,OU=Administratif,DC=neolink,DC=intra`
- Graphique : Affichage → **Fonctionnalités avancées**, puis propriétés de l'objet → onglet **Éditeur d'attributs** → `distinguishedName`
- `dsquery user -name Anna`

---

## 7. Stratégies de groupe

**Qu'est-ce qu'une GPO, pourquoi l'utiliser ?**
Un ensemble de paramètres de configuration (sécurité, registre, logiciels, scripts, raccourcis…) appliqués **automatiquement et de façon centralisée** aux ordinateurs et utilisateurs d'un site, d'un domaine ou d'une OU. Intérêt : homogénéité du parc (fin des postes « tous différents »), sécurité renforcée, gain de temps, traçabilité. Stockage : objet GPC dans l'annuaire (`ntds.dit`) + fichiers GPT dans SYSVOL.

**Types de paramètres, à qui, quand ?**
- **Configuration ordinateur** : s'applique à la **machine** quel que soit l'utilisateur, au **démarrage** puis toutes les 90 min (± 30 min ; 5 min sur les DC). Ex. : Windows Update, Defender, pare-feu, blocage USB, stratégie de mot de passe, droits utilisateur, scripts de démarrage.
- **Configuration utilisateur** : s'applique à l'**utilisateur** quel que soit le poste, à l'**ouverture de session** puis toutes les 90 min. Ex. : fond d'écran, raccourcis bureau, lecteurs réseau, blocage CMD/panneau de configuration, redirection de dossiers.
- Chacune a deux parties : **Stratégies** (imposées, grisées pour l'utilisateur, retirées si la GPO ne s'applique plus) et **Préférences** (configurées mais modifiables, avec ciblage fin au niveau de l'élément).

**Stratégie de mot de passe par défaut (Default Domain Policy) :**
| Paramètre | Valeur |
|---|---|
| Conserver l'historique | 24 mots de passe |
| Durée de vie maximale | 42 jours |
| Durée de vie minimale | 1 jour |
| Longueur minimale | 7 caractères |
| Complexité | Activée |
| Chiffrement réversible | Désactivé |
| Seuil de verrouillage | 0 (jamais de verrouillage) |

**Est-ce suffisant (ANSSI) ?**
Non :
- 7 caractères c'est trop court : l'ANSSI recommande au moins **12 caractères** (avec complexité) pour un mot de passe standard, **15 et plus** pour les comptes à privilèges, voire des phrases de passe.
- **Pas de verrouillage** : attaques par force brute en ligne possibles → mettre un seuil (ex. 5-10 tentatives).
- L'expiration tous les 42 jours pousse à des mots de passe prévisibles (`Neolink01!`, `Neolink02!`…) : l'ANSSI recommande plutôt des mots de passe robustes, un renouvellement en cas de compromission, et le **MFA**, en particulier pour les comptes d'administration.

**Stratégie de mot de passe par groupe ou par OU ?**
- **Par groupe : oui**, avec les **stratégies de mot de passe affinées (PSO – Fine-Grained Password Policy)**, créées dans ADAC → System → Password Settings Container (ou `New-ADFineGrainedPasswordPolicy`). Elles s'appliquent à des **utilisateurs** ou **groupes de sécurité globaux**. Lab : PSO-Support (verrouillage après 5 essais, historique 24) sur GG-Support-Administratif, créée avec 12 caractères minimum puis abaissée à 8 pour garder le mot de passe de lab `<mot de passe masqué>`.
- **Par OU : non**. Une stratégie de mot de passe liée à une OU n'a aucun effet sur les comptes du domaine (seule celle liée au domaine compte). Contournement : un groupe « fantôme » contenant les utilisateurs de l'OU.

**Créer la GPO du raccourci bureau ?**
GPMC → clic droit OU IT → *Créer un objet GPO et le lier ici* (`GPO_IT_Raccourci_CESI`) → Modifier → **Configuration utilisateur → Préférences → Paramètres Windows → Raccourcis** → Nouveau → Raccourci : Action *Mettre à jour*, Nom *CESI*, Type de cible *Objet URL*, Emplacement *Bureau*, URL `https://www.cesi.fr`. Les utilisateurs de l'OU IT voient le raccourci à la prochaine ouverture de session.

**Autres GPO du lab (liées à l'OU IT) :**
- Bloquer CMD : Config. utilisateur → Modèles d'administration → Système → *Désactiver l'accès à l'invite de commandes* = Activé
- Bloquer USB : Config. ordinateur → Modèles d'administration → Système → Accès au stockage amovible → *Toutes les classes de stockage amovible : refuser tous les accès* = Activé
- Windows Update : Config. ordinateur → Modèles d'administration → Composants Windows → Windows Update → *Configuration du service Mises à jour automatiques* = 4 (téléchargement + installation planifiée)

**Créer la GPO Windows Defender ?**
Config. ordinateur → Stratégies → Modèles d'administration → Composants Windows → **Antivirus Microsoft Defender** : protection en temps réel activée (*Désactiver la protection en temps réel* = Désactivé), MAPS (protection cloud) = avancé, analyse des lecteurs amovibles, détection des applications potentiellement indésirables = Bloquer. Liée à l'OU IT.

**Outils de diagnostic si une GPO ne s'applique pas ?**
- `gpresult /r` (résumé), `gpresult /h rapport.html` (détaillé), `gpresult /scope computer /r`
- `rsop.msc` (jeu de stratégies résultant)
- GPMC : **Résultats de stratégie de groupe** (ce qui s'est appliqué) et **Modélisation** (simulation)
- Observateur d'événements → Applications et services → Microsoft → Windows → GroupPolicy → Opérationnel
- Vérifier : objet dans la bonne OU ? (utilisateur ≠ ordinateur), lien activé, filtrage de sécurité, héritage bloqué, réplication SYSVOL, DNS du client, `nltest /sc_verify`.

**Forcer l'application sur un poste ?**
`gpupdate /force` sur le poste (une déconnexion/redémarrage peut être demandé pour certains paramètres), ou à distance : `Invoke-GPUpdate -Computer PC01 -Force`, ou GPMC → clic droit OU → *Mise à jour de la stratégie de groupe*.

**GPO contradictoire avec une stratégie locale : qui gagne ?**
Ordre d'application **LSDOU** : **L**ocale → **S**ite → **D**omaine → **O**U (de l'OU parente vers l'OU enfant). La **dernière appliquée gagne**, donc la **GPO de domaine/OU écrase la stratégie locale**, et une GPO liée à l'OU la plus proche écrase celle du domaine. Exceptions : *Appliqué* (Enforced) sur un lien, qui ne peut pas être écrasé, et *Bloquer l'héritage* sur une OU.

---

## 8. Partages et droits NTFS

**Permissions de partage SMB vs NTFS ? Qui est prioritaire ?**
- **Partage** : s'appliquent uniquement aux accès **par le réseau** (`\\SRVDC1\DATA-IT`). 3 niveaux : Lecture, Modifier, Contrôle total.
- **NTFS** : s'appliquent **toujours** (local et réseau), granulaires (lecture, écriture, modification, exécution, contrôle total, héritage par dossier/fichier).
- Accès réseau : on calcule le droit effectif de chaque côté, et c'est **le plus restrictif des deux** qui s'applique. Aucun n'est « prioritaire ». Bonne pratique : partage « Tout le monde : Contrôle total » (ou Utilisateurs authentifiés : Modifier) et toute la sécurité en NTFS.

**Comment partager un dossier ?**
Clic droit → Propriétés → onglet **Partage** → *Partage avancé* → Partager ce dossier → Autorisations ; onglet **Sécurité** pour le NTFS. Ou Gestionnaire de serveur → Services de fichiers → Partages → Nouveau partage. PowerShell :
```powershell
New-SmbShare -Name DATA-IT -Path C:\Partages\DATA-IT -FullAccess "Tout le monde"
icacls C:\Partages\DATA-IT /grant "NEOLINK\GDL_DATA-IT_RW:(OI)(CI)M"
```

**Après suppression de Michel ?**
Dans les autorisations du partage et du NTFS, Michel est remplacé par un **SID inconnu** (`S-1-5-21-…-1104`, icône « compte inconnu »). Windows enregistre les droits par **SID**, pas par nom : le compte n'existe plus, le SID ne se résout plus (**SID orphelin**). Il faut faire le ménage manuellement, d'où l'intérêt de ne jamais donner de droits directement aux utilisateurs.

**Un nouveau Michel a-t-il accès ?**
**Non**. Le nouveau compte a un **nouveau SID**, différent de l'ancien, même avec le même nom et le même identifiant. Les droits restés sur l'ancien SID ne le concernent pas. (Exception : restauration de l'ancien compte via la corbeille AD, qui conserve le SID.)

---

## 9. AGDLP

Principe : **A**ccount → membre d'un **G**lobal → membre d'un **D**omaine **L**ocal → qui porte les **P**ermissions NTFS.

| Groupe domaine local | Membres (globaux) | Permission NTFS |
|---|---|---|
| GDL_DATA-IT_RW | GG-IT | DATA-IT : Modification |
| GDL_DATA-IT_R | GG_Administratif | DATA-IT : Lecture et exécution |
| GDL_DATA-Admin_RW | GG_Administratif | DATA-Administratif : Modification |
| GDL_DATA-Admin_R | GG-IT | DATA-Administratif : Lecture et exécution |

- Partages `\\SRVDC1\DATA-IT` et `\\SRVDC1\DATA-Administratif` : « Tout le monde » Contrôle total côté partage, héritage NTFS désactivé (Administrateurs + SYSTÈME en contrôle total, + groupes GDL).
- Résultat : un utilisateur de l'OU Administratif lit DATA-IT mais ne peut pas y écrire ; un utilisateur IT lit DATA-Administratif sans pouvoir écrire, et chacun écrit dans son propre dossier.
- Avantages : un nouvel arrivant = 1 ajout dans un groupe global ; un changement de service = changer de groupe ; on ne touche jamais aux ACL des dossiers ; pas de SID orphelin.

---

## 10. FSRM

**Quota de 1 Go sur un dossier ? Que se passe-t-il en cas de dépassement ?**
Console *Gestionnaire de ressources du serveur de fichiers* → Gestion de quota → Quotas → Créer un quota → chemin, *Définir des propriétés personnalisées* → 1 Go, **Quota inconditionnel** (strict) → seuils de notification (mail, journal d'événements, rapport) à 85/95/100 %.
```powershell
New-FsrmQuota -Path C:\Partages\DATA-IT -Size 1GB
```
- Quota **inconditionnel (strict)** : au-delà de 1 Go l'écriture est **refusée** (« espace disque insuffisant »), et l'utilisateur voit seulement l'espace restant du quota comme taille du lecteur.
- Quota **conditionnel (souple)** : l'écriture continue, seules les notifications sont envoyées (surveillance).

**Bloquer les extensions de ransomwares ?**
Gestion du filtrage de fichiers → **Groupes de fichiers** → Créer « Ransomware » avec `*.locky, *.odin, *.vvv, *.cryptolocker` → **Filtres de fichiers** → Créer sur le dossier partagé, **filtrage actif** (bloque l'enregistrement ; le passif ne fait qu'alerter), groupe Ransomware, + notification (événement/mail, voire commande pour bloquer l'accès SMB de l'utilisateur fautif).
```powershell
New-FsrmFileGroup -Name Ransomware -IncludePattern '*.locky','*.odin','*.vvv','*.cryptolocker'
New-FsrmFileScreen -Path C:\Partages\DATA-IT -IncludeGroup Ransomware -Active
```
Limite : c'est une protection par extension seulement, elle doit compléter antivirus/EDR, sauvegardes hors ligne et moindre privilège.

---

## 11. Sites Active Directory

**Associer au site de Pau ses réseaux IP ?**
*Sites et services AD* → Sites → **Subnets** → Nouveau sous-réseau → `192.168.74.0/24` → site **Pau** ; idem `192.168.75.0/24`. (Ajouté aussi : 192.168.174.0/24 = réseau du lab → Pau ; 192.168.76.0/24 → Toulouse.) Un client dont l'IP est dans un sous-réseau de Pau utilisera en priorité les DC du site de Pau pour s'authentifier.
```powershell
New-ADReplicationSubnet -Name 192.168.74.0/24 -Site Pau
```

**Fréquence de réplication par défaut entre sites ? Modifiable ?**
**180 minutes** (3 h), coût 100, via le lien `DEFAULTIPSITELINK` (renommé Pau-Toulouse). Modifiable dans les propriétés du lien de site : *Répliquer toutes les* (minimum **15 minutes**, par multiples de 15) + **planification** (plages horaires autorisées, par exemple la nuit pour ne pas saturer la liaison lente). À l'intérieur d'un site, la réplication est quasi immédiate (notification ~15 s).
```powershell
Set-ADReplicationSiteLink Pau-Toulouse -ReplicationFrequencyInMinutes 60
```

---

## 12. Contrôleur de domaine secondaire (SRVDC2)

Installation : rôle AD DS → *Ajouter un contrôleur de domaine à un domaine existant* → neolink.intra → compte NEOLINK\Administrateur → DNS + Catalogue global, pas RODC → site Pau → mot de passe DSRM (voir `scripts/20-srvdc2-promotion.ps1`). DNS de SRVDC2 = 192.168.174.11 (SRVDC1) pour trouver le domaine.

**Vérifier que le contrôleur est installé ?**
- Il apparaît dans l'OU **Domain Controllers** et dans Sites et services (site Pau → Servers)
- `Get-ADDomainController -Filter *` / `nltest /dclist:neolink.intra`
- `dcdiag /s:SRVDC2` : tests réussis
- Partages SYSVOL et NETLOGON présents sur SRVDC2 (`net share`), service NTDS démarré
- Zone DNS neolink.intra présente sur SRVDC2

**Vérifier la réplication ?**
- `repadmin /replsummary` (aucune erreur, delta de la dernière réplication)
- `repadmin /showrepl` (partenaires et état par partition)
- `repadmin /syncall /AdeP` (forcer)
- Test pratique : créer un utilisateur sur SRVDC1 et vérifier qu'il apparaît sur SRVDC2 (`Get-ADUser -Server SRVDC2`)
- Sites et services → NTDS Settings → *Répliquer maintenant*

**Que synchronise un DC secondaire ?**
- Les **partitions de l'annuaire** : domaine (utilisateurs, groupes, ordinateurs, OU, GPC), configuration (sites, services), schéma, et partitions d'application DNS (**DomainDnsZones / ForestDnsZones** = zones DNS intégrées AD)
- Le **catalogue global** (copie partielle des objets de la forêt) puisqu'il est GC
- Le dossier **SYSVOL** (GPO et scripts) via **DFSR**
Ne sont **pas** répliqués : les rôles FSMO (ils restent sur SRVDC1, on peut les transférer avec `Move-ADDirectoryServerOperationMasterRole`) et le mot de passe DSRM (propre à chaque DC).

---

# Boucle 3 – Organisation des données (« Le dossier est partagé… »)

> Script : `scripts/30-boucle3-donnees.ps1` (SRVDC1) – Tests : `resultats/31-pc01-tests-boucle3.txt`

## Organisation retenue

**Annuaire** : OU `NEOLINK` → `Utilisateurs` (une OU par service) et `Groupes`.
8 groupes globaux `GG_<Service>` + `GG_NeoLink_Tous` (contient les 8). Un utilisateur de test par service (2 en Comptabilité).

**Chemin unique pour les utilisateurs (DFS)** : `\\neolink.intra\Partages` (espace de noms de domaine, mode Windows Server 2008)

| Dossier DFS | Cible réelle | Contenu |
|---|---|---|
| `\Services` | `\\SRVDC1\Services` | un dossier par service (`Direction`, `RH`, `Comptabilite`, `Commerce`, `BureauEtudes\Projets`, `Support`, `Atelier`, `Informatique`) |
| `\Commun` | `\\SRVDC1\Commun` | `Echanges` (tout le monde) et `Diffusion-Direction` (Direction publie, tout le monde lit) |
| `\Personnels` | `\\SRVDC1\Personnels$` (caché) | un dossier par utilisateur, monté en **H:** (attribut `homeDirectory`) |

L'utilisateur ne connaît jamais le nom du serveur : si on déplace les données, on change seulement la cible DFS.

**Lecteurs réseau** : GPO `GPO_NEOLINK_Lecteurs` liée à `OU=Utilisateurs,OU=NEOLINK` (Configuration utilisateur → Préférences → Mappages de lecteurs) : **S:** = Services, **P:** = Commun. **H:** vient du profil AD.

## Droits (AGDLP)

| Groupe domaine local | Membres | Droit NTFS |
|---|---|---|
| `GDL_SVC_<Service>_RW` | `GG_<Service>` | Modifier le contenu du dossier du service |
| `GDL_SVC_<Service>_R` | `GG_Direction` | Lecture (la Direction lit tous les services) |
| `GDL_COMMUN_Echanges_RW` | `GG_NeoLink_Tous` | Modifier |
| `GDL_COMMUN_Diffusion_RW` | `GG_Direction` | Modifier |
| `GDL_COMMUN_Diffusion_R` | `GG_NeoLink_Tous` | Lecture |

Choix techniques :
- **Partages** : « Tout le monde : contrôle total », toute la sécurité est en **NTFS** (le plus restrictif s'applique).
- **Héritage cassé** sur chaque dossier métier : il ne garde que Administrateurs, SYSTEM et ses deux groupes. Plus d'héritage « fourre-tout ».
- **Racines** (`Services`, `Commun`, `Personnels`) : les utilisateurs ont seulement « Lecture et exécution » **sur ce dossier uniquement** (ils peuvent l'ouvrir, pas y créer des dossiers).
- Groupe RW : **Lire + Écrire sur le dossier lui-même** et **Modifier sur son contenu** (`(OI)(CI)(IO)M`). Un utilisateur peut tout gérer à l'intérieur, mais **ne peut pas supprimer ou renommer le dossier du service**.
- **ABE (énumération basée sur l'accès)** sur les 3 partages et sur l'espace DFS : on **ne voit que les dossiers auxquels on a accès**.

## Quotas et filtrage (FSRM)
- **Quota automatique 2 Go** (modèle `NeoLink-Perso-2Go`) sur `C:\Partages\Personnels` : appliqué à chaque dossier personnel, y compris ceux créés plus tard.
- **Filtrage actif** du groupe `Ransomware` sur `Services` et `Commun`.

## Résultats des tests (PC01, chemin DFS)

| Utilisateur | Voit dans Services | Écrit dans son service | Lit RH | Écrit RH | Supprime le dossier du service |
|---|---|---|---|---|---|
| julie.petit (Compta) | Comptabilite seulement | ✅ | ❌ | ❌ | ❌ |
| claire.martin (Direction) | les 8 services | ✅ (Direction) | ✅ | ❌ | – |
| sophie.bernard (RH) | RH seulement | ✅ | ✅ | ✅ | – |

Julie lit `Diffusion-Direction` mais ne peut pas y écrire, écrit dans `Echanges`, voit uniquement son dossier personnel et ne peut pas lire celui de Marc.

## Réponses aux problèmes du prosit

| Problème | Solution mise en place |
|---|---|
| Documents envoyés par mail faute d'accès | Un emplacement unique par usage, accessible à toutes les personnes concernées |
| La Compta ne retrouve pas les documents de la Direction | `Commun\Diffusion-Direction` : la Direction publie, tout le monde lit |
| Le BE éparpille ses projets | Un seul dossier `BureauEtudes\Projets` |
| Doute sur l'accès aux documents RH | Seuls GG_RH (écriture) et GG_Direction (lecture) ; les autres ne voient même pas le dossier |
| Droits donnés directement aux utilisateurs | Uniquement des groupes (AGDLP), aucun compte nominatif dans les ACL |
| Héritages inadaptés | Héritage cassé et droits explicites sur chaque dossier métier |
| Il faut connaître le nom du serveur | DFS `\\neolink.intra\Partages` + lecteurs S:, P:, H: automatiques |

## Boucle 5 – Pare-feu et DMZ

- **fw01** (pfSense CE 2.9.2, VM FW02) est le **seul pare-feu** de la maquette :
  - WAN 192.168.122.x (Internet simulé) ;
  - LAN 192.168.174.254 ;
  - VISITEURS 192.168.99.1 ;
  - DMZ 172.16.0.254.
- **WEB01** (Alpine + nginx HTTPS) est en DMZ : 172.16.0.10.
- Politique : **tout est refusé par défaut**, on n'ouvre que le nécessaire.

| Source → Destination | Port | Décision |
|---|---|---|
| Internet → WEB01 | 443 | ✅ (redirection de port) |
| Internet → tout le reste | * | ❌ |
| DMZ → Internet | 80/443 | ✅ (mises à jour) |
| DMZ → DNS du pare-feu | 53 | ✅ |
| DMZ → LAN, VISITEURS | * | ❌ journalisé |
| DMZ → pare-feu | * | ❌ journalisé |
| LAN → Internet | 80/443 | ✅ (sauf sites interdits, E3) |
| LAN → DNS publics, ping, autres ports | * | ❌ journalisé (E2, E4) |
| VISITEURS → Internet | 80/443 | ✅ |
| VISITEURS → LAN, DMZ, pare-feu | * | ❌ journalisé (E5, E7) |

Pourquoi une DMZ : si le site web est piraté, l'attaquant reste coincé dans la DMZ et ne peut pas atteindre l'AD ni les partages.

## Boucle 5 – Workshop pfSense (cahier des charges E1-E8)
pfSense CE 2.9.2 (VM FW02) inséré dans la maquette sans la renumérotation : LAN 192.168.174.254, VISITEURS 192.168.99.1/24 avec DHCP.
16 règles ordonnées et décrites, 12/12 flux conformes, contournement DoH identifié.
Détail, preuves et réponses aux 14 questions : `resultats/55-workshop-pfsense.md`.

### DMZ ajoutée sur pfSense (01/12/2026)
OPT2 = DMZ 172.16.0.0/24, WEB01 publié en HTTPS par redirection WAN:443. La DMZ ne peut joindre ni le LAN, ni VISITEURS, ni le pare-feu. 7 tests sur 7 conformes (voir resultats/55-workshop-pfsense.md).

---

# Boucle 6 – Supervision (Zabbix et SNMP)

> Scripts : `scripts/60-zabbix/compose.yaml`, `61-pfsense-snmp.php`, `62-zabbix-config.py`, `63-srvdc1-zabbix.ps1`, `64-srvdc1-heure.ps1` – Résultats : `resultats/63-srvdc1-zabbix.txt`
> **Réponses aux 17 questions, couverture S1 à S8 et pannes I1 à I8 : `resultats/67-workshop-zabbix.md`**

| Élément | Valeur de référence | Notre maquette |
|---|---|---|
| Domaine | neolink.local | neolink.intra |
| LAN | 192.168.1.0/24 | 192.168.174.0/24 |
| SRV-AD | 192.168.1.10 | SRVDC1 192.168.174.11 |
| PC-01 | 192.168.1.100 | PC01 192.168.174.20 |
| Pare-feu fw01 (LAN) | 192.168.1.254 | fw01 192.168.174.254 (VM FW02) |
| SRV-SUP | 192.168.1.20 | 192.168.174.25 (Ubuntu 24.04, 2 vCPU, 2 Go, 30 Go) |
| Interface web Zabbix | http://192.168.1.20:8080 | http://192.168.174.25:8080 |
| Communauté SNMP fw01 | à choisir | 16 caractères aléatoires (identifiants.txt) |
| Utilisateur SNMPv3 | zbxsup | zbxsup, SHA + AES |

Écarts assumés : SRV-SUP créée à partir de l'image cloud d'Ubuntu 24.04 (cloud-init) au lieu de l'installeur, compte `supadmin` (le nom `admin` est réservé sous Ubuntu), 2 Go de RAM au lieu de 4 (le PC hôte n'a que 14 Go). Le DNS secondaire de SRV-SUP est 192.168.174.2 (hôte) pour pouvoir installer sans SRVDC1.

**Fait** : Docker + Zabbix 7.0 (PostgreSQL 16, serveur, web nginx) dans `/opt/zabbix`, `.env` en 600, mot de passe Admin changé ; intranet nginx (`/srv/intranet`) ; SNMPv3 authPriv sur SRV-SUP, `rocommunity public` commenté ; pfSense : SNMP v2c en lecture seule, communauté non publique, écoute LAN seulement, modules MibII/PF/Host Resources, alias `SRV_SUP` et 2 règles LAN (UDP 161, ICMP echo) avant le blocage vers le pare-feu ; Zabbix : groupe NeoLink, fw01 (PFSense by SNMP + ICMP Ping), SRV-SUP (Linux by SNMP, qui contient déjà le ping), SRVDC1 (Windows by Zabbix agent + ICMP Ping), scénario web Intranet + déclencheur High, élément eventlog 4625 + déclencheur Average, tableau de bord NeoLink.

Interfaces pfSense (ifDescr) : 1 = vtnet0 WAN, 2 = vtnet1 LAN, 3 = vtnet2 VISITEURS, 4 = vtnet3 DMZ.

# Boucle 7 – Automatisation (workshop PowerShell et Bash)

> Réponses détaillées et sorties réelles : `resultats/70-workshop-b07.md`. Scripts : `scripts/70-b07/PC01/` (= `C:\Scripts\B07`) et `scripts/70-b07/SRV-SUP/` (= `/opt/scripts`).

**Fait le 08/12/2026 :**
- **Annuaire.** `Prepare-Annuaire.ps1` crée ce qui manque (seulement `OU=Departs` cette fois) ; les noms courts de la boucle 3 sont gardés.
- **Arrivées.** `Arrivees.ps1` (CSV Excel en ANSI, `-Encoding Default`) a créé **9 comptes** à partir de `arrivants.csv` :
  - h.lefevre, j.ndiaye, a.martin, a.martin2, y.legall, c.dasilva, i.rousseau, e.garnier, z.lambert ;
  - matricule dans `employeeID`, fonction dans `title`, mot de passe à changer à la première connexion ;
  - chacun ajouté au groupe `GG_<service>` ;
  - 3 lignes en erreur (Marketing, service vide, ligne vide) et 1 doublon ignoré ;
  - journal dans `Logs\`, rapport CSV pour Excel dans `Rapports\`.
- **Départs.** `Departs.ps1` a été testé sur `test.depart1` et `test.depart2` : désactivés, retirés de leurs groupes, déplacés dans `OU=Departs,OU=NEOLINK`.
- **Contrôle de SRVDC1.** `Controle-SRVAD.ps1` contrôle NTDS, DNS, Netlogon, Kdc et l'espace libre de C: par WinRM. Code de sortie 1 en cas d'alerte.
- **SRV-SUP.**
  - `controle-sup.sh` vérifie les 4 conteneurs, l'espace libre de / et la page de l'intranet, et écrit dans `/var/log/neolink-controle.log` ;
  - `sauve-zabbix.sh` fait un `pg_dump` compressé dans `/var/backups/zabbix` (700), avec `pipefail` et une purge à 7 jours ;
  - crontab de root : contrôle toutes les 5 minutes, sauvegarde à 2 h 30.

**Écarts :**
- `sshd` avait disparu de PC01 : il a été réinstallé à distance, avec RSAT AD et l'aide (`scripts/70-pc01-preparation-b07.ps1`) ; un redémarrage de PC01 est nécessaire.
- Les scripts PowerShell ont été lancés depuis SRVDC1, en compte Administrateur du domaine.
- PC01 et SRV-SUP ne tiennent pas en même temps dans la RAM de l'hôte.
- Snapshots `avant-B07` sur SRVDC1, FW02 et SRV-SUP.

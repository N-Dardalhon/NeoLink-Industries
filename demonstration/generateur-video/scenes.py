# Décrit les scènes de la vidéo (contenus réels relevés sur la maquette le 15/12/2026)
import json, os
ICI = os.path.dirname(os.path.abspath(__file__))
B = '/home/nath/Bureau/'
WSB = open(os.path.join(ICI, 'wsb.txt'), encoding='utf-8').read().splitlines() if os.path.exists(os.path.join(ICI, 'wsb.txt')) else []
PS = 'Administrateur : Windows PowerShell - SRVDC1 (maquette)'
S = []
def ch(num, titre, texte, chapitre): S.append(dict(type='chapitre', numero=num, titre=titre, texte=texte, chapitre=chapitre, duree=3.6))

S.append(dict(type='intro', titre='NeoLink Industries', sous='Démonstration de la maquette du système d’information',
  lignes=['CESI · FISA INFO A3 · Bloc SI et Sécurité · Groupe 2', 'Alexis Manoukian · Samuel Lefevre · Nathan Dardalhon · Philippe Ruiz', 'Décembre 2026'], duree=6.5,
  sous_titre='Voici la maquette du SI de NeoLink Industries, construite et testée sur nos machines virtuelles.'))
S.append(dict(type='cartes', chapitre='Sommaire', titre='Ce que nous allons montrer', colonnes=2, duree=8.5,
  sous_titre='Huit parties : de l’architecture jusqu’au VPN des salariés nomades.',
  cartes=[dict(t='1 · Architecture', d='Les machines virtuelles et les zones réseau', i='1', c='b'), dict(t='2 · Annuaire Active Directory', d='OU, comptes, groupes, mots de passe', i='2', c='b'),
          dict(t='3 · Stratégies de groupe (GPO)', d='Lecteurs, sécurité des postes, mises à jour', i='3', c='b'), dict(t='4 · Fichiers : DFS et NTFS', d='Partages, droits AGDLP, quotas, anti-rançongiciel', i='4', c='b'),
          dict(t='5 · DHCP et DNS', d='Adressage et résolution de noms', i='5', c='b'), dict(t='6 · Sauvegardes', d='Clichés VSS, sauvegarde vers le NAS, restauration', i='6', c='b'),
          dict(t='7 · PKI interne', d='Autorité de certification NeoLink-CA', i='7', c='b'), dict(t='8 · VPN des nomades', d='OpenVPN + compte AD, intranet en HTTPS', i='8', c='b')]))

ch('1', 'Architecture', 'Cinq machines virtuelles réparties dans des zones réseau séparées.', 'Architecture')
S.append(dict(type='archi', chapitre='Architecture', duree=10, sous_titre='SRVDC1 porte l’annuaire, le DNS, le DHCP, les fichiers, la PKI et les sauvegardes. SRV-SUP héberge l’intranet.'))

ch('2', 'Annuaire Active Directory', 'Un domaine neolink.intra organisé par services, avec des comptes rangés dans des unités d’organisation.', 'Active Directory')
S.append(dict(type='terminal', chapitre='Active Directory', fenetre=PS, duree=12, sous_titre='Le domaine neolink.intra : un contrôleur, 17 unités d’organisation, une par service sous NEOLINK\\Utilisateurs.', lignes=[
 '$ Get-ADDomain | % DNSRoot ; (Get-ADDomainController).HostName', 'neolink.intra', 'SRVDC1.neolink.intra   (5 rôles FSMO)',
 '$ Get-ADOrganizationalUnit -Filter * | Sort CanonicalName | % CanonicalName',
 'neolink.intra/Administratif', 'neolink.intra/IT', 'neolink.intra/NEOLINK', 'neolink.intra/NEOLINK/Comptes-Service', 'neolink.intra/NEOLINK/Departs', 'neolink.intra/NEOLINK/Groupes',
 '!b neolink.intra/NEOLINK/Utilisateurs/Atelier', '!b neolink.intra/NEOLINK/Utilisateurs/BureauEtudes', '!b neolink.intra/NEOLINK/Utilisateurs/Commerce', '!b neolink.intra/NEOLINK/Utilisateurs/Comptabilite',
 '!b neolink.intra/NEOLINK/Utilisateurs/Direction', '!b neolink.intra/NEOLINK/Utilisateurs/Informatique', '!b neolink.intra/NEOLINK/Utilisateurs/RH', '!b neolink.intra/NEOLINK/Utilisateurs/Support']))
S.append(dict(type='terminal', chapitre='Active Directory', fenetre=PS, duree=12, sous_titre='Les comptes portent leur service et leur fonction ; chaque service a son groupe global GG_….', lignes=[
 '$ Get-ADUser -Filter * -SearchBase "OU=Utilisateurs,OU=NEOLINK,…" -Properties Department,Title',
 'hugo.michel      Atelier', 'y.legall         Atelier        Technicien de production', 'j.ndiaye         BureauEtudes   Ingénieur mécanique', 'a.martin         BureauEtudes   Dessinatrice projeteuse',
 'a.martin2        Commerce       Commercial', 'h.lefevre        Comptabilite   Comptable', '!g … 31 comptes au total',
 '$ Get-ADGroup -Filter "Name -like \'GG*\'" | % { $_.Name + " : " + (Get-ADGroupMember $_).Count }',
 'GG_Administratif : 3', 'GG_BureauEtudes : 3', 'GG_Comptabilite : 3', 'GG_Direction : 2', 'GG_Informatique : 2', 'GG_NeoLink_Tous : 8', '!o GG_VPN : 1   (droit d’utiliser le VPN)']))
S.append(dict(type='terminal', chapitre='Active Directory', fenetre=PS, duree=10, sous_titre='Mots de passe renforcés pour le support et délégation : le support gère l’OU Administratif sans être administrateur du domaine.', lignes=[
 '$ Get-ADFineGrainedPasswordPolicy -Filter * | Select Name, MinPasswordLength, LockoutThreshold',
 '!v PSO-Support   8 caractères minimum   verrouillage après 5 essais (15 min)', '!g appliquée au groupe GG-Support-Administratif',
 '$ (Get-Acl "AD:OU=Administratif,DC=neolink,DC=intra").Access | ? IdentityReference -like "*Support*"',
 '!v Autoriser NEOLINK\\GG-Support-Administratif  (réinitialiser les mots de passe, gérer les comptes)',
 '$ Get-ADOptionalFeature "Recycle Bin Feature" | % EnabledScopes', '!v Corbeille AD activée : un compte supprimé par erreur se restaure en une commande']))

ch('3', 'Stratégies de groupe', 'Les GPO configurent automatiquement les postes et les utilisateurs selon leur OU.', 'GPO')
S.append(dict(type='terminal', chapitre='GPO', fenetre=PS, duree=9, sous_titre='Huit GPO, chacune liée à l’OU qu’elle concerne.', lignes=[
 '$ Get-GPO -All | % { $_.DisplayName + "  ->  " + (liaisons) }',
 'Default Domain Policy               ->  neolink.intra', 'Default Domain Controllers Policy   ->  Domain Controllers', 'GPO_NEOLINK_Lecteurs                ->  NEOLINK\\Utilisateurs',
 'GPO_IT_Raccourci_CESI               ->  IT', 'GPO_IT_Bloquer_CMD                  ->  IT', 'GPO_IT_Bloquer_USB                  ->  IT', 'GPO_IT_WU_Defender                  ->  IT', 'GPO_Lab                             ->  Administratif']))
S.append(dict(type='cartes', chapitre='GPO', titre='Ce que font les GPO', colonnes=2, duree=9, sous_titre='Résultat sur PC01 : lecteurs montés à la connexion, invite de commande et clés USB bloquées, Defender et mises à jour gérés.',
  cartes=[dict(t='Lecteurs réseau', d='S: Services · P: Commun · H: dossier personnel', i='S:'), dict(t='Invite de commande bloquée', d='cmd.exe interdit aux utilisateurs IT', i='✖', c='r'),
          dict(t='Clés USB bloquées', d='Stockage amovible interdit (fuite de données)', i='✖', c='r'), dict(t='Windows Update + Defender', d='Mises à jour automatiques, protection temps réel', i='✔'),
          dict(t='Raccourci CESI', d='Raccourci déployé sur le bureau', i='→', c='o'), dict(t='Mots de passe', d='Complexité obligatoire + PSO pour le support', i='✔')]))

ch('4', 'Fichiers : DFS et NTFS', 'Un espace de noms unique, des droits donnés à des groupes, jamais à des personnes.', 'Fichiers')
S.append(dict(type='image', chapitre='Fichiers', titre='Espace de noms DFS \\\\neolink.intra\\Partages', fichier=B + 'Section5-NTFS/figure-5-1-dfs.png', duree=8, sous_titre='Les salariés passent par \\\\neolink.intra\\Partages : ils ne voient jamais le nom du serveur.'))
S.append(dict(type='image', chapitre='Fichiers', titre='Méthode AGDLP', fichier=B + 'Section5-NTFS/figure-5-2-agdlp.png', duree=8, sous_titre='Compte → groupe global → groupe domaine local → permission NTFS : on gère les droits en changeant juste un groupe.'))
S.append(dict(type='terminal', chapitre='Fichiers', fenetre=PS, duree=12, sous_titre='Énumération basée sur l’accès, quotas de 2 Go par dossier personnel, et blocage des extensions de rançongiciels.', lignes=[
 '$ Get-SmbShare | Select Name, Path, FolderEnumerationMode',
 'Commun          C:\\Partages\\Commun         !AccessBased'.replace('!', ''), 'Services        C:\\Partages\\Services       AccessBased', 'Personnels$     C:\\Partages\\Personnels     AccessBased  (caché)', 'Partages        C:\\DFSRoots\\Partages       AccessBased  (racine DFS)',
 '$ icacls C:\\Partages\\DATA-Administratif', 'NEOLINK\\GDL_DATA-Admin_R:(OI)(CI)(RX)', 'NEOLINK\\GDL_DATA-Admin_RW:(OI)(CI)(M)', '!g (GDL_DATA-Admin_RW ← GG_Administratif)',
 '$ Get-FsrmQuota | Select Path, Size', '!v C:\\Partages\\Personnels\\<chaque salarié>   2 Go', '!v C:\\Partages\\DATA-IT                      1 Go',
 '$ Get-FsrmFileScreen | Select Path, IncludeGroup', '!v DATA-IT, DATA-Administratif, Services, Commun  ->  groupe « Ransomware » bloqué']))

ch('5', 'DHCP et DNS', 'SRVDC1 distribue les adresses du LAN et résout les noms internes.', 'DHCP / DNS')
S.append(dict(type='terminal', chapitre='DHCP / DNS', fenetre=PS, duree=12, sous_titre='Étendue 192.168.174.100 à .200, réservation pour PC01, et noms internes résolus par le DNS de l’AD.', lignes=[
 '$ Get-DhcpServerv4Scope', 'Étendue 192.168.174.0 « LAN NeoLink (maquette) » : .100 → .200   bail 8 jours   [Active]',
 '$ Get-DhcpServerv4OptionValue -ScopeId 192.168.174.0', 'Routeur 192.168.174.254 · DNS 192.168.174.11 · domaine neolink.intra',
 '$ Get-DhcpServerv4Reservation -ScopeId 192.168.174.0', '!v PC01.neolink.intra = 192.168.174.20 (52-54-00-aa-74-20)',
 '$ Get-DhcpServerInDC', '!v srvdc1.neolink.intra  (serveur DHCP autorisé dans l’AD)',
 '$ "srvdc1","srv-sup","intranet","pc01" | % { Resolve-DnsName "$_.neolink.intra" }',
 'srvdc1.neolink.intra    → 192.168.174.11', 'srv-sup.neolink.intra   → 192.168.174.25', 'intranet.neolink.intra  → 192.168.174.25', 'pc01.neolink.intra      → 192.168.174.20']))

ch('6', 'Sauvegardes', 'Stratégie 3-2-1-1-0, sauvegardes différentielles, et surtout : des restaurations testées.', 'Sauvegardes')
S.append(dict(type='image', chapitre='Sauvegardes', titre='La stratégie cible', fichier=B + 'Images-livrable2/Figure-sauvegarde-3-2-1-1-0.png', duree=8, sous_titre='En production : 3 copies, 2 supports, 1 hors site, 1 hors ligne, 0 erreur à la vérification.'))
S.append(dict(type='terminal', chapitre='Sauvegardes', fenetre=PS, duree=14, sous_titre='Démonstration : un fichier est supprimé par erreur, puis restauré depuis un cliché instantané.', lignes=[
 '$ Get-ScheduledTask "NeoLink - Cliches instantanes C" | Get-ScheduledTaskInfo', 'Clichés de C: (partages) à 12 h et 17 h, du lundi au vendredi',
 '$ "Budget NeoLink 2027" > C:\\Partages\\Commun\\Budget-2027.xlsx.txt', '$ (Get-CimClass Win32_ShadowCopy).Create("C:\\", "ClientAccessible")', '!v Cliché créé le 15/12/2026 11:58:13',
 '$ Remove-Item C:\\Partages\\Commun\\Budget-2027.xlsx.txt ; Test-Path …', '!r False      ← fichier supprimé',
 '$ Copy-Item <cliché>\\Partages\\Commun\\Budget-2027.xlsx.txt C:\\Partages\\Commun\\', '$ Get-Content C:\\Partages\\Commun\\Budget-2027.xlsx.txt',
 '!v Budget NeoLink 2027 - document de test de la restauration (15/12/2026 11:58)', '!g Les salariés peuvent faire pareil eux-mêmes : clic droit → « Versions précédentes »']))
S.append(dict(type='terminal', chapitre='Sauvegardes', fenetre=PS, duree=13, sous_titre='Chaque soir à 22 h, sauvegarde vers le disque NAS. Test : le fichier perdu est restauré depuis le NAS.', lignes=WSB))
S.append(dict(type='image', chapitre='Sauvegardes', titre='Pourquoi la sauvegarde différentielle', fichier=B + 'Images-livrable2/Figure-sauvegarde-differentielle.png', duree=8, sous_titre='Différentielle : un peu plus de place, mais une restauration avec seulement 2 éléments (complète + dernière différentielle).'))

ch('7', 'PKI interne', 'NeoLink-CA, notre autorité de certification : des certificats reconnus par tous les postes du domaine.', 'PKI')
S.append(dict(type='terminal', chapitre='PKI', fenetre=PS, duree=13, sous_titre='AD CS installe NeoLink-CA ; elle a délivré les certificats du contrôleur de domaine, de l’intranet et du VPN.', lignes=[
 '$ certutil -CAInfo name', 'Nom de l’autorité de certification : NeoLink-CA',
 '$ Get-ChildItem Cert:\\LocalMachine\\Root | ? Subject -like "*NeoLink*"', 'CN=NeoLink-CA, O=NeoLink Industries, C=FR', 'RSA 4096 · SHA-256 · valide jusqu’au 15/12/2036',
 '$ certutil -view -restrict "Disposition=20" -out "RequestID,CommonName,CertificateTemplate,NotAfter"',
 '!v n°2  SRVDC1.neolink.intra     modèle DomainController   expire 15/12/2027', '!v n°3  intranet.neolink.intra   modèle WebServer          expire 14/12/2028', '!v n°4  fw01.neolink.intra       modèle WebServer          expire 14/12/2028',
 '$ Test LDAPS : connexion TLS à srvdc1.neolink.intra:636', '!v Tls12 · certificat CN=SRVDC1.neolink.intra émis par CN=NeoLink-CA']))

ch('8', 'VPN des salariés nomades', 'OpenVPN avec le compte Active Directory, réservé au groupe GG_VPN.', 'VPN')
S.append(dict(type='vpn', chapitre='VPN', duree=10, sous_titre='Le salarié vérifie le serveur grâce à NeoLink-CA ; le serveur vérifie le salarié dans l’annuaire, en LDAPS.'))
S.append(dict(type='terminal', chapitre='VPN', linux=True, invite='nathan@portable:~$ ', fenetre='Terminal - poste d’un salarié nomade (côté Internet)', duree=15, taille=22,
  sous_titre='Test réel depuis l’extérieur : certificat vérifié, TLS 1.3, adresse 10.30.0.2 dans le tunnel.', lignes=[
 '$ sudo openvpn --config neolink-vpn.ovpn', 'Enter Auth Username: claire.martin', 'Enter Auth Password: ••••••••',
 'TLS: Initial packet from [AF_INET]192.168.122.88:1194', '!v VERIFY OK: depth=1, C=FR, O=NeoLink Industries, CN=NeoLink-CA', '!v VERIFY EKU OK',
 '!v VERIFY X509NAME OK: C=FR, O=NeoLink Industries, CN=fw01.neolink.intra', 'Control Channel: TLSv1.3, cipher TLS_AES_256_GCM_SHA384',
 '[fw01.neolink.intra] Peer Connection Initiated with [AF_INET]192.168.122.88:1194', 'net_addr_v4_add: 10.30.0.2/24 dev tun0',
 '!v Initialization Sequence Completed', "Data Channel: cipher 'AES-256-GCM'"]))
S.append(dict(type='terminal', chapitre='VPN', linux=True, invite='nathan@portable:~$ ', fenetre='Terminal - poste d’un salarié nomade (connecté au VPN)', duree=14, taille=23,
  sous_titre='À travers le tunnel : DNS, partages et intranet en HTTPS avec un certificat valide. Un salarié hors GG_VPN est refusé.', lignes=[
 '$ ip route get 192.168.174.11', '192.168.174.11 via 10.30.0.1 dev tun0 src 10.30.0.2',
 '$ dig +short srvdc1.neolink.intra @192.168.174.11', '!v 192.168.174.11',
 '$ nc -zv 192.168.174.11 445', '!v Connexion SMB à SRVDC1 : réussie (partages accessibles)',
 '$ curl --cacert NeoLink-CA.crt https://intranet.neolink.intra/', '!v <h1>Intranet NeoLink</h1>   HTTP 200 · certificat vérifié (0 = OK)',
 '$ # test d\'authentification sur le serveur VPN', '!v claire.martin  (membre de GG_VPN)  : ACCEPTÉ', '!r julie.petit    (pas dans GG_VPN)  : REFUSÉ']))

S.append(dict(type='cartes', chapitre='Bilan', titre='Bilan : tout est en place et testé', colonnes=2, duree=10,
  sous_titre='Tout ce que vous venez de voir tourne réellement sur la maquette. Scripts et exports sont dans notre dépôt GitHub.',
  cartes=[dict(t='Active Directory', d='17 OU, 31 comptes, groupes par service, PSO, délégation'), dict(t='GPO', d='8 stratégies liées aux bonnes OU'),
          dict(t='Fichiers', d='DFS, AGDLP, ABE, quotas, anti-rançongiciel'), dict(t='DHCP / DNS', d='Étendue, réservation, zone neolink.intra'),
          dict(t='Sauvegardes', d='VSS 12 h/17 h, sauvegarde 22 h vers le NAS, restauration testée'), dict(t='PKI NeoLink-CA', d='3 certificats émis, LDAPS'),
          dict(t='VPN OpenVPN', d='Compte AD + groupe GG_VPN, tunnel testé'), dict(t='Intranet HTTPS', d='Certificat de la PKI interne, reconnu')]))
S.append(dict(type='fin', titre='Merci !', sous='Des questions ?', lignes=['github.com/N-Dardalhon/NeoLink-Industries', 'Alexis Manoukian · Samuel Lefevre · Nathan Dardalhon · Philippe Ruiz', 'CESI · FISA INFO A3 · Groupe 2'], duree=6))
json.dump(S, open(os.path.join(ICI, 'scenes.json'), 'w', encoding='utf-8'), ensure_ascii=False, indent=1)
print(len(S), 'scènes', sum(s['duree'] for s in S), 's')

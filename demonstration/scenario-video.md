# Scénario de la vidéo de démonstration (environ 10 minutes)

> Objectif : montrer **en vrai**, sur les machines virtuelles, tout ce qui a été mis en place pour la DSI de NeoLink Industries.
> Une vidéo de secours, générée automatiquement (sans pfSense ni Zabbix), existe aussi : `NeoLink-demo-maquette.webm`.

## 0. Préparation (5 min, avant d'enregistrer)

1. **Fermer le navigateur et les applications lourdes** : la RAM de l'hôte est juste (14 Go).
2. Démarrer les VM **dans cet ordre**, en attendant environ 1 minute entre chaque :
   ```bash
   for v in FW02 SRVDC1 SRV-SUP PC01; do virsh -c qemu:///system start $v; sleep 60; done
   ```
3. Ouvrir `virt-manager` et afficher les consoles de **SRVDC1** et **PC01**.
4. Mots de passe : ceux du lab (fichier `identifiants.txt`, **à ne jamais filmer**).
5. Enregistrer l'écran : touche **Impr. écran**, puis l'icône **caméra** (mode vidéo) et **Écran entier**. Pour arrêter : le bouton rouge en haut à droite.
   Pense à activer le micro si vous commentez en direct.

> Astuce : filmez **chaque partie séparément**, puis mettez-les bout à bout. Si une partie rate, vous ne refaites qu'elle.

---

## 1. Introduction (30 s)

| On montre | On dit |
|---|---|
| Le schéma `documentation/architecture-reseau.png` en plein écran | « Voici la maquette du SI de NeoLink : 5 VM sur un hyperviseur KVM. Un pare-feu pfSense découpe le réseau en 4 zones : LAN, DMZ, VISITEURS et WAN. SRVDC1 porte l'annuaire, le DNS, le DHCP, les fichiers, la PKI et les sauvegardes. SRV-SUP héberge la supervision Zabbix et l'intranet. » |

## 2. Active Directory (1 min 30), sur SRVDC1

| On montre | On dit |
|---|---|
| **Utilisateurs et ordinateurs AD** : dérouler `NEOLINK > Utilisateurs` et ses 8 OU de services | « Une OU par service, pour appliquer des GPO et déléguer par service. » |
| Ouvrir `claire.martin` : onglets *Organisation* (service, fonction) et *Membre de* | « Chaque salarié est dans le groupe global de son service, GG_… » |
| OU `NEOLINK > Groupes` | « Les groupes globaux regroupent les personnes ; les groupes domaine local portent les droits : c'est AGDLP. » |
| **Centre d'administration AD** > System > Password Settings Container > `PSO-Support` | « Stratégie de mot de passe affinée : le support a des règles plus strictes. » |
| Clic droit sur l'OU `Administratif` > Propriétés > Sécurité > `GG-Support-Administratif` | « Délégation : le support réinitialise les mots de passe de cette OU sans être administrateur du domaine. » |
| Centre d'administration AD > *Deleted Objects* | « La corbeille AD est activée : un compte supprimé par erreur se restaure en un clic. » |

## 3. GPO (1 min 30)

| On montre | On dit |
|---|---|
| Sur SRVDC1, **Gestion des stratégies de groupe** : les GPO liées aux OU `IT`, `Administratif` et `NEOLINK\Utilisateurs` | « Chaque GPO est liée seulement à l'OU qu'elle concerne. » |
| Sur PC01, ouvrir une session **claire.martin** > Explorateur | « Les lecteurs S: (Services), P: (Commun) et H: (perso) sont montés automatiquement. » |
| Sur PC01, session **ada.lovelace** (OU IT) : raccourci CESI sur le bureau, puis lancer `cmd`, qui est **bloqué** | « Pour l'OU IT : raccourci déployé, invite de commande et clés USB bloquées, Windows Update et Defender gérés. » |
| Dans `cmd` (session admin) : `gpresult /r` | « On vérifie quelles GPO s'appliquent réellement au poste et à l'utilisateur. » |

## 4. Fichiers DFS / NTFS (1 min 30), sur PC01 en claire.martin

| On montre | On dit |
|---|---|
| Ouvrir `\\neolink.intra\Partages` | « Un seul chemin DFS : l'utilisateur ne voit jamais le nom du serveur. » |
| Dans `Services` : on ne voit **que** les dossiers autorisés | « Énumération basée sur l'accès : les dossiers interdits sont invisibles. » |
| Essayer de créer un fichier dans un dossier en lecture seule : **accès refusé** | « Les droits NTFS sont appliqués par groupe. » |
| Créer un fichier `test.locky` dans `Commun` : **bloqué** | « Le filtrage FSRM bloque les extensions de rançongiciels. » |
| Clic droit sur `H:` > Propriétés : la taille limitée à **2 Go** | « Quota de 2 Go par dossier personnel. » |

## 5. DHCP et DNS (45 s), sur PC01

| On montre | On dit |
|---|---|
| `ipconfig /all` | « PC01 reçoit 192.168.174.20 (réservation) du serveur DHCP 192.168.174.11, avec le DNS de l'AD. » |
| `nslookup intranet.neolink.intra` | « Le DNS de l'AD résout les noms internes. » |
| Sur SRVDC1 : console **DHCP**, l'étendue `LAN NeoLink` et la réservation | « Étendue .100 à .200, bail de 8 jours ; le DHCP est autorisé dans l'AD. » |

## 6. Pare-feu pfSense (1 min 30), depuis PC01 : `https://192.168.174.254`

| On montre | On dit |
|---|---|
| Tableau de bord, puis *Interfaces* : WAN, LAN, DMZ, VISITEURS | « 4 zones séparées, chacune avec ses règles. » |
| *Firewall > Rules* : onglets LAN, DMZ, VISITEURS, WAN | « Tout est interdit par défaut. On n'ouvre que le nécessaire : la DMZ n'accède pas au LAN, les visiteurs n'ont qu'Internet. » |
| *Firewall > NAT* : la redirection HTTPS vers WEB01 | « Le site vitrine en DMZ est publié sur Internet. » |
| *Status > System Logs > Firewall* : des blocages | « Les blocages sont journalisés. » |

## 7. Supervision Zabbix (1 min), depuis PC01 : `http://192.168.174.25:8080`

| On montre | On dit |
|---|---|
| Le tableau de bord **NeoLink** | « Zabbix supervise le pare-feu (SNMP), SRVDC1 (agent) et SRV-SUP. Tout est au vert. » |
| *Monitoring > Hosts* : les 3 hôtes disponibles | — |
| Démo : 5 mauvais mots de passe sur PC01 avec un compte de test, puis *Problems* | « Les échecs de connexion (événement 4625) déclenchent une alerte. » |

## 8. Sauvegardes (1 min 30)

| On montre | On dit |
|---|---|
| Sur SRVDC1 : **Sauvegarde Windows Server** (`wbadmin.msc`) : planification à 22 h vers `NAS-SAUVEGARDES (S:)` | « Chaque soir : l'état du système (annuaire) et les partages vers le NAS. » |
| Planificateur de tâches : `NeoLink - Cliches instantanes C` (12 h et 17 h) | « Des clichés instantanés deux fois par jour. » |
| Sur PC01 (claire.martin) : supprimer un fichier dans `P:`, clic droit sur le dossier > **Versions précédentes** > Restaurer | « Le salarié restaure lui-même son fichier, sans appeler le support. » |
| Afficher le schéma `Figure-sauvegarde-3-2-1-1-0.png` | « En production : règle 3-2-1-1-0, sauvegarde différentielle, et des restaurations testées. » |

## 9. PKI interne (1 min)

| On montre | On dit |
|---|---|
| Sur SRVDC1 : **Autorité de certification** (`certsrv.msc`) > Certificats délivrés | « NeoLink-CA a délivré les certificats du contrôleur de domaine, de l'intranet et du VPN. » |
| Sur PC01 : Edge > `https://intranet.neolink.intra`, clic sur le cadenas > certificat > chemin d'accès | « Aucun avertissement : PC01 fait confiance à NeoLink-CA, distribuée par l'AD. » |

## 10. VPN des nomades (1 min 30), sur l'hôte Ubuntu, qui joue le portable

| On montre | On dit |
|---|---|
| Terminal : `sudo openvpn --config ~/VMs/neolink-lab/pki/neolink-vpn.ovpn`, identifiant `claire.martin` | « Le salarié se connecte avec son compte AD. » |
| Les lignes `VERIFY OK … NeoLink-CA` puis `Initialization Sequence Completed` | « Le poste vérifie le certificat du serveur ; le serveur vérifie le compte dans l'AD, en LDAPS, et son appartenance au groupe GG_VPN. » |
| Deuxième terminal : `curl --cacert ~/VMs/neolink-lab/pki/NeoLink-CA.crt https://intranet.neolink.intra` | « À travers le tunnel, l'intranet répond en HTTPS. » |
| pfSense > *Status > OpenVPN* : claire.martin connectée en 10.30.0.2 | — |
| Relancer avec `julie.petit` : **refusé** | « Hors du groupe GG_VPN, pas d'accès. » |
| Ctrl+C pour couper le VPN | — |

## 11. Conclusion (30 s)

| On montre | On dit |
|---|---|
| Le dépôt GitHub (README) | « Tout est en place et testé. Les scripts et les exports de configuration sont dans notre dépôt. Merci ! » |

---

### À la fin
- Couper le VPN (Ctrl+C), puis éteindre les VM :
  ```bash
  for v in PC01 SRV-SUP SRVDC1 FW02; do virsh -c qemu:///system shutdown $v; done
  ```
- Vidéo trop lourde pour le dépôt : la déposer sur le Drive ou le SharePoint, puis mettre le lien dans `demonstration/LISEZMOI.md`.

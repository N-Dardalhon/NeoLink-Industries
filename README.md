# NeoLink Industries – maquette du système d’information

Projet du bloc **SI et sécurité** (FISA A3, groupe 2 : Alexis Manoukian, Samuel Lefevre, Nathan Dardalhon, Philippe Ruiz).
Ce dépôt décrit la maquette virtualisée du SI de NeoLink Industries : un domaine Active Directory, un pare-feu pfSense à quatre zones,
un serveur web en DMZ et une supervision Zabbix en conteneurs. Il contient les exports de configuration et les scripts qui ont servi
à construire et administrer l’infrastructure.

> **Aucun secret dans ce dépôt.** Les mots de passe sont passés en paramètre aux scripts (fichier `identifiants.txt`, jamais versionné,
> modèle dans `scripts/deploiement/identifiants.exemple.txt`). La configuration du pare-feu est **nettoyée** : hash du mot de passe
> administrateur, clé SSH, communauté SNMP et clé privée du certificat sont remplacés par `[SECRET RETIRÉ]`.

## Machines virtuelles

| VM | Rôle | Système | Adresse IP |
|---|---|---|---|
| **FW02** (nom d’hôte `fw01.neolink.intra`) | Pare-feu à 4 zones, NAT, résolveur DNS, DHCP de la zone VISITEURS uniquement, SNMP, **VPN OpenVPN** des nomades (clients 10.30.0.0/24) | pfSense CE 2.9.2 | WAN : DHCP (NAT de l’hyperviseur)<br>LAN : 192.168.174.254/24<br>VISITEURS : 192.168.99.1/24<br>DMZ : 172.16.0.254/24 |
| **SRVDC1** | Contrôleur du domaine `neolink.intra` (5 rôles FSMO), DNS, DHCP du LAN, autorité de certification **NeoLink-CA** (AD CS), serveur de fichiers (DFS, NTFS, FSRM), source de temps, agent Zabbix 2 | Windows Server 2022 | 192.168.174.11 |
| **SRV-SUP** | Supervision Zabbix 7.0 LTS (PostgreSQL 16, serveur, web) et intranet nginx en **HTTPS** (certificat NeoLink-CA), en conteneurs Docker ; SNMP v3 ; scripts Bash planifiés | Ubuntu Server 24.04 LTS | 192.168.174.25 |
| **PC01** | Poste client du domaine (2e carte sur VISITEURS pour les tests) | Windows 11 Entreprise LTSC 2024 | 192.168.174.20 |
| **WEB01** | Site vitrine HTTPS publié par redirection WAN:443 | Alpine Linux 3.24 + nginx | 172.16.0.10 (DMZ) |

Réseaux : **LAN** 192.168.174.0/24 · **VISITEURS** 192.168.99.0/24 (Internet seulement) · **DMZ** 172.16.0.0/24 (aucun accès au LAN) ·
**WAN** = NAT de l’hyperviseur (Internet simulé). Hyperviseur de construction : KVM/libvirt sous Ubuntu (export VMware fourni par `scripts/deploiement/export-vmware.sh`).

![Réseau et zones](documentation/architecture-reseau.png)

## Contenu du dépôt

| Dossier | Contenu |
|---|---|
| `documentation/` | Schémas (réseau, pare-feu, annuaire, fichiers, supervision), compte rendu de la maquette, comptes rendus des workshops B05 à B07, captures |
| `maquette/active-directory/` | Unités d’organisation (16), groupes avec leurs membres (55), comptes sans mot de passe (30), politique de mots de passe, stratégie affinée PSO-Support, délégation de l’OU Administratif |
| `maquette/gpo/` | Rapport HTML de toutes les GPO, un rapport XML par GPO (8), liaisons GPO → OU |
| `maquette/dns/` | Zones, enregistrements des zones `neolink.intra`, `_msdcs` et inverse, redirecteur (vers pfSense) |
| `maquette/dhcp/` | Export du serveur DHCP de SRVDC1 : étendue du LAN 192.168.174.100 à .200, options (passerelle .254, DNS .11, suffixe neolink.intra), réservation de PC01 |
| `maquette/fichiers/` | Partages (ABE), espace de noms DFS `\\neolink.intra\Partages`, droits NTFS, quotas et filtrage FSRM |
| `maquette/firewall/` | Configuration pfSense nettoyée (LAN, VISITEURS, DMZ, WAN et OpenVPN ; 1 redirection NAT), nettoyée de ses secrets par `scripts/bash/nettoyer-config-pfsense.py` et scripts PHP qui l’ont construite |
| `maquette/docker/` | `compose.yaml` de Zabbix, modèle de `.env`, conteneurs, réglages SNMP v3 et crontab de SRV-SUP |
| `maquette/zabbix/` | Export des 3 hôtes supervisés (modèles, scénario web, éléments), 140 déclencheurs, tableau de bord NeoLink, script de configuration par l’API |
| `maquette/pki/` | PKI interne **NeoLink-CA** (AD CS) : certificat public de l’autorité, certificats émis (intranet, VPN), vérifications |
| `maquette/vpn/` | **OpenVPN** sur pfSense : authentification AD en LDAPS (groupe GG_VPN), certificat serveur NeoLink-CA, profil client sans clé, tests |
| `scripts/powershell/` | Construction et administration de l’AD : promotion du DC, OU/groupes/comptes, GPO, partages AGDLP, DFS, FSRM, Zabbix ; arrivées/départs depuis un CSV (B07) |
| `scripts/bash/` | Serveur web de la DMZ, contrôle et sauvegarde planifiés sur SRV-SUP (B07) |
| `scripts/deploiement/` | Création des VM (installation Windows sans intervention, cloud-init d’Ubuntu), pilotage à distance (`lab.sh`), export VMware |
| `demonstration/` | Vidéo de démonstration (à venir) |

## Exigences et vérifications
- **Pare-feu (B05)** : refus par défaut journalisé, console réservée à SRV-AD, DNS public bloqué, visiteurs isolés, DMZ sans accès au LAN, 12 flux testés conformes. Détails : `documentation/workshops/55-workshop-pfsense.md`.
- **Supervision (B06)** : exigences S1 à S8 couvertes, pannes croisées retrouvées dans Zabbix. Détails : `documentation/workshops/67-workshop-zabbix.md`.
- **PKI et VPN (B08)** : NeoLink-CA émet les certificats de l’intranet et du VPN ; un salarié de GG_VPN se connecte depuis Internet et atteint SRVDC1 et l’intranet en HTTPS ; un salarié hors groupe est refusé. Détails : `maquette/pki/` et `maquette/vpn/`.
- **Automatisation (B07)** : 13 arrivants traités depuis un CSV (9 créés, 3 erreurs détectées, 1 doublon ignoré, script relançable sans effet). Détails : `documentation/workshops/70-workshop-b07.md`.

## Remarques
- **DHCP** : SRVDC1 est le seul serveur DHCP du LAN (autorisé dans l’AD) ; pfSense ne distribue des adresses que sur la zone VISITEURS. Les serveurs et le pare-feu ont des adresses fixes, hors de l’étendue.
- Les exports ont été réalisés le 15/12/2026 par `scripts/powershell/81-export-depot.ps1` et `82-export-annuaire.ps1` (lecture seule).

## Utilisation de l’IA
Nous nous sommes aidés d’un outil d’IA générative (Claude) pour la rédaction de la documentation, certains schémas et l’écriture de scripts. L’équipe reste responsable des choix techniques présentés.

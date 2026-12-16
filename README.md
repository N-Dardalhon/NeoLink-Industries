# 🛰️ NeoLink Industries — maquette du système d’information

**Bloc SI et sécurité · CESI FISA A3 · 2026-2027 · Groupe 2**
Alexis Manoukian · Samuel Lefevre · Nathan Dardalhon · Philippe Ruiz

Une infrastructure complète et **réellement fonctionnelle**, entièrement virtualisée : domaine Active Directory, pare-feu pfSense à quatre zones,
PKI interne, VPN authentifié par l’annuaire, sauvegardes, serveur web en DMZ et supervision Zabbix.
Ce dépôt contient les **exports de configuration** et les **scripts** qui ont servi à la construire et à l’administrer.

> 🔒 **Aucun secret dans ce dépôt.** Les mots de passe sont passés en paramètre aux scripts (`identifiants.txt`, jamais versionné,
> modèle dans `scripts/deploiement/identifiants.exemple.txt`). La configuration du pare-feu est **nettoyée** : hash administrateur, clé SSH,
> communauté SNMP et clés privées sont remplacés par `[SECRET RETIRÉ]`. Aucune clé privée, aucune VM, aucune image ISO.

## 📌 En un coup d’œil

| | |
|---|---|
| 🏢 **Annuaire** | Domaine `neolink.intra`, 16 OU, 55 groupes, 30 comptes, modèle **AGDLP**, 8 GPO |
| 🧱 **Réseau** | pfSense : LAN, VISITEURS, DMZ, WAN ; refus par défaut journalisé ; 12 flux testés conformes |
| 🔐 **Confiance** | PKI **NeoLink-CA** (AD CS) : intranet en HTTPS, certificats du VPN |
| 🌍 **Accès distant** | OpenVPN, authentification AD en LDAPS, réservé au groupe `GG_VPN` |
| 💾 **Données** | Partages DFS + NTFS, FSRM anti-rançongiciel, clichés VSS, sauvegarde nocturne vers un disque NAS |
| 📈 **Supervision** | Zabbix 7.0 LTS : SNMP v3, agent Windows, scénario web, 140 déclencheurs |

## 🗺️ Architecture

```mermaid
flowchart LR
    NET([Internet simulé<br/>NAT de l'hyperviseur]) --- FW
    subgraph FW[FW02 · pfSense · fw01.neolink.intra]
        direction TB
        WAN[WAN]:::z
        LAN[LAN<br/>192.168.174.254]:::z
        VIS[VISITEURS<br/>192.168.99.1]:::z
        DMZ[DMZ<br/>172.16.0.254]:::z
    end
    LAN --- DC[SRVDC1 · .11<br/>AD · DNS · DHCP · PKI<br/>fichiers · sauvegardes]
    LAN --- SUP[SRV-SUP · .25<br/>Zabbix · intranet HTTPS]
    LAN --- PC[PC01 · .20<br/>poste du domaine]
    VIS --- INV[Invités<br/>Internet seulement]
    DMZ --- WEB[WEB01 · 172.16.0.10<br/>site vitrine HTTPS]
    NET -. VPN 10.30.0.0/24 .- WAN
    classDef z fill:#e8f0fe,stroke:#1e3a6e;
```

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

## 🔥 Règles de pare-feu (résumé)

| Zone | Ce qui est autorisé | Ce qui est refusé |
|---|---|---|
| **LAN** | Flux utiles vers Internet, DMZ (HTTPS) et services internes | Tout le reste (refus par défaut, journalisé) |
| **VISITEURS** | DNS du pare-feu et navigation web | Tout accès au LAN et à la console |
| **DMZ** | DNS du pare-feu et mises à jour (HTTP/HTTPS) de WEB01 ; WEB01 reçoit du HTTPS | Tout accès vers le LAN et les visiteurs |
| **Console pfSense** | HTTPS depuis SRVDC1 uniquement | Tous les autres postes |

## ✅ Où trouver chaque critère du livrable 3

| Domaine | Critère | Preuve dans le dépôt |
|---|---|---|
| **Annuaire** | OU, groupes, nommage, délégation | `maquette/active-directory/` |
| | Politique de comptes | `politique-mots-de-passe.csv`, `strategies-mdp-affinees.csv` |
| | DNS et DHCP | `maquette/dns/`, `maquette/dhcp/` |
| | GPO de sécurité et d’administration | `maquette/gpo/` (rapport HTML + 1 XML par GPO) |
| **Sécurité réseau** | Filtrage, pare-feu | `maquette/firewall/` |
| | Protection antimalware | GPO Defender, filtres FSRM (`maquette/fichiers/filtrage-fsrm.csv`) |
| | Outils intégrés à l’annuaire | VPN en LDAPS, `maquette/vpn/` |
| **Données et accès** | Accès distant sécurisé | `maquette/vpn/` |
| | Protocoles sûrs, confiance | `maquette/pki/` |
| | Sauvegarde | Clichés VSS à 12 h et 17 h, sauvegarde Windows Server à 22 h vers le disque NAS |
| **Infrastructure** | Virtualisation | KVM/libvirt, export VMware (`scripts/deploiement/`) |
| | Supervision | `maquette/zabbix/`, `maquette/docker/` |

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
| `demonstration/` | Scénario de la vidéo de démonstration et générateur (la vidéo est fournie à part) |

## 🧪 Exigences et vérifications
- **Pare-feu (B05)** : refus par défaut journalisé, console réservée à SRV-AD, DNS public bloqué, visiteurs isolés, DMZ sans accès au LAN, 12 flux testés conformes. Détails : `documentation/workshops/55-workshop-pfsense.md`.
- **Supervision (B06)** : exigences S1 à S8 couvertes, pannes croisées retrouvées dans Zabbix. Détails : `documentation/workshops/67-workshop-zabbix.md`.
- **PKI et VPN (B08)** : NeoLink-CA émet les certificats de l’intranet et du VPN ; un salarié de GG_VPN se connecte depuis Internet et atteint SRVDC1 et l’intranet en HTTPS ; un salarié hors groupe est refusé. Détails : `maquette/pki/` et `maquette/vpn/`.
- **Automatisation (B07)** : 13 arrivants traités depuis un CSV (9 créés, 3 erreurs détectées, 1 doublon ignoré, script relançable sans effet). Détails : `documentation/workshops/70-workshop-b07.md`.

## 🎬 Démonstration

Une vidéo d’environ 8 minutes présente l’infrastructure en fonctionnement réel : annuaire et GPO, partages et droits, restauration d’un fichier,
blocage d’un rançongiciel, intranet en HTTPS, pare-feu, Visiteurs, DMZ, sauvegardes et alerte Zabbix en direct. Le scénario est dans `demonstration/`.

## 📝 Remarques
- **DHCP** : SRVDC1 est le seul serveur DHCP du LAN (autorisé dans l’AD) ; pfSense ne distribue des adresses que sur la zone VISITEURS. Les serveurs et le pare-feu ont des adresses fixes, hors de l’étendue.
- Les exports ont été réalisés le 15/12/2026 par `scripts/powershell/81-export-depot.ps1` et `82-export-annuaire.ps1` (lecture seule).

- **Sauvegarde** : la sauvegarde de l’état du système n’a pas pu aboutir avec 2 Go de RAM sur la maquette ; elle est décrite et planifiée, les partages sont sauvegardés et restaurés avec succès.

## 🤖 Utilisation de l’IA
Nous nous sommes aidés d’un outil d’IA générative (Claude) pour la rédaction de la documentation, certains schémas et l’écriture de scripts. L’équipe reste responsable des choix techniques présentés.

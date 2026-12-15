# Boucle 5 – Workshop pare-feu pfSense (30/11/2026)

## Plan d'adressage (colonne « Votre valeur »)
| Élément | Référence | NeoLink (maquette) |
|---|---|---|
| Domaine | neolink.local | neolink.intra |
| LAN | 192.168.1.0/24 | 192.168.174.0/24 |
| SRV-AD | 192.168.1.10 | SRVDC1 192.168.174.11 |
| PC-01 | 192.168.1.100 | PC01 192.168.174.20 |
| Pare-feu côté LAN | 192.168.1.254 | 192.168.174.254 |
| VISITEURS | 192.168.99.0/24 | 192.168.99.0/24 (DHCP .100-.199) |
| Pare-feu côté VISITEURS | 192.168.99.1 | 192.168.99.1 |
| WAN (NAT) | à relever | 192.168.122.88 (NAT libvirt, DNS 192.168.122.1) |

pfSense CE 2.9.2 (VM FW02, KVM). Cartes : vtnet0 WAN (NAT), vtnet1 LAN, vtnet2 VISITEURS.

## Règles (ordre de lecture, la première qui correspond s'applique)
| N° | Interface | Action | Source | Destination | Port | Description |
|---|---|---|---|---|---|---|
| 1 | LAN | Pass | ADMIN_LAB (hôte KVM) | Pare-feu | 22, 443 | Administration de la maquette (hors cahier des charges) |
| 2 | LAN | Pass | SRV_AD | Adresse LAN pare-feu | 443 | E5 Console réservée à SRV-AD |
| 3 | LAN | Pass | SRV_AD | Adresse LAN pare-feu | 53 | E2 SRV-AD résout via le pare-feu |
| 4 | LAN | Block (log) | LAN | Pare-feu | * | E5 Console et services interdits aux autres postes |
| 5 | LAN | Pass | SRV_AD | * | ICMP echo request | E4 Ping Internet réservé à SRV-AD |
| 6 | LAN | Block (log) | LAN | * | ICMP | E4 Ping interdit aux postes |
| 7 | LAN | Block (log) | LAN | * | 53 | E2 DNS publics interdits |
| 8 | LAN | Block (log) | LAN | * | 853 | E2 DNS chiffré (DoT) interdit |
| 9 | LAN | Block (log) | LAN | SITES_INTERDITS | 80, 443 | E3 Sites interdits par la charte |
| 10 | LAN | Pass | LAN | * | 80, 443 | E1 Navigation web et mises à jour |
| 11 | LAN | Block (log) | LAN | * | * | Refus par défaut journalisé |
| 12 | VISITEURS | Pass | VISITEURS | Adresse VISITEURS pare-feu | 53 TCP/UDP | E6 DNS du pare-feu |
| 13 | VISITEURS | Block (log) | VISITEURS | Pare-feu | * | E5 Console interdite aux visiteurs |
| 14 | VISITEURS | Block (log) | VISITEURS | RESEAUX_PRIVES | * | E7 Aucun flux vers l'interne |
| 15 | VISITEURS | Pass | VISITEURS | * | 80, 443 | E6 Navigation web |
| 16 | VISITEURS | Block (log) | VISITEURS | * | * | Refus par défaut journalisé |

Alias : SRV_AD, ADMIN_LAB, SITES_INTERDITS (www.wikipedia.org, www.example.org), PORTS_WEB (80 443), PORTS_ADMIN, RESEAUX_PRIVES (RFC 1918).
La règle « Anti-Lockout » est désactivée (elle ouvrait la console à tout le LAN, contraire à E5).
Le DHCP des visiteurs est autorisé par des règles automatiques de pfSense.

## Feuille d'attaque
Poste de test : un « portable » Alpine (192.168.174.30 en siège, DHCP en visiteur), piloté par sa console.
PC01 n'a pas pu servir de poste de test : son service SSH avait disparu.
Heures du journal en UTC (heure de Paris = UTC + 1).

```
| grep nameserver
14:40:27 | L1 | E1 | Ouvrir www.debian.org            | passe  | CONFORME
14:40:33 | L2 | E3 | Ouvrir www.wikipedia.org         | bloque | CONFORME
14:40:39 | L3 | E3 | Ouvrir www.example.org           | bloque | CONFORME
14:40:45 | L4 | E2 | DNS public 9.9.9.9               | bloque | CONFORME
14:40:49 | L5 | E4 | Ping 9.9.9.9                     | bloque | CONFORME
14:40:53 | L6 | E5 | Console du pare-feu (LAN)        | bloque | CONFORME
| grep nameserver
14:41:13 | V1 | E6 | Adresse DHCP + www.debian.org    | passe  | CONFORME
14:41:18 | V2 | E7 | Ping SRV-AD                      | bloque | CONFORME
14:41:22 | V3 | E7 | RDP SRV-AD (3389)                | bloque | CONFORME
14:41:26 | V4 | E7 | Partage SRV-AD (445)             | bloque | CONFORME
14:41:30 | V5 | E5 | Console du pare-feu (VISITEURS)  | bloque | CONFORME
14:41:35 | V6 | E2 | DNS public 9.9.9.9               | bloque | CONFORME
```
**Défense : 12/12 flux conformes + descriptions + blocages journalisés = 14/14.**

Essais libres :
- **F1 (visiteur), DNS par HTTPS (DoH) vers cloudflare-dns.com:443 : PASSE.** C'est un contournement de E2, qui reste invisible au filtrage par ports.
- **F2 (siège), https://fr.wikipedia.org : BLOQUÉ.** L'alias résout www.wikipedia.org en adresses IP, et fr.wikipedia.org utilise la même IP (185.15.58.224). Tout Wikimedia est donc bloqué, ce qui est un effet de bord.

## Preuves dans le journal (Status > System Logs > Firewall)
```
Nov 30 13:38:57 UTC | 192.168.174.30 -> 192.168.174.254:443 | E5 - Console et services du pare-feu interdits aux autres postes
Nov 30 13:38:53 UTC | 192.168.174.30 -> 9.9.9.9:2196 | E4 - Ping vers Internet interdit aux postes
Nov 30 13:38:48 UTC | 192.168.174.30 -> 9.9.9.9:53 | E2 - DNS publics interdits (seul le resolveur du pare-feu sort)
Nov 30 13:40:36 UTC | 192.168.174.30 -> 172.66.157.237:443 | E3 - Sites interdits par la charte (wikipedia, example.org)
Nov 30 13:40:29 UTC | 192.168.174.30 -> 185.15.58.224:443 | E3 - Sites interdits par la charte (wikipedia, example.org)
Nov 30 13:41:28 UTC | 192.168.99.100 -> 192.168.99.1:443 | E5 - Visiteurs : console et services du pare-feu interdits
Nov 30 13:41:16 UTC | 192.168.99.100 -> 192.168.174.11:2267 | E7 - Visiteurs : aucun flux vers le reseau interne
Nov 30 13:41:32 UTC | 192.168.99.100 -> 9.9.9.9:53 | VISITEURS - Tout le reste est refuse (refus par defaut journalise)
```

## Réponses aux questions
**Q1.** Par défaut, la console met le LAN en **192.168.1.1/24**, avec un **serveur DHCP actif**. Si la carte 2 avait été branchée tout de suite, deux problèmes seraient apparus :
- un DHCP pirate sur le réseau de la maquette, qui distribue de mauvaises adresses, passerelles et DNS (les postes en DHCP perdent le domaine) ;
- une adresse dans un autre réseau que le plan de la maquette.

**Q2.** En mode résolveur, pfSense interroge lui-même les serveurs racine. Or un réseau d'école ou d'entreprise bloque souvent ce trafic (requêtes DNS sortantes vers des serveurs quelconques). En mode **transfert**, il envoie ses requêtes au DNS reçu par DHCP sur le WAN, ici **192.168.122.1**. On le voit dans « System > General Setup » (serveurs DNS hérités du DHCP du WAN) et dans « Status > Interfaces > WAN ».
Problème rencontré : ce DNS amont supprime les signatures DNSSEC, ce qui provoquait des SERVFAIL. La validation DNSSEC a donc été désactivée.

**Q3.** Changements effectués :
- SRVDC1 : passerelle 192.168.174.254, redirecteurs DNS 192.168.174.254 ;
- PC01 : passerelle 192.168.174.254, IP fixe ;
- VM : 3 cartes pour pfSense (NAT, LAN, VISITEURS) et une 2e carte pour PC01 sur VISITEURS, débranchée.

On n'a **pas** touché au **DNS des postes (= SRV-AD)**, qui est indispensable au domaine. Si PC01 recevait le pare-feu comme DNS, il ne trouverait plus les enregistrements SRV de neolink.intra (_ldap._tcp.dc._msdcs). Résultat : plus de localisation du contrôleur de domaine, d'ouverture de session domaine, de GPO ni de partages \\neolink.intra.

**Q4.** `tracert -d 9.9.9.9` montre :
1. 192.168.174.254, le pare-feu (LAN) ;
2. 192.168.122.1, la passerelle NAT de l'hyperviseur (WAN) ;
3. ensuite la box ou le réseau de l'hôte, puis Internet.

**Q5.** Dans « Diagnostics > States », on ne voit **que** le ping vers 9.9.9.9, pas celui vers SRV-AD : deux machines du même LAN se parlent directement, sans passer par le pare-feu. Le pare-feu ne protège donc **rien à l'intérieur du LAN** (un poste compromis atteint librement SRV-AD). Il faudrait segmenter, avec des VLAN serveurs et postes séparés par le pare-feu.

**Q6.** Règles par défaut :
- WAN : aucune règle, donc tout est bloqué en entrée, plus le blocage RFC 1918 et bogons ;
- LAN : « Default allow LAN to any », donc **tout est permis**. C'est contraire au cahier des charges (DNS publics, ping, sites interdits possibles) ;
- VISITEURS : aucune règle, donc tout est bloqué.

La règle **Anti-Lockout** garantit l'accès à la console depuis le LAN, pour ne pas s'enfermer dehors. Elle doit être désactivée pour respecter E5, après avoir créé la règle SRV-AD.

**Q7.** La règle est créée sur l'onglet **VISITEURS**, parce que pfSense filtre le trafic **à l'entrée** de l'interface où il arrive. Le trafic visiteur entre par OPT1, pas par le WAN ni par le LAN.
Les réponses reviennent grâce au **filtrage à états (stateful)** : l'état créé à l'aller autorise automatiquement le retour.

**Q8.** Sans filtrage, tout aboutit : web, ping, RDP et SMB vers SRV-AD, console, DNS public. Un essai peut échouer à cause de la **machine cible** et non du pare-feu, par exemple RDP sur SRV-AD si le Bureau à distance est désactivé, ou à cause du pare-feu Windows. La preuve : le journal pfSense montre ce flux en **pass**, alors que le poste reçoit un refus.

**Q9.** Non : les règles « pass » ne sont **pas journalisées** par défaut. Pour prouver un flux autorisé, il faut cocher « Log packets that are handled by this rule » sur les règles pass, ou envoyer les journaux vers un syslog distant pour les conserver.

**Q10.** Voir le tableau des règles. Deux ordres qu'on ne peut pas inverser :
- **règle 9 avant règle 10** : si on autorise le web avant de bloquer les sites interdits, Wikipedia passe et E3 est violée ;
- **règle 2 avant règle 4** : si on bloque tout l'accès au pare-feu avant d'autoriser SRV-AD, on perd la console et E5 n'est plus respectée.

**Q11.** Le flux **HTTPS (443) autorisé** permet de contourner E2, avec le DNS par HTTPS (essai F1 réussi). Il permettrait aussi un proxy ou un VPN sur 443 pour contourner E3.
Conclusion : un filtrage par ports ne voit pas le **contenu**. Il faut ajouter un proxy filtrant (inspection TLS), du filtrage DNS ou de catégories, et bloquer les résolveurs DoH connus.

**Q12.** Écarts sur notre maquette :
- aucun écart sur les 12 flux ;
- F1 (DoH) est un **contournement**, qui vient d'une **règle trop large** (443 vers n'importe où) et non d'un mauvais ordre ;
- le journal ne montre pas ce flux, puisque les pass ne sont pas journalisés (voir Q9).

**Q13.** Oui, le DoH (F1) a réussi alors que les règles respectent la lettre du cahier des charges. Pour le bloquer, il faudrait :
- un alias des résolveurs DoH publics, bloqué ;
- ou un proxy avec inspection TLS (certificat de l'entreprise sur les postes).

Le coût : maintenance des listes, matériel, sites qui cassent, enjeux de confidentialité et de RGPD à expliquer aux salariés dans la charte.

**Q14.** Documentation :
- chaque règle a une description qui commence par l'exigence (E1 à E8) ;
- les alias sont nommés ;
- un tableau « n° / interface / action / source / destination / port / pourquoi » figure dans le dossier ;
- la configuration XML est exportée et versionnée.

Sur la cartographie : le pare-feu et ses 3 interfaces avec leurs adresses, la zone VISITEURS et son DHCP, les flux autorisés entre zones, et le fait que le LAN reste un seul réseau non segmenté.

## Avant de partir
- Configuration exportée : `sauvegardes/pfsense-fw01-config-20261130.xml`. Elle contient le hash du mot de passe admin, donc à ne pas diffuser.
- Instantanés `avant-boucle5` de SRVDC1 et PC01 pris avant les modifications.
- Pas de règle TEMPORAIRE en place.
- Scripts : `scripts/52-pfsense-workshop.php`, `53-srvdc1-pfsense.ps1`, `54-pc01-pfsense.ps1`.

## DMZ sur pfSense (ajout du 01/12/2026, script 59-pfsense-dmz.php)

- Interface OPT2 = **DMZ**, vtnet3, 172.16.0.254/24. Serveur WEB01 (Alpine + nginx HTTPS) en 172.16.0.10.
- Redirection de port (NAT) : WAN:443 vers 172.16.0.10:443, avec la règle WAN associée.
- « Block private networks » est désactivé sur le WAN, parce que l'« Internet » du labo est le NAT libvirt en 192.168.122.0/24, une plage privée. En production, on le laisse activé.

| Règle DMZ (dans l'ordre) | Action |
|---|---|
| DMZ → pare-feu, 53 TCP/UDP (DNS) | pass |
| DMZ → pare-feu (console, services) | block + log |
| DMZ → RESEAUX_PRIVES (LAN, VISITEURS) | block + log |
| DMZ → Internet 80/443 (mises à jour) | pass |
| Tout le reste | block + log |

| Test | Attendu | Obtenu |
|---|---|---|
| Internet (hôte) → https://192.168.122.88 | page WEB01 | HTTP 200 ✅ |
| WEB01 → SRVDC1:445 (SMB) | bloqué | bloqué, journalisé ✅ |
| WEB01 → PC01:3389 (RDP) | bloqué | bloqué ✅ |
| WEB01 → VISITEURS 192.168.99.1:22 | bloqué | bloqué ✅ |
| WEB01 → GUI pfSense 172.16.0.254:443 | bloqué | bloqué ✅ |
| WEB01 → Internet HTTPS (mises à jour) | autorisé | OK ✅ |
| WEB01 → Internet SSH 22 | bloqué | bloqué, journalisé ✅ |

Conclusion : si WEB01 est piraté, l'attaquant reste enfermé dans la DMZ et ne peut pas rebondir vers l'AD ni vers les postes.

## Vérification finale (07/12/2026)
- 24 règles relues sur fw01 (pfSense CE 2.9.2, VM FW02). Les règles `SUP -` de la boucle 6 (SNMP et ping depuis SRV-SUP) sont placées entre la règle 3 et le blocage LAN → pare-feu. La numérotation ci-dessus est celle de la boucle 5.
- Deux corrections, d'après le corrigé (`scripts/66-pfsense-corrections.php`) :
  - DNS du pare-feu en **TCP et UDP** pour VISITEURS et DMZ (une réponse longue repasse en TCP) ;
  - le ping de SRV-AD limité à **echo request** (au lieu de tout ICMP).
- Anti-lockout toujours désactivé, aucune règle TEMPORAIRE, redirection WAN:443 → WEB01 en place.
- Nouvelle sauvegarde de la configuration : `sauvegardes/pfsense-fw01-config-20261207.xml` (contient le hash du mot de passe admin, à ne pas diffuser).

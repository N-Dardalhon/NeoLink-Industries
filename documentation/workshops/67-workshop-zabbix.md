# Boucle 6 – Workshop Supervision et SNMP (Zabbix 7.0 dans Docker)

> Mesures et tests refaits sur la maquette le 07/12/2026.
> Scripts : `scripts/60-zabbix/compose.yaml`, `61-pfsense-snmp.php`, `62-zabbix-config.py`, `63-srvdc1-zabbix.ps1`, `64-srvdc1-heure.ps1`.

## Plan d'adressage (colonne « Votre valeur »)
| Élément | Référence | NeoLink (maquette) |
|---|---|---|
| Domaine | neolink.local | neolink.intra |
| LAN | 192.168.1.0/24 | 192.168.174.0/24 |
| SRV-AD | 192.168.1.10 | SRVDC1 192.168.174.11 |
| PC-01 | 192.168.1.100 | PC01 192.168.174.20 |
| Pare-feu fw01 (LAN) | 192.168.1.254 | 192.168.174.254 (VM FW02, pfSense CE 2.9.2) |
| SRV-SUP | 192.168.1.20 | 192.168.174.25 (Ubuntu 24.04, 2 vCPU, 2 Go, 30 Go) |
| Interface web Zabbix | http://192.168.1.20:8080 | http://192.168.174.25:8080 |
| Communauté SNMP fw01 | à choisir, pas public | 16 caractères aléatoires (dans `identifiants.txt`, non diffusé) |
| Utilisateur SNMPv3 | zbxsup | zbxsup, SHA + AES |

Écarts assumés : SRV-SUP créée depuis l'image cloud Ubuntu 24.04 (cloud-init), compte `supadmin`, 2 Go de RAM (hôte de 14 Go).
L'heure de SRV-SUP vient de SRVDC1 (NTP, `RootDistanceMaxSec=30`, car l'horloge locale de Windows annonce une grande dispersion et timesyncd la refusait sinon).
Il n'y a pas de VMware Tools : sous KVM, c'est le contrôleur de domaine qui sert de source de temps.

## Ce qui est en place (vérifié le 07/12/2026)
| Point de contrôle | Constat |
|---|---|
| Conteneurs | 4 démarrés : `zabbix-postgres-server-1`, `zabbix-zabbix-server-1` (10051), `zabbix-zabbix-web-1` (8080), `intranet` (80) |
| Persistance | volume `zabbix_zbx-db` → `/var/lib/docker/volumes/zabbix_zbx-db/_data` ; `.env` en 600 (root) |
| Interface web | HTTP 200 sur :8080, mot de passe Admin changé |
| SNMP du pare-feu | v2c lecture seule, communauté non publique, écoute **192.168.174.254:161 seulement** (LAN), modules MibII, PF, Host Resources (+ UCD) |
| Règles pfSense | `SUP - SNMP` (UDP 161) et `SUP - ping` (echo request) depuis l'alias `SRV_SUP`, **avant** le blocage LAN → pare-feu |
| SNMP v3 sur SRV-SUP | `snmpget -v3 -l authPriv` OK ; `rocommunity` commentés ; v2c `public` → timeout |
| Agent de SRVDC1 | service « Zabbix Agent 2 » démarré, règle pare-feu TCP 10050, pastille ZBX verte, journal 4625 reçu |
| Découverte | services (DNS, NTDS, Netlogon, Kdc, DFSR…), disque C:, 4 interfaces de fw01 découverts |
| Ajouts | scénario web « Intranet » + déclencheur High ; élément eventlog 4625 + déclencheur Average |
| Tableau de bord | « NeoLink » : problèmes, disponibilité des machines, trafic WAN de fw01 |
| Hôte « Zabbix server » | modèle « Linux by Zabbix agent » retiré le 07/12 (Q10), il ne reste que « Zabbix server health » |

## Réponses aux questions

**Q1.** Sur SRV-SUP : **4 images** (`postgres:16-alpine`, `zabbix/zabbix-server-pgsql:alpine-7.0-latest`, `zabbix/zabbix-web-nginx-pgsql:alpine-7.0-latest`, `nginx:alpine`) et **4 conteneurs** (les 3 du fichier Compose + `intranet`).
- Une **image** est un modèle figé en lecture seule (système de fichiers + commande de démarrage).
- Un **conteneur** est une instance de l'image en cours d'exécution, avec ses processus, son adresse IP et sa propre couche modifiable.

Pour un second site web : un second `docker run` sur la même image `nginx:alpine`, avec un autre nom, un autre port publié (`-p 8081:80`) et un autre dossier (`-v /srv/site2:/usr/share/nginx/html:ro`). Rien à télécharger.

**Q2.** Ports publiés :
- **8080** : interface web (nginx du conteneur web) ;
- **10051** : serveur Zabbix, qui reçoit les données des agents en mode actif (journal 4625 de SRVDC1) ;
- **80** : l'intranet (conteneur lancé à part).

PostgreSQL (5432) n'est **pas publié** : seuls le serveur et le frontal web l'utilisent, dans le réseau interne `zabbix_default` (172.18.0.0/16) créé par Compose. Le publier exposerait la base à tout le LAN. Ils la trouvent par le **DNS interne de Docker** : le nom du service `postgres-server` (variable `DB_SERVER_HOST`) est résolu en adresse du conteneur, qui peut changer à chaque recréation.

**Q3.** La configuration et l'historique sont dans la base PostgreSQL, donc dans le volume nommé **`zabbix_zbx-db`** (`/var/lib/docker/volumes/zabbix_zbx-db/_data`).
- `docker compose down` puis `up -d` : on ne perd **rien**, seuls les conteneurs et le réseau sont recréés.
- `down -v` supprime aussi le volume : hôtes, modèles et historique sont perdus.
- La page de l'intranet est dans **/srv/intranet** sur SRV-SUP, montée en lecture seule.

À sauvegarder : le volume, `/srv/intranet` et `/opt/zabbix` (compose.yaml, .env).

**Q4.** Mesuré : web 76 Mo, serveur 79 Mo, PostgreSQL 143 Mo, intranet quelques Mo. SRV-SUP utilise environ **590 Mo** sur 1,9 Go.
- Les conteneurs **partagent le noyau** de SRV-SUP : leurs processus sont visibles avec `ps aux` sur l'hôte. Une VM a son propre noyau et son matériel virtuel.
- Avantages : léger (une VM par composant coûterait 1 à 2 Go chacune), démarrage en secondes, déploiement reproductible et décrit dans un fichier versionnable.
- Inconvénients : isolation plus faible (une faille du noyau touche tous les conteneurs), Linux seulement, et qui pilote Docker est root sur l'hôte. Les volumes sont à sauvegarder et à superviser.

**Q5.** `1.3.6.1.2.1.1.5.0` se décompose ainsi :
- `1.3.6.1` = iso.org.dod.internet ;
- `2.1` = mgmt.mib-2 ;
- `1` = groupe *system* ;
- `5` = *sysName* ;
- `0` = instance d'un objet simple (une seule valeur).

`ifDescr` (1.3.6.1.2.1.2.2.1.2) est une **colonne du tableau ifTable** : une ligne par interface, et le dernier nombre est l'**ifIndex**, le même dans toutes les colonnes.

Relevé : **1 = vtnet0 (WAN), 2 = vtnet1 (LAN), 3 = vtnet2 (VISITEURS), 4 = vtnet3 (DMZ)**, puis enc0, lo0, pflog0, pfsync0. `ifOperStatus` vaut 1 pour les 4 cartes et pour lo0, et 2 pour enc0, pflog0 et pfsync0.

**Q6.** Mesure sur ifHCInOctets.2 (LAN), à 10 s d'intervalle : 122 569 puis 125 839 octets, soit (125 839 − 122 569) × 8 / 10 = **2,6 kbit/s** (trafic de supervision seul). La méthode est la même avec 30 s.
- Un compteur ne fait que croître : il faut la valeur et l'heure précédentes pour calculer un débit. Zabbix applique « Change per second » puis × 8.
- Au redémarrage du pare-feu, le compteur repart de 0 : la différence est négative et Zabbix l'écarte.
- Un compteur 32 bits déborde après 4 Go (moins de 6 min à 100 Mbit/s), d'où les compteurs 64 bits (`ifHC…`).

En `-v1`, la norme interdit le type Counter64, qui n'existe qu'à partir de SNMP v2. Observé : l'agent **bsnmpd** de pfSense répond quand même (`Counter64: 125839`), ce qui n'est pas conforme à la norme. Un équipement strict renverrait `noSuchName` : superviser des débits demande la v2c au minimum.

**Q7.** Avec la communauté `public` : **« Timeout: No Response »**. En v1/v2c, l'agent ignore sans répondre une requête dont la communauté est fausse. Répondre par une erreur confirmerait qu'un agent écoute. Il incrémente seulement `snmpInBadCommunityNames`.

Conséquence pour le dépannage : une mauvaise communauté et un flux bloqué donnent le même symptôme.

Avec `public` sur toutes les interfaces, n'importe qui lit gratuitement :
- la version du système ;
- les interfaces, les routes et la table ARP (donc les machines présentes) ;
- les processus.

C'est une reconnaissance complète. Sur Internet, l'agent sert aussi à des attaques par amplification.

**Q8.** Captures réelles :
- **v2c** : `{ SNMPv2c C="<communauté en clair>" { GetRequest .1.3.6.1.2.1.1.5.0 } }` puis la réponse `="fw01.neolink.intra"`. La communauté, les OID et les valeurs sont en clair.
- **v3 authPriv** : `{ SNMPv3 { F=apr } { USM B=6 T=7 U="zbxsup" } { ScopedPDU [!scoped PDU]c6_33_85_… } }`. Restent lisibles la version, le nom d'utilisateur, l'identifiant de l'agent (engineID), les compteurs de boot et de temps, et les drapeaux (auth+priv). Les OID et les valeurs sont **chiffrés** (AES). Le message est authentifié par HMAC-SHA, aucun mot de passe ne circule, et un message rejoué hors de sa fenêtre de temps est refusé.

pfSense (bsnmpd) ne propose pas la v3. Ce qui compense :
- l'accès en **lecture seule** ;
- l'écoute sur le **LAN seulement** ;
- la règle qui n'autorise UDP 161 **que depuis SRV_SUP** ;
- une communauté longue et aléatoire.

Risque restant : la communauté passe en clair sur le LAN, donc quelqu'un qui écoute ou usurpe une adresse peut la lire. Pistes : un VLAN d'administration, ou le paquet NET-SNMP de pfSense, qui gère la v3.

**Q9.** Ce sont les **traps** (v1, v2c, v3) et les **informs** (v2c, v3) : l'équipement envoie de lui-même un message sur **UDP 162** (interface qui tombe, redémarrage, échec d'authentification).

Limites :
- en UDP, une trap n'a pas d'accusé de réception et peut se perdre ;
- surtout, une machine éteinte ou figée n'envoie rien, et le silence ressemble à « tout va bien ».

L'interrogation régulière, avec des alertes sur l'absence de données, reste indispensable. Les traps la complètent (conteneur `zabbix-snmptraps`).

**Q10.** L'hôte « Zabbix server » a une interface agent sur **127.0.0.1**. Dans un conteneur, 127.0.0.1 désigne le conteneur lui-même, et aucun agent n'y tourne. Il était indisponible depuis le 03/12, avec un problème permanent.

Correction faite le 07/12 : modèle « Linux by Zabbix agent » retiré (*Unlink and clear*). On garde « Zabbix server health » (files d'attente, caches, processus internes). SRV-SUP, la machine, est déjà supervisée par son propre hôte en SNMP v3.

**Q11.** Méthode par machine :

| Machine | Méthode | Pourquoi |
|---|---|---|
| fw01 | SNMP v2c + ICMP | Équipement réseau, SNMP est le standard, et rien n'est installé sur le pare-feu (S4). La v3 n'est pas proposée par bsnmpd. |
| SRV-SUP | SNMP v3 authPriv (« Linux by SNMP », qui contient déjà les éléments ICMP) + scénario web | net-snmp gère la v3 (authentification et chiffrement). |
| SRVDC1 | Agent Zabbix 2 + ICMP | L'agent voit les services, les journaux d'événements et les compteurs de performance. Le service SNMP de Windows est obsolète, ne fait que v1/v2c et ne voit ni les journaux ni l'état fin des services. |

Pas d'agent sur le pare-feu : ce serait un logiciel de plus sur l'équipement de sécurité, pour des informations que SNMP donne déjà. Le ping tranche une autre question : la machine est-elle seulement joignable ?

Trafic WAN de fw01 (« Interface [vtnet0(WAN)]: Bits received ») : affiché en **bps**, calculé à partir de `ifHCInOctets` avec les prétraitements **Change per second** puis **Custom multiplier 8**. C'est le calcul fait à la main en Q6.

**Q12.**
- Le contrôle du port 80 est de la **supervision technique** : quelque chose répond.
- Le scénario web est de la **supervision fonctionnelle** : il demande la page, vérifie le code 200 et le texte « Intranet NeoLink », comme un utilisateur. Il voit une page de maintenance, une page par défaut après un mauvais déploiement, une erreur 500 ou un contenu vide, alors que le port reste ouvert (incident I7).
- Le contrôle du port est plus léger et localise la panne : port fermé = conteneur ou service arrêté (I6) ; port ouvert mais page fausse = application ou contenu (I7).

**Q13.** Couverture du cahier des charges :

| Exig. | Hôte | Méthode | Déclencheur | Sévérité |
|---|---|---|---|---|
| S1 | les trois | ICMP, agent, SNMP | Unavailable by ICMP ping ; Zabbix agent is not available (SRVDC1) ; No SNMP data collection (fw01, SRV-SUP) | High, Average, Warning |
| S2 | SRVDC1 | agent (découverte des services) | « DNS », « NTDS », « Netlogon », « Kdc », « DFSR » … is not running | Average |
| S3 | SRVDC1 | agent | FS [C:]: Space is low (> 80 %) puis critically low (> 90 %) ; High CPU utilization ; High memory utilization | Warning, Average |
| S4 | fw01 | SNMP v2c | Interface vtnetX(…): Link down, pour WAN, LAN, VISITEURS, DMZ ; trafic en dernières données et sur le tableau de bord | Average |
| S5 | fw01, SRV-SUP | configuration | aucun déclencheur : exigence de configuration | – |
| S6 | SRV-SUP | scénario web | Intranet NeoLink : page indisponible ou incorrecte (ajouté) | High |
| S7 | SRVDC1 | agent actif, journal Sécurité | SRVDC1 : ouvertures de session refusees en serie (ajouté, ≥ 3 × 4625 en 5 min) | Average |
| S8 | tous | – | noms explicites, sévérités adaptées, tableau de bord NeoLink | – |

**S5** ne se surveille pas par un déclencheur. Elle se vérifie par une revue de configuration : page SNMP de pfSense, règles `SUP -`, `snmpd.conf` et les tests de ce document (`public` → timeout). Piste : surveiller `snmpInBadCommunityNames` (1.3.6.1.2.1.11.4.0) sur fw01. **S6** et **S7** ne sont couvertes que par les ajouts manuels : les modèles ignorent l'intranet et la politique de sécurité de NeoLink.

## Partie 4 – Pannes I1 à I8 (provoquées le 07/12/2026 avec les commandes du catalogue)

Il n'y avait pas de binôme voisin : les pannes ont été lancées depuis l'hôte, puis retrouvées **uniquement dans Zabbix** (Monitoring › Problems).
Les équivalents KVM des actions VMware sont :
- I4 : `virsh domif-setlink FW02 vnet11 down`, équivalent de « Network Adapter 3 › Disconnect » ;
- I5 : `virsh suspend` / `resume`, équivalent de « Pause » / « Unpause ».

PC01 n'étant pas démarrée, I3 est lancé sur SRVDC1 vers sa propre adresse LAN (`net use \\192.168.174.11\IPC$`). Les événements 4625 sont les mêmes.

| N° | Hôte | Panne (heure) | Problème affiché dans Zabbix | Sév. | Début | Délai de détection | Remise en état → résolu |
|---|---|---|---|---|---|---|---|
| I1 | SRVDC1 | `Stop-Service DNS` (14:28:13) | « DNS » (Serveur DNS) is not running | Average | 14:30:45 | **2 min 32** | `Start-Service DNS` 14:34:58 → 14:35:45 |
| I2 | SRVDC1 | `fsutil` : 2 Go libres (14:28:14) | FS [Windows(C:)]: Space is critically low (used > 90 %) | Average | 14:34:11 | **5 min 57** | `Remove-Item C:\remplissage.bin` 14:35:00 → 14:35:11 |
| I3 | SRVDC1 | 3 × `net use … NEOLINK\intrus` (14:28:18) | SRVDC1 : ouvertures de session refusees en serie | Average | 14:28:50 | **32 s** | rien ; fermé à la main après analyse (14:42:30) |
| I4 | fw01 | carte VISITEURS débranchée (14:28:18) | **rien avec le modèle** (voir Q14) | – | – | **non détecté** | – |
| I4 bis | fw01 | rejoué après correction (14:31:55) | fw01 : interface VISITEURS (vtnet2) hors service | Average | 14:32:53 | **58 s** | carte rebranchée 14:35:01 → 14:35:53 |
| I5 | fw01 | VM en pause 4 min (14:36:10) | ICMP Ping: Unavailable by ICMP ping | High | 14:38:31 | **2 min 21** | reprise 14:40:10 → 14:40:31 |
| I6 | SRV-SUP | `docker stop intranet` (14:28:18) | Intranet NeoLink : page indisponible ou incorrecte | High | 14:29:01 | **43 s** | `docker start intranet` 14:35:01 → 14:36:01 |
| I7 | SRV-SUP | page remplacée par « Maintenance » (14:36:09) | Intranet NeoLink : page indisponible ou incorrecte | High | 14:37:01 | **52 s** | page recréée 14:40:10 → 14:41:01 |
| I8 | SRV-SUP | `systemctl stop snmpd` (14:28:19, arrêt effectif 14:29:20*) | Linux: No SNMP data collection | Warning | 14:34:53 | **5 min 33** | `systemctl start snmpd` 14:35:02 → 14:35:53 |

\* snmpd a été relancé 13 secondes (14:29:07 à 14:29:20) pour la capture de la question 8. Le délai d'I8 se compte donc depuis 14:29:20.

Bruit relevé pendant la manche :
- « StateRepository is not running » sur SRVDC1. C'est un service à la demande, donc un faux positif. Il a été exclu de la découverte des services (macro `{$SERVICE.NAME.NOT_MATCHES}`) et son déclencheur découvert a été désactivé.
- « Linux: High CPU utilization » sur SRV-SUP à 14:35:03, juste après le redémarrage de snmpd. La première valeur de charge après l'interruption est aberrante, et c'est la seule des 5 dernières minutes. Le problème s'est résolu seul en 54 s.

**Résultat : les 8 incidents du catalogue sont retrouvés dans Zabbix**, après une correction pour I4.

**Q14.** Incident non retrouvé : **I4, au premier essai**. La cause est un **seuil inadapté**.
- Le déclencheur du modèle « Interface …: Link down » teste `ifOperStatus = 2` (down).
- Sous KVM, la carte virtio débranchée remonte **5 (dormant)** : l'élément est bien collecté (valeur 5 à 14:28:53), mais aucun problème ne se lève.
- Correction : un déclencheur par interface `last(/fw01/net.if.status[N])<>1` (« fw01 : interface … hors service », Average), ajouté dans `62-zabbix-config.py`. Rejoué, I4 est détecté en 58 s.

Sous VMware, une carte déconnectée donne en principe 2 et le modèle suffit. La leçon : **toujours tester un déclencheur en provoquant la panne**.

Distinguer I6 de I7, qui lèvent le même problème : on lit le dernier message d'erreur du scénario (élément `web.test.error[Intranet]`, dernières données de SRV-SUP) :
- I6 : `Failed to connect to 192.168.174.25:80 … Could not connect to server`. Le port est fermé, le conteneur est arrêté.
- I7 : `required pattern "Intranet NeoLink" was not found`. Le serveur répond mais le contenu est faux.

Pendant I5, seul le ping lève un problème. La pause de 4 minutes est plus courte que le délai SNMP de 5 minutes, donc il n'y a pas de second problème « No SNMP data » à confondre.

**Q15.** Délai de détection = intervalle de collecte × nombre de valeurs exigées, plus le délai de disponibilité de l'interface :

| Incident | Délai | Explication |
|---|---|---|
| I3 | 32 s | Journal lu en **agent actif**, envoyé dès l'écriture de l'événement. |
| I6, I7 | 43 s et 52 s | Le scénario web tourne toutes les minutes, et `last()` suffit. |
| I4 bis | 58 s | Collecte SNMP toutes les minutes, `last()`. |
| I1 | 2 min 32 | Le service est lu toutes les minutes, et le déclencheur exige `min(…,#3)`, soit **3 valeurs** de suite. |
| I5 | 2 min 21 | ICMP ping toutes les minutes, le déclencheur exige 3 échecs consécutifs (`max(…,#3)=0`). |
| I8 | 5 min 33 | `{$SNMP.TIMEOUT}` = 5 min sans données SNMP. |
| I2 | 5 min 57 | `min(…,5m)>90` : le disque doit rester plein **5 minutes**. |

Réduire ces délais (intervalle de 30 s, `#1` au lieu de `#3`, timeout SNMP de 2 min) détecte plus vite, mais charge le serveur et les équipements, et crée de fausses alertes sur des coupures de quelques secondes. C'est un choix à justifier par la criticité du service : par exemple, garder 5 min pour le disque, et passer à 1 min pour le DNS de l'annuaire.

**Q16.** Durées affichées par Zabbix :

| Incident | Durée du problème |
|---|---|
| I1 | 5 min 00 |
| I2 | 1 min 00 |
| I3 | 13 min 40 (fermeture manuelle) |
| I4 bis | 3 min 00 |
| I5 | 2 min 00 |
| I6 | 7 min 00 |
| I7 | 4 min 00 |
| I8 | 1 min 00 |

Le délai entre la remise en état et la résolution va de 11 s (I2) à 60 s (I6).

- **Temps de détection** : de la panne à l'alerte (feuille du saboteur → début du problème). Ici de 32 s à 6 min.
- **Temps de rétablissement** : de l'alerte au retour à la normale, c'est-à-dire la durée du problème dans Zabbix.

En moyenne, on parle de **MTTD** et de **MTTR**.

Disponibilité = temps de service rendu / temps total. 99,9 % sur un mois autorise environ 43 min d'interruption. NeoLink peut :
- fixer un objectif par service (intranet, annuaire) ;
- le mesurer avec les services et SLA de Zabbix ;
- en rendre compte chaque mois ;
- justifier ses choix (second contrôleur de domaine, supervision plus fine, astreinte).

Sans supervision, on ne mesure que les plaintes.

**Q17.** Événements déjà supervisés, avec leur raison métier :
1. pare-feu injoignable (plus d'Internet pour personne) ;
2. plus de données SNMP du pare-feu ;
3. interface du pare-feu hors service (un réseau entier coupé) ;
4. filtrage pf arrêté (modèle pfSense : plus aucune protection) ;
5. SRVDC1 injoignable (plus d'ouverture de session) ;
6. agent de SRVDC1 muet ;
7. service DNS arrêté (plus de résolution, donc plus de domaine) ;
8. services de l'annuaire arrêtés (NTDS, Kdc, Netlogon) ;
9. DFSR arrêté (SYSVOL et GPO plus répliqués) ;
10. disque C: presque plein (l'annuaire et les partages s'arrêtent) ;
11. processeur ou mémoire saturés ;
12. ouvertures de session refusées en série (force brute) ;
13. intranet indisponible ou incorrect ;
14. disque de SRV-SUP presque plein (base et images Docker qui grossissent).

Manquent encore :
- la sauvegarde échouée (boucle 4) ;
- les blocages répétés du pare-feu (syslog vers SRV-SUP) ;
- le verrouillage de compte (4740) et l'ajout à un groupe d'administration (4728/4732) ;
- l'expiration des certificats (WEB01) ;
- l'état du VPN (boucle 8).

**Si SRV-SUP tombe, personne n'est prévenu.** Il faut surveiller le superviseur, par exemple avec une tâche planifiée sur SRVDC1 qui teste http://192.168.174.25:8080 et envoie un courriel (boucle 7 : scripts). Au-delà : un service externe à « battement de cœur », ou Zabbix en haute disponibilité.

# VPN des salariés nomades – OpenVPN sur pfSense (boucle 8)

Script : `87-pfsense-pki-vpn.php` · Résumé de la configuration : `openvpn-serveur.txt` · Profil client (sans clé) : `client-nomade.ovpn.exemple`

| Élément | Valeur |
|---|---|
| Type | Accès distant, authentification des utilisateurs (« Remote Access (User Auth) ») |
| Écoute | WAN, UDP 1194 (seule ouverture ajoutée sur le WAN) |
| Certificat du serveur | `fw01.neolink.intra`, signé par **NeoLink-CA** ; le client vérifie la chaîne, le nom et l’usage « authentification serveur » |
| Authentification | Compte de l’annuaire, en **LDAPS** vers SRVDC1 ; seuls les membres du groupe **GG_VPN** sont acceptés ; liaison par le compte de service `svc-vpn` (lecture seule) |
| Chiffrement | Canal de contrôle TLS 1.3 + `tls-crypt` ; données en AES-256-GCM |
| Clients | 10.30.0.0/24 (plan d’adressage du livrable 1), DNS SRVDC1, suffixe neolink.intra |
| Filtrage | Onglet OpenVPN : nomades → LAN autorisé et journalisé, tout le reste refusé |

## Tests réalisés le 15/12/2026
| Test | Résultat |
|---|---|
| Authentification de `claire.martin` (membre de GG_VPN) | **Acceptée** |
| Authentification de `julie.petit` (hors GG_VPN) | **Refusée** |
| Connexion depuis l’hôte (côté WAN, « Internet ») | Tunnel établi : `VERIFY OK … CN=NeoLink-CA`, `VERIFY X509NAME OK … CN=fw01.neolink.intra`, TLS 1.3, AES-256-GCM, adresse 10.30.0.2 |
| DNS, SMB (445) et LDAP (389) de SRVDC1 à travers le tunnel | Joignables ; états vus sur pfSense : `ovpns1 … 10.30.0.2 → 192.168.174.11` |
| Intranet en HTTPS à travers le tunnel | HTTP 200, certificat vérifié |

Sur la maquette, l’hôte est aussi branché sur le LAN : le profil client force donc SRVDC1 et SRV-SUP à passer par le tunnel (`route-nopull` + routes /32).

## Suite prévue
Certificat client par salarié (délivré par NeoLink-CA, révocable en cas de perte du portable) et double authentification ; VPN IPsec site à site avec l’atelier.

# PKI interne – NeoLink-CA (boucle 8)

| Élément | Valeur |
|---|---|
| Rôle | AD CS, **autorité de certification d’entreprise racine**, sur SRVDC1 (`scripts/powershell/86-pki-adcs.ps1`) |
| Nom | `CN=NeoLink-CA, O=NeoLink Industries, C=FR` |
| Clé | RSA 4096, SHA-256, fournisseur Microsoft Software Key Storage Provider |
| Validité | 10 ans (jusqu’au 15/12/2036) |
| Diffusion | Publiée dans l’AD : tous les postes du domaine lui font confiance automatiquement |

`NeoLink-CA.crt` est le certificat **public** de l’autorité (aucune clé privée dans le dépôt).

## Certificats émis (modèle « Serveur Web »)
| Certificat | Usage | Où |
|---|---|---|
| `intranet.neolink.intra` (+ `srv-sup.neolink.intra`) | HTTPS de l’intranet | Conteneur nginx de SRV-SUP (`scripts/bash/88-srvsup-intranet-https.sh`) |
| `fw01.neolink.intra` | Certificat du serveur OpenVPN | pfSense (`maquette/vpn/87-pfsense-pki-vpn.php`) |
| `SRVDC1.neolink.intra` | LDAPS (port 636), délivré automatiquement au contrôleur de domaine | SRVDC1 |

Détails (sujets, noms alternatifs, usages, dates) : `certificats-emis/details.txt`.

## Vérifications (15/12/2026)
- `openssl verify -CAfile NeoLink-CA.crt` : les deux certificats émis sont **OK**.
- Intranet : `curl https://intranet.neolink.intra` depuis un poste distant connecté au VPN → **HTTP 200, certificat vérifié** (aucun avertissement).
- pfSense joint l’AD en **LDAPS** : le certificat de SRVDC1 est validé grâce à NeoLink-CA, ajoutée au magasin de confiance de pfSense.

## Écart avec l’architecture cible
La cible prévoit une **racine hors ligne** et une **AC émettrice** en service. Sur la maquette, une seule AC d’entreprise racine porte les deux rôles, faute de ressources (RAM de l’hôte). Le portail public de la DMZ (WEB01) garde un certificat auto-signé : en production, il recevrait un certificat d’une AC publique.

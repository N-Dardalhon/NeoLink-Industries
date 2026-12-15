# Démonstration

| Fichier | Contenu |
|---|---|
| `scenario-video.md` | Scénario minute par minute de la vidéo filmée par le groupe (AD, GPO, fichiers, DHCP/DNS, pfSense, Zabbix, sauvegardes, PKI, VPN) |
| `generateur-video/` | Script qui fabrique la vidéo de secours (4 min 20, 1080p) à partir des sorties réelles relevées sur la maquette le 15/12/2026 (Pillow + GStreamer) |

Les vidéos sont trop lourdes pour le dépôt (80 Mo et plus) : elles sont déposées sur le Drive ou le SharePoint du groupe, avec le lien ajouté ici.

## Sauvegardes testées le 15/12/2026 (SRVDC1)
- Disque `NAS-SAUVEGARDES (S:)` de 40 Go, qui joue le NAS ; Sauvegarde Windows Server planifiée à 22 h (état du système et `C:\Partages`) : `scripts/powershell/89-sauvegardes-srvdc1.ps1`.
- Clichés instantanés de C: à 12 h et 17 h, les jours ouvrés (« Versions précédentes »).
- Fichier supprimé puis **restauré depuis un cliché** (`90-test-vss.ps1`) et **depuis la sauvegarde du NAS** (`92`, `93`) : contenu identique.
- Limite de la maquette : avec 2 Go de RAM, la sauvegarde de l'état du système lancée à la main n'a pas abouti dans un délai raisonnable ; la sauvegarde des fichiers et la restauration ont réussi.

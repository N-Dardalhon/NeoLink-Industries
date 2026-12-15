#!/bin/bash
# Sauvegarde de la base PostgreSQL de Zabbix (questions 19 et 20).
#  - dossier /var/backups/zabbix réservé à root (700) : le dump contient toute la configuration de Zabbix ;
#  - un fichier compressé daté par sauvegarde ; résultat noté dans /var/log/neolink-sauvegarde.log ;
#  - en cas d'échec : fichier incomplet supprimé, code de sortie 1 ;
#  - sinon : purge des sauvegardes de plus de 7 jours, notée PURGE dans le journal.
# Usage : sudo /opt/scripts/sauve-zabbix.sh   (planifié chaque jour à 2 h 30 dans la crontab de root)
set -u
# Sans pipefail, le code de « pg_dump | gzip » serait celui de gzip, qui réussit même si pg_dump échoue :
# une base arrêtée donnerait une « sauvegarde » vide notée OK.
set -o pipefail
umask 077

DOSSIER=/var/backups/zabbix
JOURNAL=/var/log/neolink-sauvegarde.log
COMPOSE=/opt/zabbix/compose.yaml
RETENTION=7
FICHIER="$DOSSIER/zabbix_$(date +%F_%H%M%S).sql.gz"

# journal NIVEAU MESSAGE : ligne datée, affichée et ajoutée au journal
journal() {
    echo "$(date '+%F %T') $1 $2" | tee -a "$JOURNAL"
}

mkdir -p "$DOSSIER"
chmod 700 "$DOSSIER"

if docker compose -f "$COMPOSE" exec -T postgres-server \
    pg_dump -U zabbix zabbix | gzip > "$FICHIER"; then
    journal OK "$FICHIER ($(du -h "$FICHIER" | cut -f1))"
else
    rm -f "$FICHIER"
    journal ERREUR "échec de la sauvegarde, fichier incomplet supprimé : $FICHIER"
    exit 1
fi

# Purge : plus de 7 jours (-mtime +7) ; -print donne le nom de chaque fichier supprimé, pour le journal
find "$DOSSIER" -name 'zabbix_*.sql.gz' -mtime +"$RETENTION" -print -delete | while read -r ancien; do
    journal PURGE "$ancien"
done
exit 0

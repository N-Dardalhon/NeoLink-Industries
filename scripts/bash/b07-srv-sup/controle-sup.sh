#!/bin/bash
# Contrôle de SRV-SUP (question 16) : traduction en Bash de Controle-SRVAD.ps1.
# Une ligne OK ou ALERTE par contrôle : les 4 conteneurs, l'espace libre de /, la page de l'intranet.
# Chaque ligne est affichée et ajoutée, datée, au journal. Code de sortie 1 s'il y a au moins une alerte.
# Usage : sudo /opt/scripts/controle-sup.sh   (docker et /var/log demandent les droits de root)
set -u

JOURNAL=/var/log/neolink-controle.log
CONTENEURS=(zabbix-postgres-server-1 zabbix-zabbix-server-1 zabbix-zabbix-web-1 intranet)
SEUIL_LIBRE=15                       # % minimum d'espace libre sur /
URL_INTRANET=http://localhost/

alertes=0

# resultat STATUT ÉLÉMENT DÉTAIL
# L'élément tient en deux mots (« conteneur intranet », « disque / », « page intranet ») :
# dans le journal, ce sont les champs 4 et 5, comptés à la question 18.
resultat() {
    local statut=$1 element=$2 detail=$3
    if [ "$statut" != "OK" ]; then
        alertes=$((alertes + 1))
    fi
    printf '%s %-6s %-35s %s\n' "$(date '+%F %T')" "$statut" "$element" "$detail" | tee -a "$JOURNAL"
}

# 1. Conteneurs : état « running » attendu
for c in "${CONTENEURS[@]}"; do
    etat=$(docker inspect -f '{{.State.Status}}' "$c" 2>/dev/null)
    if [ "$etat" = "running" ]; then
        resultat OK "conteneur $c" "$etat"
    else
        resultat ALERTE "conteneur $c" "${etat:-introuvable}"
    fi
done

# 2. Espace libre de / (df donne le pourcentage utilisé, par exemple « 23% »)
utilise=$(df --output=pcent / | tail -n 1 | tr -dc '0-9')
libre=$((100 - utilise))
if [ "$libre" -ge "$SEUIL_LIBRE" ]; then
    resultat OK "disque /" "$libre % libre (minimum $SEUIL_LIBRE %)"
else
    resultat ALERTE "disque /" "$libre % libre (minimum $SEUIL_LIBRE %)"
fi

# 3. Page de l'intranet : code HTTP 200 attendu (000 = pas de réponse)
code=$(curl -s -o /dev/null -m 5 -w '%{http_code}' "$URL_INTRANET")
if [ "$code" = "200" ]; then
    resultat OK "page intranet" "HTTP $code"
else
    resultat ALERTE "page intranet" "HTTP $code"
fi

echo "$alertes alerte(s)"
if [ "$alertes" -gt 0 ]; then
    exit 1
fi
exit 0

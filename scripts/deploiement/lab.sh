#!/usr/bin/env bash
# Pilotage des VM depuis Ubuntu
#   ./lab.sh ssh  SRVDC1 'commande'                       -> commande PowerShell sur la VM
#   ./lab.sh run  SRVDC1 scripts/02-annuaire.ps1 [-Param valeur ...]  -> copie + exécute un script
set -euo pipefail
L="$(cd "$(dirname "$0")" && pwd)"
declare -A IP=([SRVDC1]=192.168.174.11 [SRVDC2]=192.168.174.10 [PC01]=192.168.174.20)
declare -A USR=([SRVDC1]=Administrateur [SRVDC2]=Administrateur [PC01]=admin)
OPTS=(-i "$L/lab_key" -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR -o ConnectTimeout=5)
# -tt : un terminal est nécessaire aux cmdlets ServerManager ; on nettoie ensuite les codes d'affichage
clean() { sed -u -e 's/\x1b\[[0-9;?]*[A-Za-z]//g' -e 's/\r//g' -e 's/ *$//' -e 's/\x1b\]0;[^\x07]*\x07//g' | grep --line-buffered -v -E '^\s*$|^ *\[o+ *\]|Collecte des donn|^ +[0-9]+ %' || true; }
cmd=$1 vm=$2; shift 2
target="${USR[$vm]}@${IP[$vm]}"
case $cmd in
  ssh) ssh "${OPTS[@]}" "$target" "\$ProgressPreference='SilentlyContinue'; $*" 2>&1 | clean ;;
  run) script=$1; shift
       scp -q "${OPTS[@]}" "$L/$script" "$target:C:/Windows/Temp/$(basename "$script")"
       ssh -tt "${OPTS[@]}" "$target" "powershell -NoProfile -ExecutionPolicy Bypass -File C:\\Windows\\Temp\\$(basename "$script") $*" 2>&1 | clean ;;
esac

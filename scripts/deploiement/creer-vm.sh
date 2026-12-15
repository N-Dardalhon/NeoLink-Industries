#!/usr/bin/env bash
# Crée une VM Windows installée automatiquement sur le réseau neolink-lab (192.168.174.0/24)
# Usage : ./creer-vm.sh SRVDC1|SRVDC2|PC01
set -euo pipefail
L="$(cd "$(dirname "$0")" && pwd)"
source "$L/identifiants.txt"

case "${1:-}" in
  SRVDC1) IP=192.168.174.11; MAC=52:54:00:aa:74:11; DNS=192.168.174.2;  ISO=WS2022_fr.iso;   INDEX=2; RAM=3072; AUSER=Administrateur ;;
  SRVDC2) IP=192.168.174.10; MAC=52:54:00:aa:74:10; DNS=192.168.174.11; ISO=WS2022_fr.iso;   INDEX=2; RAM=2560; AUSER=Administrateur ;;
  PC01)   IP=192.168.174.20; MAC=52:54:00:aa:74:20; DNS=192.168.174.2;  ISO=W11LTSC_fr.iso;  INDEX=1; RAM=2560; AUSER=admin ;;
  *) echo "Usage: $0 SRVDC1|SRVDC2|PC01"; exit 1 ;;
esac
NAME=$1

LOCAL=""
if [ "$AUSER" = admin ]; then
  LOCAL="        <LocalAccounts><LocalAccount wcm:action=\"add\"><Name>admin</Name><Group>Administrateurs</Group><Password><Value>$ADMIN_PW</Value><PlainText>true</PlainText></Password></LocalAccount></LocalAccounts>"
fi

W="$L/unattend/$NAME"; mkdir -p "$W"
sed -e "s|@NAME@|$NAME|g" -e "s|@IP@|$IP|g" -e "s|@MAC@|${MAC//:/-}|g" -e "s|@DNS@|$DNS|g" \
    -e "s|@INDEX@|$INDEX|g" -e "s|@ADMINPW@|$ADMIN_PW|g" -e "s|@AUTOUSER@|$AUSER|g" \
    "$L/unattend/autounattend.template.xml" | awk -v l="$LOCAL" '{ if ($0 ~ /@LOCALACCOUNTS@/) print l; else print }' > "$W/autounattend.xml"
cp "$L/unattend/firstlogon.ps1" "$L/lab_key.pub" "$W/"
genisoimage -quiet -J -r -V UNATTEND -o "$L/disks/$NAME-unattend.iso" "$W"

virt-install --connect qemu:///system \
  --name "$NAME" --memory "$RAM" --vcpus 2 --cpu host-passthrough \
  --osinfo detect=off,require=off \
  --disk path="$L/disks/$NAME.qcow2",size=40,format=qcow2,bus=sata,boot.order=1 \
  --disk path="$L/iso/$ISO",device=cdrom,bus=sata,boot.order=2 \
  --disk path="$L/disks/$NAME-unattend.iso",device=cdrom,bus=sata \
  --network network=neolink-lab,model=e1000e,mac="$MAC" \
  --graphics spice --video qxl --sound none \
  --features hyperv.relaxed.state=on,hyperv.vapic.state=on,hyperv.spinlocks.state=on,hyperv.spinlocks.retries=8191 \
  --clock hypervclock_present=yes \
  --import --noautoconsole
echo "$NAME lancée ($IP). Suivi : virt-manager"

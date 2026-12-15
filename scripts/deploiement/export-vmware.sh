#!/usr/bin/env bash
# Exporte les VM du lab (KVM/libvirt) pour VMware Workstation : UNE ARCHIVE PAR VM, pour répartir la maquette
# sur plusieurs PC (ou tout ouvrir sur un seul). Chaque archive contient la VM (.vmx + .vmdk), un LISEZMOI.txt
# et la Documentation (sans secrets). Une archive NeoLink-Documentation.zip est faite à part.
# Usage : ./export-vmware.sh [dossier_sortie]     (défaut : ../export-collegues)
# Prérequis : VM éteintes. Les disques (propriété de root) sont lus via libvirt (pool « disks »).
set -euo pipefail
L="$(cd "$(dirname "$0")" && pwd)"
OUT="${1:-$(dirname "$L")/export-collegues}"
VMS=(FW02 WEB01 SRVDC1 SRV-SUP PC01)
W="$OUT/.travail"

# Segments LAN VMware : réseaux isolés (pas de DHCP VMware, pas d'IP côté hôte),
# reliés entre toutes les VM d'un même PC qui portent le même identifiant.
PVN_LAN="52 4e 4c 41 42 00 01 74-00 00 00 00 00 00 01 74"
PVN_DMZ="52 4e 4c 41 42 00 01 72-00 00 00 00 00 00 01 72"
PVN_VIS="52 4e 4c 41 42 00 00 99-00 00 00 00 00 00 00 99"

# --- Vérifications ---------------------------------------------------------
for vm in "${VMS[@]}"; do
  st=$(virsh -c qemu:///system domstate "$vm" 2>/dev/null || echo inconnu)
  case "$st" in "shut off"|fermé) ;; *) echo "ERREUR : $vm n'est pas éteinte ($st)"; exit 1 ;; esac
done

# --- Fonctions .vmx ----------------------------------------------------------
vmx_base() { # nom guestOS ram_Mo vcpus description
  cat <<EOF
.encoding = "UTF-8"
config.version = "8"
virtualHW.version = "16"
displayName = "$1"
annotation = "$5"
guestOS = "$2"
firmware = "bios"
memsize = "$3"
numvcpus = "$4"
cpuid.coresPerSocket = "1"
nvram = "$1.nvram"
pciBridge0.present = "TRUE"
pciBridge4.present = "TRUE"
pciBridge4.virtualDev = "pcieRootPort"
pciBridge4.functions = "8"
pciBridge5.present = "TRUE"
pciBridge5.virtualDev = "pcieRootPort"
pciBridge5.functions = "8"
pciBridge6.present = "TRUE"
pciBridge6.virtualDev = "pcieRootPort"
pciBridge6.functions = "8"
pciBridge7.present = "TRUE"
pciBridge7.virtualDev = "pcieRootPort"
pciBridge7.functions = "8"
vmci0.present = "TRUE"
hpet0.present = "TRUE"
floppy0.present = "FALSE"
usb.present = "TRUE"
mouse.vusb.enable = "TRUE"
mouse.vusb.useBasicMouse = "FALSE"
sata0.present = "TRUE"
sata0:0.present = "TRUE"
sata0:0.fileName = "$1.vmdk"
sata0:1.present = "TRUE"
sata0:1.deviceType = "cdrom-raw"
sata0:1.fileName = "auto detect"
sata0:1.autodetect = "TRUE"
sata0:1.startConnected = "FALSE"
EOF
}

vmx_nic() { # index modèle(e1000|e1000e) réseau(nat|lan|dmz|vis) mac
  local i=$1 id=""
  echo "ethernet$i.present = \"TRUE\""
  echo "ethernet$i.virtualDev = \"$2\""
  case $3 in
    nat) echo "ethernet$i.connectionType = \"nat\"" ;;
    lan) id=$PVN_LAN ;; dmz) id=$PVN_DMZ ;; vis) id=$PVN_VIS ;;
  esac
  if [ -n "$id" ]; then
    echo "ethernet$i.connectionType = \"pvn\""
    echo "ethernet$i.pvnID = \"$id\""
  fi
  echo "ethernet$i.addressType = \"static\""
  echo "ethernet$i.address = \"$4\""
  echo "ethernet$i.startConnected = \"TRUE\""
}

vmx() { # nom -> écrit le .vmx de la VM
  case $1 in
    SRV-SUP) vmx_base SRV-SUP ubuntu-64 2048 2 "Ubuntu Server 24.04 - supervision Zabbix 7.0 (Docker), SNMP v3, intranet. 192.168.174.25"
            vmx_nic 0 e1000 lan 00:50:56:2A:74:25 ;;
    FW02)   vmx_base FW02 freebsd12-64 1536 2 "pfSense CE 2.9.2 - pare-feu fw01. WAN em0 / LAN em1 192.168.174.254 / VISITEURS em2 192.168.99.1 / DMZ em3 172.16.0.254"
            vmx_nic 0 e1000 nat 00:50:56:2A:FE:11
            vmx_nic 1 e1000 lan 00:50:56:2A:FE:12
            vmx_nic 2 e1000 vis 00:50:56:2A:FE:13
            vmx_nic 3 e1000 dmz 00:50:56:2A:FE:14 ;;
    SRVDC1) vmx_base SRVDC1 windows2019srv-64 3072 2 "Windows Server 2022 - DC neolink.intra, DNS, fichiers. 192.168.174.11"
            vmx_nic 0 e1000e lan 00:50:56:2A:74:11 ;;
    PC01)   vmx_base PC01 windows9-64 2560 2 "Windows 11 LTSC - poste du domaine. LAN DHCP (reservation .20) + VISITEURS DHCP"
            vmx_nic 0 e1000e lan 00:50:56:2A:74:20
            vmx_nic 1 e1000e vis 00:50:56:2A:99:20 ;;
    WEB01)  vmx_base WEB01 otherlinux-64 384 1 "Alpine + nginx HTTPS - DMZ 172.16.0.10"
            vmx_nic 0 e1000 dmz 00:50:56:2A:72:10 ;;
  esac
}

# --- LISEZMOI ----------------------------------------------------------------
entete() { # nom taille_disque -> en-tête propre à l'archive de cette VM
  local pc ram role faire
  case $1 in
    FW02)    pc="PC 1, avec WEB01";  ram="1,5 Go"; role="pare-feu fw01 (pfSense CE 2.9.2)"
             faire="section 5 (réaffecter les cartes) ; en répartition sur 4 PC : section 3.B, carte LAN seulement" ;;
    WEB01)   pc="PC 1, avec FW02 (obligatoire : la DMZ ne relie que des VM du même PC)"; ram="0,4 Go"
             role="serveur web HTTPS de la DMZ (Alpine + nginx)"
             faire="rien : sa carte DMZ reste en segment LAN, même en répartition sur 4 PC" ;;
    SRVDC1)  pc="PC 2"; ram="3 Go"; role="contrôleur de domaine neolink.intra, DNS, serveur de fichiers"
             faire="section 6 (IP fixe), puis section 7 (réservation DHCP de PC01, depuis SRVDC1) ; 4 PC : section 3.B" ;;
    SRV-SUP) pc="PC 3"; ram="2 Go"; role="supervision Zabbix 7.0 (Docker), SNMP v3, intranet"
             faire="section 8 (IP fixe) ; en répartition sur 4 PC : section 3.B" ;;
    PC01)    pc="PC 4"; ram="2,5 Go"; role="poste Windows 11 membre du domaine"
             faire="section 7 (ipconfig /renew) ; en répartition sur 4 PC : section 3.B (carte VISITEURS débranchée)" ;;
  esac
  cat <<EOF
MAQUETTE NEOLINK - ARCHIVE $1
$(printf '=%.0s' $(seq 1 $((27 + ${#1}))))

Cette archive contient la VM $1 : $role.
  $(printf '%-20s' "$1/")la VM ($1.vmx) et son disque ($1.vmdk, $2)
  Documentation/      l'architecture complète : schémas (PDF), compte-rendu, résultats, scripts
                      -> commencer par Documentation/LISEZMOI.md

À installer sur : $pc
Mémoire à prévoir : $ram
À faire pour cette VM : $faire

EOF
}

commun() { cat <<'EOF'
0. LES ARCHIVES DE LA MAQUETTE
------------------------------
Archive                VM      Système               Rôle                          Adresses
---------------------  ------  --------------------  ----------------------------  ------------------------------
NeoLink-FW02.zip       FW02    pfSense CE 2.9.2      pare-feu fw01 (unique)        WAN DHCP (NAT VMware)
                                                                                   LAN 192.168.174.254
                                                                                   VISITEURS 192.168.99.1
                                                                                   DMZ 172.16.0.254
NeoLink-WEB01.zip      WEB01   Alpine + nginx        site web HTTPS en DMZ         172.16.0.10
NeoLink-SRVDC1.zip     SRVDC1  Windows Server 2022   DC neolink.intra, DNS,        192.168.174.11
                                                     serveur de fichiers
NeoLink-SRV-SUP.zip    SRV-SUP Ubuntu Server 24.04   supervision Zabbix 7.0        192.168.174.25
                                                     (Docker), SNMP v3, intranet   (Zabbix : http://192.168.174.25:8080)
NeoLink-PC01.zip       PC01    Windows 11 LTSC       poste membre du domaine       LAN DHCP (réservé 192.168.174.20)
NeoLink-Documentation.zip      la documentation seule (déjà incluse dans chaque archive)


1. PRÉREQUIS (sur chaque PC)
----------------------------
- VMware Workstation Pro 17 (gratuit). Ce format ne s'importe pas tel quel dans ESXi.
- Décompresser l'archive (7-Zip ou l'Explorateur Windows) dans un dossier avec assez de place.


2. RÉPARTITION
--------------
A. Sur 4 PC (une personne par PC) :

   PC     VM              Mémoire     Rôle
   -----  --------------  ----------  -------------------------------------------
   PC 1   FW02 + WEB01    2 Go        pare-feu, accès Internet de toute la maquette, DMZ
   PC 2   SRVDC1          3 Go        annuaire, DNS, fichiers
   PC 3   SRV-SUP         2 Go        supervision Zabbix, intranet
   PC 4   PC01            2,5 Go      poste utilisateur du domaine

   WEB01 doit être sur le même PC que FW02 : la DMZ et le réseau VISITEURS restent internes au PC 1.
   Seul le LAN 192.168.174.0/24 passe d'un PC à l'autre (section 3.B).

B. Tout sur un seul PC : environ 10 Go de RAM libres, rien à régler côté réseau (section 3.A).


3. RÉSEAU
---------
A. TOUT SUR UN SEUL PC : rien à faire.
   Les cartes sont déjà branchées : WAN du pare-feu -> NAT (joue le rôle d'Internet) ; LAN, DMZ,
   VISITEURS -> « segments LAN » VMware (réseaux isolés, comme dans la maquette d'origine).
   Si une carte apparaît non connectée : paramètres de la VM > Carte réseau > Segments LAN... > créer
   LAN, DMZ et VISITEURS, puis brancher chaque carte d'après le tableau de la section 0.

B. RÉPARTI SUR 4 PC : relier les LAN des 4 PC par un switch DÉDIÉ.
   Matériel : un switch Ethernet relié à RIEN d'autre, et un câble RJ45 par PC. Le Wi-Fi ne convient pas.
   JAMAIS le réseau de l'école ou de la maison : FW02 distribue des adresses (DHCP) et SRVDC1 est un
   contrôleur de domaine, ils perturberaient tous les autres appareils.

   Sur chaque PC (une fois) :
   1) Brancher le câble du switch. Panneau de configuration > Réseau > Modifier les paramètres de la carte
      > carte Ethernet > Propriétés : décocher « Protocole Internet version 4 » et « version 6 »,
      LAISSER coché « VMware Bridge Protocol ». (Le PC lui-même reste ainsi en dehors de la maquette ;
      recocher à la fin.)
   2) VMware : Édition > Éditeur de réseau virtuel > Modifier les paramètres > VMnet0 (« Pont ») >
      « Connecté en pont à » : choisir la carte Ethernet branchée au switch (pas « Automatique »).
   3) Paramètres de la VM > carte réseau du LAN > « Connexion par pont » (Bridged), sans cocher
      « Répliquer l'état de la connexion physique ». Seule la carte du LAN change :
        PC 1  FW02    : la 2e carte (LAN, MAC 00:50:56:2A:FE:12). WAN reste en NAT,
                        VISITEURS et DMZ restent en segments LAN.
              WEB01   : rien (DMZ en segment LAN, partagé avec FW02 sur ce PC).
        PC 2  SRVDC1  : sa seule carte.
        PC 3  SRV-SUP : sa seule carte.
        PC 4  PC01    : la 1re carte (LAN, MAC 00:50:56:2A:74:20) ; la 2e (VISITEURS) : décocher
                        « Connecté » (le réseau visiteurs n'existe que sur le PC 1).
   Internet : toute la maquette sort par le PC 1 (WAN de FW02 en NAT). Ce PC doit avoir Internet
   (Wi-Fi par exemple, c'est indépendant du câble du switch).


4. OUVRIR ET DÉMARRER
---------------------
Fichier > Ouvrir > choisir le .vmx.
Au premier démarrage, VMware demande si la VM a été déplacée ou copiée : répondre « Je l'ai copiée ».
Ordre de démarrage : FW02 (et WEB01), puis SRVDC1, puis SRV-SUP, puis PC01.


5. FW02 : RÉAFFECTER LES CARTES (une seule fois)
------------------------------------------------
Sous KVM les cartes s'appelaient vtnet0..3, sous VMware elles s'appellent em0..3.
Au démarrage, la console affiche « Network interface mismatch » et lance l'affectation
(sinon : option 1 « Assign Interfaces » du menu console). Répondre « n » aux questions LAGG/VLAN,
puis associer chaque interface à la carte qui a la bonne adresse MAC (affichée à côté de emX) :

  FW02 (pfSense)    WAN        = 00:50:56:2a:fe:11   (normalement em0)
                    LAN        = 00:50:56:2a:fe:12   (em1)
                    Optional 1 = 00:50:56:2a:fe:13   (em2, VISITEURS)
                    Optional 2 = 00:50:56:2a:fe:14   (em3, DMZ)

Toute la configuration (règles, NAT, DHCP, DMZ) est conservée.
La console web du pare-feu s'ouvre depuis SRVDC1 seulement (https://192.168.174.254), c'est voulu.


6. SRVDC1 : REMETTRE L'IP FIXE (une seule fois)
-----------------------------------------------
Windows voit une nouvelle carte réseau et perd son IP fixe. Dans PowerShell en administrateur :

  $c = (Get-NetAdapter | Where-Object MacAddress -eq '00-50-56-2A-74-11').Name
  Set-NetIPInterface -InterfaceAlias $c -Dhcp Disabled
  New-NetIPAddress -InterfaceAlias $c -IPAddress 192.168.174.11 -PrefixLength 24 -DefaultGateway 192.168.174.254
  Set-DnsClientServerAddress -InterfaceAlias $c -ServerAddresses 127.0.0.1

Si Windows signale que l'adresse est déjà attribuée à une autre carte : c'est l'ancienne carte KVM
(invisible), on peut continuer.


7. PC01 : METTRE À JOUR SA RÉSERVATION DHCP (une seule fois)
------------------------------------------------------------
PC01 obtient 192.168.174.20 par une réservation DHCP sur FW02, liée à son adresse MAC, qui a changé.
Depuis SRVDC1, console web de FW02 : Services > DHCP Server > LAN > réservation « PC01 »
-> remplacer l'adresse MAC par 00:50:56:2a:74:20 > Save.
Puis sur PC01 : ipconfig /renew   (il doit obtenir 192.168.174.20).


8. SRV-SUP (ZABBIX) : REMETTRE L'IP FIXE (une seule fois)
---------------------------------------------------------
L'adresse était liée à l'ancienne adresse MAC de la carte : Ubuntu ne la reconnaît plus.
Ouvrir la console de la VM, se connecter (compte supadmin, mot de passe transmis à part), puis :

  echo 'network: {config: disabled}' | sudo tee /etc/cloud/cloud.cfg.d/99-disable-network-config.cfg
  sudo sed -i 's/52:54:00:aa:74:25/00:50:56:2a:74:25/' /etc/netplan/*.yaml
  sudo netplan apply

Vérifier : ip -br a, puis ouvrir http://192.168.174.25:8080 depuis SRVDC1 ou PC01 (compte Admin de Zabbix,
mot de passe transmis à part). Les conteneurs démarrent seuls : sudo docker ps doit en montrer 4.
Les machines supervisées sont déjà déclarées : fw01, SRV-SUP et SRVDC1 (groupe NeoLink).
L'heure : SRV-SUP se synchronise sur SRVDC1 (192.168.174.11). Démarrer SRVDC1 avant.


9. VÉRIFIER QUE TOUT SE PARLE
-----------------------------
Depuis SRVDC1 (PowerShell) :
  ping 192.168.174.254 ; ping 192.168.174.25 ; ping 192.168.174.20      (pare-feu, SRV-SUP, PC01)
  Resolve-DnsName www.debian.org                                         (Internet via FW02)
Depuis PC01 : se connecter avec un compte du domaine (NEOLINK\...), ouvrir http://192.168.174.25 (intranet).
Dans Zabbix (Surveillance > Hôtes) : fw01, SRV-SUP et SRVDC1 doivent être disponibles (vert).


10. À SAVOIR
------------
- Une seule copie de la maquette par switch : deux copies du domaine neolink.intra sur le même réseau
  entreraient en conflit (mêmes adresses, même domaine).
- VMware Tools sur les VM Windows (VM > Installer VMware Tools) : meilleur affichage et souris.
- Les mots de passe des comptes sont transmis à part.
EOF
}

lisezmoi() { # nom taille -> LISEZMOI.txt pour Windows (UTF-8 avec BOM, fins de ligne CRLF)
  { printf '\xEF\xBB\xBF'; { entete "$1" "$2"; commun; } | sed 's/$/\r/'; }
}

# --- Export -------------------------------------------------------------------
rm -rf "$W"; mkdir -p "$W/tmp"
echo "[$(date +%T)] Documentation (sans secrets)..."
"$L/exporter-docs.sh" "$W/Documentation"

for vm in "${VMS[@]}"; do
  d="$W/NeoLink-$vm"; mkdir -p "$d/$vm"
  src="$L/disks/$vm.qcow2"
  if [ ! -r "$src" ]; then   # disque appartenant à root : copie lue par libvirtd
    echo "[$(date +%T)] $vm : copie du disque via libvirt..."
    src="$W/tmp/$vm.qcow2"
    virsh -c qemu:///system vol-download --pool disks --vol "$vm.qcow2" --file "$src" --sparse
  fi
  echo "[$(date +%T)] $vm : conversion du disque..."
  qemu-img convert -O vmdk -o subformat=monolithicSparse "$src" "$d/$vm/$vm.vmdk"
  [ "$src" = "$W/tmp/$vm.qcow2" ] && rm -f "$src"
  vmx "$vm" > "$d/$vm/$vm.vmx"
  lisezmoi "$vm" "$(du -h "$d/$vm/$vm.vmdk" | cut -f1 | sed -E 's/([0-9])([KMG])$/\1 \2o/')" > "$d/LISEZMOI.txt"
  cp -r "$W/Documentation" "$d/"
  echo "[$(date +%T)] $vm : prêt ($(du -h "$d/$vm/$vm.vmdk" | cut -f1))"
done
rmdir "$W/tmp"

# Archives : une par VM, compressées en parallèle ; « zip -m » supprime les fichiers une fois archivés.
echo "[$(date +%T)] Création des archives..."
mkdir -p "$OUT"
cp -r "$W/Documentation" "$W/NeoLink-Documentation"
pids=()
for a in "${VMS[@]/#/NeoLink-}" NeoLink-Documentation; do
  rm -f "$OUT/$a.zip"
  ( cd "$W" && zip -r -q -m "$OUT/$a.zip" "$a" ) & pids+=($!)
done
for p in "${pids[@]}"; do wait "$p"; done
{ printf '\xEF\xBB\xBF'; commun | sed 's/$/\r/'; } > "$OUT/LISEZMOI-repartition.txt"
rm -rf "$W"
echo "[$(date +%T)] Terminé dans $OUT :"
ls -lh "$OUT" | awk 'NR>1 {print "  " $5 "\t" $9}'

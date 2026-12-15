#!/bin/bash
# Si la mémoire disponible de l'hôte passe sous 600 Mo : PC01 puis SRV-SUP sont sauvegardées sur disque (libère leur RAM)
while true; do
  a=$(awk '/MemAvailable/{print int($2/1024)}' /proc/meminfo)
  if [ "$a" -lt 600 ]; then
    for v in PC01 SRV-SUP; do
      if virsh -c qemu:///system domstate $v 2>/dev/null | grep -q cution; then
        echo "$(date +%T) RAM dispo ${a} Mo -> sauvegarde de $v"; virsh -c qemu:///system managedsave $v; break
      fi
    done
  fi
  sleep 5
done

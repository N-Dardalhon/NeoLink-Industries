<?php
// Vérification finale (07/12/2026) : corrections demandées par le corrigé du workshop B05
//  - DNS vers le résolveur du pare-feu en TCP ET UDP (une réponse longue repasse en TCP) : VISITEURS et DMZ
//  - E4 : le ping de SRV-AD n'autorise que l'« echo request », pas tout l'ICMP
// Usage (depuis l'hôte) : ssh admin@192.168.174.254 'cat > /tmp/c.php; php /tmp/c.php' < 66-pfsense-corrections.php
require_once('config.inc'); require_once('util.inc'); require_once('filter.inc');
global $config;
$n = 0;
foreach ($config['filter']['rule'] as &$r) {
    $d = $r['descr'] ?? '';
    if (in_array($r['interface'], ['opt1', 'opt2']) && $r['type'] === 'pass' && ($r['destination']['port'] ?? '') === '53') {
        $r['protocol'] = 'tcp/udp'; $n++;
    }
    if ($r['interface'] === 'lan' && $r['type'] === 'pass' && ($r['protocol'] ?? '') === 'icmp' && ($r['source']['address'] ?? '') === 'SRV_AD') {
        $r['icmptype'] = 'echoreq'; $n++;
    }
}
unset($r);
write_config("NEOLINK verification finale : DNS TCP+UDP (VISITEURS, DMZ), ping SRV-AD en echo request");
passthru("/etc/rc.filter_configure_sync");
echo "$n regles corrigees\n";

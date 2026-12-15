<?php
// Livrable 2 (10/12/2026) : règles resserrées d'après la grille « Politique de filtrage »
//  1.8 : le web du LAN ne va plus que vers Internet (!RESEAUX_PRIVES) ; LAN -> WEB01 en HTTPS par une règle dédiée
//  1.9 : SRVDC1 (source de temps du domaine) synchronise son heure sur Internet en NTP
//  1.7 : les blocages DNS 53/853 sont gardés exprès, pour un journal nommé (E2) : descriptions précisées
//  1.10 : alias PORT_NTP
// Rejouable : les règles ajoutées sont retirées puis remises.
// Usage (depuis l'hôte) : ssh admin@192.168.174.254 'cat > /tmp/l2.php; php /tmp/l2.php' < 80-pfsense-livrable2.php
require_once('config.inc'); require_once('util.inc'); require_once('filter.inc');
global $config;

// Alias
$config['aliases']['alias'] = array_values(array_filter($config['aliases']['alias'], fn($a) => $a['name'] !== 'PORT_NTP'));
$config['aliases']['alias'][] = ['name' => 'PORT_NTP', 'type' => 'port', 'address' => '123', 'descr' => 'NTP (synchronisation de l heure)'];

$t = 1765360000;
function r($type, $proto, $src, $dst, $port, $descr, $log = true) {
    global $t; $t++;
    $x = ['type' => $type, 'interface' => 'lan', 'ipprotocol' => 'inet', 'tracker' => (string)$t,
          'protocol' => $proto, 'source' => $src, 'destination' => $dst, 'descr' => $descr];
    if ($port) { $x['destination']['port'] = $port; }
    if ($log)  { $x['log'] = ''; }
    return $x;
}
$NTP   = r('pass', 'udp', ['address' => 'SRV_AD'], ['address' => 'RESEAUX_PRIVES', 'not' => ''], 'PORT_NTP',
           'E9 - SRV-AD synchronise l heure du domaine sur Internet (NTP)');
$WEB01 = r('pass', 'tcp', ['network' => 'lan'], ['address' => 'WEB01'], '443',
           'E1 - Postes du LAN vers le site WEB01 (DMZ) en HTTPS uniquement', false);

$out = [];
foreach ($config['filter']['rule'] as $x) {
    $d = $x['descr'] ?? '';
    if (strpos($d, 'E9 - ') === 0 || strpos($d, 'E1 - Postes du LAN vers le site WEB01') === 0) { continue; } // rejouable
    if ($x['interface'] === 'lan') {
        if (strpos($d, 'E2 - DNS publics interdits') === 0) {
            $x['descr'] = 'E2 - DNS publics interdits (redondant avec le refus par defaut, garde pour un journal nomme)';
        } elseif (strpos($d, 'E2 - DNS chiffre') === 0) {
            $x['descr'] = 'E2 - DNS chiffre (DoT) interdit (redondant avec le refus par defaut, garde pour un journal nomme)';
        } elseif (strpos($d, 'E1 - Navigation web') === 0) {
            $out[] = $WEB01;   // juste avant la navigation générale
            $x['destination'] = ['address' => 'RESEAUX_PRIVES', 'not' => '', 'port' => 'PORTS_WEB'];
            $x['descr'] = 'E1 - Navigation web et mises a jour vers Internet uniquement (HTTP, HTTPS)';
        }
    }
    $out[] = $x;
    if (strpos($d, 'E4 - Ping vers Internet reserve a SRV-AD') === 0) { $out[] = $NTP; }
}
$config['filter']['rule'] = $out;
write_config('NEOLINK livrable 2 : web LAN limite a Internet, LAN -> WEB01 443, NTP pour SRV-AD');
passthru('/etc/rc.filter_configure_sync');
echo "Livrable 2 OK\n";

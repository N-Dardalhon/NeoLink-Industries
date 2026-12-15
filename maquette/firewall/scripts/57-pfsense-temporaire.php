<?php
// Boucle 5 - Partie 2, test de référence : règle TEMPORAIRE (tout autoriser depuis VISITEURS)
// php 57-pfsense-temporaire.php ajouter | retirer
require_once('config.inc'); require_once('filter.inc');
global $config;
$regles = array_values(array_filter($config['filter']['rule'], fn($r) => ($r['descr'] ?? '') !== 'TEMPORAIRE'));
if (($argv[1] ?? '') === 'ajouter') {
    $tmp = ['type' => 'pass', 'interface' => 'opt1', 'ipprotocol' => 'inet', 'tracker' => '1764509999',
            'source' => ['network' => 'opt1'], 'destination' => ['any' => ''], 'log' => '', 'descr' => 'TEMPORAIRE'];
    // placée avant la première règle VISITEURS
    $i = 0; while ($i < count($regles) && $regles[$i]['interface'] !== 'opt1') { $i++; }
    array_splice($regles, $i, 0, [$tmp]);
}
$config['filter']['rule'] = $regles;
write_config('NEOLINK règle TEMPORAIRE : ' . ($argv[1] ?? ''));
passthru('/etc/rc.filter_configure_sync');
echo "TEMPORAIRE " . ($argv[1] ?? '') . " : OK\n";

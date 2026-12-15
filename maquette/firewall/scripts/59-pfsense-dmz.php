<?php
// Boucle 5 - DMZ sur pfSense : OPT2 (vtnet3) = DMZ 172.16.0.254/24, serveur web WEB01 = 172.16.0.10
// Internet -> WEB01 en HTTPS seulement ; DMZ -> LAN/VISITEURS interdit ; DMZ -> Internet web pour les mises à jour
require_once('config.inc'); require_once('util.inc'); require_once('interfaces.inc');
global $config;

// 1. Interface DMZ
$config['interfaces']['opt2'] = ['if' => 'vtnet3', 'enable' => '', 'descr' => 'DMZ',
                                 'ipaddr' => '172.16.0.254', 'subnet' => '24'];
// 2. WAN de labo : "Internet" = réseau NAT libvirt en adresses privées -> sinon le blocage RFC1918 rejette les visiteurs
unset($config['interfaces']['wan']['blockpriv']);

// 3. Alias du serveur publié
$config['aliases']['alias'] = array_values(array_filter($config['aliases']['alias'], fn($a) => $a['name'] !== 'WEB01'));
$config['aliases']['alias'][] = ['name' => 'WEB01', 'type' => 'host', 'address' => '172.16.0.10', 'descr' => 'Serveur web public en DMZ'];

// 4. Règles DMZ (+ règle WAN associée à la redirection)
$t = 1764501000;
function r($if, $type, $proto, $src, $dst, $port, $descr, $log = true) {
    global $t; $t++;
    $x = ['type' => $type, 'interface' => $if, 'ipprotocol' => 'inet', 'tracker' => (string)$t,
          'source' => $src, 'destination' => $dst, 'descr' => $descr];
    if ($proto) { $x['protocol'] = $proto; }
    if ($port)  { $x['destination']['port'] = $port; }
    if ($log)   { $x['log'] = ''; }
    return $x;
}
$DMZ = ['network' => 'opt2'];
$regles = array_values(array_filter($config['filter']['rule'],
    fn($x) => $x['interface'] !== 'opt2' && strpos($x['descr'] ?? '', 'DMZ') === false));
$regles = array_merge($regles, [
  r('wan',  'pass',  'tcp',     ['any' => ''], ['address' => 'WEB01'], '443', 'DMZ - Internet vers WEB01 en HTTPS uniquement (redirection de port)'),
  r('opt2', 'pass',  'udp',     $DMZ, ['network' => 'opt2ip'], '53',  'DMZ - DNS du pare-feu'),
  r('opt2', 'block', '',        $DMZ, ['network' => '(self)'], '',    'DMZ - Console et services du pare-feu interdits'),
  r('opt2', 'block', '',        $DMZ, ['address' => 'RESEAUX_PRIVES'], '', 'DMZ - vers LAN et VISITEURS INTERDIT (un serveur pirate reste enferme)'),
  r('opt2', 'pass',  'tcp',     $DMZ, ['any' => ''], 'PORTS_WEB',     'DMZ - Mises a jour du serveur (HTTP, HTTPS)', false),
  r('opt2', 'block', '',        $DMZ, ['any' => ''], '',              'DMZ - Tout le reste est refuse (refus par defaut journalise)'),
]);
$config['filter']['rule'] = $regles;

// 5. Redirection de port WAN:443 -> WEB01:443
if (!is_array($config['nat'] ?? null)) { $config['nat'] = []; }
$nat = array_values(array_filter($config['nat']['rule'] ?? [], fn($x) => strpos($x['descr'] ?? '', 'WEB01') === false));
$nat[] = ['interface' => 'wan', 'ipprotocol' => 'inet', 'protocol' => 'tcp',
          'source' => ['any' => ''], 'destination' => ['network' => 'wanip', 'port' => '443'],
          'target' => '172.16.0.10', 'local-port' => '443', 'descr' => 'HTTPS public vers WEB01 (DMZ)'];
$config['nat']['rule'] = $nat;

write_config('NEOLINK DMZ : WEB01 publie en HTTPS');
interface_configure('opt2'); interface_configure('wan');
passthru('/etc/rc.filter_configure_sync');
echo "DMZ OK\n";

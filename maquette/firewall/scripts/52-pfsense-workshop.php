<?php
// Boucle 5 - Workshop pare-feu : configuration de pfSense FW02 selon le cahier des charges NeoLink (E1 à E8)
// WAN vtnet0 = NAT libvirt (192.168.122.x) | LAN vtnet1 = 192.168.174.254 | VISITEURS vtnet2 = 192.168.99.1 (DHCP .100-.199)
// Lancé depuis la console pfSense (option 8) : fetch -o /tmp/s.php http://192.168.174.2:8000/52-pfsense-workshop.php ; php /tmp/s.php
require_once('config.inc'); require_once('util.inc'); require_once('auth.inc');
require_once('filter.inc'); require_once('system.inc'); require_once('services.inc');
global $config;
// Sections vides dans une config neuve -> on les initialise en tableaux
foreach (['aliases', 'filter', 'dhcpd', 'unbound'] as $k) { if (!is_array($config[$k] ?? null)) { $config[$k] = []; } }

// --- Assistant de départ (étape 8) : nom, domaine, fuseau ---
$config['system']['hostname'] = 'fw01';
$config['system']['domain']   = 'neolink.intra';
$config['system']['timezone'] = 'Europe/Paris';
unset($config['trigger_initial_wizard']);

// --- Étape 9 : résolveur en mode transfert (forwarding) ---
$config['unbound']['forwarding'] = '';
// Le DNS amont (dnsmasq de libvirt) supprime les signatures DNSSEC -> validation désactivée, sinon SERVFAIL
unset($config['unbound']['dnssec']);
// --- Étapes 6 et 10 : OPT1 = VISITEURS, 192.168.99.1/24, DHCP .100 à .199 ---
$config['interfaces']['opt1'] = array_merge($config['interfaces']['opt1'] ?? [], [
    'if' => 'vtnet2', 'enable' => '', 'descr' => 'VISITEURS', 'ipaddr' => '192.168.99.1', 'subnet' => '24']);
$config['dhcpd']['opt1'] = ['enable' => '', 'range' => ['from' => '192.168.99.100', 'to' => '192.168.99.199']];

// --- E5 : la règle anti-lockout ouvrirait la console à tout le LAN -> désactivée ---
$config['system']['webgui']['noantilockout'] = '';

// --- Administration du labo par SSH (clé uniquement) depuis l'hôte KVM ---
$config['system']['ssh']['enable'] = 'enabled';
$config['system']['ssh']['sshdkeyonly'] = 'enabled';
foreach ($config['system']['user'] as &$u) {
    if ($u['name'] == 'admin') { $u['authorizedkeys'] = base64_encode("ssh-ed25519 <CLE_PUBLIQUE_SSH> neolink-lab"); local_user_set($u); }
}
unset($u);

// --- Alias : des noms lisibles dans les règles ---
$config['aliases']['alias'] = [
  ['name' => 'SRV_AD',          'type' => 'host',    'address' => '192.168.174.11',            'descr' => 'Controleur de domaine SRVDC1'],
  ['name' => 'ADMIN_LAB',       'type' => 'host',    'address' => '192.168.174.2',             'descr' => 'Hote KVM qui pilote la maquette'],
  ['name' => 'SITES_INTERDITS', 'type' => 'host',    'address' => 'www.wikipedia.org www.example.org', 'descr' => 'E3 Sites interdits par la charte'],
  ['name' => 'PORTS_ADMIN',     'type' => 'port',    'address' => '22 443',                    'descr' => 'SSH et console web du pare-feu'],
  ['name' => 'PORTS_WEB',       'type' => 'port',    'address' => '80 443',                    'descr' => 'HTTP et HTTPS'],
  ['name' => 'RESEAUX_PRIVES',  'type' => 'network', 'address' => '10.0.0.0/8 172.16.0.0/12 192.168.0.0/16', 'descr' => 'RFC 1918 : tous les reseaux internes'],
];

// --- Règles, dans l'ordre de lecture (la première qui correspond s'applique) ---
$t = 1764500000;
function r($if, $type, $proto, $src, $dst, $port, $descr, $log = true) {
    global $t; $t++;
    $x = ['type' => $type, 'interface' => $if, 'ipprotocol' => 'inet', 'tracker' => (string)$t,
          'source' => $src, 'destination' => $dst, 'descr' => $descr];
    if ($proto) { $x['protocol'] = $proto; }
    if ($proto == 'icmp') { $x['icmptype'] = 'any'; }
    if ($port)  { $x['destination']['port'] = $port; }
    if ($log)   { $x['log'] = ''; }
    return $x;
}
$LAN = ['network' => 'lan']; $VIS = ['network' => 'opt1']; $ANY = ['any' => ''];
$SELF = ['network' => '(self)']; $AD = ['address' => 'SRV_AD'];
$regles = [
  // LAN
  r('lan',  'pass',  'tcp',     ['address' => 'ADMIN_LAB'], $SELF, 'PORTS_ADMIN', 'ADMIN LAB - SSH et console depuis l hote KVM qui heberge la maquette (hors cahier des charges)'),
  r('lan',  'pass',  'tcp',     $AD,  ['network' => 'lanip'], '443',       'E5 - Console web du pare-feu autorisee depuis SRV-AD uniquement'),
  r('lan',  'pass',  'tcp/udp', $AD,  ['network' => 'lanip'], '53',        'E2 - SRV-AD resout les noms Internet via le resolveur du pare-feu', false),
  r('lan',  'block', '',        $LAN, $SELF, '',                         'E5 - Console et services du pare-feu interdits aux autres postes'),
  // NB : la règle précédente bloque aussi le DNS du pare-feu pour les postes : seul SRV-AD l'utilise (E2)
  r('lan',  'pass',  'icmp',    $AD,  $ANY, '',                           'E4 - Ping vers Internet reserve a SRV-AD (diagnostic)'),
  r('lan',  'block', 'icmp',    $LAN, $ANY, '',                           'E4 - Ping vers Internet interdit aux postes'),
  r('lan',  'block', 'tcp/udp', $LAN, $ANY, '53',                         'E2 - DNS publics interdits (seul le resolveur du pare-feu sort)'),
  r('lan',  'block', 'tcp/udp', $LAN, $ANY, '853',                        'E2 - DNS chiffre (DoT) vers l exterieur interdit'),
  r('lan',  'block', 'tcp',     $LAN, ['address' => 'SITES_INTERDITS'], 'PORTS_WEB', 'E3 - Sites interdits par la charte (wikipedia, example.org)'),
  r('lan',  'pass',  'tcp',     $LAN, $ANY, 'PORTS_WEB',                  'E1 - Navigation web et mises a jour (HTTP, HTTPS)', false),
  r('lan',  'block', '',        $LAN, $ANY, '',                           'LAN - Tout le reste est refuse (refus par defaut journalise)'),
  // VISITEURS
  r('opt1', 'pass',  'udp',     $VIS, ['network' => 'opt1ip'], '53',      'E6 - Visiteurs : DNS du pare-feu'),
  r('opt1', 'block', '',        $VIS, $SELF, '',                         'E5 - Visiteurs : console et services du pare-feu interdits'),
  r('opt1', 'block', '',        $VIS, ['address' => 'RESEAUX_PRIVES'], '', 'E7 - Visiteurs : aucun flux vers le reseau interne'),
  r('opt1', 'pass',  'tcp',     $VIS, $ANY, 'PORTS_WEB',                  'E6 - Visiteurs : navigation web uniquement', false),
  r('opt1', 'block', '',        $VIS, $ANY, '',                           'VISITEURS - Tout le reste est refuse (refus par defaut journalise)'),
];
$garder = [];
foreach ((is_array($config['filter']['rule'] ?? null) ? $config['filter']['rule'] : []) as $x) {
    if (!in_array($x['interface'], ['lan', 'opt1'])) { $garder[] = $x; }
}
$config['filter']['rule'] = array_merge($garder, $regles);

write_config('NEOLINK workshop boucle 5 : cahier des charges E1-E8');
require_once('interfaces.inc');
interface_configure('opt1');
system_hostname_configure(); system_timezone_configure();
services_unbound_configure();
services_dhcpd_configure();
filter_configure_sync();
passthru('/usr/local/sbin/pfSsh.php playback svc restart sshd 2>&1 | tail -1');
echo "\n=== NEOLINK OK ===\n";

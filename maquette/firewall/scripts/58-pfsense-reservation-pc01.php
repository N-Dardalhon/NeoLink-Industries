<?php
// Boucle 5 - Réservation DHCP pour PC01 sur le LAN (sa carte est repassée en DHCP)
// Plage minuscule .240-.249 (aucune autre machine du LAN n'est en DHCP) + réservation MAC -> 192.168.174.20
require_once('config.inc'); require_once('util.inc'); require_once('services.inc');
global $config;
if (!is_array($config['dhcpd'] ?? null)) { $config['dhcpd'] = []; }
$config['dhcpd']['lan'] = [
    'enable' => '',
    'range' => ['from' => '192.168.174.240', 'to' => '192.168.174.249'],
    'gateway' => '192.168.174.254',
    'dnsserver' => ['192.168.174.11'],          // DNS = SRV-AD, indispensable au domaine
    'domain' => 'neolink.intra',
    'staticmap' => [[
        'mac' => '52:54:00:aa:74:20', 'ipaddr' => '192.168.174.20', 'hostname' => 'PC01',
        'gateway' => '192.168.174.254', 'dnsserver' => ['192.168.174.11'], 'domain' => 'neolink.intra',
        'descr' => 'PC01 - adresse reservee'],
    ],
];
write_config('NEOLINK reservation DHCP PC01');
services_dhcpd_configure();
passthru('/etc/rc.filter_configure_sync');
echo "RESERVATION PC01 OK\n";

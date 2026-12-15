<?php
// Boucle L3 : le DHCP du LAN passe sur SRVDC1. pfSense ne distribue plus d'adresses sur le LAN (VISITEURS inchangé).
require_once('config.inc'); require_once('util.inc'); require_once('services.inc');
global $config;
if (isset($config['dhcpd']['lan']['enable'])) { unset($config['dhcpd']['lan']['enable']); }
write_config('NEOLINK : DHCP du LAN confié à SRVDC1');
services_dhcpd_configure();
echo 'DHCP LAN pfSense : ' . (isset($config['dhcpd']['lan']['enable']) ? 'actif' : 'coupé') . ' / VISITEURS : ' . (isset($config['dhcpd']['opt1']['enable']) ? 'actif' : 'coupé') . "\n";

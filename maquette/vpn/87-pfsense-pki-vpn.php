<?php
// Boucle 8 - VPN nomades sur pfSense, appuyé sur la PKI interne NeoLink-CA (AD CS).
//  - CA NeoLink-CA importée (certificat public seul) + certificat serveur fw01.neolink.intra signé par NeoLink-CA
//  - serveur d'authentification LDAPS vers SRVDC1 : seuls les membres de GG_VPN peuvent se connecter
//  - OpenVPN « Remote Access (User Auth) », UDP 1194 sur le WAN, clients en 10.30.0.0/24, accès au LAN seulement
// Fichiers attendus dans /tmp : NeoLink-CA.crt, vpn-fw01.crt, vpn-fw01.key. Mot de passe de svc-vpn lu sur l'entrée standard.
require_once('config.inc'); require_once('util.inc'); require_once('certs.inc'); require_once('openvpn.inc');
require_once('filter.inc'); require_once('services.inc'); require_once('unbound.inc');
global $config;
$bindpw = trim(fgets(STDIN));
$rd = fn($f) => file_get_contents("/tmp/$f");

// 1. Autorité et certificat
foreach (['ca', 'cert'] as $k) { if (!is_array($config[$k] ?? null)) $config[$k] = []; }
$config['ca'] = array_values(array_filter($config['ca'], fn($c) => $c['descr'] !== 'NeoLink-CA (AD CS)'));
$ca = ['refid' => uniqid(), 'descr' => 'NeoLink-CA (AD CS)', 'trust' => 'enabled', 'randomserial' => 'disabled',
       'crt' => base64_encode($rd('NeoLink-CA.crt'))];
$config['ca'][] = $ca;
$config['cert'] = array_values(array_filter($config['cert'], fn($c) => $c['descr'] !== 'VPN fw01 (NeoLink-CA)'));
$cert = ['refid' => uniqid(), 'descr' => 'VPN fw01 (NeoLink-CA)', 'type' => 'server', 'caref' => $ca['refid'],
         'crt' => base64_encode($rd('vpn-fw01.crt')), 'prv' => base64_encode($rd('vpn-fw01.key'))];
$config['cert'][] = $cert;

// 2. Résolution du domaine interne par SRVDC1 (pour joindre srvdc1.neolink.intra en LDAPS)
if (!is_array($config['unbound']['domainoverrides'] ?? null)) $config['unbound']['domainoverrides'] = [];
$config['unbound']['domainoverrides'] = array_values(array_filter($config['unbound']['domainoverrides'], fn($d) => $d['domain'] !== 'neolink.intra'));
$config['unbound']['domainoverrides'][] = ['domain' => 'neolink.intra', 'ip' => '192.168.174.11', 'descr' => 'Domaine AD : résolu par SRVDC1'];

// 3. Serveur d'authentification LDAPS (Active Directory)
if (!is_array($config['system']['authserver'] ?? null)) $config['system']['authserver'] = [];
$config['system']['authserver'] = array_values(array_filter($config['system']['authserver'], fn($a) => $a['name'] !== 'NeoLink AD'));
$config['system']['authserver'][] = ['refid' => uniqid(), 'type' => 'ldap', 'name' => 'NeoLink AD',
  'host' => 'srvdc1.neolink.intra', 'ldap_port' => '636', 'ldap_urltype' => 'SSL/TLS Encrypted', 'ldap_caref' => 'global',
  'ldap_protver' => '3', 'ldap_timeout' => '25', 'ldap_scope' => 'subtree', 'ldap_basedn' => 'DC=neolink,DC=intra',
  'ldap_authcn' => 'OU=NEOLINK,DC=neolink,DC=intra', 'ldap_extended_enabled' => 'yes',
  'ldap_extended_query' => 'memberOf=CN=GG_VPN,OU=Groupes,OU=NEOLINK,DC=neolink,DC=intra',
  'ldap_binddn' => 'CN=svc-vpn,OU=Comptes-Service,OU=NEOLINK,DC=neolink,DC=intra', 'ldap_bindpw' => $bindpw,
  'ldap_attr_user' => 'samAccountName', 'ldap_attr_group' => 'cn', 'ldap_attr_member' => 'memberOf', 'ldap_attr_groupobj' => 'group',
  'ldap_template' => 'msad'];

// 4. Serveur OpenVPN
if (!is_array($config['openvpn'] ?? null)) $config['openvpn'] = [];
$ancien = array_values(array_filter($config['openvpn']['openvpn-server'] ?? [], fn($s) => ($s['description'] ?? '') === 'VPN nomades NeoLink'));
$config['openvpn']['openvpn-server'] = array_values(array_filter($config['openvpn']['openvpn-server'] ?? [], fn($s) => ($s['description'] ?? '') !== 'VPN nomades NeoLink'));
$srv = ['vpnid' => $ancien ? $ancien[0]['vpnid'] : openvpn_vpnid_next(), 'mode' => 'server_user', 'authmode' => 'NeoLink AD',
  'protocol' => 'UDP4', 'dev_mode' => 'tun', 'interface' => 'wan', 'ipaddr' => '', 'local_port' => '1194',
  'description' => 'VPN nomades NeoLink', 'custom_options' => '',
  'tls' => base64_encode(openvpn_create_key()), 'tls_type' => 'crypt', 'tlsauth_keydir' => 'default',
  'caref' => $ca['refid'], 'crlref' => '', 'certref' => $cert['refid'], 'dh_length' => 'none', 'ecdh_curve' => 'none', 'cert_depth' => '1',
  'digest' => 'SHA256', 'data_ciphers' => 'AES-256-GCM,AES-128-GCM,CHACHA20-POLY1305', 'data_ciphers_fallback' => 'AES-256-CBC',
  'tunnel_network' => '10.30.0.0/24', 'local_network' => '192.168.174.0/24', 'topology' => 'subnet',
  'allow_compression' => 'no', 'compression' => '', 'dns_domain' => 'neolink.intra', 'dns_server1' => '192.168.174.11',
  'username_as_common_name' => 'enabled', 'ping_method' => 'keepalive', 'keepalive_interval' => '10', 'keepalive_timeout' => '60',
  'create_gw' => 'both', 'verbosity_level' => '1', 'inactive_seconds' => '300'];
$config['openvpn']['openvpn-server'][] = $srv;

// 5. Règles : WAN UDP 1194, et sur l'onglet OpenVPN : nomades -> LAN, le reste refusé
$t = 1764503000;
function regle($if, $type, $proto, $src, $dst, $port, $descr) {
  global $t; $t++;
  $r = ['type' => $type, 'interface' => $if, 'ipprotocol' => 'inet', 'tracker' => (string)$t, 'log' => '',
        'source' => $src, 'destination' => $dst, 'descr' => $descr];
  if ($proto) $r['protocol'] = $proto; if ($port) $r['destination']['port'] = $port; return $r;
}
$config['filter']['rule'] = array_values(array_filter($config['filter']['rule'], fn($r) => strpos($r['descr'] ?? '', 'VPN -') !== 0));
array_unshift($config['filter']['rule'], regle('wan', 'pass', 'udp', ['any' => ''], ['network' => 'wanip'], '1194', 'VPN - OpenVPN des salariés nomades (UDP 1194)'));
$config['filter']['rule'][] = regle('openvpn', 'pass', '', ['address' => '10.30.0.0/24'], ['network' => 'lan'], '', 'VPN - Nomades authentifiés (GG_VPN) vers le LAN');
$config['filter']['rule'][] = regle('openvpn', 'block', '', ['any' => ''], ['any' => ''], '', 'VPN - Tout le reste est refusé (journalisé)');

ca_setup_trust_store();   // NeoLink-CA (trust) ajoutée au magasin de confiance de pfSense, utilisé par le LDAPS
write_config('NEOLINK boucle 8 : PKI NeoLink-CA et VPN OpenVPN');
services_unbound_configure();
openvpn_resync('server', $srv);
passthru('/etc/rc.filter_configure_sync');
foreach (['NeoLink-CA.crt', 'vpn-fw01.crt', 'vpn-fw01.key'] as $f) @unlink("/tmp/$f");
echo "PKI et VPN configurés (vpnid {$srv['vpnid']})\n";

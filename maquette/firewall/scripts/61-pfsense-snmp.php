<?php
// Boucle 6 - SNMP v2c sur pfSense : lecture seule, communauté non publique, écoute sur le LAN uniquement,
// accès réservé à SRV-SUP (192.168.174.25). Usage : php 61-pfsense-snmp.php <communauté>
require_once('config.inc'); require_once('util.inc'); require_once('services.inc'); require_once('filter.inc');
global $config;
$comm = $argv[1];
$config['snmpd'] = ['enable' => '', 'pollport' => '161', 'syslocation' => 'Siege NeoLink, salle serveur',
    'syscontact' => 'Equipe IT NeoLink (CESITECH)', 'rocommunity' => $comm, 'bindip' => 'lan',
    'modules' => ['mibii' => true, 'pf' => true, 'hostres' => true, 'ucd' => true]];
// Alias SRV_SUP
$config['aliases']['alias'] = array_values(array_filter($config['aliases']['alias'], fn($a) => $a['name'] !== 'SRV_SUP'));
$config['aliases']['alias'][] = ['name' => 'SRV_SUP', 'type' => 'host', 'address' => '192.168.174.25', 'descr' => 'Serveur de supervision Zabbix'];
// Deux règles LAN, insérées avant "block LAN -> self"
$regles = array_values(array_filter($config['filter']['rule'], fn($r) => strpos($r['descr'] ?? '', 'SUP -') !== 0));
$new = [
  ['type'=>'pass','interface'=>'lan','ipprotocol'=>'inet','protocol'=>'udp','tracker'=>'1764502001','log'=>'',
   'source'=>['address'=>'SRV_SUP'],'destination'=>['network'=>'lanip','port'=>'161'],
   'descr'=>'SUP - Zabbix interroge le pare-feu en SNMP (lecture seule)'],
  ['type'=>'pass','interface'=>'lan','ipprotocol'=>'inet','protocol'=>'icmp','icmptype'=>'echoreq','tracker'=>'1764502002',
   'source'=>['address'=>'SRV_SUP'],'destination'=>['network'=>'lanip'],
   'descr'=>'SUP - Zabbix verifie que le pare-feu repond au ping'],
];
$pos = 0;
foreach ($regles as $i => $r) { if ($r['interface'] === 'lan' && $r['type'] === 'block' && ($r['destination']['network'] ?? '') === '(self)') { $pos = $i; break; } }
array_splice($regles, $pos, 0, $new);
$config['filter']['rule'] = $regles;
write_config('NEOLINK boucle 6 : SNMP pour SRV-SUP');
services_snmpd_configure();
passthru('/etc/rc.filter_configure_sync');
echo "SNMP OK\n";

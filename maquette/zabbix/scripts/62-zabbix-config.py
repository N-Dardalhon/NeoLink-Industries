#!/usr/bin/env python3
"""Boucle 6 - configure Zabbix 7.0 (SRV-SUP) par l'API : groupe NeoLink, 3 hôtes, scénario web, déclencheurs, tableau de bord.
Usage : ADMIN_PW=... SNMP_COMM=... SNMP_AUTH=... SNMP_PRIV=... python3 62-zabbix-config.py"""
import json, os, urllib.request
URL = 'http://192.168.174.25:8080/api_jsonrpc.php'
E = os.environ
tok = None
def api(method, params):
    h = {'Content-Type': 'application/json-rpc'}
    if tok: h['Authorization'] = 'Bearer ' + tok
    r = json.load(urllib.request.urlopen(urllib.request.Request(URL, json.dumps(
        {'jsonrpc': '2.0', 'method': method, 'params': params, 'id': 1}).encode(), h)))
    if 'error' in r: raise SystemExit(f"{method}: {r['error']}")
    return r['result']

# 1. Connexion, puis mot de passe Admin remplacé par celui du lab
try:
    tok = api('user.login', {'username': 'Admin', 'password': 'zabbix'})
    uid = api('user.get', {'filter': {'username': 'Admin'}})[0]['userid']
    api('user.update', {'userid': uid, 'current_passwd': 'zabbix', 'passwd': E['ADMIN_PW']})
    tok = None
    print('Mot de passe Admin changé')
except SystemExit as e:
    if 'user.login' not in str(e): raise
tok = api('user.login', {'username': 'Admin', 'password': E['ADMIN_PW']})

# 2. Groupe et modèles
g = api('hostgroup.get', {'filter': {'name': ['NeoLink']}})
gid = g[0]['groupid'] if g else api('hostgroup.create', {'name': 'NeoLink'})['groupids'][0]
T = {t['host']: t['templateid'] for t in api('template.get', {'output': ['host'], 'filter': {'host':
     ['PFSense by SNMP', 'Linux by SNMP', 'Windows by Zabbix agent', 'ICMP Ping']}})}
print('Modèles trouvés :', ', '.join(T))

def host(name, iface, tpls, macros=(), desc=''):
    old = api('host.get', {'filter': {'host': [name]}})
    p = {'host': name, 'groups': [{'groupid': gid}], 'description': desc,
         'templates': [{'templateid': T[t]} for t in tpls], 'macros': list(macros)}
    if old:
        hid = old[0]['hostid']
        api('host.update', dict(p, hostid=hid))
    else:
        hid = api('host.create', dict(p, interfaces=[iface]))['hostids'][0]
    print('Hôte', name, 'OK'); return hid

fw = host('fw01', {'type': 2, 'main': 1, 'useip': 1, 'ip': '192.168.174.254', 'dns': '', 'port': '161',
          'details': {'version': 2, 'community': '{$SNMP_COMMUNITY}', 'bulk': 1}},
          ['PFSense by SNMP', 'ICMP Ping'], [{'macro': '{$SNMP_COMMUNITY}', 'value': E['SNMP_COMM'], 'type': 1}],
          'Pare-feu pfSense, supervise en SNMP v2c sans logiciel installe (S4)')
sup = host('SRV-SUP', {'type': 2, 'main': 1, 'useip': 1, 'ip': '192.168.174.25', 'dns': '', 'port': '161',
          'details': {'version': 3, 'bulk': 1, 'securityname': 'zbxsup', 'securitylevel': 2, 'contextname': '',
                      'authprotocol': 1, 'authpassphrase': E['SNMP_AUTH'], 'privprotocol': 1, 'privpassphrase': E['SNMP_PRIV']}},
          ['Linux by SNMP'], desc='Serveur de supervision Zabbix (Docker), supervise en SNMP v3 authPriv (S5)')
ad = host('SRVDC1', {'type': 1, 'main': 1, 'useip': 1, 'ip': '192.168.174.11', 'dns': '', 'port': '10050'},
          ['Windows by Zabbix agent', 'ICMP Ping'], desc='Controleur de domaine neolink.intra, agent Zabbix 2 (S2, S3, S7)')

# 3. Scénario web de l'intranet (S6) + déclencheur
if not api('httptest.get', {'hostids': sup, 'filter': {'name': 'Intranet'}}):
    api('httptest.create', {'name': 'Intranet', 'hostid': sup, 'delay': '1m', 'steps': [
        {'name': 'Accueil', 'no': 1, 'url': 'http://192.168.174.25/', 'required': 'Intranet NeoLink', 'status_codes': '200'}]})
def trig(desc, expr, prio, comment, manual_close=0):
    if not api('trigger.get', {'filter': {'description': desc}}):
        api('trigger.create', {'description': desc, 'expression': expr, 'priority': prio, 'comments': comment,
                               'manual_close': manual_close})
    print('Déclencheur :', desc)
trig('Intranet NeoLink : page indisponible ou incorrecte', 'last(/SRV-SUP/web.test.fail[Intranet])<>0', 4,
     'La page http://192.168.174.25/ ne repond pas, ne renvoie pas 200 ou ne contient plus "Intranet NeoLink" (S6).')

# 4. Ouvertures de session refusées en série sur SRVDC1 (S7)
key = 'eventlog[Security,,,,^4625$,,skip]'
if not api('item.get', {'hostids': ad, 'filter': {'key_': key}}):
    api('item.create', {'hostid': ad, 'name': 'Journal Securite : ouvertures de session refusees (4625)', 'key_': key,
                        'type': 7, 'value_type': 2, 'delay': '1m'})
trig('SRVDC1 : ouvertures de session refusees en serie', f'count(/SRVDC1/{key},5m)>=3', 3,
     'Au moins 3 evenements 4625 en 5 minutes : mot de passe errone repete ou tentative de force brute (S7). '
     'Se ferme a la main apres analyse (un declencheur sur journal ne se referme pas seul).', manual_close=1)

# 4 bis. S4 : interfaces de fw01. Le modèle PFSense ne lève « Link down » que si ifOperStatus = 2 ;
# sous KVM une carte virtio débranchée remonte 5 (dormant) -> déclencheur « différent de 1 (up) » (ajout du 07/12/2026)
for n, nom in {1: 'WAN (vtnet0)', 2: 'LAN (vtnet1)', 3: 'VISITEURS (vtnet2)', 4: 'DMZ (vtnet3)'}.items():
    trig(f'fw01 : interface {nom} hors service', f'last(/fw01/net.if.status[{n}])<>1', 3,
         'ifOperStatus different de 1 (up). Le modele ne teste que 2 (down) ; une carte virtio debranchee remonte 5 (dormant) (S4).')

# 4 ter. Q10 : l'hôte « Zabbix server » interroge 127.0.0.1, c'est-à-dire le conteneur, où aucun agent ne tourne
zs = api('host.get', {'filter': {'host': ['Zabbix server']}, 'selectParentTemplates': ['host']})
la = api('template.get', {'filter': {'host': ['Linux by Zabbix agent']}, 'output': ['templateid']})
if zs and la and any(t['host'] == 'Linux by Zabbix agent' for t in zs[0]['parentTemplates']):
    api('host.update', {'hostid': zs[0]['hostid'], 'templates_clear': [{'templateid': la[0]['templateid']}]})
print('Hôte Zabbix server : seul « Zabbix server health » est conservé')

# 4 quater. Bruit : StateRepository (service à la demande) remonté « not running » sur SRVDC1 -> exclu de la découverte
mt = {x['macro']: x['value'] for x in api('template.get', {'filter': {'host': ['Windows by Zabbix agent']},
      'selectMacros': ['macro', 'value']})[0]['macros']}['{$SERVICE.NAME.NOT_MATCHES}']
hm = api('host.get', {'hostids': ad, 'selectMacros': ['hostmacroid', 'macro']})[0]['macros']
if not any(x['macro'] == '{$SERVICE.NAME.NOT_MATCHES}' for x in hm):
    api('usermacro.create', {'hostid': ad, 'macro': '{$SERVICE.NAME.NOT_MATCHES}', 'value': mt[:-2] + '|StateRepository)$',
                             'description': 'Defaut du modele + StateRepository (service a la demande, faux positif sur SRVDC1)'})

# 5. Découvertes lancées tout de suite (sinon une fois par heure)
rules = api('discoveryrule.get', {'hostids': [fw, sup, ad], 'output': ['itemid']})
if rules: api('task.create', [{'type': 6, 'request': {'itemid': r['itemid']}} for r in rules])
print(len(rules), 'règles de découverte lancées')

# 6. Tableau de bord NeoLink (S8)
if not api('dashboard.get', {'filter': {'name': 'NeoLink'}}):
    api('dashboard.create', {'name': 'NeoLink', 'display_period': 30, 'pages': [{'widgets': [
        {'type': 'problems', 'name': 'Problemes en cours', 'x': 0, 'y': 0, 'width': 36, 'height': 6,
         'fields': [{'type': 2, 'name': 'groupids.0', 'value': gid}]},
        {'type': 'hostavail', 'name': 'Disponibilite des machines', 'x': 36, 'y': 0, 'width': 36, 'height': 3,
         'fields': [{'type': 2, 'name': 'groupids.0', 'value': gid}]},
        {'type': 'svggraph', 'name': 'Trafic WAN du pare-feu (vtnet0)', 'x': 0, 'y': 6, 'width': 72, 'height': 5,
         'fields': [{'type': 1, 'name': 'ds.0.hosts.0', 'value': 'fw01'},
                    {'type': 1, 'name': 'ds.0.items.0', 'value': '*vtnet0*Bits*'}]}]}]})
print('Tableau de bord NeoLink OK')

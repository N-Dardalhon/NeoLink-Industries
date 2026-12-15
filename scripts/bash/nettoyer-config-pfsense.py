import sys,re,xml.etree.ElementTree as ET
SECRETS={'bcrypt-hash','sha512-hash','password','authorizedkeys','rocommunity','rwcommunity','prv','pre-shared-key','bindpw','ldap_bindpw',
 'radius_secret','apikey','apisecret','shared_key','tls','auth_pass','md5-hash','nt-hash','passwordenc','secret'}
t=ET.parse(sys.argv[1]); n={}
for el in t.getroot().iter():
    if el.tag in SECRETS and (el.text or '').strip():
        el.text='[SECRET RETIRÉ]'; n[el.tag]=n.get(el.tag,0)+1
t.write(sys.argv[2],encoding='utf-8',xml_declaration=True)
s=open(sys.argv[2],encoding='utf-8').read()
assert not re.search(r'\$2[aby]\$\d\d\$|PRIVATE KEY|OpenVPN Static key',s)
print('secrets retirés :',n)

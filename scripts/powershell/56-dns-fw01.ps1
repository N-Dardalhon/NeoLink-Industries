# Boucle 5 - Déclare le pare-feu dans le DNS de l'AD : fw01.neolink.intra <-> 192.168.174.254
$ProgressPreference = 'SilentlyContinue'
if (-not (Get-DnsServerZone -Name '174.168.192.in-addr.arpa' -ErrorAction SilentlyContinue)) {
    Add-DnsServerPrimaryZone -NetworkId '192.168.174.0/24' -ReplicationScope Domain
    "Zone inversée 174.168.192.in-addr.arpa créée"
}
if (-not (Get-DnsServerResourceRecord -ZoneName neolink.intra -Name fw01 -ErrorAction SilentlyContinue)) {
    Add-DnsServerResourceRecordA -ZoneName neolink.intra -Name fw01 -IPv4Address 192.168.174.254 -CreatePtr
}
"Enregistrement A   : $((Resolve-DnsName fw01.neolink.intra -Server 127.0.0.1).IPAddress)"
"Enregistrement PTR : $((Resolve-DnsName 192.168.174.254 -Server 127.0.0.1).NameHost)"

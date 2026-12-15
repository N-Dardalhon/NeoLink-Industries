# Export de la configuration de SRVDC1 pour le dépôt GitHub (lecture seule, aucun secret exporté)
$ErrorActionPreference = 'Continue'
$D = 'C:\Windows\Temp\export-depot'
Remove-Item $D -Recurse -Force -ErrorAction SilentlyContinue
New-Item -ItemType Directory "$D\active-directory","$D\gpo","$D\dns","$D\dhcp","$D\fichiers" | Out-Null
$enc = @{ Delimiter = ';'; Encoding = 'UTF8'; NoTypeInformation = $true }

# Annuaire : OU, groupes (avec membres), comptes (sans aucun mot de passe)
Get-ADOrganizationalUnit -Filter * -Properties CanonicalName, Description, ProtectedFromAccidentalDeletion |
  Sort-Object CanonicalName | Select-Object CanonicalName, Name, DistinguishedName, Description, ProtectedFromAccidentalDeletion |
  Export-Csv "$D\active-directory\unites-organisation.csv" @enc
Get-ADGroup -Filter * -SearchBase (Get-ADDomain).DistinguishedName -Properties Description, Members |
  Where-Object { $_.DistinguishedName -notmatch 'CN=Builtin|CN=Users' } |
  Select-Object Name, GroupScope, GroupCategory, Description, DistinguishedName,
    @{n='Membres';e={ ($_.Members | ForEach-Object { ($_ -split ',')[0] -replace '^CN=' }) -join ', ' }} |
  Sort-Object Name | Export-Csv "$D\active-directory\groupes.csv" @enc
Get-ADUser -Filter * -Properties Department, Title, EmployeeID, Enabled, HomeDirectory, HomeDrive, MemberOf, whenCreated |
  Select-Object SamAccountName, Name, Department, Title, EmployeeID, Enabled, HomeDrive, HomeDirectory, DistinguishedName,
    @{n='Groupes';e={ ($_.MemberOf | ForEach-Object { ($_ -split ',')[0] -replace '^CN=' }) -join ', ' }}, whenCreated |
  Sort-Object DistinguishedName | Export-Csv "$D\active-directory\comptes.csv" @enc
Get-ADDefaultDomainPasswordPolicy | Select-Object MinPasswordLength, ComplexityEnabled, PasswordHistoryCount, MaxPasswordAge, MinPasswordAge, LockoutThreshold |
  Export-Csv "$D\active-directory\politique-mots-de-passe.csv" @enc
Get-ADFineGrainedPasswordPolicy -Filter * | Select-Object Name, Precedence, MinPasswordLength, LockoutThreshold, LockoutDuration, @{n='AppliqueeA';e={$_.AppliesTo -join ', '}} |
  Export-Csv "$D\active-directory\strategies-mdp-affinees.csv" @enc
dsacls (Get-ADOrganizationalUnit -LDAPFilter '(name=Administratif)').DistinguishedName | Select-String 'Support' |
  ForEach-Object { $_.Line.Trim() } | Set-Content "$D\active-directory\delegation-ou-administratif.txt" -Encoding UTF8

# Stratégies de groupe : rapport HTML global, un rapport XML par GPO, liaisons
Get-GPOReport -All -ReportType Html -Path "$D\gpo\rapport-toutes-gpo.html"
foreach ($g in Get-GPO -All) { Get-GPOReport -Guid $g.Id -ReportType Xml -Path ("$D\gpo\" + ($g.DisplayName -replace '[^\w-]','_') + '.xml') }
$liens = foreach ($o in @((Get-ADDomain).DistinguishedName) + (Get-ADOrganizationalUnit -Filter * | ForEach-Object DistinguishedName)) {
  foreach ($l in (Get-GPInheritance -Target $o).GpoLinks) { [pscustomobject]@{ GPO = $l.DisplayName; LieeA = $o; Active = $l.Enabled; Appliquee = $l.Enforced; Ordre = $l.Order } } }
$liens | Export-Csv "$D\gpo\liaisons-gpo.csv" @enc

# DNS : zones, enregistrements, redirecteurs
Get-DnsServerZone | Select-Object ZoneName, ZoneType, IsDsIntegrated, ReplicationScope, IsReverseLookupZone | Export-Csv "$D\dns\zones.csv" @enc
foreach ($z in Get-DnsServerZone | Where-Object { -not $_.IsAutoCreated -and $_.ZoneName -ne 'TrustAnchors' }) {
  Get-DnsServerResourceRecord -ZoneName $z.ZoneName | Select-Object HostName, RecordType,
    @{n='Donnee';e={ $r=$_.RecordData; if($r.IPv4Address){$r.IPv4Address}elseif($r.NameServer){$r.NameServer}elseif($r.HostNameAlias){$r.HostNameAlias}elseif($r.DomainName){"$($r.DomainName) port $($r.Port)"}elseif($r.PtrDomainName){$r.PtrDomainName}else{''} }}, TimeToLive |
    Export-Csv ("$D\dns\enregistrements-" + ($z.ZoneName -replace '[^\w.-]','_') + '.csv') @enc }
Get-DnsServerForwarder | Select-Object @{n='Redirecteurs';e={$_.IPAddress -join ', '}}, UseRootHint | Export-Csv "$D\dns\redirecteurs.csv" @enc

# DHCP : seulement si le rôle est installé sur SRVDC1
if (Get-WindowsFeature DHCP | Where-Object Installed) {
  Export-DhcpServer -File "$D\dhcp\dhcp-srvdc1.xml" -Force
  Get-DhcpServerv4Scope | Export-Csv "$D\dhcp\etendues.csv" @enc
} else { 'Le rôle DHCP n''est pas installé sur SRVDC1 : sur la maquette, le DHCP est assuré par pfSense (voir maquette/firewall).' | Set-Content "$D\dhcp\LISEZMOI.txt" -Encoding UTF8 }

# Fichiers : partages, DFS, droits NTFS, FSRM
Get-SmbShare | Where-Object { $_.Name -notmatch '\$$' -or $_.Name -eq 'Personnels$' } | Select-Object Name, Path, FolderEnumerationMode, Description | Export-Csv "$D\fichiers\partages.csv" @enc
Get-DfsnFolder -Path '\\neolink.intra\Partages\*' | ForEach-Object { Get-DfsnFolderTarget -Path $_.Path } | Select-Object Path, TargetPath, State | Export-Csv "$D\fichiers\dfs.csv" @enc
Get-ChildItem C:\Partages -Directory -Recurse -Depth 1 | ForEach-Object { "=== $($_.FullName)"; (icacls $_.FullName) | Select-Object -SkipLast 2 } | Set-Content "$D\fichiers\droits-ntfs.txt" -Encoding UTF8
Get-FsrmQuota | Select-Object Path, @{n='Limite';e={"{0} Go" -f ($_.Size/1GB)}}, Template | Export-Csv "$D\fichiers\quotas-fsrm.csv" @enc
Get-FsrmFileScreen | Select-Object Path, Active, @{n='Groupes';e={$_.IncludeGroup -join ', '}} | Export-Csv "$D\fichiers\filtrage-fsrm.csv" @enc

Compress-Archive -Path "$D\*" -DestinationPath C:\Windows\Temp\export-depot.zip -Force
Get-ChildItem $D -Recurse -File | Measure-Object | ForEach-Object { "$($_.Count) fichiers exportés" }

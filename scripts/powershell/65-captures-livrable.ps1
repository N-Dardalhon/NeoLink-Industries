# Captures de la maquette pour le livrable 1 (lecture seule)
$out = @()
$out += "### OU"
$out += Get-ADOrganizationalUnit -Filter * -Properties CanonicalName | Sort-Object CanonicalName | ForEach-Object { $_.CanonicalName }
$ou = (Get-ADOrganizationalUnit -LDAPFilter "(name=NEOLINK)").DistinguishedName
$out += "### COMPTES"
$out += "Utilisateurs : $((Get-ADUser -Filter *).Count) | Ordinateurs : $((Get-ADComputer -Filter *).Count) | Groupes NEOLINK : $((Get-ADGroup -Filter * -SearchBase $ou).Count)"
$out += "### GPO"
foreach ($o in @((Get-ADDomain).DistinguishedName) + (Get-ADOrganizationalUnit -Filter * | ForEach-Object DistinguishedName)) {
  foreach ($g in (Get-GPInheritance -Target $o).GpoLinks) { $out += ("{0,-36} -> {1}" -f $g.DisplayName, (($o -replace '^DC=neolink,DC=intra$','neolink.intra' -replace ',DC=neolink,DC=intra','' -replace 'OU=','') -replace '^DC=neolink,DC=intra$','neolink.intra (domaine)')) }
}
$out | Out-File C:\Windows\Temp\captures.txt -Encoding utf8

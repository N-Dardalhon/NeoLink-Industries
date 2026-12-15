# Export de l'annuaire (OU, groupes, comptes, délégation) et des liaisons de GPO, sans aucun secret
$D = 'C:\Windows\Temp\export-ad'; Remove-Item $D -Recurse -Force -ErrorAction SilentlyContinue; New-Item -ItemType Directory $D | Out-Null
$enc = @{ Delimiter = ';'; Encoding = 'UTF8'; NoTypeInformation = $true }
$dom = (Get-ADDomain).DistinguishedName
Get-ADOrganizationalUnit -Filter * -Properties CanonicalName, Description, ProtectedFromAccidentalDeletion |
  Sort-Object CanonicalName | Select-Object CanonicalName, Name, Description, ProtectedFromAccidentalDeletion, DistinguishedName |
  Export-Csv "$D\unites-organisation.csv" @enc
Get-ADGroup -Filter * -Properties Description, Members |
  Where-Object { $_.DistinguishedName -notmatch 'CN=Builtin' } |
  ForEach-Object { [pscustomobject]@{ Nom = $_.Name; Etendue = "$($_.GroupScope)"; Type = "$($_.GroupCategory)"; Description = $_.Description
      Membres = (($_.Members | ForEach-Object { ($_ -split ',')[0] -replace '^CN=' }) -join ', '); DN = $_.DistinguishedName } } |
  Sort-Object Nom | Export-Csv "$D\groupes.csv" @enc
Get-ADUser -Filter * -Properties Department, Title, EmployeeID, HomeDirectory, HomeDrive, MemberOf |
  ForEach-Object { [pscustomobject]@{ Login = $_.SamAccountName; Nom = $_.Name; Service = $_.Department; Fonction = $_.Title; Matricule = $_.EmployeeID
      Actif = $_.Enabled; Lecteur = $_.HomeDrive; DossierPerso = $_.HomeDirectory
      Groupes = (($_.MemberOf | ForEach-Object { ($_ -split ',')[0] -replace '^CN=' }) -join ', '); DN = $_.DistinguishedName } } |
  Sort-Object DN | Export-Csv "$D\comptes.csv" @enc
Get-ADFineGrainedPasswordPolicy -Filter * | ForEach-Object { [pscustomobject]@{ Nom = $_.Name; Priorite = $_.Precedence; LongueurMin = $_.MinPasswordLength
  SeuilVerrouillage = $_.LockoutThreshold; DureeVerrouillage = "$($_.LockoutDuration)"; AppliqueeA = (($_.AppliesTo | ForEach-Object { ($_ -split ',')[0] -replace '^CN=' }) -join ', ') } } |
  Export-Csv "$D\strategies-mdp-affinees.csv" @enc
$ou = (Get-ADOrganizationalUnit -LDAPFilter '(name=Administratif)').DistinguishedName
(dsacls $ou) | Where-Object { $_ -match 'Support' } | ForEach-Object { $_.Trim() } | Set-Content "$D\delegation-ou-administratif.txt" -Encoding UTF8
$cibles = @($dom) + @(Get-ADOrganizationalUnit -Filter * | ForEach-Object { $_.DistinguishedName })
$liens = foreach ($o in $cibles) { foreach ($l in (Get-GPInheritance -Target $o).GpoLinks) {
  [pscustomobject]@{ GPO = $l.DisplayName; LieeA = ($o -replace ",?DC=neolink,DC=intra$",'' -replace 'OU=',''); Active = $l.Enabled; Appliquee = $l.Enforced; Ordre = $l.Order } } }
$liens | ForEach-Object { if (-not $_.LieeA) { $_.LieeA = 'neolink.intra (domaine)' }; $_ } | Export-Csv "$D\liaisons-gpo.csv" @enc
Get-ChildItem $D | ForEach-Object { "{0} {1} lignes" -f $_.Name, (Get-Content $_.FullName).Count }
Compress-Archive "$D\*" C:\Windows\Temp\export-ad.zip -Force

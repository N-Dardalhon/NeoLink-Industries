# Lab : comptes locaux de PC01 avec un mot de passe simple
param([Parameter(Mandatory)][string]$Pw)
$s = ConvertTo-SecureString $Pw -AsPlainText -Force
foreach ($n in 'admin', (Get-LocalUser | Where-Object SID -like '*-500').Name) {
  try { Set-LocalUser $n -Password $s -ErrorAction Stop; "OK  $n" } catch { "ERR $n : $($_.Exception.Message)" }
}

<#
  Busca en qué regiones tu suscripción puede crear PostgreSQL Flexible Server (B1ms, versión 16).
  Uso:  powershell -ExecutionPolicy Bypass -File infra\find-db-region.ps1
#>
$regions = @("centralus", "eastus", "westus3", "westus2", "southcentralus", "northcentralus", "canadacentral", "mexicocentral", "brazilsouth", "eastus2")
Write-Host "Revisando regiones (tarda unos segundos por región)..." -ForegroundColor Yellow
$found = @()
foreach ($r in $regions) {
  $ok = $false
  try {
    $json = az postgres flexible-server list-skus --location $r -o json 2>$null
    if ($json) {
      $caps = $json | ConvertFrom-Json
      $text = ($caps | ConvertTo-Json -Depth 20)
      if ($text -match '"16"' -and $text -match 'Standard_B1ms') { $ok = $true }
    }
  } catch { }
  if ($ok) { Write-Host "  OK      $r" -ForegroundColor Green; $found += $r } else { Write-Host "  no      $r" -ForegroundColor DarkGray }
}
Write-Host ""
if ($found.Count -gt 0) {
  Write-Host "Usa la primera que salió OK, por ejemplo:" -ForegroundColor Cyan
  Write-Host "  powershell -ExecutionPolicy Bypass -File infra\deploy.ps1 -DbLocation $($found[0])"
} else {
  Write-Host "Ninguna región ofrece PostgreSQL Flexible a esta suscripción. Avísame y usamos PostgreSQL en contenedor." -ForegroundColor Red
}

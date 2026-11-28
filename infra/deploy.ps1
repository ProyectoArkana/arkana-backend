<#
  Despliega el backend de Arkana en Azure (Container Apps + PostgreSQL) con Terraform.

  Requisitos (una sola vez):
    - Azure CLI      winget install Microsoft.AzureCLI
    - Terraform      winget install Hashicorp.Terraform
    - Docker Desktop (abierto)   -> construye la imagen en tu PC
    - az login

  Uso (desde arkana-backend):
    powershell -ExecutionPolicy Bypass -File infra\deploy.ps1
    powershell -ExecutionPolicy Bypass -File infra\deploy.ps1 -Location centralus

  Volver a ejecutarlo publica una nueva versión del código (nueva etiqueta de imagen).
#>
param(
  [string]$Location = "eastus2",
  [string]$DbLocation = "",   # región solo para PostgreSQL si la principal no lo ofrece (ver find-db-region.ps1)
  [string]$ResourceGroup = "rg-arkana-tcg"
)

$ErrorActionPreference = "Stop"
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$backend = Split-Path -Parent $here
$tf = Join-Path $here "terraform"

function Step($msg) { Write-Host "`n==> $msg" -ForegroundColor Yellow }
function Check($code, $what) { if ($code -ne 0) { throw "Falló: $what (código $code)" } }

Step "Comprobando herramientas"
foreach ($cmd in @("az", "terraform")) {
  if (-not (Get-Command $cmd -ErrorAction SilentlyContinue)) { throw "Falta '$cmd'. Instálalo y abre una terminal nueva." }
}
$useDocker = [bool](Get-Command docker -ErrorAction SilentlyContinue)
if ($useDocker) {
  try { docker info *> $null } catch { }
  if ($LASTEXITCODE -ne 0) { Write-Host "Docker no está corriendo: se intentará construir en la nube (az acr build)."; $useDocker = $false }
}

Step "Sesión de Azure"
$sub = $null
try { $sub = az account show --query id -o tsv 2>$null } catch { }
if (-not $sub) { az login | Out-Null; $sub = az account show --query id -o tsv }
$env:ARM_SUBSCRIPTION_ID = $sub
Write-Host ("Suscripción: " + (az account show --query name -o tsv))

Step "Registrando proveedores de recursos (solo la primera vez tarda)"
foreach ($ns in @("Microsoft.App", "Microsoft.OperationalInsights", "Microsoft.ContainerRegistry", "Microsoft.DBforPostgreSQL")) {
  az provider register --namespace $ns --wait | Out-Null
}

Push-Location $tf
try {
  Step "terraform init"
  terraform init -upgrade -input=false
  Check $LASTEXITCODE "terraform init"

  $vars = @("-var", "location=$Location", "-var", "resource_group_name=$ResourceGroup", "-var", "db_location=$DbLocation")

  Step "Creando grupo de recursos y registro de imágenes (ACR)"
  terraform apply -auto-approve -input=false @vars -target="azurerm_container_registry.acr"
  Check $LASTEXITCODE "terraform apply (ACR)"

  $acr = az acr list -g $ResourceGroup --query "[0].name" -o tsv
  $server = az acr list -g $ResourceGroup --query "[0].loginServer" -o tsv
  $tag = Get-Date -Format "yyyyMMdd-HHmmss"
  $image = "$server/arkana-backend:$tag"

  Step "Construyendo y subiendo la imagen $image"
  if ($useDocker) {
    az acr login --name $acr
    Check $LASTEXITCODE "az acr login"
    docker build --platform linux/amd64 -t $image $backend
    Check $LASTEXITCODE "docker build"
    docker push $image
    Check $LASTEXITCODE "docker push"
  } else {
    az acr build --registry $acr --image "arkana-backend:$tag" --platform linux/amd64 $backend
    Check $LASTEXITCODE "az acr build (si tu suscripción no permite ACR Tasks, abre Docker Desktop y vuelve a ejecutar)"
  }

  Step "Creando PostgreSQL, Container Apps y monitoreo (la base de datos tarda 5-10 min la primera vez)"
  terraform apply -auto-approve -input=false @vars -var "image_tag=$tag"
  Check $LASTEXITCODE "terraform apply"

  $url = terraform output -raw api_url
}
finally {
  Pop-Location
}

Step "Esperando a que el API responda en $url/health"
$ok = $false
for ($i = 1; $i -le 40; $i++) {
  try {
    $r = Invoke-RestMethod -Uri "$url/health" -TimeoutSec 10
    if ($r.status -eq "up") { $ok = $true; break }
  } catch { }
  Start-Sleep -Seconds 10
}

Write-Host ""
if ($ok) {
  Write-Host "LISTO. El backend de Arkana está en Azure:" -ForegroundColor Green
} else {
  Write-Host "El API aún no responde (puede tardar unos minutos más). Revisa los logs con:" -ForegroundColor Red
  Write-Host "  az containerapp logs show -n ca-arkana-api -g $ResourceGroup --follow"
}
Write-Host ""
Write-Host "  $url" -ForegroundColor Cyan
Write-Host ""
Write-Host "Pega esa URL en ArkanaMobile/src/api/config.ts  ->  const CLOUD_URL = '$url';"

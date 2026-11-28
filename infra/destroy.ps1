<#
  Borra TODA la infraestructura de Arkana en Azure (para no gastar créditos después de la evaluación).
  Uso (desde arkana-backend):  powershell -ExecutionPolicy Bypass -File infra\destroy.ps1
#>
param([string]$Location = "eastus2", [string]$DbLocation = "", [string]$ResourceGroup = "rg-arkana-tcg")
$ErrorActionPreference = "Stop"
$env:ARM_SUBSCRIPTION_ID = az account show --query id -o tsv
Push-Location (Join-Path (Split-Path -Parent $MyInvocation.MyCommand.Path) "terraform")
try {
  terraform destroy -auto-approve -var "location=$Location" -var "resource_group_name=$ResourceGroup" -var "db_location=$DbLocation"
} finally { Pop-Location }

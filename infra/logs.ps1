# Muestra en vivo los logs del backend en Azure (los 6 microservicios)
param([string]$ResourceGroup = "rg-arkana-tcg")
az containerapp logs show -n ca-arkana-api -g $ResourceGroup --follow --tail 100

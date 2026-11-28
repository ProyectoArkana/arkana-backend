# Arkana TCG · Despliegue en Azure (Terraform)

## Arquitectura

```mermaid
flowchart LR
  subgraph Celular
    APP[App React Native<br/>NFC + Socket.IO]
  end
  subgraph Azure["Azure · rg-arkana-tcg"]
    subgraph CAE["Container Apps Environment"]
      CA["Container App ca-arkana-api<br/>HTTPS público · 1 réplica<br/>api-gateway :3000<br/>auth · users · cards<br/>matchmaking · match"]
    end
    ACR[(Container Registry<br/>imagen arkana-backend)]
    PG[(PostgreSQL Flexible Server 16<br/>arkana_db · TLS)]
    LOG[Log Analytics<br/>logs y métricas]
  end
  APP -- "HTTPS (REST) / WSS (Socket.IO)" --> CA
  ACR -- "imagen" --> CA
  CA -- "SQL sobre TLS" --> PG
  CA -- "stdout/stderr" --> LOG
```

| Recurso | Para qué | Tamaño (demo) |
|---|---|---|
| Azure Container Apps | Ejecuta los 6 microservicios Node.js; el gateway es el único puerto expuesto (HTTPS con certificado administrado, WebSockets incluidos). | 0.5 vCPU · 1 GiB · 1 réplica |
| Azure Database for PostgreSQL Flexible | Usuarios, catálogo, etiquetas NFC, galería, historial. | B1ms · 32 GB · 7 días de respaldo |
| Azure Container Registry | Guarda la imagen Docker del backend (versionada por fecha). | Basic |
| Log Analytics | Logs centralizados de los contenedores (monitoreo). | 30 días |

**Decisiones**
- **Una réplica:** la cola de matchmaking y las partidas viven en memoria (el equipo de 5 cartas es efímero por diseño), así que escalar a 2+ réplicas partiría el estado. Para escalar habría que mover ese estado a Redis.
- **Un contenedor con los 6 servicios:** se comunican por `127.0.0.1` sin red interna ni descubrimiento de servicios. Es más simple y barato para el MVP; el siguiente paso sería un Container App por servicio.
- **Migraciones automáticas:** al arrancar, `scripts/migrate.js` ejecuta `init-db.sql` y las semillas (todas idempotentes), así la base queda lista sin conectarse a mano.
- **Seguridad:** HTTPS obligatorio; PostgreSQL con TLS y firewall solo para servicios de Azure; contraseña de BD, `JWT_SECRET` e `INTERNAL_API_KEY` generadas por Terraform y guardadas como *secrets* del Container App (no en el código ni en la imagen); contenedor sin root; límite de peticiones por IP real (`TRUST_PROXY`).
- **Infraestructura como código:** todo se crea y se destruye con Terraform; el estado (`*.tfstate`) contiene secretos y está en `.gitignore`.

## Desplegar

Requisitos (una vez): [Azure CLI](https://learn.microsoft.com/cli/azure/install-azure-cli), [Terraform](https://developer.hashicorp.com/terraform/install), Docker Desktop abierto, y `az login`.

```powershell
cd arkana-backend
powershell -ExecutionPolicy Bypass -File infra\deploy.ps1
```

Tarda 10-15 minutos la primera vez (PostgreSQL es lo más lento). Al final imprime la URL, por ejemplo
`https://ca-arkana-api.happyriver-1234.eastus2.azurecontainerapps.io`. Pégala en
`ArkanaMobile/src/api/config.ts` → `const CLOUD_URL = '...'` y recompila la app / APK.

Para publicar cambios del código, vuelve a ejecutar `deploy.ps1` (crea una imagen nueva y una nueva revisión).

**Si tu suscripción (Azure for Students) restringe la región**, usa otra:
`infra\deploy.ps1 -Location centralus` (o `westus3`, `canadacentral`, `mexicocentral`).

## Operar

```powershell
powershell -File infra\logs.ps1                            # logs en vivo de los 6 servicios
az containerapp revision list -n ca-arkana-api -g rg-arkana-tcg -o table
cd infra\terraform; terraform output                       # URL, servidor de BD, ACR
terraform output -raw postgres_password                    # contraseña de arkana_admin
```

Vincular chips NFC a cartas en la base de la nube (agrega tu IP con `-var admin_ip=TU.IP` o desde el portal):
```powershell
$env:DB_HOST = (terraform output -raw postgres_host); $env:DB_PORT = "5432"; $env:DB_SSL = "true"
$env:DB_PASSWORD = (terraform output -raw postgres_password); $env:DB_USER = "arkana_admin"; $env:DB_NAME = "arkana_db"
cd ..\..; npm run tag:register -- list
```

En el portal de Azure: *Container Apps → ca-arkana-api → Monitoring → Log stream / Metrics* para la evidencia de monitoreo.

## Borrar todo (para no gastar créditos)

```powershell
powershell -ExecutionPolicy Bypass -File infra\destroy.ps1
```

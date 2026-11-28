# ============================================================================================
# ARKANA TCG · Infraestructura en Azure
#
#   App móvil ──HTTPS/WSS──▶ Azure Container Apps (gateway :3000 + 5 microservicios Node.js)
#                                 │  TLS
#                                 ▼
#                           Azure Database for PostgreSQL (Flexible Server)
#
#   · Azure Container Registry guarda la imagen Docker del backend.
#   · Log Analytics recibe los logs de los contenedores (monitoreo).
#   · Contraseñas y secretos se generan aquí y viajan como "secrets" del Container App.
# ============================================================================================

resource "random_string" "suffix" {
  length  = 5
  upper   = false
  special = false
}

resource "random_password" "db" {
  length           = 24
  special          = true
  override_special = "-_"
  min_upper        = 2
  min_lower        = 2
  min_numeric      = 2
}

resource "random_password" "jwt" {
  length  = 48
  special = false
}

resource "random_password" "internal_key" {
  length  = 32
  special = false
}

locals {
  suffix = random_string.suffix.result
  tags   = var.tags
}

# --------------------------------------------------------------------------- Grupo de recursos
resource "azurerm_resource_group" "rg" {
  name     = var.resource_group_name
  location = var.location
  tags     = local.tags
}

# --------------------------------------------------------------------------- Monitoreo
resource "azurerm_log_analytics_workspace" "logs" {
  name                = "log-arkana-${local.suffix}"
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name
  sku                 = "PerGB2018"
  retention_in_days   = 30
  tags                = local.tags
}

# --------------------------------------------------------------------------- Registro de imágenes
resource "azurerm_container_registry" "acr" {
  name                = "acrarkana${local.suffix}"
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name
  sku                 = "Basic"
  admin_enabled       = true
  tags                = local.tags
}

# --------------------------------------------------------------------------- Base de datos
resource "azurerm_postgresql_flexible_server" "db" {
  name                          = "psql-arkana-${local.suffix}"
  location                      = var.db_location != "" ? var.db_location : azurerm_resource_group.rg.location
  resource_group_name           = azurerm_resource_group.rg.name
  version                       = "16"
  administrator_login           = "arkana_admin"
  administrator_password        = random_password.db.result
  sku_name                      = "B_Standard_B1ms" # 1 vCore burstable: suficiente para el MVP
  storage_mb                    = 32768
  backup_retention_days         = 7
  public_network_access_enabled = true
  tags                          = local.tags

  lifecycle {
    ignore_changes = [zone] # Azure elige la zona; no recrear el servidor por eso
  }
}

# init-db.sql usa gen_random_uuid() de pgcrypto: en Azure hay que permitir la extensión
resource "azurerm_postgresql_flexible_server_configuration" "extensions" {
  name      = "azure.extensions"
  server_id = azurerm_postgresql_flexible_server.db.id
  value     = "PGCRYPTO"
}

resource "azurerm_postgresql_flexible_server_database" "arkana" {
  name      = "arkana_db"
  server_id = azurerm_postgresql_flexible_server.db.id
  charset   = "UTF8"
  collation = "en_US.utf8"
}

# Solo los servicios de Azure (el Container App) pueden entrar a la base de datos
resource "azurerm_postgresql_flexible_server_firewall_rule" "azure_services" {
  name             = "AllowAzureServices"
  server_id        = azurerm_postgresql_flexible_server.db.id
  start_ip_address = "0.0.0.0"
  end_ip_address   = "0.0.0.0"
}

# Opcional: tu IP, para revisar la base de datos con psql o DBeaver
resource "azurerm_postgresql_flexible_server_firewall_rule" "admin" {
  count            = var.admin_ip == "" ? 0 : 1
  name             = "AdminIP"
  server_id        = azurerm_postgresql_flexible_server.db.id
  start_ip_address = var.admin_ip
  end_ip_address   = var.admin_ip
}

# --------------------------------------------------------------------------- Contenedores
resource "azurerm_container_app_environment" "env" {
  name                       = "cae-arkana-${local.suffix}"
  location                   = azurerm_resource_group.rg.location
  resource_group_name        = azurerm_resource_group.rg.name
  log_analytics_workspace_id = azurerm_log_analytics_workspace.logs.id
  tags                       = local.tags
}

resource "azurerm_container_app" "api" {
  name                         = "ca-arkana-api"
  container_app_environment_id = azurerm_container_app_environment.env.id
  resource_group_name          = azurerm_resource_group.rg.name
  revision_mode                = "Single"
  tags                         = local.tags

  registry {
    server               = azurerm_container_registry.acr.login_server
    username             = azurerm_container_registry.acr.admin_username
    password_secret_name = "acr-password"
  }

  secret {
    name  = "acr-password"
    value = azurerm_container_registry.acr.admin_password
  }
  secret {
    name  = "db-password"
    value = random_password.db.result
  }
  secret {
    name  = "jwt-secret"
    value = random_password.jwt.result
  }
  secret {
    name  = "internal-key"
    value = random_password.internal_key.result
  }

  # HTTPS público con certificado administrado por Azure. WebSockets (Socket.IO) incluidos.
  ingress {
    external_enabled           = true
    target_port                = 3000
    transport                  = "auto"
    allow_insecure_connections = false

    traffic_weight {
      latest_revision = true
      percentage      = 100
    }
  }

  template {
    # Las partidas y la cola de matchmaking viven en memoria: UNA réplica siempre encendida.
    min_replicas = 1
    max_replicas = 1

    container {
      name   = "arkana-backend"
      image  = "${azurerm_container_registry.acr.login_server}/arkana-backend:${var.image_tag}"
      cpu    = 0.5
      memory = "1Gi"

      env {
        name  = "NODE_ENV"
        value = "production"
      }
      env {
        name  = "GATEWAY_PORT"
        value = "3000"
      }
      env {
        name  = "TRUST_PROXY"
        value = "1"
      }
      env {
        name  = "DB_HOST"
        value = azurerm_postgresql_flexible_server.db.fqdn
      }
      env {
        name  = "DB_PORT"
        value = "5432"
      }
      env {
        name  = "DB_USER"
        value = azurerm_postgresql_flexible_server.db.administrator_login
      }
      env {
        name        = "DB_PASSWORD"
        secret_name = "db-password"
      }
      env {
        name  = "DB_NAME"
        value = azurerm_postgresql_flexible_server_database.arkana.name
      }
      env {
        name  = "DB_SSL"
        value = "true"
      }
      env {
        name        = "JWT_SECRET"
        secret_name = "jwt-secret"
      }
      env {
        name        = "INTERNAL_API_KEY"
        secret_name = "internal-key"
      }
      env {
        name  = "MAX_COPIES_PER_CARD"
        value = tostring(var.max_copies_per_card)
      }
      env {
        name  = "DISCONNECT_GRACE_SECONDS"
        value = "30"
      }
    }
  }

  depends_on = [
    azurerm_postgresql_flexible_server_configuration.extensions,
    azurerm_postgresql_flexible_server_firewall_rule.azure_services,
  ]
}

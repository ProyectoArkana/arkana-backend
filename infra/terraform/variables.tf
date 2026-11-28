variable "location" {
  description = "Región de Azure. Con Azure for Students, si una región está restringida prueba otra (eastus2, centralus, westus3, canadacentral, mexicocentral)."
  type        = string
  default     = "eastus2"
}

variable "db_location" {
  description = "Región SOLO para PostgreSQL (vacío = la misma que el resto). Algunas suscripciones no ofrecen PostgreSQL Flexible en todas las regiones; usa infra/find-db-region.ps1 para encontrar una."
  type        = string
  default     = ""
}

variable "resource_group_name" {
  description = "Grupo de recursos donde vive todo Arkana."
  type        = string
  default     = "rg-arkana-tcg"
}

variable "image_tag" {
  description = "Etiqueta de la imagen arkana-backend en el ACR (la pone deploy.ps1)."
  type        = string
  default     = "latest"
}

variable "max_copies_per_card" {
  description = "Veces que el mismo chip NFC puede ir en un equipo (1-5)."
  type        = number
  default     = 2
}

variable "admin_ip" {
  description = "Tu IP pública para conectarte a PostgreSQL con psql/DBeaver (opcional). Vacío = solo servicios de Azure."
  type        = string
  default     = ""
}

variable "tags" {
  description = "Etiquetas para identificar y costear los recursos."
  type        = map(string)
  default = {
    proyecto = "arkana-tcg"
    entorno  = "demo"
    gestion  = "terraform"
  }
}

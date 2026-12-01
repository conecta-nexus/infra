# ==============================================================================
# Cloud SQL (PostgreSQL 16) Instance, Databases & Credentials
# ==============================================================================

resource "random_id" "db_suffix" {
  count       = var.use_cloud_sql ? 1 : 0
  byte_length = 3
}

resource "random_password" "generated_password" {
  count   = var.use_cloud_sql ? 1 : 0
  length  = 20
  special = false
}

locals {
  db_password = var.db_password != "" ? var.db_password : (
    var.use_cloud_sql ? random_password.generated_password[0].result : ""
  )

  # All microservice databases to provision when use_cloud_sql = true
  microservice_databases = [
    "db_auth",          # Auth microservice
    "db_profiles",      # Profile microservice
    "db_applications",  # Application microservice
    "db_moderation",    # Moderation microservice
    "db_notifications", # Notification microservice
  ]
}

resource "google_sql_database_instance" "postgres" {
  count            = var.use_cloud_sql ? 1 : 0
  name             = "${var.db_instance_name}-${random_id.db_suffix[0].hex}"
  database_version = "POSTGRES_16"
  region           = var.region

  # Important for dev/class environments so destruction isn't blocked
  deletion_protection = false

  settings {
    edition           = var.db_edition
    tier              = var.db_tier
    disk_size         = 10
    disk_type         = "PD_SSD"
    availability_type = "ZONAL"

    database_flags {
      name  = "max_connections"
      value = "100"
    }

    database_flags {
      name  = "shared_buffers"
      value = "16384" # 128MB (in 8kB blocks)
    }

    database_flags {
      name  = "work_mem"
      value = "16384" # 16MB (in kB) for JSONB indexing optimization
    }

    ip_configuration {
      ipv4_enabled = true
    }

    backup_configuration {
      enabled    = true
      start_time = "04:00"
    }

    user_labels = {
      project     = "conecta-nexus"
      environment = var.environment
    }
  }

  depends_on = [
    google_project_service.services["sqladmin.googleapis.com"]
  ]
}

# Microservice Database User
resource "google_sql_user" "db_user" {
  count    = var.use_cloud_sql ? 1 : 0
  name     = var.db_user
  instance = google_sql_database_instance.postgres[0].name
  password = local.db_password
}

# Cloud SQL IAM Database User for Challenge / Cloud Run Service Account
resource "google_sql_user" "iam_challenge_sa_user" {
  count    = var.use_cloud_sql ? 1 : 0
  name     = trimsuffix(google_service_account.cloud_run_sa.email, ".gserviceaccount.com")
  instance = google_sql_database_instance.postgres[0].name
  type     = "CLOUD_IAM_SERVICE_ACCOUNT"
}

# Dedicated database resource for Challenge microservice
resource "google_sql_database" "challenges" {
  count    = var.use_cloud_sql ? 1 : 0
  name     = "db_challenges"
  instance = google_sql_database_instance.postgres[0].name
}

# Provision databases for each microservice declaratively
resource "google_sql_database" "databases" {
  for_each = var.use_cloud_sql ? toset(local.microservice_databases) : toset([])

  name     = each.key
  instance = google_sql_database_instance.postgres[0].name
}

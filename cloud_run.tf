# ==============================================================================
# Cloud Run Services (Phase 2 - Enabled when deploy_services = true)
# ==============================================================================

# ------------------------------------------------------------------------------
# RSA Key Pair for RS256 JWT Authentication (ADR-002)
# ------------------------------------------------------------------------------
resource "tls_private_key" "jwt_key" {
  algorithm = "RSA"
  rsa_bits  = 2048
}

locals {
  jwt_private_key = var.jwt_private_key != "" ? var.jwt_private_key : tls_private_key.jwt_key.private_key_pem
  jwt_public_key  = var.jwt_public_key != "" ? var.jwt_public_key : tls_private_key.jwt_key.public_key_pem

  gateway_default_url = "https://conecta-gateway-${data.google_project.current.number}.${var.region}.run.app"
  frontend_base_url   = trimspace(var.frontend_base_url) != "" ? trimspace(var.frontend_base_url) : local.gateway_default_url

  cloudsql_connection_name = var.use_cloud_sql ? google_sql_database_instance.postgres[0].connection_name : ""
  cloudsql_socket          = var.use_cloud_sql ? "/cloudsql/${local.cloudsql_connection_name}" : ""
  challenge_db_name        = var.use_cloud_sql ? google_sql_database.challenges[0].name : "db_challenges"

  required_db_services = ["auth", "profile", "challenge", "application", "notification", "moderation"]
  missing_external_db_urls = [
    for svc in local.required_db_services : svc
    if trimspace(lookup(var.service_database_urls, svc, "")) == ""
  ]

  service_database_urls = {
    auth         = lookup(var.service_database_urls, "auth", "postgresql+asyncpg://${var.db_user}:${local.db_password}@/db_auth?host=${local.cloudsql_socket}")
    profile      = lookup(var.service_database_urls, "profile", "postgresql://${var.db_user}:${local.db_password}@/db_profiles?host=${local.cloudsql_socket}")
    challenge    = lookup(var.service_database_urls, "challenge", "postgresql+asyncpg://${var.db_user}:${local.db_password}@/${local.challenge_db_name}?host=${local.cloudsql_socket}")
    application  = lookup(var.service_database_urls, "application", "postgresql://${var.db_user}:${local.db_password}@/db_applications?host=${local.cloudsql_socket}")
    notification = lookup(var.service_database_urls, "notification", "postgresql+asyncpg://${var.db_user}:${local.db_password}@/db_notifications?host=${local.cloudsql_socket}")
    moderation   = lookup(var.service_database_urls, "moderation", "postgresql://${var.db_user}:${local.db_password}@/db_moderation?host=${local.cloudsql_socket}")
  }
}

resource "terraform_data" "database_constraint" {
  lifecycle {
    precondition {
      condition     = var.use_cloud_sql || length(local.missing_external_db_urls) == 0
      error_message = "When use_cloud_sql = false (e.g. Supabase), service_database_urls must define non-empty URLs for all services: auth, profile, challenge, application, notification, moderation."
    }
  }
}

resource "terraform_data" "internal_service_token_constraint" {
  lifecycle {
    precondition {
      condition     = !var.deploy_services || trimspace(var.internal_service_token) != ""
      error_message = "When deploy_services = true, internal_service_token must be set (a signed RS256 service JWT matching jwt_public_key). Run python3 scripts/generate_jwt_tfvars.py to generate a keypair + service token."
    }
  }
}

# ------------------------------------------------------------------------------
# 1. Microservice: Auth (FastAPI + uv)
# ------------------------------------------------------------------------------
resource "google_cloud_run_v2_service" "auth" {
  count               = var.deploy_services ? 1 : 0
  name                = "conecta-auth"
  location            = var.region
  ingress             = "INGRESS_TRAFFIC_ALL"
  deletion_protection = false

  template {
    service_account = google_service_account.cloud_run_sa.email

    scaling {
      min_instance_count = 0
      max_instance_count = var.cloud_run_max_instances
    }

    dynamic "volumes" {
      for_each = var.use_cloud_sql ? [1] : []
      content {
        name = "cloudsql"
        cloud_sql_instance {
          instances = [local.cloudsql_connection_name]
        }
      }
    }

    containers {
      image = "${local.artifact_repo_url}/auth:${var.image_tag}"

      ports {
        container_port = 8000
      }

      dynamic "volume_mounts" {
        for_each = var.use_cloud_sql ? [1] : []
        content {
          name       = "cloudsql"
          mount_path = "/cloudsql"
        }
      }

      env {
        name  = "PYTHONUNBUFFERED"
        value = "1"
      }
      env {
        name  = "APP_ENV"
        value = "production"
      }
      env {
        name  = "DB_ECHO"
        value = "false"
      }
      env {
        name  = "DB_POOL_SIZE"
        value = "2"
      }
      env {
        name  = "DB_MAX_OVERFLOW"
        value = "2"
      }
      env {
        name  = "DATABASE_URL"
        value = local.service_database_urls["auth"]
      }
      env {
        name  = "JWT_PRIVATE_KEY"
        value = local.jwt_private_key
      }
      env {
        name  = "JWT_PUBLIC_KEY"
        value = local.jwt_public_key
      }

      resources {
        limits = {
          cpu    = "1"
          memory = "512Mi"
        }
      }
    }
  }

  depends_on = [
    terraform_data.database_constraint,
    google_sql_database.databases,
    google_sql_user.db_user,
    google_project_service.services["run.googleapis.com"]
  ]
}

# ------------------------------------------------------------------------------
# 2. Microservice: Profile (Django + DRF + uv)
# ------------------------------------------------------------------------------
resource "google_cloud_run_v2_service" "profile" {
  count               = var.deploy_services ? 1 : 0
  name                = "conecta-profile"
  location            = var.region
  ingress             = "INGRESS_TRAFFIC_ALL"
  deletion_protection = false

  template {
    service_account = google_service_account.cloud_run_sa.email

    scaling {
      min_instance_count = 0
      max_instance_count = var.cloud_run_max_instances
    }

    dynamic "volumes" {
      for_each = var.use_cloud_sql ? [1] : []
      content {
        name = "cloudsql"
        cloud_sql_instance {
          instances = [local.cloudsql_connection_name]
        }
      }
    }

    containers {
      image = "${local.artifact_repo_url}/profile:${var.image_tag}"

      ports {
        container_port = 8000
      }

      dynamic "volume_mounts" {
        for_each = var.use_cloud_sql ? [1] : []
        content {
          name       = "cloudsql"
          mount_path = "/cloudsql"
        }
      }

      env {
        name  = "PYTHONUNBUFFERED"
        value = "1"
      }
      env {
        name  = "DJANGO_DEBUG"
        value = "False"
      }
      env {
        name  = "DJANGO_ALLOWED_HOSTS"
        value = "*"
      }
      env {
        name  = "DJANGO_SECRET_KEY"
        value = var.django_secret_key
      }
      env {
        name  = "POSTGRES_CONN_MAX_AGE"
        value = "0"
      }
      env {
        name  = "DATABASE_URL"
        value = local.service_database_urls["profile"]
      }
      dynamic "env" {
        for_each = var.use_cloud_sql ? {
          POSTGRES_DB       = "db_profiles"
          POSTGRES_USER     = var.db_user
          POSTGRES_PASSWORD = local.db_password
          POSTGRES_HOST     = local.cloudsql_socket
          POSTGRES_PORT     = "5432"
        } : {}
        content {
          name  = env.key
          value = env.value
        }
      }
      env {
        name  = "JWT_PUBLIC_KEY"
        value = local.jwt_public_key
      }

      resources {
        limits = {
          cpu    = "1"
          memory = "512Mi"
        }
      }
    }
  }

  depends_on = [
    terraform_data.database_constraint,
    google_sql_database.databases,
    google_sql_user.db_user,
    google_project_service.services["run.googleapis.com"]
  ]
}

# ------------------------------------------------------------------------------
# 3. Frontend: Nuxt 4 (Vue 3, Vite, Tailwind CSS)
# ------------------------------------------------------------------------------
resource "google_cloud_run_v2_service" "frontend" {
  count               = var.deploy_services ? 1 : 0
  name                = "conecta-frontend"
  location            = var.region
  ingress             = "INGRESS_TRAFFIC_ALL"
  deletion_protection = false

  template {
    service_account = google_service_account.cloud_run_sa.email

    containers {
      image = "${local.artifact_repo_url}/frontend:${var.image_tag}"

      ports {
        container_port = 3000
      }

      env {
        name  = "HOST"
        value = "0.0.0.0"
      }
      env {
        name  = "NODE_ENV"
        value = "production"
      }
      env {
        name  = "NUXT_TELEMETRY_DISABLED"
        value = "1"
      }
      env {
        name  = "NUXT_PUBLIC_API_BASE"
        value = "/api/v1"
      }
      env {
        name  = "NUXT_SSR_API_BASE"
        value = "${local.frontend_base_url}/api/v1"
      }

      resources {
        limits = {
          cpu    = "1"
          memory = "512Mi"
        }
      }
    }
  }

  depends_on = [
    google_project_service.services["run.googleapis.com"]
  ]
}

# ------------------------------------------------------------------------------
# 4. API Gateway: Nginx Reverse Proxy
# ------------------------------------------------------------------------------
resource "google_cloud_run_v2_service" "gateway" {
  count               = var.deploy_services ? 1 : 0
  name                = "conecta-gateway"
  location            = var.region
  ingress             = "INGRESS_TRAFFIC_ALL"
  deletion_protection = false

  template {
    service_account = google_service_account.cloud_run_sa.email

    containers {
      image = "${local.artifact_repo_url}/gateway:${var.image_tag}"

      ports {
        container_port = 80
      }

      env {
        name  = "AUTH_URL"
        value = google_cloud_run_v2_service.auth[0].uri
      }
      env {
        name  = "PROFILE_URL"
        value = google_cloud_run_v2_service.profile[0].uri
      }
      env {
        name  = "CHALLENGE_URL"
        value = google_cloud_run_v2_service.challenge[0].uri
      }
      env {
        name  = "APPLICATION_URL"
        value = google_cloud_run_v2_service.application[0].uri
      }
      env {
        name  = "NOTIFICATION_URL"
        value = google_cloud_run_v2_service.notification[0].uri
      }
      env {
        name  = "MODERATION_URL"
        value = google_cloud_run_v2_service.moderation[0].uri
      }
      env {
        name  = "FRONTEND_URL"
        value = google_cloud_run_v2_service.frontend[0].uri
      }

      resources {
        limits = {
          cpu    = "1"
          memory = "512Mi"
        }
      }
    }
  }

  depends_on = [
    google_cloud_run_v2_service.auth,
    google_cloud_run_v2_service.profile,
    google_cloud_run_v2_service.challenge,
    google_cloud_run_v2_service.application,
    google_cloud_run_v2_service.notification,
    google_cloud_run_v2_service.moderation,
    google_cloud_run_v2_service.frontend,
    google_project_service.services["run.googleapis.com"]
  ]
}

# ------------------------------------------------------------------------------
# Serverless VPC Access Connector: Challenge
# ------------------------------------------------------------------------------
resource "google_vpc_access_connector" "challenge" {
  count         = (var.deploy_services && var.use_cloud_sql) ? 1 : 0
  name          = "conecta-challenge-vpc"
  region        = var.region
  network       = var.challenge_vpc_network
  ip_cidr_range = var.challenge_vpc_connector_cidr
  min_instances = var.challenge_vpc_min_instances
  max_instances = var.challenge_vpc_max_instances
  machine_type  = "e2-micro"

  depends_on = [
    google_project_service.services["vpcaccess.googleapis.com"]
  ]
}

# ------------------------------------------------------------------------------
# 5. Microservice: Challenge (FastAPI + uv)
# ------------------------------------------------------------------------------
resource "google_cloud_run_v2_service" "challenge" {
  count               = var.deploy_services ? 1 : 0
  name                = "conecta-challenge"
  location            = var.region
  ingress             = "INGRESS_TRAFFIC_ALL"
  deletion_protection = false

  template {
    service_account = google_service_account.cloud_run_sa.email

    scaling {
      min_instance_count = 0
      max_instance_count = var.cloud_run_max_instances
    }

    dynamic "vpc_access" {
      for_each = var.use_cloud_sql ? [1] : []
      content {
        connector = google_vpc_access_connector.challenge[0].id
        egress    = "PRIVATE_RANGES_ONLY"
      }
    }

    dynamic "volumes" {
      for_each = var.use_cloud_sql ? [1] : []
      content {
        name = "cloudsql"
        cloud_sql_instance {
          instances = [local.cloudsql_connection_name]
        }
      }
    }

    containers {
      image = "${local.artifact_repo_url}/challenge:${var.image_tag}"

      ports {
        container_port = 8000
      }

      dynamic "volume_mounts" {
        for_each = var.use_cloud_sql ? [1] : []
        content {
          name       = "cloudsql"
          mount_path = "/cloudsql"
        }
      }

      env {
        name  = "PYTHONUNBUFFERED"
        value = "1"
      }
      env {
        name  = "APP_ENV"
        value = "production"
      }
      env {
        name  = "DB_ECHO"
        value = "false"
      }
      env {
        name  = "DB_POOL_SIZE"
        value = "2"
      }
      env {
        name  = "DB_MAX_OVERFLOW"
        value = "2"
      }
      env {
        name  = "DATABASE_URL"
        value = local.service_database_urls["challenge"]
      }
      env {
        name  = "JWT_PUBLIC_KEY"
        value = local.jwt_public_key
      }
      env {
        name  = "JWT_PUBLIC_KEY_PATH"
        value = "certs/jwt_public.pem"
      }
      env {
        name  = "STORAGE_PROVIDER"
        value = "gcs"
      }
      env {
        name  = "STORAGE_AUTO_CREATE_BUCKET"
        value = "false"
      }
      env {
        name  = "STORAGE_BUCKET"
        value = google_storage_bucket.challenge_attachments.name
      }
      env {
        name  = "STORAGE_REGION"
        value = var.region
      }
      env {
        name  = "GCS_SIGNING_SERVICE_ACCOUNT"
        value = google_service_account.cloud_run_sa.email
      }

      resources {
        limits = {
          cpu    = "1"
          memory = "512Mi"
        }
      }
    }
  }

  depends_on = [
    terraform_data.database_constraint,
    google_sql_database.databases,
    google_sql_database.challenges,
    google_sql_user.db_user,
    google_project_service.services["run.googleapis.com"],
    google_vpc_access_connector.challenge
  ]
}

# ------------------------------------------------------------------------------
# 6. Microservice: Application (Django + DRF + uv)
# ------------------------------------------------------------------------------
resource "google_cloud_run_v2_service" "application" {
  count               = var.deploy_services ? 1 : 0
  name                = "conecta-application"
  location            = var.region
  ingress             = "INGRESS_TRAFFIC_ALL"
  deletion_protection = false

  template {
    service_account = google_service_account.cloud_run_sa.email

    scaling {
      min_instance_count = 0
      max_instance_count = var.cloud_run_max_instances
    }

    dynamic "volumes" {
      for_each = var.use_cloud_sql ? [1] : []
      content {
        name = "cloudsql"
        cloud_sql_instance {
          instances = [local.cloudsql_connection_name]
        }
      }
    }

    containers {
      image = "${local.artifact_repo_url}/application:${var.image_tag}"

      ports {
        container_port = 8000
      }

      dynamic "volume_mounts" {
        for_each = var.use_cloud_sql ? [1] : []
        content {
          name       = "cloudsql"
          mount_path = "/cloudsql"
        }
      }

      env {
        name  = "PYTHONUNBUFFERED"
        value = "1"
      }
      env {
        name  = "DEBUG"
        value = "False"
      }
      env {
        name  = "ALLOWED_HOSTS"
        value = "*"
      }
      env {
        name  = "SECRET_KEY"
        value = var.django_secret_key
      }
      env {
        name  = "DATABASE_URL"
        value = local.service_database_urls["application"]
      }
      dynamic "env" {
        for_each = var.use_cloud_sql ? {
          POSTGRES_DB       = "db_applications"
          POSTGRES_USER     = var.db_user
          POSTGRES_PASSWORD = local.db_password
          POSTGRES_HOST     = local.cloudsql_socket
          POSTGRES_PORT     = "5432"
        } : {}
        content {
          name  = env.key
          value = env.value
        }
      }
      env {
        name  = "JWT_PUBLIC_KEY"
        value = local.jwt_public_key
      }
      env {
        name  = "CHALLENGE_SERVICE_URL"
        value = google_cloud_run_v2_service.challenge[0].uri
      }
      env {
        name  = "PROFILE_SERVICE_URL"
        value = google_cloud_run_v2_service.profile[0].uri
      }
      env {
        name  = "NOTIFICATION_SERVICE_URL"
        value = google_cloud_run_v2_service.notification[0].uri
      }
      env {
        name  = "APPLICATION_EVENT_SECRET"
        value = var.application_event_secret
      }
      env {
        name  = "INTERNAL_SERVICE_TOKEN"
        value = var.internal_service_token
      }
      env {
        name  = "CHALLENGE_SERVICE_TIMEOUT_SECONDS"
        value = "5.0"
      }

      resources {
        limits = {
          cpu    = "1"
          memory = "512Mi"
        }
      }
    }
  }

  depends_on = [
    terraform_data.database_constraint,
    terraform_data.internal_service_token_constraint,
    google_sql_database.databases,
    google_sql_user.db_user,
    google_cloud_run_v2_service.challenge,
    google_cloud_run_v2_service.profile,
    google_cloud_run_v2_service.notification,
    google_project_service.services["run.googleapis.com"]
  ]
}

# ------------------------------------------------------------------------------
# 7. Microservice: Notification (FastAPI + SQLAlchemy Async + uv)
# ------------------------------------------------------------------------------
resource "google_cloud_run_v2_service" "notification" {
  count               = var.deploy_services ? 1 : 0
  name                = "conecta-notification"
  location            = var.region
  ingress             = "INGRESS_TRAFFIC_ALL"
  deletion_protection = false

  template {
    service_account = google_service_account.cloud_run_sa.email

    scaling {
      min_instance_count = 0
      max_instance_count = var.cloud_run_max_instances
    }

    dynamic "volumes" {
      for_each = var.use_cloud_sql ? [1] : []
      content {
        name = "cloudsql"
        cloud_sql_instance {
          instances = [local.cloudsql_connection_name]
        }
      }
    }

    containers {
      image = "${local.artifact_repo_url}/notification:${var.image_tag}"

      ports {
        container_port = 8000
      }

      dynamic "volume_mounts" {
        for_each = var.use_cloud_sql ? [1] : []
        content {
          name       = "cloudsql"
          mount_path = "/cloudsql"
        }
      }

      env {
        name  = "PYTHONUNBUFFERED"
        value = "1"
      }
      env {
        name  = "APP_ENV"
        value = "production"
      }
      env {
        name  = "DB_POOL_SIZE"
        value = "2"
      }
      env {
        name  = "DB_MAX_OVERFLOW"
        value = "2"
      }
      env {
        name  = "DATABASE_URL"
        value = local.service_database_urls["notification"]
      }
      env {
        name  = "JWT_PUBLIC_KEY"
        value = local.jwt_public_key
      }
      env {
        name  = "SMTP_HOST"
        value = var.smtp_host
      }
      env {
        name  = "SMTP_PORT"
        value = tostring(var.smtp_port)
      }
      env {
        name  = "SMTP_TLS_MODE"
        value = var.smtp_tls_mode
      }
      env {
        name  = "SMTP_USERNAME"
        value = var.smtp_username
      }
      env {
        name  = "SMTP_PASSWORD"
        value = var.smtp_password
      }
      env {
        name  = "SMTP_FROM_EMAIL"
        value = var.smtp_from_email
      }
      env {
        name  = "MAILTRAP_API_TOKEN"
        value = var.mailtrap_api_token
      }
      env {
        name  = "MAILTRAP_SANDBOX"
        value = tostring(var.mailtrap_sandbox)
      }
      env {
        name  = "MAILTRAP_SANDBOX_ID"
        value = var.mailtrap_sandbox_id
      }
      env {
        name  = "FRONTEND_BASE_URL"
        value = local.frontend_base_url
      }
      env {
        name  = "APPLICATION_EVENT_SECRET"
        value = var.application_event_secret
      }
      env {
        name  = "CHALLENGE_EVENT_SECRET"
        value = var.challenge_event_secret
      }

      resources {
        limits = {
          cpu    = "1"
          memory = "512Mi"
        }
      }
    }
  }

  depends_on = [
    terraform_data.database_constraint,
    google_sql_database.databases,
    google_sql_user.db_user,
    google_cloud_run_v2_service.frontend,
    google_project_service.services["run.googleapis.com"]
  ]
}

# ------------------------------------------------------------------------------
# 8. Microservice: Moderation (Django + DRF + uv)
# ------------------------------------------------------------------------------
resource "google_cloud_run_v2_service" "moderation" {
  count               = var.deploy_services ? 1 : 0
  name                = "conecta-moderation"
  location            = var.region
  ingress             = "INGRESS_TRAFFIC_ALL"
  deletion_protection = false

  template {
    service_account = google_service_account.cloud_run_sa.email

    scaling {
      min_instance_count = 0
      max_instance_count = var.cloud_run_max_instances
    }

    dynamic "volumes" {
      for_each = var.use_cloud_sql ? [1] : []
      content {
        name = "cloudsql"
        cloud_sql_instance {
          instances = [local.cloudsql_connection_name]
        }
      }
    }

    containers {
      image = "${local.artifact_repo_url}/moderation:${var.image_tag}"

      ports {
        container_port = 8000
      }

      dynamic "volume_mounts" {
        for_each = var.use_cloud_sql ? [1] : []
        content {
          name       = "cloudsql"
          mount_path = "/cloudsql"
        }
      }

      env {
        name  = "PYTHONUNBUFFERED"
        value = "1"
      }
      env {
        name  = "DEBUG"
        value = "False"
      }
      env {
        name  = "ALLOWED_HOSTS"
        value = "*"
      }
      env {
        name  = "CSRF_TRUSTED_ORIGINS"
        value = local.frontend_base_url
      }
      env {
        name  = "SECRET_KEY"
        value = var.django_secret_key
      }
      env {
        name  = "DATABASE_URL"
        value = local.service_database_urls["moderation"]
      }
      dynamic "env" {
        for_each = var.use_cloud_sql ? {
          POSTGRES_DB       = "db_moderation"
          POSTGRES_USER     = var.db_user
          POSTGRES_PASSWORD = local.db_password
          POSTGRES_HOST     = local.cloudsql_socket
          POSTGRES_PORT     = "5432"
        } : {}
        content {
          name  = env.key
          value = env.value
        }
      }
      env {
        name  = "JWT_PUBLIC_KEY"
        value = local.jwt_public_key
      }
      env {
        name  = "CHALLENGE_SERVICE_URL"
        value = google_cloud_run_v2_service.challenge[0].uri
      }
      env {
        name  = "AUTH_SERVICE_URL"
        value = google_cloud_run_v2_service.auth[0].uri
      }
      env {
        name  = "PROFILE_SERVICE_URL"
        value = google_cloud_run_v2_service.profile[0].uri
      }
      env {
        name  = "SERVICE_TIMEOUT_SECONDS"
        value = "10.0"
      }

      resources {
        limits = {
          cpu    = "1"
          memory = "512Mi"
        }
      }
    }
  }

  depends_on = [
    terraform_data.database_constraint,
    google_sql_database.databases,
    google_sql_user.db_user,
    google_cloud_run_v2_service.auth,
    google_cloud_run_v2_service.profile,
    google_cloud_run_v2_service.challenge,
    google_project_service.services["run.googleapis.com"]
  ]
}

# ------------------------------------------------------------------------------
# Public Access Permissions (roles/run.invoker for allUsers)
# ------------------------------------------------------------------------------

resource "google_cloud_run_v2_service_iam_member" "public_gateway" {
  count    = var.deploy_services ? 1 : 0
  project  = var.project_id
  location = var.region
  name     = google_cloud_run_v2_service.gateway[0].name
  role     = "roles/run.invoker"
  member   = "allUsers"
}

resource "google_cloud_run_v2_service_iam_member" "public_frontend" {
  count    = var.deploy_services ? 1 : 0
  project  = var.project_id
  location = var.region
  name     = google_cloud_run_v2_service.frontend[0].name
  role     = "roles/run.invoker"
  member   = "allUsers"
}

resource "google_cloud_run_v2_service_iam_member" "public_auth" {
  count    = var.deploy_services ? 1 : 0
  project  = var.project_id
  location = var.region
  name     = google_cloud_run_v2_service.auth[0].name
  role     = "roles/run.invoker"
  member   = "allUsers"
}

resource "google_cloud_run_v2_service_iam_member" "public_profile" {
  count    = var.deploy_services ? 1 : 0
  project  = var.project_id
  location = var.region
  name     = google_cloud_run_v2_service.profile[0].name
  role     = "roles/run.invoker"
  member   = "allUsers"
}

resource "google_cloud_run_v2_service_iam_member" "public_challenge" {
  count    = var.deploy_services ? 1 : 0
  project  = var.project_id
  location = var.region
  name     = google_cloud_run_v2_service.challenge[0].name
  role     = "roles/run.invoker"
  member   = "allUsers"
}

resource "google_cloud_run_v2_service_iam_member" "public_application" {
  count    = var.deploy_services ? 1 : 0
  project  = var.project_id
  location = var.region
  name     = google_cloud_run_v2_service.application[0].name
  role     = "roles/run.invoker"
  member   = "allUsers"
}

resource "google_cloud_run_v2_service_iam_member" "public_notification" {
  count    = var.deploy_services ? 1 : 0
  project  = var.project_id
  location = var.region
  name     = google_cloud_run_v2_service.notification[0].name
  role     = "roles/run.invoker"
  member   = "allUsers"
}

resource "google_cloud_run_v2_service_iam_member" "public_moderation" {
  count    = var.deploy_services ? 1 : 0
  project  = var.project_id
  location = var.region
  name     = google_cloud_run_v2_service.moderation[0].name
  role     = "roles/run.invoker"
  member   = "allUsers"
}

# ------------------------------------------------------------------------------
# Service-to-Service Access Permissions (Gateway Runtime SA -> Microservices)
# ------------------------------------------------------------------------------

resource "google_cloud_run_v2_service_iam_member" "challenge_invoker" {
  count    = var.deploy_services ? 1 : 0
  project  = var.project_id
  location = var.region
  name     = google_cloud_run_v2_service.challenge[0].name
  role     = "roles/run.invoker"
  member   = "serviceAccount:${google_service_account.cloud_run_sa.email}"
}

resource "google_cloud_run_v2_service_iam_member" "application_invoker" {
  count    = var.deploy_services ? 1 : 0
  project  = var.project_id
  location = var.region
  name     = google_cloud_run_v2_service.application[0].name
  role     = "roles/run.invoker"
  member   = "serviceAccount:${google_service_account.cloud_run_sa.email}"
}

resource "google_cloud_run_v2_service_iam_member" "notification_invoker" {
  count    = var.deploy_services ? 1 : 0
  project  = var.project_id
  location = var.region
  name     = google_cloud_run_v2_service.notification[0].name
  role     = "roles/run.invoker"
  member   = "serviceAccount:${google_service_account.cloud_run_sa.email}"
}

resource "google_cloud_run_v2_service_iam_member" "moderation_invoker" {
  count    = var.deploy_services ? 1 : 0
  project  = var.project_id
  location = var.region
  name     = google_cloud_run_v2_service.moderation[0].name
  role     = "roles/run.invoker"
  member   = "serviceAccount:${google_service_account.cloud_run_sa.email}"
}

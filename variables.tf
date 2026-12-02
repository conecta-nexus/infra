# ==============================================================================
# Input Variables for Conecta Nexus Infrastructure
# ==============================================================================

variable "project_id" {
  type        = string
  description = "The Google Cloud Platform (GCP) Project ID."
}

variable "region" {
  type        = string
  description = "The GCP region for regional resources (Artifact Registry, Cloud Run, Cloud SQL)."
  default     = "us-central1"
}

variable "environment" {
  type        = string
  description = "Environment label / identifier (e.g. dev, staging, prod)."
  default     = "dev"
}

# ------------------------------------------------------------------------------
# Artifact Registry
# ------------------------------------------------------------------------------

variable "artifact_registry_repo_id" {
  type        = string
  description = "Repository name in Google Artifact Registry for container images."
  default     = "conecta-nexus"
}

# ------------------------------------------------------------------------------
# Database Backend Toggle (Cloud SQL vs External PostgreSQL / Supabase)
# ------------------------------------------------------------------------------

variable "use_cloud_sql" {
  type        = bool
  description = "When true, provisions a managed Cloud SQL PostgreSQL 16 instance and mounts its Auth Proxy socket in Cloud Run. Set to false when connecting all backend services to external PostgreSQL instances such as Supabase via service_database_urls."
  default     = true
}

# ------------------------------------------------------------------------------
# Cloud SQL (PostgreSQL)
# ------------------------------------------------------------------------------

variable "db_instance_name" {
  type        = string
  description = "Base name for the Cloud SQL PostgreSQL instance."
  default     = "conecta-nexus-pg"
}

variable "db_edition" {
  type        = string
  description = "The edition of the Cloud SQL instance (ENTERPRISE or ENTERPRISE_PLUS). Must be ENTERPRISE for shared-core tiers like db-f1-micro."
  default     = "ENTERPRISE"
}

variable "db_tier" {
  type        = string
  description = "Machine type for the Cloud SQL instance (e.g., db-f1-micro, db-g1-small, db-custom-1-3840)."
  default     = "db-f1-micro"
}

variable "db_user" {
  type        = string
  description = "Main PostgreSQL username for microservice database access."
  default     = "postgres"
}

variable "db_password" {
  type        = string
  description = "Password for the database user. If left empty, a secure random password is generated."
  sensitive   = true
  default     = ""
}

# ------------------------------------------------------------------------------
# Deployment Strategy (Partial Deployment Flag)
# ------------------------------------------------------------------------------

variable "deploy_services" {
  type        = bool
  description = "When false (Phase 1), only APIs, Artifact Registry, IAM, and Cloud SQL are created. When true (Phase 2), Cloud Run services are deployed using the pushed images."
  default     = false
}

variable "image_tag" {
  type        = string
  description = "Docker image tag to deploy to Cloud Run."
  default     = "latest"
}

variable "django_secret_key" {
  type        = string
  description = "Secret key for Django-based microservices (profile, etc.)."
  sensitive   = true
  default     = "django-insecure-conecta-nexus-cloud-production-secret"
}

# ------------------------------------------------------------------------------
# Cryptographic Keys (RS256 JWT Authentication - ADR-002)
# ------------------------------------------------------------------------------

variable "jwt_private_key" {
  type        = string
  description = "Optional custom 2048-bit RSA private key in PEM format for RS256 token signing. If empty, a secure key pair is automatically generated."
  sensitive   = true
  default     = ""
}

variable "jwt_public_key" {
  type        = string
  description = "Optional custom 2048-bit RSA public key in PEM format for RS256 token verification. If empty, derived from generated private key."
  default     = ""
}

# ------------------------------------------------------------------------------
# Serverless VPC Access (Challenge Microservice)
# ------------------------------------------------------------------------------

variable "internal_service_token" {
  type        = string
  description = "Signed RS256 internal service JWT used by conecta-application when calling protected internal endpoints on profile and challenge."
  sensitive   = true
  default     = ""
}

variable "cloud_run_max_instances" {
  type        = number
  description = "Maximum Cloud Run container instances per service to keep external PostgreSQL connection pools bounded."
  default     = 2
}

variable "challenge_vpc_network" {
  type        = string
  description = "VPC network name for the Challenge Serverless VPC Access connector."
  default     = "default"
}

variable "challenge_vpc_connector_cidr" {
  type        = string
  description = "CIDR /28 IP range for the Challenge Serverless VPC Access connector."
  default     = "10.8.0.0/28"
}

variable "challenge_vpc_min_instances" {
  type        = number
  description = "Minimum instances for the Challenge VPC connector (between 2 and 9)."
  default     = 2
}

variable "challenge_vpc_max_instances" {
  type        = number
  description = "Maximum instances for the Challenge VPC connector (between 3 and 10)."
  default     = 3
}

# ------------------------------------------------------------------------------
# Cloud Storage CORS Configuration
# ------------------------------------------------------------------------------

variable "cors_allowed_origins" {
  type        = list(string)
  description = "Allowed origins for Cloud Storage CORS configuration."
  default     = ["http://localhost:3000", "http://localhost:8080", "https://conectanexus.ufps.edu.co"]
}

variable "frontend_base_url" {
  type        = string
  description = "Optional canonical frontend/gateway origin used for notification email CTAs (e.g., a custom domain). When empty, defaults to the deployed conecta-gateway Cloud Run URL."
  default     = ""
}

# ------------------------------------------------------------------------------
# External DATABASE_URL Overrides (e.g., Supabase PostgreSQL Swap)
# ------------------------------------------------------------------------------

variable "service_database_urls" {
  type        = map(string)
  description = "Optional map of external DATABASE_URL overrides keyed by service name (auth, profile, challenge, application, notification, moderation). Falls back to Cloud SQL when omitted."
  sensitive   = true
  default     = {}
}

# ------------------------------------------------------------------------------
# Notification SMTP & Event Secrets
# ------------------------------------------------------------------------------

variable "smtp_host" {
  type        = string
  description = "SMTP relay host for transactional notification emails. Leave empty when using Mailtrap API or disabling SMTP."
  default     = ""
}

variable "smtp_port" {
  type        = number
  description = "SMTP port for transactional notification emails."
  default     = 587
}

variable "smtp_tls_mode" {
  type        = string
  description = "SMTP TLS transport mode (plain, starttls, or tls). Production deployments with SMTP_HOST set require starttls or tls."
  default     = "starttls"
}

variable "smtp_username" {
  type        = string
  description = "Optional SMTP authentication username."
  default     = ""
}

variable "smtp_password" {
  type        = string
  description = "Optional SMTP authentication password."
  sensitive   = true
  default     = ""
}

variable "smtp_from_email" {
  type        = string
  description = "Default sender email address for transactional notifications."
  default     = "noreply@conectanexus.ufps.edu.co"
}

variable "mailtrap_api_token" {
  type        = string
  description = "Optional Mailtrap Email Sending / Sandbox API token used by the notification service."
  sensitive   = true
  default     = ""
}

variable "mailtrap_sandbox" {
  type        = bool
  description = "When true, routes Mailtrap API delivery to the configured Mailtrap Sandbox inbox."
  default     = false
}

variable "mailtrap_sandbox_id" {
  type        = string
  description = "Mailtrap Sandbox inbox ID required when mailtrap_sandbox = true."
  default     = ""
}

variable "application_event_secret" {
  type        = string
  description = "Shared HMAC/secret header used between application and notification services."
  sensitive   = true
  default     = "conecta-nexus-application-event-secret"
}

variable "challenge_event_secret" {
  type        = string
  description = "Shared HMAC/secret header used between challenge and notification services."
  sensitive   = true
  default     = "conecta-nexus-challenge-event-secret"
}

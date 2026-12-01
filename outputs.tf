# ==============================================================================
# Terraform Outputs
# ==============================================================================

# ------------------------------------------------------------------------------
# Artifact Registry Outputs
# ------------------------------------------------------------------------------
output "artifact_registry_repository_name" {
  description = "Name of the created Artifact Registry repository."
  value       = google_artifact_registry_repository.docker_repo.name
}

output "artifact_registry_repository_url" {
  description = "Full Docker image repository prefix for pushing containers."
  value       = "${var.region}-docker.pkg.dev/${var.project_id}/${google_artifact_registry_repository.docker_repo.name}"
}

# ------------------------------------------------------------------------------
# Database Outputs (Cloud SQL vs External / Supabase)
# ------------------------------------------------------------------------------
output "database_backend" {
  description = "Active database backend mode ('cloud_sql' or 'external')."
  value       = var.use_cloud_sql ? "cloud_sql" : "external"
}

output "cloud_sql_instance_name" {
  description = "The name of the Cloud SQL PostgreSQL instance (null when use_cloud_sql = false)."
  value       = var.use_cloud_sql ? google_sql_database_instance.postgres[0].name : null
}

output "cloud_sql_connection_name" {
  description = "Connection name for the Cloud SQL instance (null when use_cloud_sql = false)."
  value       = var.use_cloud_sql ? google_sql_database_instance.postgres[0].connection_name : null
}

output "cloud_sql_public_ip" {
  description = "The public IPv4 address of the Cloud SQL instance (null when use_cloud_sql = false)."
  value       = var.use_cloud_sql ? google_sql_database_instance.postgres[0].public_ip_address : null
}

output "database_user" {
  description = "Database username configured for Cloud SQL microservices (null when use_cloud_sql = false)."
  value       = var.use_cloud_sql ? var.db_user : null
}

output "database_password" {
  description = "Database user password for Cloud SQL (sensitive, null when use_cloud_sql = false)."
  value       = var.use_cloud_sql ? local.db_password : null
  sensitive   = true
}

# ------------------------------------------------------------------------------
# Cloud Run Service URLs (Phase 2)
# ------------------------------------------------------------------------------
output "gateway_url" {
  description = "Public entrypoint URL for the API Gateway."
  value       = var.deploy_services ? google_cloud_run_v2_service.gateway[0].uri : "Not deployed yet (Phase 1). Run with -var='deploy_services=true' after pushing images."
}

output "frontend_url" {
  description = "Public URL for the Nuxt 4 Frontend service."
  value       = var.deploy_services ? google_cloud_run_v2_service.frontend[0].uri : "Not deployed yet (Phase 1)."
}

output "auth_service_url" {
  description = "Direct URL for the Auth microservice."
  value       = var.deploy_services ? google_cloud_run_v2_service.auth[0].uri : "Not deployed yet (Phase 1)."
}

output "profile_service_url" {
  description = "Direct URL for the Profile microservice."
  value       = var.deploy_services ? google_cloud_run_v2_service.profile[0].uri : "Not deployed yet (Phase 1)."
}

output "challenge_service_url" {
  description = "Direct URL for the Challenge microservice."
  value       = var.deploy_services ? google_cloud_run_v2_service.challenge[0].uri : "Not deployed yet (Phase 1)."
}

output "application_service_url" {
  description = "Direct URL for the Application microservice."
  value       = var.deploy_services ? google_cloud_run_v2_service.application[0].uri : "Not deployed yet (Phase 1)."
}

output "notification_service_url" {
  description = "Direct URL for the Notification microservice."
  value       = var.deploy_services ? google_cloud_run_v2_service.notification[0].uri : "Not deployed yet (Phase 1)."
}

output "moderation_service_url" {
  description = "Direct URL for the Moderation microservice."
  value       = var.deploy_services ? google_cloud_run_v2_service.moderation[0].uri : "Not deployed yet (Phase 1)."
}

# ------------------------------------------------------------------------------
# Cloud Storage Outputs
# ------------------------------------------------------------------------------
output "challenge_attachments_bucket_name" {
  description = "Name of the Google Cloud Storage bucket for challenge attachments."
  value       = google_storage_bucket.challenge_attachments.name
}

output "challenge_attachments_bucket_url" {
  description = "URL of the Google Cloud Storage bucket for challenge attachments."
  value       = google_storage_bucket.challenge_attachments.url
}

# ==============================================================================
# Service Accounts & IAM Permissions
# ==============================================================================

# Service Account dedicated to running Conecta Nexus Cloud Run services
resource "google_service_account" "cloud_run_sa" {
  account_id   = "sa-conecta-runner"
  display_name = "Conecta Nexus Cloud Run Runtime SA"
  description  = "Assigned to Cloud Run services to allow Cloud SQL connection and logging"

  depends_on = [
    google_project_service.services["iam.googleapis.com"]
  ]
}

# Grant Cloud SQL Client permission so Cloud Run instances can connect via Cloud SQL Auth Proxy
resource "google_project_iam_member" "cloudsql_client" {
  count   = var.use_cloud_sql ? 1 : 0
  project = var.project_id
  role    = "roles/cloudsql.client"
  member  = "serviceAccount:${google_service_account.cloud_run_sa.email}"
}

# Grant Cloud SQL Instance User permission for IAM database authentication
resource "google_project_iam_member" "cloudsql_instance_user" {
  count   = var.use_cloud_sql ? 1 : 0
  project = var.project_id
  role    = "roles/cloudsql.instanceUser"
  member  = "serviceAccount:${google_service_account.cloud_run_sa.email}"
}

# Grant Cloud Run SA permission to sign GCS V4 URLs keylessly via IAM signBlob
resource "google_service_account_iam_member" "cloud_run_sa_token_creator" {
  service_account_id = google_service_account.cloud_run_sa.name
  role               = "roles/iam.serviceAccountTokenCreator"
  member             = "serviceAccount:${google_service_account.cloud_run_sa.email}"

  depends_on = [
    google_project_service.services["iamcredentials.googleapis.com"]
  ]
}

# Grant Logging permission
resource "google_project_iam_member" "logging_writer" {
  project = var.project_id
  role    = "roles/logging.logWriter"
  member  = "serviceAccount:${google_service_account.cloud_run_sa.email}"
}

# Grant Artifact Registry Reader to ensure Cloud Run can pull images
resource "google_project_iam_member" "artifact_reader" {
  project = var.project_id
  role    = "roles/artifactregistry.reader"
  member  = "serviceAccount:${google_service_account.cloud_run_sa.email}"
}

# ------------------------------------------------------------------------------
# Cloud Build Permissions
# ------------------------------------------------------------------------------

# Retrieve project number to resolve default Cloud Build Service Account
data "google_project" "current" {
  project_id = var.project_id
}

# Grant Cloud Build SA permission to push images to Artifact Registry
resource "google_project_iam_member" "cloudbuild_artifact_writer" {
  project = var.project_id
  role    = "roles/artifactregistry.writer"
  member  = "serviceAccount:${data.google_project.current.number}@cloudbuild.gserviceaccount.com"

  depends_on = [
    google_project_service.services["cloudbuild.googleapis.com"]
  ]
}

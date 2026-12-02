# ==============================================================================
# Google Cloud APIs Enablement
# ==============================================================================

locals {
  required_services = concat(
    [
      "artifactregistry.googleapis.com", # Artifact Registry for Docker images
      "cloudbuild.googleapis.com",       # Cloud Build for container builds
      "run.googleapis.com",              # Cloud Run for serverless container deployment
      "iam.googleapis.com",              # Identity and Access Management
      "iamcredentials.googleapis.com",   # IAM Credentials API (GCS V4 signed URLs via signBlob)
      "secretmanager.googleapis.com",    # Secret Manager (optional secret storage)
      "storage.googleapis.com",          # Cloud Storage API for technical attachments
    ],
    var.use_cloud_sql ? ["sqladmin.googleapis.com", "vpcaccess.googleapis.com"] : []
  )
}

resource "google_project_service" "services" {
  for_each = toset(local.required_services)

  project            = var.project_id
  service            = each.key
  disable_on_destroy = false
}

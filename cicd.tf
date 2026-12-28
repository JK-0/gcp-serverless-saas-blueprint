# GitHub Actions signs in with a short-lived OIDC token, so no key is stored.
locals {
  deploy = var.github == null ? {} : { github = var.github }
}

# A deleted pool blocks its ID for 30 days. To recreate one sooner, undelete it.
resource "google_iam_workload_identity_pool" "github" {
  for_each = local.deploy

  workload_identity_pool_id = "${var.name}-github"
  display_name              = "GitHub Actions"

  depends_on = [google_project_service.this]
}

resource "google_iam_workload_identity_pool_provider" "github" {
  for_each = local.deploy

  workload_identity_pool_id          = google_iam_workload_identity_pool.github[each.key].workload_identity_pool_id
  workload_identity_pool_provider_id = "github"

  # Tokens from any other repository or branch are refused.
  attribute_condition = "assertion.repository == \"${each.value.repository}\" && assertion.ref == \"refs/heads/${each.value.branch}\""
  attribute_mapping = {
    "google.subject"       = "assertion.sub"
    "attribute.repository" = "assertion.repository"
  }

  oidc {
    issuer_uri = "https://token.actions.githubusercontent.com"
  }
}

resource "google_service_account" "deploy" {
  for_each = local.deploy

  account_id   = "${var.name}-deploy"
  display_name = "GitHub Actions deploys"

  depends_on = [google_project_service.this]
}

resource "google_service_account_iam_member" "github" {
  for_each = local.deploy

  service_account_id = google_service_account.deploy[each.key].name
  role               = "roles/iam.workloadIdentityUser"
  member             = "principalSet://iam.googleapis.com/${google_iam_workload_identity_pool.github[each.key].name}/attribute.repository/${each.value.repository}"
}

resource "google_artifact_registry_repository_iam_member" "deploy" {
  for_each = local.deploy

  repository = google_artifact_registry_repository.this.name
  location   = var.region
  role       = "roles/artifactregistry.writer"
  member     = google_service_account.deploy[each.key].member
}

# Update services and run jobs, and read usage. It can't make a service public,
# read secrets, or grant roles.
resource "google_project_iam_member" "deploy" {
  for_each = var.github == null ? toset([]) : toset(["roles/run.developer", "roles/monitoring.viewer"])

  project = var.project_id
  role    = each.value
  member  = google_service_account.deploy["github"].member
}

# Cloud Run requires this to deploy code that runs as another account.
resource "google_service_account_iam_member" "deploy_acts_as" {
  for_each = var.github == null ? {} : google_service_account.workload

  service_account_id = each.value.name
  role               = "roles/iam.serviceAccountUser"
  member             = google_service_account.deploy["github"].member
}

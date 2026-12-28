# Terraform creates the secrets with a placeholder. You set the real values with
# scripts/set-secret.sh, so they never reach Terraform or its state.
resource "google_secret_manager_secret" "this" {
  for_each = local.secret_names

  secret_id = "${var.name}-${each.value}"

  replication {
    auto {}
  }

  depends_on = [google_project_service.this]
}

# Cloud Run can't start with a secret that has no value. Keep this version: if
# it's destroyed, Terraform creates it again and it becomes the latest value.
resource "google_secret_manager_secret_version" "placeholder" {
  for_each = local.secret_names

  secret      = google_secret_manager_secret.this[each.value].id
  secret_data = "not-set-yet"
}

resource "google_secret_manager_secret_iam_member" "reader" {
  for_each = local.secret_readers

  secret_id = google_secret_manager_secret.this[each.value.secret].id
  role      = "roles/secretmanager.secretAccessor"
  member    = google_service_account.workload[each.value.workload].member
}

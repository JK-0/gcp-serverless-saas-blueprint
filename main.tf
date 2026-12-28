locals {
  # First-apply images. The deploy pipeline replaces them.
  placeholder_app_image = "us-docker.pkg.dev/cloudrun/container/hello"
  placeholder_job_image = "us-docker.pkg.dev/cloudrun/container/job"

  # Which app or job may read which secret.
  secret_readers = merge([
    for key, workload in merge(var.apps, var.jobs) : {
      for secret in workload.secrets : "${key}/${secret}" => { workload = key, secret = secret }
    }
  ]...)
  secret_names = toset([for reader in values(local.secret_readers) : reader.secret])

  # Monthly Cloud Run allowance, per billing account.
  free_vcpu_seconds = 180000
}

resource "google_project_service" "this" {
  for_each = toset([
    "artifactregistry.googleapis.com",
    "billingbudgets.googleapis.com",
    "cloudscheduler.googleapis.com",
    "iam.googleapis.com",
    "iamcredentials.googleapis.com",
    "monitoring.googleapis.com",
    "run.googleapis.com",
    "secretmanager.googleapis.com",
    "sts.googleapis.com",
  ])

  service            = each.value
  disable_on_destroy = false
}

resource "google_artifact_registry_repository" "this" {
  repository_id = var.name
  location      = var.region
  format        = "DOCKER"
  description   = "Container images"

  # A keep policy wins over a delete policy.
  cleanup_policies {
    id     = "delete-old"
    action = "DELETE"
    condition {
      tag_state = "ANY"
    }
  }

  cleanup_policies {
    id     = "keep-recent"
    action = "KEEP"
    most_recent_versions {
      keep_count = var.images_to_keep
    }
  }

  depends_on = [google_project_service.this]
}

# Each app and job runs as its own account, with no access until it's granted.
resource "google_service_account" "workload" {
  for_each = toset(concat(keys(var.apps), keys(var.jobs)))

  account_id   = "${var.name}-${each.value}"
  display_name = "Runs ${var.name}-${each.value}"

  depends_on = [google_project_service.this]
}

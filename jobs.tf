locals {
  scheduled_jobs = { for key, job in var.jobs : key => job if job.cron != null }
  usage_jobs     = { for key, job in var.jobs : key => job if job.read_usage }
}

resource "google_cloud_run_v2_job" "this" {
  for_each = var.jobs

  name                = "${var.name}-${each.key}"
  location            = var.region
  deletion_protection = var.deletion_protection

  template {
    template {
      service_account = google_service_account.workload[each.key].email
      timeout         = "${each.value.timeout}s"
      max_retries     = each.value.retries

      containers {
        image = local.placeholder_job_image
        args  = each.value.args

        resources {
          limits = {
            cpu    = tostring(each.value.cpu)
            memory = each.value.memory
          }
        }

        dynamic "env" {
          for_each = merge(each.value.settings, each.value.read_usage ? { GCP_PROJECT_ID = var.project_id } : {})
          content {
            name  = env.key
            value = env.value
          }
        }

        dynamic "env" {
          for_each = each.value.secrets
          content {
            name = env.value
            value_source {
              secret_key_ref {
                secret  = google_secret_manager_secret.this[env.value].secret_id
                version = "latest"
              }
            }
          }
        }
      }
    }
  }

  lifecycle {
    # Owned by the deploy pipeline.
    ignore_changes = [template[0].template[0].containers[0].image, client, client_version]
  }

  depends_on = [
    google_secret_manager_secret_iam_member.reader,
    google_secret_manager_secret_version.placeholder,
  ]
}

# The scheduler may start these jobs, and do nothing else.
resource "google_service_account" "cron" {
  count = length(local.scheduled_jobs) > 0 ? 1 : 0

  account_id   = "${var.name}-cron"
  display_name = "Starts scheduled jobs"

  depends_on = [google_project_service.this]
}

resource "google_cloud_run_v2_job_iam_member" "cron" {
  for_each = local.scheduled_jobs

  name     = google_cloud_run_v2_job.this[each.key].name
  location = var.region
  role     = "roles/run.invoker"
  member   = google_service_account.cron[0].member
}

resource "google_cloud_scheduler_job" "this" {
  for_each = local.scheduled_jobs

  name      = "${var.name}-${each.key}"
  region    = var.region
  schedule  = each.value.cron
  time_zone = each.value.timezone

  http_target {
    http_method = "POST"
    uri         = "https://run.googleapis.com/v2/${google_cloud_run_v2_job.this[each.key].id}:run"

    oauth_token {
      service_account_email = google_service_account.cron[0].email
    }
  }

  depends_on = [google_cloud_run_v2_job_iam_member.cron]
}

# Read-only access for jobs that report usage.
resource "google_project_iam_member" "job_metrics" {
  for_each = local.usage_jobs

  project = var.project_id
  role    = "roles/monitoring.viewer"
  member  = google_service_account.workload[each.key].member
}

resource "google_project_iam_member" "job_logs" {
  for_each = local.usage_jobs

  project = var.project_id
  role    = "roles/logging.viewer"
  member  = google_service_account.workload[each.key].member
}

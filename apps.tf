resource "google_cloud_run_v2_service" "this" {
  for_each = var.apps

  name                = "${var.name}-${each.key}"
  location            = var.region
  ingress             = "INGRESS_TRAFFIC_ALL"
  deletion_protection = var.deletion_protection

  template {
    service_account                  = google_service_account.workload[each.key].email
    timeout                          = "${each.value.timeout}s"
    max_instance_request_concurrency = each.value.concurrency

    scaling {
      min_instance_count = each.value.min_instances
      max_instance_count = each.value.max_instances
    }

    containers {
      image = local.placeholder_app_image

      ports {
        container_port = each.value.port
      }

      resources {
        limits = {
          cpu    = tostring(each.value.cpu)
          memory = each.value.memory
        }
        cpu_idle          = true # Bill CPU only while handling requests.
        startup_cpu_boost = true # Shorter cold starts.
      }

      dynamic "env" {
        for_each = each.value.settings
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

  lifecycle {
    # Owned by the deploy pipeline.
    ignore_changes = [template[0].containers[0].image, client, client_version]
  }

  depends_on = [
    google_secret_manager_secret_iam_member.reader,
    google_secret_manager_secret_version.placeholder,
  ]
}

resource "google_cloud_run_v2_service_iam_member" "public" {
  for_each = { for key, app in var.apps : key => app if app.public }

  name     = google_cloud_run_v2_service.this[each.key].name
  location = var.region
  role     = "roles/run.invoker"
  member   = "allUsers"
}

# Free HTTPS certificates, renewed automatically.
resource "google_cloud_run_domain_mapping" "this" {
  for_each = { for key, app in var.apps : key => app.domain if var.connect_domains && app.domain != null }

  name     = each.value
  location = var.region

  metadata {
    namespace = var.project_id
  }

  spec {
    route_name = google_cloud_run_v2_service.this[each.key].name
  }
}

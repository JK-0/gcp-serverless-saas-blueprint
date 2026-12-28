output "app_urls" {
  description = "Address of each app before you connect a domain."
  value       = { for key, app in google_cloud_run_v2_service.this : key => app.uri }
}

output "image_repository" {
  description = "Push images here, as <repository>/<image>:<tag>."
  value       = "${var.region}-docker.pkg.dev/${var.project_id}/${google_artifact_registry_repository.this.repository_id}"
}

output "dns_records" {
  description = "Records to create at your DNS provider, without a proxy in front."
  value = {
    for key, mapping in google_cloud_run_domain_mapping.this : mapping.name => [
      for record in try(mapping.status[0].resource_records, []) : { type = record.type, name = record.name, value = record.rrdata }
    ]
  }
}

output "github_settings" {
  description = "Values for the deploy and usage workflows. Store them as GitHub variables."
  value = var.github == null ? null : {
    GCP_PROJECT_ID      = var.project_id
    GCP_REGION          = var.region
    GCP_WIF_PROVIDER    = google_iam_workload_identity_pool_provider.github["github"].name
    GCP_SERVICE_ACCOUNT = google_service_account.deploy["github"].email
  }
}

output "free_busy_hours" {
  description = "Hours a month one instance of each app can spend handling requests before Google charges for CPU, if that app used the whole allowance."
  value       = { for key, app in var.apps : key => floor(local.free_vcpu_seconds / app.cpu / 3600) }
}

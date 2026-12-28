# Plans the whole stack against a fake Google Cloud: no account needed.
mock_provider "google" {}

variables {
  project_id  = "your-project-id"
  name        = "orbit"
  alert_email = "ops@example.com"
}

run "minimal" {
  command = plan

  variables {
    apps = { web = {} }
  }

  assert {
    condition     = google_cloud_run_v2_service.this["web"].template[0].scaling[0].min_instance_count == 0 && google_cloud_run_v2_service.this["web"].template[0].scaling[0].max_instance_count == 3
    error_message = "Apps must scale to zero, and to three instances at most, by default."
  }

  assert {
    condition     = google_cloud_run_v2_service.this["web"].template[0].containers[0].resources[0].cpu_idle
    error_message = "CPU must be billed only during requests."
  }

  assert {
    condition     = output.free_busy_hours == { web = 50 }
    error_message = "1 vCPU fits 50 hours into 180,000 vCPU-seconds."
  }

  assert {
    condition     = length(google_iam_workload_identity_pool.github) == 0 && length(google_billing_budget.this) == 0 && length(google_monitoring_alert_policy.server_errors) == 0
    error_message = "The deploy identity, budget and alerts must be opt-in."
  }
}

run "complete" {
  command = plan

  variables {
    apps = {
      web = {
        domain   = "example.com"
        settings = { DEBUG = "false" }
        secrets  = ["SECRET_KEY", "DATABASE_URL"]
      }
      api = { public = false }
    }
    jobs = {
      daily-report = { cron = "0 6 * * *", read_usage = true, secrets = ["DATABASE_URL"] }
      migrate      = { secrets = ["DATABASE_URL"] }
    }
    github               = { repository = "your-org/your-app" }
    billing_account      = "000000-AAAAAA-BBBBBB"
    error_alerts_enabled = true
  }

  assert {
    condition     = keys(google_cloud_run_v2_service_iam_member.public) == ["web"]
    error_message = "Only public apps may accept anonymous visitors."
  }

  assert {
    condition     = toset(keys(google_secret_manager_secret_iam_member.reader)) == toset(["web/SECRET_KEY", "web/DATABASE_URL", "daily-report/DATABASE_URL", "migrate/DATABASE_URL"])
    error_message = "Each app and job may read only the secrets it lists."
  }

  assert {
    condition     = length(google_secret_manager_secret.this) == 2
    error_message = "A shared secret must be created once."
  }

  assert {
    condition     = keys(google_cloud_scheduler_job.this) == ["daily-report"] && keys(google_project_iam_member.job_logs) == ["daily-report"]
    error_message = "Only scheduled jobs get a schedule, and only usage jobs may read usage."
  }

  assert {
    condition     = google_iam_workload_identity_pool_provider.github["github"].attribute_condition == "assertion.repository == \"your-org/your-app\" && assertion.ref == \"refs/heads/main\""
    error_message = "Only the given repository and branch may deploy."
  }

  assert {
    condition     = length(google_cloud_run_domain_mapping.this) == 0 && length(google_billing_budget.this) == 1
    error_message = "Domains must wait for connect_domains, and the budget must exist."
  }
}

run "connected_domain" {
  command = plan

  variables {
    apps            = { web = { domain = "example.com" }, api = {} }
    connect_domains = true
  }

  assert {
    condition     = keys(google_cloud_run_domain_mapping.this) == ["web"] && google_cloud_run_domain_mapping.this["web"].name == "example.com"
    error_message = "Only apps with a domain get one."
  }
}

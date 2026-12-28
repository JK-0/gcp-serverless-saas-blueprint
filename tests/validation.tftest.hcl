# Unsafe or impossible input is rejected. Needs no Google Cloud account.
mock_provider "google" {}

variables {
  project_id  = "your-project-id"
  alert_email = "ops@example.com"
  apps        = { web = {} }
}

run "rejects_project_number" {
  command = plan

  variables {
    project_id = "123456789012"
  }

  expect_failures = [var.project_id]
}

run "rejects_unsupported_cpu" {
  command = plan

  variables {
    apps = { web = { cpu = 3 } }
  }

  expect_failures = [var.apps]
}

run "rejects_min_above_max" {
  command = plan

  variables {
    apps = { web = { min_instances = 4 } }
  }

  expect_failures = [var.apps]
}

run "rejects_domain_on_a_private_app" {
  command = plan

  variables {
    apps = { web = { public = false, domain = "example.com" } }
  }

  expect_failures = [var.apps]
}

run "rejects_secret_repeated_as_a_plain_setting" {
  command = plan

  variables {
    apps = { web = { settings = { API_KEY = "x" }, secrets = ["API_KEY"] } }
  }

  expect_failures = [var.apps]
}

run "rejects_reserved_port_setting" {
  command = plan

  variables {
    apps = { web = { settings = { PORT = "80" } } }
  }

  expect_failures = [var.apps]
}

run "rejects_job_named_like_an_app" {
  command = plan

  variables {
    jobs = { web = {} }
  }

  expect_failures = [var.jobs]
}

run "rejects_incomplete_cron" {
  command = plan

  variables {
    jobs = { report = { cron = "0 6 * *" } }
  }

  expect_failures = [var.jobs]
}

run "rejects_wildcard_branch" {
  command = plan

  variables {
    github = { repository = "your-org/your-app", branch = "release-*" }
  }

  expect_failures = [var.github]
}

run "rejects_malformed_billing_account" {
  command = plan

  variables {
    billing_account = "my-account"
  }

  expect_failures = [var.billing_account]
}

# Two public apps, a daily report and a migration job, with keyless deploys.
project_id      = "your-project-id"
name            = "orbit"
region          = "us-central1"
alert_email     = "ops@example.com"
billing_account = "000000-AAAAAA-BBBBBB"
monthly_budget  = 5

apps = {
  web = {
    domain = "example.com"
    settings = {
      SITE_URL = "https://example.com"
      DEBUG    = "false"
    }
    secrets = ["SECRET_KEY", "DATABASE_URL"]
  }

  api = {
    domain  = "api.example.com"
    timeout = 300
    settings = {
      API_BASE = "https://example.com/api"
    }
  }
}

jobs = {
  daily-report = {
    cron       = "0 6 * * *"
    args       = ["python", "manage.py", "send_report"]
    read_usage = true
    settings   = { REPORT_TO = "ops@example.com" }
    secrets    = ["SECRET_KEY", "DATABASE_URL"]
  }

  migrate = {
    args    = ["python", "manage.py", "migrate", "--noinput"]
    retries = 0
    secrets = ["SECRET_KEY", "DATABASE_URL"]
  }
}

github = {
  repository = "your-org/your-app"
  branch     = "main"
}

connect_domains      = false # Set to true after verifying the domains with Google.
error_alerts_enabled = true
deletion_protection  = true

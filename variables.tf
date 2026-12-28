variable "project_id" {
  description = "Existing Google Cloud project, with billing enabled."
  type        = string

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{4,28}[a-z0-9]$", var.project_id))
    error_message = "Enter the project ID, not its name or number."
  }
}

variable "name" {
  description = "Short product name. Prefixes every resource."
  type        = string
  default     = "orbit"

  validation {
    condition     = can(regex("^[a-z][a-z0-9]*(-[a-z0-9]+)*$", var.name)) && length(var.name) >= 3 && length(var.name) <= 14
    error_message = "Use 3 to 14 lowercase letters, digits and single hyphens, starting with a letter."
  }
}

variable "region" {
  description = "Region for everything. Domain mappings work only in some regions, including the default."
  type        = string
  default     = "us-central1"
}

variable "apps" {
  description = <<-EOT
    Cloud Run services, keyed by a short name such as "web" or "api".

    port          Port the container listens on. Cloud Run also passes it as PORT.
    cpu, memory   Size of each instance.
    concurrency   Requests one instance handles at the same time.
    min_instances 0 scales to zero when idle. 1 or more is billed around the clock.
    max_instances Upper limit, which also limits the worst-case bill.
    timeout       Seconds before a request is cut off, up to 3600.
    public        true for a public site, false to accept only callers with permission.
    domain        Optional custom domain. Connected only when connect_domains is true.
    settings      Plain environment variables. Not for secrets.
    secrets       Names of environment variables read from Secret Manager.
  EOT
  type = map(object({
    port          = optional(number, 8080)
    cpu           = optional(number, 1)
    memory        = optional(string, "512Mi")
    concurrency   = optional(number, 80)
    min_instances = optional(number, 0)
    max_instances = optional(number, 3)
    timeout       = optional(number, 120)
    public        = optional(bool, true)
    domain        = optional(string)
    settings      = optional(map(string), {})
    secrets       = optional(set(string), [])
  }))

  validation {
    condition     = length(var.apps) > 0 && alltrue([for key in keys(var.apps) : can(regex("^[a-z][a-z0-9]*(-[a-z0-9]+)*$", key)) && length(key) >= 2 && length(key) <= 15 && !contains(["deploy", "cron"], key)])
    error_message = "Define at least one app. Names use 2 to 15 lowercase letters, digits and single hyphens, and can't be \"deploy\" or \"cron\"."
  }

  validation {
    condition     = alltrue([for app in var.apps : contains([1, 2, 4], app.cpu)])
    error_message = "cpu must be 1, 2 or 4."
  }

  validation {
    condition     = alltrue([for app in var.apps : app.min_instances >= 0 && app.max_instances >= 1 && app.min_instances <= app.max_instances])
    error_message = "max_instances must be at least 1, and min_instances between 0 and max_instances."
  }

  validation {
    condition     = alltrue([for app in var.apps : app.timeout >= 1 && app.timeout <= 3600])
    error_message = "timeout must be 1 to 3600 seconds."
  }

  validation {
    condition     = alltrue([for app in var.apps : app.domain == null || app.public])
    error_message = "Only a public app can have a domain."
  }

  validation {
    condition     = alltrue([for app in var.apps : length(setintersection(keys(app.settings), app.secrets)) == 0 && !contains(keys(app.settings), "PORT")])
    error_message = "A name can't be in both settings and secrets, and Cloud Run sets PORT for you."
  }

  validation {
    condition     = alltrue(flatten([for app in var.apps : [for key in app.secrets : can(regex("^[A-Z][A-Z0-9]*(_[A-Z0-9]+)*$", key))]]))
    error_message = "Write secret names like environment variables, such as DATABASE_URL."
  }
}

variable "jobs" {
  description = <<-EOT
    Containers that run and finish, keyed by a short name.

    cron       Five-field cron expression. null for a job you start yourself, such as a migration.
    timezone   Time zone of the schedule.
    args       Optional arguments for the container.
    timeout    Seconds before a run is stopped.
    retries    Extra attempts after a failure.
    read_usage true lets the job read the project's metrics and logs, for usage reports.
    Other fields work as they do for apps.
  EOT
  type = map(object({
    cron       = optional(string)
    timezone   = optional(string, "Etc/UTC")
    cpu        = optional(number, 1)
    memory     = optional(string, "512Mi")
    args       = optional(list(string), [])
    timeout    = optional(number, 600)
    retries    = optional(number, 1)
    read_usage = optional(bool, false)
    settings   = optional(map(string), {})
    secrets    = optional(set(string), [])
  }))
  default = {}

  validation {
    condition     = alltrue([for key in keys(var.jobs) : can(regex("^[a-z][a-z0-9]*(-[a-z0-9]+)*$", key)) && length(key) >= 2 && length(key) <= 15 && !contains(concat(["deploy", "cron"], keys(var.apps)), key)])
    error_message = "Job names use 2 to 15 lowercase letters, digits and single hyphens. They can't be \"deploy\" or \"cron\", or repeat an app's name."
  }

  validation {
    condition     = alltrue([for job in var.jobs : job.cron == null || length(split(" ", coalesce(job.cron, "-"))) == 5])
    error_message = "cron needs five fields, such as \"0 6 * * *\"."
  }

  validation {
    condition     = alltrue([for job in var.jobs : length(setintersection(keys(job.settings), job.secrets)) == 0])
    error_message = "A name can't be in both settings and secrets."
  }

  validation {
    condition     = alltrue(flatten([for job in var.jobs : [for key in job.secrets : can(regex("^[A-Z][A-Z0-9]*(_[A-Z0-9]+)*$", key))]]))
    error_message = "Write secret names like environment variables, such as DATABASE_URL."
  }
}

variable "connect_domains" {
  description = "Map the custom domains. Verify that you own each domain with Google first: see docs/operations.md."
  type        = bool
  default     = false
}

variable "github" {
  description = "Repository and branch allowed to deploy without a stored key. null creates no deploy identity."
  type = object({
    repository = string
    branch     = optional(string, "main")
  })
  default = null

  validation {
    condition     = var.github == null || can(regex("^[A-Za-z0-9-]+/[A-Za-z0-9._-]+$", var.github.repository))
    error_message = "Write the repository as owner/name."
  }

  validation {
    condition     = var.github == null || can(regex("^[A-Za-z0-9._/-]+$", var.github.branch))
    error_message = "Enter one exact branch name. Wildcards don't work."
  }
}

variable "images_to_keep" {
  description = "Recent container images to keep. Older ones are deleted. The first 0.5 GB of storage is free."
  type        = number
  default     = 2

  validation {
    condition     = var.images_to_keep >= 1
    error_message = "Keep at least 1 image."
  }
}

variable "alert_email" {
  description = "Receives budget warnings and, if enabled, error alerts."
  type        = string

  validation {
    condition     = can(regex("^[^@ ]+@[^@ ]+\\.[^@ ]+$", var.alert_email))
    error_message = "Enter an email address."
  }
}

variable "billing_account" {
  description = "Billing account ID, such as 000000-AAAAAA-BBBBBB, for the budget. null creates no budget."
  type        = string
  default     = null

  validation {
    condition     = var.billing_account == null || can(regex("^[0-9A-F]{6}-[0-9A-F]{6}-[0-9A-F]{6}$", var.billing_account))
    error_message = "Write the billing account as three groups of six characters."
  }
}

variable "monthly_budget" {
  description = "Budget for this project, in whole units of the billing currency. It sends warnings and doesn't stop anything."
  type        = number
  default     = 5

  validation {
    condition     = var.monthly_budget >= 1 && floor(var.monthly_budget) == var.monthly_budget
    error_message = "The budget must be a whole number, at least 1."
  }
}

variable "error_alerts_enabled" {
  description = "Email when an app returns server errors. Check whether Google charges for alert policies."
  type        = bool
  default     = false
}

variable "deletion_protection" {
  description = "Stop Terraform from deleting apps and jobs. Turn it on for production."
  type        = bool
  default     = false
}

terraform {
  required_version = ">= 1.10"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 8.12"
    }
  }
}

provider "google" {
  project = var.project_id
  region  = var.region

  # The budget API needs a project to count its requests against.
  billing_project       = var.project_id
  user_project_override = true

  default_labels = {
    app        = var.name
    managed-by = "terraform"
  }
}

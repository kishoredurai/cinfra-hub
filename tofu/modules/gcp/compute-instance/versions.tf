terraform {
  required_version = ">= 1.13.0" # OpenTofu

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = ">= 8.0"
    }
  }
}

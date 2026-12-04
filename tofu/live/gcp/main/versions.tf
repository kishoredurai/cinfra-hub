terraform {
  required_version = ">= 1.13.0" # OpenTofu; latest stable as of writing: 1.13.10

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 8.12"
    }
  }
}

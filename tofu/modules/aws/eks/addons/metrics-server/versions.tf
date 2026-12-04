terraform {
  required_version = ">= 1.13.0" # OpenTofu

  required_providers {
    helm = {
      source  = "hashicorp/helm"
      version = ">= 3.0"
    }
  }
}

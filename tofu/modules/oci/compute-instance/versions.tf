terraform {
  required_version = ">= 1.13.0" # OpenTofu

  required_providers {
    oci = {
      source  = "oracle/oci"
      version = ">= 9.0"
    }
  }
}

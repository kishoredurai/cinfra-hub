terraform {
  required_version = ">= 1.13.0" # OpenTofu; latest stable as of writing: 1.13.10

  required_providers {
    oci = {
      source  = "oracle/oci"
      version = "~> 9.14"
    }
  }
}

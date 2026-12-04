# Authenticates via ~/.oci/config profile var.oci_config_profile, either
# with an API signing key (oci_auth = "ApiKey") or a short-lived session
# from `oci session authenticate` (oci_auth = "SecurityToken"; refresh
# with `oci session refresh --profile <profile>` or re-authenticate when
# it expires).
provider "oci" {
  region              = var.region
  auth                = var.oci_auth
  config_file_profile = var.oci_config_profile
}

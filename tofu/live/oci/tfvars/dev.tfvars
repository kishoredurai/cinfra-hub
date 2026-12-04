# See README.md "OCI: Always Free VM" for the exact commands.

# Auth: session from `oci session authenticate` (profile "oci"). Expires
# after ~1h — `oci session refresh --profile oci` or re-authenticate.
# For an API key instead: oci_auth = "ApiKey", oci_config_profile = "DEFAULT".
oci_auth           = "SecurityToken"
oci_config_profile = "oci"

region         = "us-ashburn-1"                                                                    # your tenancy's HOME region, e.g. us-ashburn-1
tenancy_ocid   = "ocid1.tenancy.oc1..aaaaaaaafrszq4omfmgvirtz234ozeostcawoux3gr4yt227jpxflu4i7jpq" # ocid1.tenancy.oc1..xxxx
compartment_id = "ocid1.tenancy.oc1..aaaaaaaafrszq4omfmgvirtz234ozeostcawoux3gr4yt227jpxflu4i7jpq" # tenancy OCID for root, or ocid1.compartment.oc1..xxxx
project_name   = "dev"
environment    = "dev"

vcn_cidr           = "10.20.0.0/16"
public_subnet_cidr = "10.20.0.0/24"

# Only your machine can reach the VM. Get your IP with `curl -4 ifconfig.me`
# and replace the placeholder (must be a valid CIDR or plan fails).
allowed_source_ranges = ["103.184.107.79/32"]
ingress_ports         = [22] # add 80, 443 etc. to expose more

# Always Free Arm: 2 OCPU / 12 GB total per tenancy — this one instance
# uses all of it, so no other A1 instance can stay free. For two smaller
# ones use ocpus = 1 / memory_in_gbs = 6 each. Or switch to shape =
# "VM.Standard.E2.1.Micro" (AMD, 1/8 OCPU, 1 GB; ocpus/memory_in_gbs ignored).
shape                      = "VM.Standard.A1.Flex"
ocpus                      = 2
memory_in_gbs              = 12
boot_volume_size_gb        = 50
availability_domain_number = 1 # try 2 or 3 on "Out of host capacity"
enforce_free_tier          = true

image_operating_system         = "Canonical Ubuntu"
image_operating_system_version = "24.04"

ssh_public_key_path = "~/.ssh/personal.pub"

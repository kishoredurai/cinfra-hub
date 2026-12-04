# One compute instance with a public IP, sized to stay inside OCI's
# Always Free tier by default:
#   - VM.Standard.A1.Flex (Arm): 2 OCPUs / 12 GB total per tenancy
#   - VM.Standard.E2.1.Micro (AMD): up to 2 instances (1/8 OCPU, 1 GB)
#   - boot + block volumes: 200 GB total, boot volume min 47 GB
# Always Free resources must live in your tenancy's home region. With
# enforce_free_tier = true (default), plan fails if this instance alone
# would exceed those limits; it can't see other instances in the
# tenancy, so the tenancy-wide totals are still on you.

locals {
  is_flex  = endswith(var.shape, ".Flex")
  is_a1    = var.shape == "VM.Standard.A1.Flex"
  image_id = var.image_id != null ? var.image_id : data.oci_core_images.this[0].images[0].id

  free_tier_shapes = ["VM.Standard.A1.Flex", "VM.Standard.E2.1.Micro"]
}

data "oci_identity_availability_domains" "this" {
  compartment_id = var.tenancy_ocid
}

# Newest image for the requested OS that's compatible with the shape
# (so A1 gets an aarch64 image, E2.1.Micro an x86_64 one).
data "oci_core_images" "this" {
  count = var.image_id == null ? 1 : 0

  compartment_id           = var.compartment_id
  operating_system         = var.image_operating_system
  operating_system_version = var.image_operating_system_version
  shape                    = var.shape
  state                    = "AVAILABLE"
  sort_by                  = "TIMECREATED"
  sort_order               = "DESC"
}

resource "oci_core_instance" "this" {
  compartment_id      = var.compartment_id
  availability_domain = data.oci_identity_availability_domains.this.availability_domains[var.availability_domain_number - 1].name
  display_name        = var.name
  shape               = var.shape
  freeform_tags       = var.freeform_tags

  dynamic "shape_config" {
    for_each = local.is_flex ? [1] : []

    content {
      ocpus         = var.ocpus
      memory_in_gbs = var.memory_in_gbs
    }
  }

  source_details {
    source_type             = "image"
    source_id               = local.image_id
    boot_volume_size_in_gbs = var.boot_volume_size_gb
  }

  create_vnic_details {
    subnet_id        = var.subnet_id
    assign_public_ip = true # ephemeral IP; kept across stop/start, released on terminate
    display_name     = "${var.name}-vnic"
    hostname_label   = var.hostname_label
  }

  metadata = {
    ssh_authorized_keys = trimspace(var.ssh_public_key)
  }

  preserve_boot_volume = false

  lifecycle {
    # A newer image appearing must not replace a running instance.
    ignore_changes = [source_details[0].source_id]

    precondition {
      condition     = !var.enforce_free_tier || contains(local.free_tier_shapes, var.shape)
      error_message = "enforce_free_tier: shape must be one of ${join(", ", local.free_tier_shapes)}."
    }

    precondition {
      condition     = !var.enforce_free_tier || !local.is_a1 || (var.ocpus <= 2 && var.memory_in_gbs <= 12)
      error_message = "enforce_free_tier: VM.Standard.A1.Flex is free up to 2 OCPUs / 12 GB per tenancy."
    }

    precondition {
      condition     = !var.enforce_free_tier || (var.boot_volume_size_gb >= 47 && var.boot_volume_size_gb <= 200)
      error_message = "enforce_free_tier: boot volume must be 47-200 GB (200 GB is the tenancy-wide Always Free total)."
    }
  }
}

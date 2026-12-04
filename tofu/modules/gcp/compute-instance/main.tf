# A single Compute Engine VM with a static external IP, reachable only
# from allowed_source_ranges on ingress_ports. Runs as a dedicated
# service account with no IAM roles (grant any it needs from the caller),
# instead of the broad default compute service account.

locals {
  network_tag = "${var.name}-public"

  # With OS Login on, GCP ignores metadata ssh-keys and you connect via
  # `gcloud compute ssh` using your Google identity instead.
  metadata = merge(
    { enable-oslogin = var.enable_os_login ? "TRUE" : "FALSE" },
    var.enable_os_login || var.ssh_public_key == null ? {} : {
      ssh-keys = "${var.ssh_user}:${trimspace(var.ssh_public_key)}"
    },
  )
}

resource "google_service_account" "this" {
  project      = var.project_id
  account_id   = substr(var.name, 0, 30)
  display_name = "Service account for VM ${var.name}"
}

resource "google_compute_address" "this" {
  project = var.project_id
  name    = "${var.name}-ip"
  region  = join("-", slice(split("-", var.zone), 0, 2))
}

# SSH gets its own rule when ssh_source_ranges is set (e.g. open to
# 0.0.0.0/0 while web ports stay restricted); otherwise port 22 is just one
# of ingress_ports from allowed_source_ranges.
locals {
  ssh_separate = var.ssh_source_ranges != null
  other_ports  = local.ssh_separate ? [for p in var.ingress_ports : p if p != "22"] : var.ingress_ports
}

resource "google_compute_firewall" "ingress" {
  # An empty ports list would mean "all ports", so skip the rule instead.
  count = length(local.other_ports) > 0 ? 1 : 0

  project     = var.project_id
  name        = "${var.name}-allow-ingress"
  network     = var.network
  direction   = "INGRESS"
  target_tags = [local.network_tag]

  source_ranges = var.allowed_source_ranges

  allow {
    protocol = "tcp"
    ports    = local.other_ports
  }
}

moved {
  from = google_compute_firewall.ingress
  to   = google_compute_firewall.ingress[0]
}

resource "google_compute_firewall" "ssh" {
  count = local.ssh_separate ? 1 : 0

  project     = var.project_id
  name        = "${var.name}-allow-ssh"
  network     = var.network
  direction   = "INGRESS"
  target_tags = [local.network_tag]

  source_ranges = var.ssh_source_ranges

  allow {
    protocol = "tcp"
    ports    = ["22"]
  }
}

# Boot disk as its own resource, so its lifecycle is independent of the
# instance (see boot_disk below).
resource "google_compute_disk" "boot" {
  project = var.project_id
  name    = "${var.name}-boot"
  zone    = var.zone
  image   = var.image
  size    = var.disk_size_gb
  type    = var.disk_type
  labels  = var.labels

  lifecycle {
    # A newer image in the family must not recreate the disk (and wipe it).
    ignore_changes = [image]
  }
}

resource "google_compute_instance" "this" {
  project      = var.project_id
  name         = var.name
  zone         = var.zone
  machine_type = var.machine_type
  tags         = [local.network_tag]
  labels       = var.labels

  # Attach the separately managed disk below. auto_delete = false means
  # deleting/replacing the instance (in OpenTofu or the console) leaves the
  # disk and its data in place; a replacement instance re-attaches it.
  boot_disk {
    source      = google_compute_disk.boot.self_link
    auto_delete = var.boot_disk_auto_delete
  }

  network_interface {
    subnetwork = var.subnetwork

    access_config {
      nat_ip = google_compute_address.this.address
    }
  }

  metadata = local.metadata

  service_account {
    email  = google_service_account.this.email
    scopes = ["cloud-platform"] # access is governed by the SA's IAM roles
  }

  shielded_instance_config {
    enable_secure_boot          = true
    enable_vtpm                 = true
    enable_integrity_monitoring = true
  }

  allow_stopping_for_update = true
}

terraform {
  required_version = ">= 1.10"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 7.0"
    }
    # The Firebase project and its Android app exist only in the beta provider.
    google-beta = {
      source  = "hashicorp/google-beta"
      version = "~> 7.0"
    }
  }

  backend "gcs" {
    prefix = "infra"
  }
}

provider "google" {
  project = var.project_id
  region  = var.region
  zone    = var.zone
}

provider "google-beta" {
  project = var.project_id
  region  = var.region
  # The Firebase APIs need a quota project when called with a person's credentials.
  user_project_override = true
  billing_project       = var.project_id
}

locals {
  secret_names = toset([
    "KATARU_API_TOKEN",
    # Lets agents elsewhere search and read the articles, and nothing more (blood/server/mcp.blood).
    "KATARU_SEARCH_TOKEN",
    "GEMINI_API_KEY",
    # Workers AI, which judges whether a found article is about the search (blood/server/search.blood).
    "CLOUDFLARE_AI_TOKEN",
    "CLOUDFLARE_ACCOUNT_ID",
  ])

  api_url = "https://${replace(google_compute_address.this.address, ".", "-")}.sslip.io"
}

resource "google_project_service" "this" {
  for_each = toset([
    "compute.googleapis.com",
    "iap.googleapis.com",
    "iam.googleapis.com",
    # infra/builds.tf
    "cloudbuild.googleapis.com",
    "logging.googleapis.com",
    "secretmanager.googleapis.com",
    "firebase.googleapis.com",
    "fcm.googleapis.com",
    # The articles' audio. It asks for no role: any account of the project may call it.
    "texttospeech.googleapis.com",
    # deploy/release-blood-app hands each new build of the app to the phone through App Distribution.
    "firebaseappdistribution.googleapis.com",
    # Firebase Test Lab (infra/blood.tf), and where it keeps what came of a test.
    "testing.googleapis.com",
    "toolresults.googleapis.com",
  ])

  service            = each.value
  disable_on_destroy = false
}

# The app gets its notifications through Firebase Cloud Messaging.
resource "google_firebase_project" "this" {
  provider   = google-beta
  depends_on = [google_project_service.this]
}

resource "google_project_iam_member" "vm_sends_notifications" {
  project = var.project_id
  role    = "roles/firebasecloudmessaging.admin"
  member  = google_service_account.vm.member
}

# The agent reads untrusted pages with every permission granted, so the VM's identity can only read these secrets,
# send the app's notifications, add articles to their bucket and have text read aloud.
resource "google_service_account" "vm" {
  account_id   = "${var.name}-vm"
  display_name = "kataru VM"
}

resource "google_compute_firewall" "ssh_from_iap" {
  depends_on = [google_project_service.this]

  name          = "allow-ssh-from-iap"
  network       = "default"
  direction     = "INGRESS"
  source_ranges = ["35.235.240.0/20"]

  allow {
    protocol = "tcp"
    ports    = ["22"]
  }
}

# HTTPS, and port 80, by which Let's Encrypt sees that the name is ours (ACME HTTP-01).
resource "google_compute_firewall" "https" {
  depends_on = [google_project_service.this]

  name          = "allow-https"
  network       = "default"
  direction     = "INGRESS"
  source_ranges = ["0.0.0.0/0"]
  target_tags   = ["https"]

  allow {
    protocol = "tcp"
    ports    = ["80", "443"]
  }
}

# The app's address is built into it, so the IP must survive the VM being stopped or recreated.
resource "google_compute_address" "this" {
  depends_on = [google_project_service.this]

  name = var.name
}

resource "google_secret_manager_secret" "this" {
  for_each = local.secret_names

  secret_id = each.value

  replication {
    auto {}
  }

  depends_on = [google_project_service.this]
}

resource "google_secret_manager_secret_iam_member" "vm_reads" {
  for_each = local.secret_names

  secret_id = google_secret_manager_secret.this[each.value].id
  role      = "roles/secretmanager.secretAccessor"
  member    = google_service_account.vm.member
}

# The articles' source of truth: the VM's disk has no backups. A few thousand articles stay far inside the
# Always Free 5 GB of Standard storage in us-west1.
resource "google_storage_bucket" "articles" {
  name                        = coalesce(var.articles_bucket, "${var.project_id}-kataru")
  location                    = upper(var.region)
  storage_class               = "STANDARD"
  uniform_bucket_level_access = true
  public_access_prevention    = "enforced"

  versioning {
    enabled = true
  }

  soft_delete_policy {
    retention_duration_seconds = 30 * 86400
  }

  # News is stale after three months, so articles go 90 days after they were put here, which is minutes
  # after they were made unless uploads failed for a while: the VM drops its copies 90 days after they
  # were made (blood/server/archive.blood). With versioning, that only makes them past versions, which
  # go a day later; soft delete still keeps them 30 days more.
  lifecycle_rule {
    condition {
      age = 90
    }
    action {
      type = "Delete"
    }
  }

  lifecycle_rule {
    condition {
      days_since_noncurrent_time = 1
    }
    action {
      type = "Delete"
    }
  }
}

# The agent runs with every permission on the VM, so the VM may add articles but never read, overwrite or delete them.
resource "google_storage_bucket_iam_member" "vm_adds_articles" {
  bucket = google_storage_bucket.articles.name
  role   = "roles/storage.objectCreator"
  member = google_service_account.vm.member
}

# e2-micro and a standard disk up to 30 GB in us-west1, us-central1 or us-east1 stay within the Always Free tier.
resource "google_compute_instance" "this" {
  depends_on = [google_project_service.this]

  name                      = var.name
  machine_type              = "e2-micro"
  allow_stopping_for_update = true

  boot_disk {
    device_name = "persistent-disk-0"

    initialize_params {
      # Ubuntu, because the people who log in apply dotfiles whose setup scripts target it.
      image = "ubuntu-os-cloud/ubuntu-minimal-2604-lts-amd64"
      size  = 30
      type  = "pd-standard"
    }
  }

  tags = ["https"]

  network_interface {
    network = "default"

    access_config {
      nat_ip = google_compute_address.this.address
    }
  }

  metadata = {
    startup-script = file("${path.module}/startup.sh")
  }

  service_account {
    email  = google_service_account.vm.email
    scopes = ["cloud-platform"]
  }

  shielded_instance_config {
    enable_secure_boot = true
  }

  lifecycle {
    ignore_changes = [
      boot_disk[0].initialize_params[0].image,
      # The keys that the builds log in with, each good for minutes.
      metadata["ssh-keys"],
    ]
  }
}

output "api_url" {
  value = local.api_url
}

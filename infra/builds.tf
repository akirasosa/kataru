# Cloud Build checks each pull request, and brings what main gets to the VM and to the phone. A person joins it to
# GitHub once, in the console; docs/google-cloud.md tells how.

locals {
  # What the server and its deploy are made of. A change elsewhere, such as in docs or in the tests' own tools, deploys
  # nothing. The app has its own list, in blood.tf.
  server_files = [
    "blood/**", "agent/**", "deploy/vm/**", "deploy/push", "deploy/on-vm", "scripts/build",
    "scripts/build-tools", "cloudbuild/server.yaml", ".mise.toml",
  ]
  # What only the app is made of.
  not_server_files = ["blood/android/**", "blood/app/**", "blood/dex/**", "blood/jni/**", "blood/*.md"]

  # A tag vm-<look>-<anything> runs one of these. What runs is here and not in the repository's files, since a tag may
  # stand on any commit, which nobody has approved.
  vm_looks = {
    status = "status"
    logs   = "logs"
  }

  builders = {
    check  = "kataru checks"
    server = "kataru server deploys and looks at the VM"
    blood  = "kataru app releases"
    phone  = "kataru tests of the app on a phone"
  }
}

# One for each kind of build, so that a pull request reaches no secret and no VM.
resource "google_service_account" "builder" {
  for_each = local.builders

  account_id   = "${var.name}-build-${each.key}"
  display_name = each.value
}

resource "google_project_iam_member" "builder_logs" {
  for_each = local.builders

  project = var.project_id
  role    = "roles/logging.logWriter"
  member  = google_service_account.builder[each.key].member
}

# Cloud Build takes this to send a build's log to GitHub. It opens every log of the project, the server's in the looks
# at the VM included, so the checks of pull requests go without: GitHub shows only whether they passed. The tests on a
# phone have it, though nobody approves what they run: a session in the cloud must see why they failed.
resource "google_project_iam_member" "builder_sends_logs" {
  for_each = toset(["server", "blood", "phone"])

  project = var.project_id
  role    = "roles/logging.viewer"
  member  = google_service_account.builder[each.value].member
}

# What Blood has compiled, for scripts/build-cache. What the VM runs is made from it, so only the server's build writes it:
# never the build of a pull request, which nobody has approved.
resource "google_storage_bucket" "build_cache" {
  name                        = "${var.project_id}-build-cache"
  location                    = upper(var.region)
  storage_class               = "STANDARD"
  uniform_bucket_level_access = true
  public_access_prevention    = "enforced"

  soft_delete_policy {
    retention_duration_seconds = 0
  }

  # Each build of the server writes it anew, so this takes what older versions of Blood left. After a month without such a
  # build it takes the last one too, and the next build is slow once.
  lifecycle_rule {
    condition {
      age = 30
    }
    action {
      type = "Delete"
    }
  }
}

resource "google_storage_bucket_iam_member" "build_cache" {
  for_each = {
    server = "roles/storage.objectUser"
    check  = "roles/storage.objectViewer"
    blood  = "roles/storage.objectViewer"
  }

  bucket = google_storage_bucket.build_cache.name
  role   = each.value
  member = google_service_account.builder[each.key].member
}

resource "google_cloudbuild_trigger" "check" {
  depends_on = [google_project_iam_member.builder_logs]

  name            = "kataru-check"
  service_account = google_service_account.builder["check"].id
  filename        = "cloudbuild/check.yaml"

  github {
    owner = var.github_owner
    name  = var.github_repository
    pull_request {
      branch = "^main$"
      # One from outside waits for /gcbrun from the owner or a collaborator: a build runs what it brings.
      comment_control = "COMMENTS_ENABLED_FOR_EXTERNAL_CONTRIBUTORS_ONLY"
    }
  }
}

resource "google_cloudbuild_trigger" "server" {
  depends_on = [
    google_project_iam_member.builder_logs,
    google_project_iam_member.builder_sends_logs,
    google_iap_tunnel_instance_iam_member.builder_reaches_vm,
    google_compute_instance_iam_member.builder_logs_in,
    google_service_account_iam_member.builder_uses_vm_identity,
    google_project_iam_member.builder_waits,
  ]

  name               = "kataru-server"
  service_account    = google_service_account.builder["server"].id
  filename           = "cloudbuild/server.yaml"
  included_files     = local.server_files
  ignored_files      = local.not_server_files
  include_build_logs = "INCLUDE_BUILD_LOGS_WITH_STATUS"

  substitutions = {
    _VM = google_compute_instance.this.name
  }

  github {
    owner = var.github_owner
    name  = var.github_repository
    push {
      branch = "^main$"
    }
  }
}

resource "google_cloudbuild_trigger" "vm_look" {
  for_each = local.vm_looks
  depends_on = [
    google_project_iam_member.builder_logs,
    google_project_iam_member.builder_sends_logs,
    google_iap_tunnel_instance_iam_member.builder_reaches_vm,
    google_compute_instance_iam_member.builder_logs_in,
    google_service_account_iam_member.builder_uses_vm_identity,
    google_project_iam_member.builder_waits,
  ]

  name               = "kataru-vm-${each.key}"
  service_account    = google_service_account.builder["server"].id
  include_build_logs = "INCLUDE_BUILD_LOGS_WITH_STATUS"

  github {
    owner = var.github_owner
    name  = var.github_repository
    push {
      tag = "^vm-${each.key}-"
    }
  }

  build {
    timeout = "600s"
    step {
      name = "gcr.io/google.com/cloudsdktool/google-cloud-cli:stable"
      # Outside /workspace, which holds the tag's commit.
      dir = "/"
      script = join("\n", [
        "#!/usr/bin/env bash",
        "set -euo pipefail",
        "apt-get update -qq",
        "apt-get install -y -qq openssh-client >/dev/null",
        "echo ${filebase64("${path.module}/../deploy/vm/${each.value}")} | base64 -d >/tmp/look",
        "gcloud compute ssh builder@${google_compute_instance.this.name} --project ${var.project_id} --zone ${var.zone} --tunnel-through-iap -q --ssh-key-expire-after 30m --command 'sudo bash -s' </tmp/look",
      ])
    }
    options {
      logging = "CLOUD_LOGGING_ONLY"
    }
  }
}

# What `gcloud compute ssh` needs, on this VM alone: the tunnel, and to put its key in the VM's metadata. Whoever may do
# that is root on the VM.
resource "google_iap_tunnel_instance_iam_member" "builder_reaches_vm" {
  zone     = google_compute_instance.this.zone
  instance = google_compute_instance.this.name
  role     = "roles/iap.tunnelResourceAccessor"
  member   = google_service_account.builder["server"].member
}

resource "google_project_iam_custom_role" "vm_login" {
  role_id     = "${var.name}VmLogin"
  title       = "Log in to a VM with a key in its metadata"
  permissions = ["compute.instances.get", "compute.instances.setMetadata"]
}

resource "google_compute_instance_iam_member" "builder_logs_in" {
  zone          = google_compute_instance.this.zone
  instance_name = google_compute_instance.this.name
  role          = google_project_iam_custom_role.vm_login.id
  member        = google_service_account.builder["server"].member
}

# Changing a VM that has an identity takes the right to use that identity.
resource "google_service_account_iam_member" "builder_uses_vm_identity" {
  service_account_id = google_service_account.vm.name
  role               = "roles/iam.serviceAccountUser"
  member             = google_service_account.builder["server"].member
}

# gcloud reads the project's SSH keys, and waits for its change of the metadata.
resource "google_project_iam_custom_role" "vm_login_waits" {
  role_id     = "${var.name}VmLoginWaits"
  title       = "Read the project and its operations"
  permissions = ["compute.projects.get", "compute.zoneOperations.get"]
}

resource "google_project_iam_member" "builder_waits" {
  project = var.project_id
  role    = google_project_iam_custom_role.vm_login_waits.id
  member  = google_service_account.builder["server"].member
}

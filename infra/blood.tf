# The Android app, made in the language Blood. Cloud Build hands it out as cloudbuild/blood-app.yaml says, and tests it on a
# phone as cloudbuild/phone-test.yaml says.
#
# The build that hands it out has an identity of its own, so that what goes wrong in it, such as in a library it fetches,
# reaches neither the VM nor this configuration's state. What it does reach: the API with the app's own
# key, the releases and testers of the apps, and the project's logs, so that why a build failed shows on GitHub.

resource "google_firebase_android_app" "blood" {
  provider     = google-beta
  display_name = "kataru"
  package_name = "io.github.akirasosa.kataru"
  depends_on   = [google_firebase_project.this]
}

data "google_firebase_android_app_config" "blood" {
  provider = google-beta
  app_id   = google_firebase_android_app.blood.app_id
}

# The key that signs it, and the key's password.
resource "google_secret_manager_secret" "blood_signing" {
  for_each = toset(["BLOOD_KEYSTORE", "BLOOD_KEYSTORE_PASSWORD"])

  secret_id = each.value

  replication {
    auto {}
  }

  depends_on = [google_project_service.this]
}

resource "google_secret_manager_secret_iam_member" "blood_builder_reads" {
  for_each = {
    keystore          = google_secret_manager_secret.blood_signing["BLOOD_KEYSTORE"].id
    keystore_password = google_secret_manager_secret.blood_signing["BLOOD_KEYSTORE_PASSWORD"].id
    # The app calls the API with it.
    api_token = google_secret_manager_secret.this["KATARU_API_TOKEN"].id
  }

  secret_id = each.value
  role      = "roles/secretmanager.secretAccessor"
  member    = google_service_account.builder["blood"].member
}

# The role cannot be narrowed to one app.
resource "google_project_iam_member" "blood_builder_distributes" {
  for_each = toset(["roles/firebaseappdistro.admin", "roles/serviceusage.serviceUsageConsumer"])

  project = var.project_id
  role    = each.value
  member  = google_service_account.builder["blood"].member
}

resource "google_cloudbuild_trigger" "blood_app" {
  depends_on = [
    google_project_iam_member.builder_logs,
    google_project_iam_member.builder_sends_logs,
    google_secret_manager_secret_iam_member.blood_builder_reads,
    google_project_iam_member.blood_builder_distributes,
  ]

  name            = "kataru-blood-app"
  service_account = google_service_account.builder["blood"].id
  filename        = "cloudbuild/blood-app.yaml"
  included_files = [
    "blood/**", "scripts/build-blood-app", "scripts/build-blood-push", "scripts/build-tools", "deploy/release-blood-app",
    "deploy/app-distribution", "cloudbuild/blood-app.yaml", ".mise.toml",
  ]
  # What only the server is made of.
  ignored_files = [
    "blood/agents/**", "blood/clients/**", "blood/front/**", "blood/openssl/**", "blood/outside/**", "blood/page/**",
    "blood/server/**", "blood/store/**", "blood/*.md",
    # What only the tests on a phone are made of.
    "blood/android/test/**",
  ]
  include_build_logs = "INCLUDE_BUILD_LOGS_WITH_STATUS"

  # None of these is a secret, so the build need not read the state for them.
  substitutions = {
    _ANDROID_APP     = "projects/${split(":", google_firebase_android_app.blood.app_id)[1]}/apps/${google_firebase_android_app.blood.app_id}"
    _API_URL         = local.api_url
    _GOOGLE_SERVICES = jsonencode(jsondecode(base64decode(data.google_firebase_android_app_config.blood.config_file_contents)))
  }

  github {
    owner = var.github_owner
    name  = var.github_repository
    push {
      branch = "^main$"
    }
  }
}

# Each pull request that changes the app runs it on a real phone of Firebase Test Lab, as cloudbuild/phone-test.yaml
# of that pull request says. Nobody has approved what runs then, so this identity reaches no secret, no VM and no release.
# What it does reach: Test Lab, whose minutes cost money past 30 a day, the bucket below, the project's logs, and, as every
# account of the project does, what asks for no role, such as the audio's API.
resource "google_storage_bucket" "phone_tests" {
  name                        = "${var.project_id}-phone-tests"
  location                    = upper(var.region)
  storage_class               = "STANDARD"
  uniform_bucket_level_access = true
  public_access_prevention    = "enforced"

  # Deleted is gone: these are pictures and videos of made-up posts.
  soft_delete_policy {
    retention_duration_seconds = 0
  }

  lifecycle_rule {
    condition {
      age = 30
    }
    action {
      type = "Delete"
    }
  }
}

# A bucket of our own, as Test Lab's needs the role of editor. gcloud first asks whether the bucket is there, which no
# role for objects lets it do.
resource "google_storage_bucket_iam_member" "phone_builder_keeps_results" {
  for_each = toset(["roles/storage.legacyBucketReader", "roles/storage.objectUser"])

  bucket = google_storage_bucket.phone_tests.name
  role   = each.value
  member = google_service_account.builder["phone"].member
}

# Google asks for roles/cloudtestservice.testAdmin and the role below
# (https://firebase.google.com/docs/test-lab/android/iam-permissions-reference). The first also reads and deletes the files of
# every bucket of the project, the articles included, so this is that role without storage and without its settings.
resource "google_project_iam_custom_role" "phone_tests" {
  role_id = "${var.name}PhoneTests"
  title   = "Run tests in Firebase Test Lab"
  permissions = [
    "cloudtestservice.environmentcatalog.get",
    "cloudtestservice.matrices.create",
    "cloudtestservice.matrices.get",
    "cloudtestservice.matrices.update",
    "cloudtoolresults.executions.create",
    "cloudtoolresults.executions.get",
    "cloudtoolresults.executions.list",
    "cloudtoolresults.executions.update",
    "cloudtoolresults.histories.create",
    "cloudtoolresults.histories.get",
    "cloudtoolresults.histories.list",
    "cloudtoolresults.settings.get",
    "cloudtoolresults.steps.create",
    "cloudtoolresults.steps.get",
    "cloudtoolresults.steps.list",
    "cloudtoolresults.steps.update",
    "firebase.projects.get",
    "resourcemanager.projects.get",
  ]
}

resource "google_project_iam_member" "phone_builder_tests" {
  for_each = {
    tests     = google_project_iam_custom_role.phone_tests.id
    analytics = "roles/firebase.analyticsViewer"
  }

  project = var.project_id
  role    = each.value
  member  = google_service_account.builder["phone"].member
}

resource "google_cloudbuild_trigger" "phone_test" {
  depends_on = [
    google_project_service.this,
    google_project_iam_member.builder_logs,
    google_project_iam_member.builder_sends_logs,
    google_storage_bucket_iam_member.phone_builder_keeps_results,
    google_project_iam_member.phone_builder_tests,
  ]

  name            = "kataru-phone-test"
  service_account = google_service_account.builder["phone"].id
  filename        = "cloudbuild/phone-test.yaml"
  included_files = [
    "blood/android/**", "blood/app/**", "blood/contract/**", "blood/dex/**", "blood/jni/**", "blood/text/**",
    "blood/workspace.blood", "blood/package.lock", "scripts/build-blood-app",
    "scripts/build-blood-push", "scripts/build-phone-test", "scripts/phone-test", "scripts/build-tools",
    "cloudbuild/phone-test.yaml", ".mise.toml",
  ]
  include_build_logs = "INCLUDE_BUILD_LOGS_WITH_STATUS"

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

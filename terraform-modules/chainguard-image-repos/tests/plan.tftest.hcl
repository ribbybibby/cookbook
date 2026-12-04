mock_provider "chainguard" {}

variables {
  parent_id = "0123456789abcdef0123456789abcdef01234567"
  repos     = yamldecode(file("example/repos.yaml"))
}

run "plan" {
  command = plan

  assert {
    condition     = length(chainguard_image_repo.this) == 3 && length(chainguard_image_overlay_binding.this) == 4
    error_message = "unexpected counts"
  }
  assert {
    condition     = chainguard_image_overlay.this["python/tools"].packages == tolist(["curl", "jq"]) && chainguard_image_overlay.this["python/tools"].config == null
    error_message = "packages-only overlay wrong"
  }
  assert {
    condition     = jsondecode(chainguard_image_overlay.this["python/corp"].config) == { environment = { TZ = "UTC" }, annotations = { "com.example/team" = "platform" } }
    error_message = "config overlay wrong: ${chainguard_image_overlay.this["python/corp"].config}"
  }
  assert {
    condition     = chainguard_image_overlay_binding.this["python/tools"].tag_selector.kind == "ALL" && chainguard_image_overlay_binding.this["python/debug"].tag_selector.kind == "VARIANT" && chainguard_image_overlay_binding.this["python/corp"].tag_selector.kind == "EXACT"
    error_message = "selector kinds wrong"
  }
  assert {
    condition     = chainguard_image_overlay.this["go-fips/git"].name == "go-fips-git"
    error_message = "overlay name wrong"
  }
}

run "no_overlays" {
  command = plan
  variables {
    repos = { nginx = { source = "nginx" } }
  }
  assert {
    condition     = length(chainguard_image_overlay.this) == 0
    error_message = "expected no overlays"
  }
}

run "rejects_tags_and_variant" {
  command = plan
  variables {
    repos = { p = { source = "python", overlays = { x = { packages = ["a"], tags = ["t"], variant = "DEV" } } } }
  }
  expect_failures = [var.repos]
}

run "rejects_empty_overlay" {
  command = plan
  variables {
    repos = { p = { source = "python", overlays = { x = { tags = ["t"] } } } }
  }
  expect_failures = [var.repos]
}

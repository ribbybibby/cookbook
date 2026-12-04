# The provider validates UIDP format, so mocked IDs must look real.
mock_provider "chainguard" {
  mock_resource "chainguard_image_repo" {
    defaults = { id = "0123456789abcdef0123456789abcdef01234567/0123456789abcdef" }
  }
  mock_resource "chainguard_image_overlay" {
    defaults = { id = "0123456789abcdef0123456789abcdef01234567/fedcba9876543210" }
  }
}

variables {
  parent_id = "0123456789abcdef0123456789abcdef01234567"
}

run "root_list" {
  command = apply

  variables {
    repos = [
      { name = "nginx", source = "nginx" },
      { name = "python", source = "python", custom_overlay = { packages = ["curl", "jq"] } },
      { name = "go-fips", source = "go-fips", custom_overlay = { packages = ["git"], environment = { TZ = "UTC" } } },
    ]
  }

  assert {
    condition     = keys(output.repo_ids) == ["go-fips", "nginx", "python"]
    error_message = "unexpected repos: ${jsonencode(keys(output.repo_ids))}"
  }
  assert {
    condition     = keys(output.overlay_ids) == ["go-fips", "python"]
    error_message = "unexpected overlays: ${jsonencode(keys(output.overlay_ids))}"
  }
}

run "rejects_duplicate_names" {
  command = plan

  variables {
    repos = [
      { name = "python", source = "python" },
      { name = "python", source = "python-fips" },
    ]
  }

  expect_failures = [var.repos]
}

run "packages_overlay" {
  command = plan

  module {
    source = "./modules/image-repo"
  }

  variables {
    name           = "python"
    catalog_source = "python"
    custom_overlay = { packages = ["curl", "jq"] }
  }

  assert {
    condition     = chainguard_image_repo.this.sync_config.source == "python"
    error_message = "wrong source"
  }
  assert {
    condition     = chainguard_image_overlay.this[0].name == "python" && chainguard_image_overlay.this[0].packages == tolist(["curl", "jq"]) && chainguard_image_overlay.this[0].config == null
    error_message = "packages-only overlay wrong"
  }
  assert {
    condition     = chainguard_image_overlay_binding.this[0].tag_selector.kind == "ALL"
    error_message = "binding should apply to all tags"
  }
}

run "config_overlay" {
  command = plan

  module {
    source = "./modules/image-repo"
  }

  variables {
    name           = "go-fips"
    catalog_source = "go-fips"
    custom_overlay = { packages = ["git"], environment = { TZ = "UTC" } }
  }

  assert {
    condition     = chainguard_image_overlay.this[0].packages == null && jsondecode(chainguard_image_overlay.this[0].config) == { contents = { packages = ["git"] }, environment = { TZ = "UTC" } }
    error_message = "config overlay wrong: ${chainguard_image_overlay.this[0].config}"
  }
}

run "no_overlay" {
  command = plan

  module {
    source = "./modules/image-repo"
  }

  variables {
    name           = "nginx"
    catalog_source = "nginx"
  }

  assert {
    condition     = length(chainguard_image_overlay.this) == 0 && length(chainguard_image_overlay_binding.this) == 0
    error_message = "expected no overlay"
  }
}

run "rejects_empty_overlay" {
  command = plan

  module {
    source = "./modules/image-repo"
  }

  variables {
    name           = "p"
    catalog_source = "python"
    custom_overlay = {}
  }

  expect_failures = [var.custom_overlay]
}

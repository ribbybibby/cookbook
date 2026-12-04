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

run "root_from_yaml" {
  command = apply

  variables {
    repos = yamldecode(file("examples/yaml/repos.yaml"))
  }

  assert {
    condition     = keys(output.repo_ids) == ["go-fips", "nginx", "python"]
    error_message = "unexpected repos: ${jsonencode(keys(output.repo_ids))}"
  }
  assert {
    condition     = keys(output.overlay_ids) == ["go-fips/git", "python/corp", "python/debug", "python/tools"]
    error_message = "unexpected overlays: ${jsonencode(keys(output.overlay_ids))}"
  }
}

run "submodule" {
  command = plan

  module {
    source = "./modules/image-repo"
  }

  variables {
    name           = "python"
    catalog_source = "python"
    overlays = {
      tools = { packages = ["curl", "jq"] }
      debug = { variant = "DEV", packages = ["strace", "gdb"] }
      corp  = { tags = ["3.13"], environment = { TZ = "UTC" } }
    }
  }

  assert {
    condition     = chainguard_image_repo.this.sync_config.source == "python"
    error_message = "wrong source"
  }
  assert {
    condition     = chainguard_image_overlay.this["tools"].name == "python-tools" && chainguard_image_overlay.this["tools"].packages == tolist(["curl", "jq"]) && chainguard_image_overlay.this["tools"].config == null
    error_message = "packages-only overlay wrong"
  }
  assert {
    condition     = jsondecode(chainguard_image_overlay.this["corp"].config) == { environment = { TZ = "UTC" } }
    error_message = "config overlay wrong: ${chainguard_image_overlay.this["corp"].config}"
  }
  assert {
    condition     = chainguard_image_overlay_binding.this["tools"].tag_selector.kind == "ALL" && chainguard_image_overlay_binding.this["debug"].tag_selector.kind == "VARIANT" && chainguard_image_overlay_binding.this["corp"].tag_selector.kind == "EXACT"
    error_message = "selector kinds wrong"
  }
}

run "submodule_no_overlays" {
  command = plan

  module {
    source = "./modules/image-repo"
  }

  variables {
    name           = "nginx"
    catalog_source = "nginx"
  }

  assert {
    condition     = length(chainguard_image_overlay.this) == 0
    error_message = "expected no overlays"
  }
}

run "rejects_tags_and_variant" {
  command = plan

  module {
    source = "./modules/image-repo"
  }

  variables {
    name           = "p"
    catalog_source = "python"
    overlays       = { x = { packages = ["a"], tags = ["t"], variant = "DEV" } }
  }

  expect_failures = [var.overlays]
}

run "rejects_empty_overlay" {
  command = plan

  module {
    source = "./modules/image-repo"
  }

  variables {
    name           = "p"
    catalog_source = "python"
    overlays       = { x = { tags = ["t"] } }
  }

  expect_failures = [var.overlays]
}

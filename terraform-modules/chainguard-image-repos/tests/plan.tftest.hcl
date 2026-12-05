# The provider validates UIDP format, so mocked IDs must look real.
mock_provider "chainguard" {
  mock_resource "chainguard_image_repo" {
    defaults = { id = "0123456789abcdef0123456789abcdef01234567/0123456789abcdef" }
  }
  mock_resource "chainguard_image_overlay" {
    defaults = { id = "0123456789abcdef0123456789abcdef01234567/fedcba9876543210" }
  }
}

# The root's chainguard_group lookup can't be mocked (its id isn't computed),
# so these run against the submodule.
variables {
  parent_id      = "0123456789abcdef0123456789abcdef01234567"
  name           = "python"
  catalog_source = "python"
}

run "overlay_and_dev_overlay" {
  command = plan

  module {
    source = "./modules/image-repo"
  }

  variables {
    overlays     = [{ packages = ["curl", "jq"] }]
    dev_overlays = [{ packages = ["strace", "gdb"] }]
  }

  assert {
    condition     = chainguard_image_repo.this.sync_config.source == "python"
    error_message = "wrong source"
  }
  assert {
    condition     = chainguard_image_overlay.this["all"].name == "python" && chainguard_image_overlay.this["all"].packages == tolist(["curl", "jq"]) && chainguard_image_overlay.this["all"].config == null
    error_message = "overlay wrong"
  }
  assert {
    condition     = chainguard_image_overlay_binding.this["all"].tag_selector.kind == "ALL"
    error_message = "overlay should apply to all tags"
  }
  assert {
    condition     = chainguard_image_overlay.this["dev"].name == "python dev" && chainguard_image_overlay.this["dev"].packages == tolist(["strace", "gdb"])
    error_message = "dev overlay wrong"
  }
  assert {
    condition     = chainguard_image_overlay_binding.this["dev"].tag_selector.kind == "VARIANT" && chainguard_image_overlay_binding.this["dev"].tag_selector.variant_type == "DEV"
    error_message = "dev overlay should apply to the DEV variant"
  }
}

run "merge_order" {
  command = plan

  module {
    source = "./modules/image-repo"
  }

  variables {
    overlays = [
      { packages = ["curl"], environment = { TZ = "UTC", LANG = "C" }, run_as = "65532" },
      { environment = { LANG = "C.UTF-8", PAGER = "less" }, run_as = "1000" },
      { packages = ["jq", "curl"], environment = { TZ = "Europe/London" } },
    ]
    dev_overlays = [{ packages = ["strace"] }, { packages = ["strace", "gdb"] }]
  }

  assert {
    condition = jsondecode(chainguard_image_overlay.this["all"].config) == {
      contents    = { packages = ["curl", "jq"] }
      environment = { LANG = "C.UTF-8", PAGER = "less", TZ = "Europe/London" }
      accounts    = { run_as = "1000" }
    }
    error_message = "merged overlay wrong: ${chainguard_image_overlay.this["all"].config}"
  }
  assert {
    condition     = chainguard_image_overlay.this["dev"].packages == tolist(["strace", "gdb"])
    error_message = "merged dev overlay should de-duplicate packages"
  }
}

run "all_fields" {
  command = plan

  module {
    source = "./modules/image-repo"
  }

  variables {
    overlays = [
      {
        runtime_repositories  = ["https://apk.example.com/a"]
        runtime_keyring       = { "a.rsa.pub" = "KEY-A" }
        users                 = { app = { uid = 1000, gid = 1000, home_dir = "/home/app" } }
        groups                = { app = { gid = 1000, members = ["app"] } }
        certificates          = { corp = "PEM-OLD" }
        certificate_providers = ["ca-certificates"]
      },
      {
        runtime_repositories = ["https://apk.example.com/b", "https://apk.example.com/a"]
        users                = { app = { uid = 2000 } }
        certificates         = { corp = "PEM-NEW" }
      },
    ]
  }

  assert {
    condition = jsondecode(chainguard_image_overlay.this["all"].config) == {
      contents = {
        runtime_repositories = ["https://apk.example.com/a", "https://apk.example.com/b"]
        runtime_keyring      = [{ name = "a.rsa.pub", content = "KEY-A" }]
      }
      accounts = {
        users  = [{ username = "app", uid = 2000 }]
        groups = [{ groupname = "app", gid = 1000, members = ["app"] }]
      }
      certificates = {
        additional = [{ name = "corp", content = "PEM-NEW" }]
        providers  = ["ca-certificates"]
      }
    }
    error_message = "API config wrong: ${chainguard_image_overlay.this["all"].config}"
  }
}

run "base_overlay_only" {
  command = plan

  module {
    source = "./modules/image-repo"
  }

  variables {
    overlays = [{ annotations = { "com.example/managed-by" = "platform-team" } }]
  }

  assert {
    condition     = keys(chainguard_image_overlay.this) == ["all"]
    error_message = "expected only the all-tags overlay"
  }
}

run "rejects_reserved_env" {
  command = plan

  module {
    source = "./modules/image-repo"
  }

  variables {
    overlays = [{ environment = { CHAINGUARD_FOO = "x" } }]
  }

  expect_failures = [chainguard_image_overlay.this]
}

run "rejects_reserved_annotation" {
  command = plan

  module {
    source = "./modules/image-repo"
  }

  variables {
    dev_overlays = [{ annotations = { "org.opencontainers.image.title" = "x" } }]
  }

  expect_failures = [chainguard_image_overlay.this]
}

run "tag_overlays" {
  command = plan

  module {
    source = "./modules/image-repo"
  }

  variables {
    tag_overlays = {
      "3.10"       = { packages = ["py3.10-pip"] }
      "Latest-dev" = { environment = { TZ = "UTC" } }
    }
  }

  assert {
    condition     = chainguard_image_overlay.this["tag:3.10"].name == "python tag 3.10" && chainguard_image_overlay.this["tag:Latest-dev"].name == "python tag latest-dev"
    error_message = "tag overlay names wrong"
  }
  assert {
    condition     = chainguard_image_overlay_binding.this["tag:3.10"].tag_selector.kind == "EXACT" && chainguard_image_overlay_binding.this["tag:3.10"].tag_selector.tags == tolist(["3.10"]) && chainguard_image_overlay_binding.this["tag:3.10"].tag_selector.variant_type == null
    error_message = "tag binding wrong"
  }
  assert {
    condition     = chainguard_image_overlay_binding.this["tag:Latest-dev"].tag_selector.tags == tolist(["Latest-dev"])
    error_message = "binding should keep the tag's case"
  }
}

run "rejects_invalid_tag" {
  command = plan

  module {
    source = "./modules/image-repo"
  }

  variables {
    tag_overlays = { "-bad" = { packages = ["a"] } }
  }

  expect_failures = [var.tag_overlays]
}

run "rejects_tags_differing_by_case" {
  command = plan

  module {
    source = "./modules/image-repo"
  }

  variables {
    tag_overlays = {
      "latest" = { packages = ["a"] }
      "LATEST" = { packages = ["a"] }
    }
  }

  expect_failures = [var.tag_overlays]
}

run "rejects_empty_tag_overlay" {
  command = plan

  module {
    source = "./modules/image-repo"
  }

  variables {
    tag_overlays = { "latest" = {} }
  }

  expect_failures = [var.tag_overlays]
}

run "dev_overlay_only" {
  command = plan

  module {
    source = "./modules/image-repo"
  }

  variables {
    dev_overlays = [{ packages = ["strace"] }]
  }

  assert {
    condition     = keys(chainguard_image_overlay.this) == ["dev"] && keys(chainguard_image_overlay_binding.this) == ["dev"]
    error_message = "expected only the dev overlay"
  }
}

run "no_overlay" {
  command = plan

  module {
    source = "./modules/image-repo"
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
    overlays     = [{}]
    dev_overlays = [{}]
  }

  expect_failures = [var.overlays, var.dev_overlays]
}

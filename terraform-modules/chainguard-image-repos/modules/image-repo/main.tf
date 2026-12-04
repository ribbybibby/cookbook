locals {
  overlay = var.custom_overlay
  packages_only = local.overlay == null ? false : (
    length(local.overlay.environment) + length(local.overlay.annotations) + length(local.overlay.certificates) == 0 && local.overlay.run_as == null
  )
}

resource "chainguard_image_repo" "this" {
  parent_id = var.parent_id
  name      = var.name

  sync_config {
    source = var.catalog_source
  }

  # Set by the catalog sync, not by this configuration.
  lifecycle {
    ignore_changes = [
      active_tags,
      bundles,
      tier,
      readme,
      description,
    ]
  }
}

# The provider's repo resource has no overlay argument; an overlay is a
# separate resource bound to the repo.
resource "chainguard_image_overlay" "this" {
  count = local.overlay == null ? 0 : 1

  parent_id = var.parent_id
  name      = var.name

  # The provider accepts exactly one of packages or config.
  packages = local.packages_only ? local.overlay.packages : null
  config = local.packages_only ? null : jsonencode({
    for k, v in {
      contents    = length(local.overlay.packages) > 0 ? { packages = local.overlay.packages } : null
      environment = length(local.overlay.environment) > 0 ? local.overlay.environment : null
      annotations = length(local.overlay.annotations) > 0 ? local.overlay.annotations : null
      accounts    = local.overlay.run_as != null ? { run_as = local.overlay.run_as } : null
      certificates = length(local.overlay.certificates) > 0 ? {
        additional = [for n, pem in local.overlay.certificates : { name = n, content = pem }]
      } : null
    } : k => v if v != null
  })
}

resource "chainguard_image_overlay_binding" "this" {
  count = local.overlay == null ? 0 : 1

  repo_id    = chainguard_image_repo.this.id
  overlay_id = chainguard_image_overlay.this[0].id

  tag_selector {
    kind = "ALL"
  }
}

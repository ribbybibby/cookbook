locals {
  overlays = {
    for k, o in {
      all = { name = var.name, config = var.overlay }
      dev = { name = "${var.name}-dev", config = var.dev_overlay }
    } : k => o if o.config != null
  }

  packages_only = {
    for k, o in local.overlays :
    k => length(o.config.environment) + length(o.config.annotations) + length(o.config.certificates) == 0 && o.config.run_as == null
  }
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
  for_each = local.overlays

  parent_id = var.parent_id
  name      = each.value.name

  # The provider accepts exactly one of packages or config.
  packages = local.packages_only[each.key] ? each.value.config.packages : null
  config = local.packages_only[each.key] ? null : jsonencode({
    for k, v in {
      contents    = length(each.value.config.packages) > 0 ? { packages = each.value.config.packages } : null
      environment = length(each.value.config.environment) > 0 ? each.value.config.environment : null
      annotations = length(each.value.config.annotations) > 0 ? each.value.config.annotations : null
      accounts    = each.value.config.run_as != null ? { run_as = each.value.config.run_as } : null
      certificates = length(each.value.config.certificates) > 0 ? {
        additional = [for n, pem in each.value.config.certificates : { name = n, content = pem }]
      } : null
    } : k => v if v != null
  })
}

# On "-dev" tags the VARIANT binding layers on top of the ALL binding.
resource "chainguard_image_overlay_binding" "this" {
  for_each = local.overlays

  repo_id    = chainguard_image_repo.this.id
  overlay_id = chainguard_image_overlay.this[each.key].id

  tag_selector {
    kind         = each.key == "dev" ? "VARIANT" : "ALL"
    variant_type = each.key == "dev" ? "DEV" : null
  }
}

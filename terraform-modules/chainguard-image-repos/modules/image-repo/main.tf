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

# One overlay per entry rather than shared ones, because an overlay can be
# bound to a given repo only once.
resource "chainguard_image_overlay" "this" {
  for_each = var.overlays

  parent_id = var.parent_id
  name      = "${var.name}-${each.key}"

  # The provider accepts exactly one of packages or config.
  packages = local.packages_only[each.key] ? each.value.packages : null
  config = local.packages_only[each.key] ? null : jsonencode({
    for k, v in {
      contents    = length(each.value.packages) > 0 ? { packages = each.value.packages } : null
      environment = length(each.value.environment) > 0 ? each.value.environment : null
      annotations = length(each.value.annotations) > 0 ? each.value.annotations : null
      accounts    = each.value.run_as != null ? { run_as = each.value.run_as } : null
      certificates = length(each.value.certificates) > 0 ? {
        additional = [for n, pem in each.value.certificates : { name = n, content = pem }]
      } : null
    } : k => v if v != null
  })
}

resource "chainguard_image_overlay_binding" "this" {
  for_each = var.overlays

  repo_id    = chainguard_image_repo.this.id
  overlay_id = chainguard_image_overlay.this[each.key].id

  tag_selector {
    kind         = each.value.tags != null ? "EXACT" : each.value.variant != null ? "VARIANT" : "ALL"
    tags         = each.value.tags
    variant_type = each.value.variant
  }
}

locals {
  packages_only = {
    for k, o in var.overlays :
    k => length(o.environment) + length(o.annotations) + length(o.certificates) == 0 && o.run_as == null
  }
}

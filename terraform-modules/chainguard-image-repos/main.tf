locals {
  # One entry per repo/overlay pair. Each pair gets its own overlay resource
  # because an overlay can be bound to a given repo only once.
  overlays = merge([
    for repo, r in var.repos : {
      for name, o in r.overlays : "${repo}/${name}" => merge(o, {
        repo = repo
        name = name
        packages_only = (
          length(o.environment) + length(o.annotations) + length(o.certificates) == 0 && o.run_as == null
        )
      })
    }
  ]...)
}

resource "chainguard_image_repo" "this" {
  for_each = var.repos

  parent_id = var.parent_id
  name      = each.key

  sync_config {
    source = each.value.source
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

resource "chainguard_image_overlay" "this" {
  for_each = local.overlays

  parent_id = var.parent_id
  name      = "${each.value.repo}-${each.value.name}"

  # The provider accepts exactly one of packages or config.
  packages = each.value.packages_only ? each.value.packages : null
  config = each.value.packages_only ? null : jsonencode({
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
  for_each = local.overlays

  repo_id    = chainguard_image_repo.this[each.value.repo].id
  overlay_id = chainguard_image_overlay.this[each.key].id

  tag_selector {
    kind         = each.value.tags != null ? "EXACT" : each.value.variant != null ? "VARIANT" : "ALL"
    tags         = each.value.tags
    variant_type = each.value.variant
  }
}

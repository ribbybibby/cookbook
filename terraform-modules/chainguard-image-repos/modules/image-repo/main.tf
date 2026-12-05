locals {
  # The base overlays are merged into the repo's own rather than bound
  # separately: bindings of the same kind on one repo must not conflict,
  # whereas a merge lets the repo override the base field by field.
  layered = {
    for k, pair in { all = [var.base_overlay, var.overlay], dev = [var.base_dev_overlay, var.dev_overlay] } :
    k => pair[0] == null && pair[1] == null ? null : {
      packages     = distinct(concat(try(pair[0].packages, []), try(pair[1].packages, [])))
      environment  = merge(try(pair[0].environment, {}), try(pair[1].environment, {}))
      annotations  = merge(try(pair[0].annotations, {}), try(pair[1].annotations, {}))
      run_as       = try(coalesce(try(pair[1].run_as, null), try(pair[0].run_as, null)), null)
      certificates = merge(try(pair[0].certificates, {}), try(pair[1].certificates, {}))
    }
  }

  # Overlay names must be unique in the owning organization or folder. Repo
  # names are OCI names and never contain a space, so the space-separated
  # names of the dev and tag overlays can't collide with any repo's overlay.
  overlays = merge(
    local.layered.all == null ? {} : {
      all = { name = var.name, config = local.layered.all, kind = "ALL", tag = null }
    },
    local.layered.dev == null ? {} : {
      dev = { name = "${var.name} dev", config = local.layered.dev, kind = "VARIANT", tag = null }
    },
    {
      for t, o in var.tag_overlays :
      "tag:${t}" => { name = "${var.name} tag ${lower(t)}", config = o, kind = "EXACT", tag = t }
    },
  )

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

# Bindings matching the same tag layer ALL, then VARIANT, then EXACT.
resource "chainguard_image_overlay_binding" "this" {
  for_each = local.overlays

  repo_id    = chainguard_image_repo.this.id
  overlay_id = chainguard_image_overlay.this[each.key].id

  tag_selector {
    kind         = each.value.kind
    variant_type = each.value.kind == "VARIANT" ? "DEV" : null
    tags         = each.value.kind == "EXACT" ? [each.value.tag] : null
  }
}

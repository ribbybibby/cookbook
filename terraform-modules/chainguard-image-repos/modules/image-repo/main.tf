locals {
  # Overlay names must be unique in the organization. overlay_name never
  # contains a space, so the space-separated names of the dev and tag
  # overlays can't collide with another repo's overlay.
  overlay_name = coalesce(var.overlay_name, var.name)
  overlays = merge(
    var.overlay == null ? {} : {
      all = { name = local.overlay_name, config = var.overlay, kind = "ALL", tag = null }
    },
    var.dev_overlay == null ? {} : {
      dev = { name = "${local.overlay_name} dev", config = var.dev_overlay, kind = "VARIANT", tag = null }
    },
    {
      for t, o in var.tag_overlays :
      "tag:${t}" => { name = "${local.overlay_name} tag ${lower(t)}", config = o, kind = "EXACT", tag = t }
    },
  )

  shared_bindings = merge(
    { for n, id in var.shared_overlay_ids : "all:${n}" => { overlay_id = id, kind = "ALL", tag = null } },
    { for n, id in var.shared_dev_overlay_ids : "dev:${n}" => { overlay_id = id, kind = "VARIANT", tag = null } },
    merge([
      for t, ids in var.shared_tag_overlay_ids : {
        for n, id in ids : "tag:${t}:${n}" => { overlay_id = id, kind = "EXACT", tag = t }
      }
    ]...),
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

module "config" {
  source   = "../overlay-config"
  for_each = local.overlays

  overlay = each.value.config
}

# The provider's repo resource has no overlay argument; an overlay is a
# separate resource bound to the repo.
resource "chainguard_image_overlay" "this" {
  for_each = local.overlays

  parent_id = coalesce(var.overlay_parent_id, var.parent_id)
  name      = each.value.name
  packages  = module.config[each.key].packages
  config    = module.config[each.key].config
}

# Bindings matching the same tag layer ALL, then VARIANT, then EXACT. Bindings
# of the same kind must not conflict.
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

resource "chainguard_image_overlay_binding" "shared" {
  for_each = local.shared_bindings

  repo_id    = chainguard_image_repo.this.id
  overlay_id = each.value.overlay_id

  tag_selector {
    kind         = each.value.kind
    variant_type = each.value.kind == "VARIANT" ? "DEV" : null
    tags         = each.value.kind == "EXACT" ? [each.value.tag] : null
  }
}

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

  label = coalesce(var.label, var.name)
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

# The provider's delete for chainguard_image_repo always fails, so removing a
# repo here would otherwise leave it behind and fail the apply. This runs chainctl when the repo
# is removed, if delete_on_destroy was true at the last apply. The flag lives
# in input, which updates in place, so changing it never deletes anything;
# the repo ID is in triggers_replace, so a replaced repo is deleted too.
resource "terraform_data" "delete_on_destroy" {
  triggers_replace = chainguard_image_repo.this.id
  input = {
    id      = chainguard_image_repo.this.id
    enabled = var.delete_on_destroy
  }

  provisioner "local-exec" {
    when    = destroy
    command = self.input.enabled ? "yes | chainctl images repos delete ${self.input.id} --allow-missing" : "true"
  }
}

module "config" {
  source   = "../overlay-config"
  for_each = local.overlays

  overlay = each.value.config
  raw     = each.value.config
  label   = "${local.label} ${each.key == "all" ? "overlay" : each.key == "dev" ? "dev_overlay" : "tag_overlays.${each.value.tag}"}"
}

# The provider's repo resource has no overlay argument; an overlay is a
# separate resource bound to the repo.
resource "chainguard_image_overlay" "this" {
  for_each = local.overlays

  parent_id = var.organization_id
  name      = each.value.name
  packages  = module.config[each.key].packages
  config    = module.config[each.key].config
}

# Bindings matching the same tag layer ALL, then VARIANT, then EXACT. Bindings
# of the same kind must not conflict.
resource "chainguard_image_overlay_binding" "this" {
  for_each = local.overlays

  # Destroyed before the repo is deleted.
  depends_on = [terraform_data.delete_on_destroy]

  repo_id    = chainguard_image_repo.this.id
  overlay_id = chainguard_image_overlay.this[each.key].id

  tag_selector {
    kind         = each.value.kind
    variant_type = each.value.kind == "VARIANT" ? "DEV" : null
    tags         = each.value.kind == "EXACT" ? [each.value.tag] : null
  }
}

# Keyed by name alone, so moving an overlay to another selector replaces the
# binding in order rather than racing a new binding against the old one: the
# API allows only one binding per overlay and repo.
resource "chainguard_image_overlay_binding" "shared" {
  for_each = var.shared_bindings

  # Destroyed before the repo is deleted.
  depends_on = [terraform_data.delete_on_destroy]

  repo_id    = chainguard_image_repo.this.id
  overlay_id = each.value.overlay_id

  tag_selector {
    kind         = each.value.kind
    variant_type = each.value.kind == "VARIANT" ? "DEV" : null
    tags         = each.value.kind == "EXACT" ? [each.value.tag] : null
  }
}

locals {
  # Overlays in a list are merged into one rather than bound separately:
  # bindings of the same kind on one repo must not conflict, whereas a merge
  # lets later overlays override earlier ones field by field.
  layered = {
    for k, chain in { all = var.overlays, dev = var.dev_overlays } :
    k => length(chain) == 0 ? null : {
      packages              = distinct(flatten([for o in chain : o.packages]))
      runtime_repositories  = distinct(flatten([for o in chain : o.runtime_repositories]))
      runtime_keyring       = merge([for o in chain : o.runtime_keyring]...)
      environment           = merge([for o in chain : o.environment]...)
      annotations           = merge([for o in chain : o.annotations]...)
      run_as                = try(reverse([for o in chain : o.run_as if o.run_as != null])[0], null)
      users                 = merge([for o in chain : o.users]...)
      groups                = merge([for o in chain : o.groups]...)
      certificates          = merge([for o in chain : o.certificates]...)
      certificate_providers = distinct(flatten([for o in chain : o.certificate_providers]))
    }
  }

  # Overlay names must be unique in the organization. overlay_name never
  # contains a space, so the space-separated names of the dev and tag
  # overlays can't collide with another repo's overlay.
  overlay_name = coalesce(var.overlay_name, var.name)
  overlays = merge(
    local.layered.all == null ? {} : {
      all = { name = local.overlay_name, config = local.layered.all, kind = "ALL", tag = null }
    },
    local.layered.dev == null ? {} : {
      dev = { name = "${local.overlay_name} dev", config = local.layered.dev, kind = "VARIANT", tag = null }
    },
    {
      for t, o in var.tag_overlays :
      "tag:${t}" => { name = "${local.overlay_name} tag ${lower(t)}", config = o, kind = "EXACT", tag = t }
    },
  )

  packages_only = {
    for k, o in local.overlays : k => o.config.run_as == null && 0 == (
      length(o.config.runtime_repositories) + length(o.config.runtime_keyring) + length(o.config.environment) +
      length(o.config.annotations) + length(o.config.users) + length(o.config.groups) +
      length(o.config.certificates) + length(o.config.certificate_providers)
    )
  }

  # The API's CustomOverlay shape, with empty fields left out. Maps keyed by
  # name become the API's lists of named entries.
  api_configs = {
    for k, o in local.overlays : k => {
      for field, value in {
        contents = {
          for f, v in {
            packages             = o.config.packages
            runtime_repositories = o.config.runtime_repositories
            runtime_keyring      = [for n, pem in o.config.runtime_keyring : { name = n, content = pem }]
          } : f => v if length(v) > 0
        }
        environment = o.config.environment
        annotations = o.config.annotations
        accounts = {
          for f, v in {
            run_as = o.config.run_as
            users = length(o.config.users) == 0 ? null : [
              for u, d in o.config.users : {
                for f2, v2 in merge(d, { username = u }) : f2 => v2 if v2 != null
              }
            ]
            groups = length(o.config.groups) == 0 ? null : [
              for g, d in o.config.groups : {
                for f2, v2 in { groupname = g, gid = d.gid, members = d.members } : f2 => v2 if v2 != null
              }
            ]
          } : f => v if v != null
        }
        certificates = {
          for f, v in {
            additional = [for n, pem in o.config.certificates : { name = n, content = pem }]
            providers  = o.config.certificate_providers
          } : f => v if length(v) > 0
        }
      } : field => value if length(value) > 0
    }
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

  parent_id = coalesce(var.overlay_parent_id, var.parent_id)
  name      = each.value.name

  # The provider accepts exactly one of packages or config.
  packages = local.packages_only[each.key] ? each.value.config.packages : null
  config   = local.packages_only[each.key] ? null : jsonencode(local.api_configs[each.key])

  # The API rejects these prefixes; checking here fails the plan instead.
  lifecycle {
    precondition {
      condition     = alltrue([for k in keys(each.value.config.environment) : !startswith(k, "CHAINGUARD_")])
      error_message = "Overlay \"${each.value.name}\": environment variable names may not start with CHAINGUARD_."
    }
    precondition {
      condition     = alltrue([for k in keys(each.value.config.annotations) : !startswith(k, "dev.chainguard.") && !startswith(k, "org.opencontainers.")])
      error_message = "Overlay \"${each.value.name}\": annotation keys may not start with dev.chainguard. or org.opencontainers."
    }
  }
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

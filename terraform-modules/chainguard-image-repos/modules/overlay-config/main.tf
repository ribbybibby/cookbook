# Creates no resources: it validates an overlay and converts it into the
# arguments chainguard_image_overlay takes, so shared and per-repo overlays
# are built the same way.
locals {
  o = var.overlay

  packages_only = local.o.accounts.run_as == null && 0 == (
    length(local.o.contents.runtime_repositories) + length(local.o.contents.runtime_keyring) +
    length(local.o.environment) + length(local.o.annotations) + length(local.o.accounts.users) +
    length(local.o.accounts.groups) + length(local.o.certificates.additional) + length(local.o.certificates.providers)
  )

  # The overlay as given, with empty and unset fields left out.
  api_config = {
    for field, value in {
      contents    = { for f, v in local.o.contents : f => v if length(v) > 0 }
      environment = local.o.environment
      annotations = local.o.annotations
      accounts = {
        for f, v in {
          run_as = local.o.accounts.run_as
          users = length(local.o.accounts.users) == 0 ? null : [
            for u in local.o.accounts.users : { for k, x in u : k => x if x != null }
          ]
          groups = length(local.o.accounts.groups) == 0 ? null : [
            for g in local.o.accounts.groups : { for k, x in g : k => x if x != null }
          ]
        } : f => v if v != null
      }
      certificates = { for f, v in local.o.certificates : f => v if length(v) > 0 }
    } : field => value if length(value) > 0
  }
}

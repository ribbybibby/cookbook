# Creates no resources: it converts an overlay into the arguments
# chainguard_image_overlay takes, so shared and per-repo overlays build them
# the same way.
locals {
  o = var.overlay

  packages_only = local.o.run_as == null && 0 == (
    length(local.o.runtime_repositories) + length(local.o.runtime_keyring) + length(local.o.environment) +
    length(local.o.annotations) + length(local.o.users) + length(local.o.groups) +
    length(local.o.certificates) + length(local.o.certificate_providers)
  )

  # The API's CustomOverlay shape, with empty fields left out. Maps keyed by
  # name become the API's lists of named entries.
  api_config = {
    for field, value in {
      contents = {
        for f, v in {
          packages             = local.o.packages
          runtime_repositories = local.o.runtime_repositories
          runtime_keyring      = [for n, pem in local.o.runtime_keyring : { name = n, content = pem }]
        } : f => v if length(v) > 0
      }
      environment = local.o.environment
      annotations = local.o.annotations
      accounts = {
        for f, v in {
          run_as = local.o.run_as
          users = length(local.o.users) == 0 ? null : [
            for u, d in local.o.users : { for f2, v2 in merge(d, { username = u }) : f2 => v2 if v2 != null }
          ]
          groups = length(local.o.groups) == 0 ? null : [
            for g, d in local.o.groups : { for f2, v2 in { groupname = g, gid = d.gid, members = d.members } : f2 => v2 if v2 != null }
          ]
        } : f => v if v != null
      }
      certificates = {
        for f, v in {
          additional = [for n, pem in local.o.certificates : { name = n, content = pem }]
          providers  = local.o.certificate_providers
        } : f => v if length(v) > 0
      }
    } : field => value if length(value) > 0
  }
}

data "chainguard_group" "org" {
  name = var.organization
}

locals {
  # One file per repo; the filename is the repo name. A file with no content
  # other than comments is valid and means "sync the catalog image of the
  # same name", but yamldecode rejects it, hence the regex.
  repo_files = {
    for f in fileset("${path.module}/repos", "*.yaml") :
    trimsuffix(f, ".yaml") => file("${path.module}/repos/${f}")
  }
  repos = {
    for name, content in local.repo_files :
    name => yamldecode(length(regexall("(?m)^[ \\t]*[^#\\s]", content)) == 0 ? "{}" : content)
  }

  # Object type conversion silently drops unknown attributes, so a misspelled
  # key would otherwise be ignored rather than rejected.
  repo_keys    = ["source", "overlay", "dev_overlay"]
  overlay_keys = ["packages", "environment", "annotations", "run_as", "certificates"]
  unknown_keys = flatten([
    for name, r in local.repos : concat(
      [for k in keys(r) : "${name}.yaml: ${k}" if !contains(local.repo_keys, k)],
      flatten([
        for o in ["overlay", "dev_overlay"] : [
          for k in keys(try(r[o], {})) : "${name}.yaml: ${o}.${k}" if !contains(local.overlay_keys, k)
        ]
      ]),
    )
  ])
}

module "repo" {
  source   = "./modules/image-repo"
  for_each = local.repos

  parent_id = data.chainguard_group.org.id
  name      = each.key

  # try rather than lookup: yamldecode returns a map, not an object, when a
  # file's values share a type, and lookup's default must match that type.
  catalog_source = try(each.value.source, each.key)
  overlay        = try(each.value.overlay, null)
  dev_overlay    = try(each.value.dev_overlay, null)
}

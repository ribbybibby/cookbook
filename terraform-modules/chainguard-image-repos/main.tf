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
  repo_keys    = ["source", "overlay", "dev_overlay", "tag_overlays"]
  overlay_keys = ["packages", "environment", "annotations", "run_as", "certificates"]
  overlay_blocks = flatten([
    for name, r in local.repos : concat(
      [for o in ["overlay", "dev_overlay"] : { at = "${name}.yaml: ${o}", value = r[o] } if contains(keys(r), o)],
      [for t, v in try(r.tag_overlays, {}) : { at = "${name}.yaml: tag_overlays.${t}", value = v }],
    )
  ])
  unknown_keys = concat(
    flatten([for name, r in local.repos : [for k in keys(r) : "${name}.yaml: ${k}" if !contains(local.repo_keys, k)]]),
    flatten([for b in local.overlay_blocks : [for k in keys(b.value) : "${b.at}.${k}" if !contains(local.overlay_keys, k)]]),
  )

  # YAML reads an unquoted 3.10 as a number, which yamldecode turns into the
  # key "3.1", silently binding the overlay to the wrong tag. Number-like
  # keys must therefore appear quoted in the file.
  unquoted_tags = flatten([
    for name, r in local.repos : [
      for t in keys(try(r.tag_overlays, {})) : "${name}.yaml: ${t}"
      if can(regex("^[0-9][0-9._]*([eE][-+]?[0-9]+)?$", t)) &&
      !strcontains(local.repo_files[name], "\"${t}\"") &&
      !strcontains(local.repo_files[name], "'${t}'")
    ]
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
  tag_overlays   = try(each.value.tag_overlays, {})
}

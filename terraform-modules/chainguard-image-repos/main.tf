data "chainguard_group" "org" {
  name = var.organization
}

module "repo" {
  source = "./modules/image-repo"
  # Repos nested too deeply have no folder to go in; the precondition on
  # output.repo_ids reports them.
  for_each = { for p, r in local.repos : p => r if local.repo_meta[p].depth <= local.max_depth }

  parent_id = local.repo_meta[each.key].folder == "" ? data.chainguard_group.org.id : local.folder_ids[local.repo_meta[each.key].folder]
  name      = local.repo_meta[each.key].name

  # The API only accepts overlays on the organization, so their names must be
  # unique across folders. The path's folders are joined with "..", which no
  # OCI path component contains: custom/team/python becomes custom..team..python.
  overlay_parent_id = data.chainguard_group.org.id
  overlay_name      = replace(each.key, "/", "..")

  # try rather than lookup: yamldecode returns a map, not an object, when a
  # file's values share a type, and lookup's default must match that type.
  catalog_source = try(each.value.source, local.repo_meta[each.key].name)

  # Merged in order, later winning: the subscribed overlays/ files as listed,
  # then the repo's own overlay. Unknown names are skipped here and reported
  # by the precondition on output.repo_ids.
  overlays = concat(
    [for n in local.subscriptions[each.key].overlays : local.common_overlays[n] if contains(keys(local.common_overlays), n)],
    can(each.value.overlay) ? [each.value.overlay] : [],
  )
  dev_overlays = concat(
    [for n in local.subscriptions[each.key].dev_overlays : local.common_overlays[n] if contains(keys(local.common_overlays), n)],
    can(each.value.dev_overlay) ? [each.value.dev_overlay] : [],
  )
  tag_overlays = try(each.value.tag_overlays, {})
}

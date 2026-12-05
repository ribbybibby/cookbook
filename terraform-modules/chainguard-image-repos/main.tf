data "chainguard_group" "org" {
  name = var.organization
}

module "repo" {
  source = "./modules/image-repo"
  # Repos nested too deeply have no folder to go in; the precondition on
  # output.repo_ids reports them.
  for_each = { for p, r in local.repos : p => r if local.repo_meta[p].depth <= local.max_depth }

  # Overlays are owned by the repo's folder too, so overlay names only need
  # to be unique within a folder.
  parent_id = local.repo_meta[each.key].folder == "" ? data.chainguard_group.org.id : local.folder_ids[local.repo_meta[each.key].folder]
  name      = local.repo_meta[each.key].name

  # try rather than lookup: yamldecode returns a map, not an object, when a
  # file's values share a type, and lookup's default must match that type.
  catalog_source = try(each.value.source, local.repo_meta[each.key].name)

  # Merged in order, later winning: _overlays.yaml, then the subscribed
  # overlays/ files as listed, then the repo's own overlay. Unknown names are
  # skipped here and reported by the precondition on output.repo_ids.
  overlays = concat(
    can(local.root_overlays.overlay) ? [local.root_overlays.overlay] : [],
    [for n in local.subscriptions[each.key].overlays : local.common_overlays[n] if contains(keys(local.common_overlays), n)],
    can(each.value.overlay) ? [each.value.overlay] : [],
  )
  dev_overlays = concat(
    can(local.root_overlays.dev_overlay) ? [local.root_overlays.dev_overlay] : [],
    [for n in local.subscriptions[each.key].dev_overlays : local.common_overlays[n] if contains(keys(local.common_overlays), n)],
    can(each.value.dev_overlay) ? [each.value.dev_overlay] : [],
  )
  tag_overlays = try(each.value.tag_overlays, {})
}

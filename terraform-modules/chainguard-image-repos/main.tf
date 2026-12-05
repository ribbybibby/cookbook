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
  catalog_source   = try(each.value.source, local.repo_meta[each.key].name)
  base_overlay     = try(local.root_overlays.overlay, null)
  base_dev_overlay = try(local.root_overlays.dev_overlay, null)
  overlay          = try(each.value.overlay, null)
  dev_overlay      = try(each.value.dev_overlay, null)
  tag_overlays     = try(each.value.tag_overlays, {})
}

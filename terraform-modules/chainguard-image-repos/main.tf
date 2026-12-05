data "chainguard_group" "org" {
  name = var.organization
}

module "shared_config" {
  source   = "./modules/overlay-config"
  for_each = local.common_overlays

  overlay = each.value
}

# Each overlays/ file is one overlay, bound to every repo that subscribes to
# it. The leading "_" keeps the name apart from repo overlays, which start
# with a letter or digit.
resource "chainguard_image_overlay" "shared" {
  for_each = local.common_overlays

  parent_id = data.chainguard_group.org.id
  name      = "_${each.key}"
  packages  = module.shared_config[each.key].packages
  config    = module.shared_config[each.key].config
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
  catalog_source    = try(each.value.source, local.repo_meta[each.key].name)
  delete_on_destroy = var.delete_removed_repos

  # Shared overlays are bound, not merged, so they and the repo's own overlays
  # must not conflict; repos.tf checks that at plan time. Unknown names are
  # skipped here and reported by the precondition on output.repo_ids.
  shared_overlay_ids = {
    for n in distinct(local.bindings[each.key].all) : n => chainguard_image_overlay.shared[n].id
    if contains(keys(local.common_overlays), n)
  }
  shared_dev_overlay_ids = {
    for n in distinct(local.bindings[each.key].dev) : n => chainguard_image_overlay.shared[n].id
    if contains(keys(local.common_overlays), n)
  }
  shared_tag_overlay_ids = {
    for t, names in local.bindings[each.key].tag : t => {
      for n in distinct(names) : n => chainguard_image_overlay.shared[n].id
      if contains(keys(local.common_overlays), n)
    }
  }
  overlay      = try(each.value.overlay, null)
  dev_overlay  = try(each.value.dev_overlay, null)
  tag_overlays = try(each.value.tag_overlays, {})
}

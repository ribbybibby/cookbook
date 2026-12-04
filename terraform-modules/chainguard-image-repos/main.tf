module "repo" {
  source   = "./modules/image-repo"
  for_each = var.repos

  parent_id      = var.parent_id
  name           = each.key
  catalog_source = each.value.source
  overlays       = each.value.overlays
}

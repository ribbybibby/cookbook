module "repo" {
  source   = "./modules/image-repo"
  for_each = { for r in var.repos : r.name => r }

  parent_id      = var.parent_id
  name           = each.key
  catalog_source = each.value.source
  custom_overlay = each.value.custom_overlay
}

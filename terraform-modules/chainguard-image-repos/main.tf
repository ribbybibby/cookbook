data "chainguard_group" "org" {
  name = var.organization
}

locals {
  repos = [
    {
      name   = "nginx"
      source = "nginx"
    },
    {
      name   = "python"
      source = "python"
      custom_overlay = {
        packages = ["curl", "jq"]
      }
    },
    {
      name   = "go-fips"
      source = "go-fips"
      custom_overlay = {
        packages    = ["git"]
        environment = { TZ = "UTC" }
        annotations = { "com.example/team" = "platform" }
      }
    },
  ]
}

module "repo" {
  source   = "./modules/image-repo"
  for_each = { for r in local.repos : r.name => r }

  parent_id      = data.chainguard_group.org.id
  name           = each.value.name
  catalog_source = each.value.source
  custom_overlay = lookup(each.value, "custom_overlay", null)
}

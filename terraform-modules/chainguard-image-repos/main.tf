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
      overlay = {
        packages = ["curl", "jq"]
      }
      dev_overlay = {
        packages = ["strace", "gdb"]
      }
    },
    {
      name   = "go-fips"
      source = "go-fips"
      overlay = {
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
  overlay        = lookup(each.value, "overlay", null)
  dev_overlay    = lookup(each.value, "dev_overlay", null)
}

terraform {
  required_providers {
    chainguard = {
      source = "chainguard-dev/chainguard"
    }
  }
}

variable "organization" {
  description = "Verified Chainguard organization name, e.g. example.com."
  type        = string
}

data "chainguard_group" "org" {
  name = var.organization
}

module "nginx" {
  source = "../../modules/image-repo"

  parent_id      = data.chainguard_group.org.id
  name           = "nginx"
  catalog_source = "nginx"
}

module "python" {
  source = "../../modules/image-repo"

  parent_id      = data.chainguard_group.org.id
  name           = "python"
  catalog_source = "python"

  custom_overlay = {
    packages = ["curl", "jq"]
  }
}

module "go_fips" {
  source = "../../modules/image-repo"

  parent_id      = data.chainguard_group.org.id
  name           = "go-fips"
  catalog_source = "go-fips"

  custom_overlay = {
    packages    = ["git"]
    environment = { TZ = "UTC" }
    annotations = { "com.example/team" = "platform" }
  }
}

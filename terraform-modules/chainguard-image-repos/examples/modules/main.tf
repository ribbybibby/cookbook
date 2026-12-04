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

  overlays = {
    # No tags or variant: applies to every tag.
    tools = {
      packages = ["curl", "jq"]
    }

    # Only the "-dev" tags.
    debug = {
      variant  = "DEV"
      packages = ["strace", "gdb"]
    }

    # Only these two tags, and a config overlay rather than just packages.
    corp = {
      tags        = ["3.13", "3.13-dev"]
      environment = { TZ = "UTC" }
      annotations = { "com.example/team" = "platform" }
    }
  }
}

module "go_fips" {
  source = "../../modules/image-repo"

  parent_id      = data.chainguard_group.org.id
  name           = "go-fips"
  catalog_source = "go-fips"

  overlays = {
    git = {
      packages = ["git"]
    }
  }
}

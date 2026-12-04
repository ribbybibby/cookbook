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

module "image_repos" {
  source = "../../"

  parent_id = data.chainguard_group.org.id
  repos     = yamldecode(file("${path.module}/repos.yaml"))
}

output "repo_ids" {
  value = module.image_repos.repo_ids
}

output "overlay_ids" {
  value = module.image_repos.overlay_ids
}

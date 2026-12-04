terraform {
  required_version = ">= 1.5.0"

  required_providers {
    chainguard = {
      source  = "chainguard-dev/chainguard"
      version = ">= 0.4.6"
    }
  }
}

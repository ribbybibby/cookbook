variable "parent_id" {
  description = "UIDP of the Chainguard organization that owns the repo and its overlays."
  type        = string
}

variable "name" {
  description = "Name of the repo in your registry."
  type        = string
}

variable "catalog_source" {
  description = "Catalog image the repo syncs from, e.g. python or go-fips."
  type        = string
}

variable "base_overlay" {
  description = "Overlay shared by many repos, merged into overlay: packages are combined, and overlay wins where both set the same environment variable, annotation, certificate or run_as."

  type = object({
    packages     = optional(list(string), [])
    environment  = optional(map(string), {})
    annotations  = optional(map(string), {})
    run_as       = optional(string)
    certificates = optional(map(string), {}) # name => PEM content
  })
  default = null

  validation {
    condition = var.base_overlay == null ? true : (
      length(var.base_overlay.packages) + length(var.base_overlay.environment) + length(var.base_overlay.annotations) + length(var.base_overlay.certificates) > 0 || var.base_overlay.run_as != null
    )
    error_message = "base_overlay must set at least one of packages, environment, annotations, run_as or certificates."
  }
}

variable "base_dev_overlay" {
  description = "Dev overlay shared by many repos, merged into dev_overlay the same way base_overlay is merged into overlay."

  type = object({
    packages     = optional(list(string), [])
    environment  = optional(map(string), {})
    annotations  = optional(map(string), {})
    run_as       = optional(string)
    certificates = optional(map(string), {}) # name => PEM content
  })
  default = null

  validation {
    condition = var.base_dev_overlay == null ? true : (
      length(var.base_dev_overlay.packages) + length(var.base_dev_overlay.environment) + length(var.base_dev_overlay.annotations) + length(var.base_dev_overlay.certificates) > 0 || var.base_dev_overlay.run_as != null
    )
    error_message = "base_dev_overlay must set at least one of packages, environment, annotations, run_as or certificates."
  }
}

variable "overlay" {
  description = "Custom Assembly overlay applied to every tag of the repo. Omit for none."

  type = object({
    packages     = optional(list(string), [])
    environment  = optional(map(string), {})
    annotations  = optional(map(string), {})
    run_as       = optional(string)
    certificates = optional(map(string), {}) # name => PEM content
  })
  default = null

  validation {
    condition = var.overlay == null ? true : (
      length(var.overlay.packages) + length(var.overlay.environment) + length(var.overlay.annotations) + length(var.overlay.certificates) > 0 || var.overlay.run_as != null
    )
    error_message = "overlay must set at least one of packages, environment, annotations, run_as or certificates."
  }
}

variable "dev_overlay" {
  description = "Custom Assembly overlay applied only to the repo's \"-dev\" tags, on top of overlay. Omit for none."

  type = object({
    packages     = optional(list(string), [])
    environment  = optional(map(string), {})
    annotations  = optional(map(string), {})
    run_as       = optional(string)
    certificates = optional(map(string), {}) # name => PEM content
  })
  default = null

  validation {
    condition = var.dev_overlay == null ? true : (
      length(var.dev_overlay.packages) + length(var.dev_overlay.environment) + length(var.dev_overlay.annotations) + length(var.dev_overlay.certificates) > 0 || var.dev_overlay.run_as != null
    )
    error_message = "dev_overlay must set at least one of packages, environment, annotations, run_as or certificates."
  }
}

variable "tag_overlays" {
  description = "Custom Assembly overlays keyed by exact tag, each applied to that tag only, on top of overlay and dev_overlay."

  type = map(object({
    packages     = optional(list(string), [])
    environment  = optional(map(string), {})
    annotations  = optional(map(string), {})
    run_as       = optional(string)
    certificates = optional(map(string), {}) # name => PEM content
  }))
  default = {}

  validation {
    condition = alltrue([
      for o in values(var.tag_overlays) :
      length(o.packages) + length(o.environment) + length(o.annotations) + length(o.certificates) > 0 || o.run_as != null
    ])
    error_message = "Each tag overlay must set at least one of packages, environment, annotations, run_as or certificates."
  }

  validation {
    condition     = alltrue([for t in keys(var.tag_overlays) : can(regex("^[A-Za-z0-9_][A-Za-z0-9._-]{0,127}$", t))])
    error_message = "tag_overlays keys must be valid OCI tags."
  }

  # Overlay names are lowercase, so tags differing only by case would clash.
  validation {
    condition     = length(distinct([for t in keys(var.tag_overlays) : lower(t)])) == length(var.tag_overlays)
    error_message = "tag_overlays keys must not differ only by case."
  }
}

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

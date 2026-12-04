variable "parent_id" {
  description = "UIDP of the Chainguard organization that owns the repo and its overlay."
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

variable "custom_overlay" {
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
    condition = var.custom_overlay == null ? true : (
      length(var.custom_overlay.packages) + length(var.custom_overlay.environment) + length(var.custom_overlay.annotations) + length(var.custom_overlay.certificates) > 0 || var.custom_overlay.run_as != null
    )
    error_message = "custom_overlay must set at least one of packages, environment, annotations, run_as or certificates."
  }
}

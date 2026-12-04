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

variable "overlays" {
  description = <<-EOT
    Overlays bound to this repo, keyed by overlay name. An overlay applies to
    every tag unless it sets either tags (exact tag names) or variant (e.g. DEV
    for "-dev" tags).
  EOT

  type = map(object({
    packages     = optional(list(string), [])
    environment  = optional(map(string), {})
    annotations  = optional(map(string), {})
    run_as       = optional(string)
    certificates = optional(map(string), {}) # name => PEM content
    tags         = optional(list(string))
    variant      = optional(string)
  }))
  default = {}

  validation {
    condition = alltrue([
      for o in values(var.overlays) :
      length(o.packages) + length(o.environment) + length(o.annotations) + length(o.certificates) > 0 || o.run_as != null
    ])
    error_message = "Each overlay must set at least one of packages, environment, annotations, run_as or certificates."
  }

  validation {
    condition     = alltrue([for o in values(var.overlays) : !(o.tags != null && o.variant != null)])
    error_message = "An overlay may set tags or variant, not both."
  }
}

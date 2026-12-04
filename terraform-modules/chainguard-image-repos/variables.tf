variable "parent_id" {
  description = "UIDP of the Chainguard organization that owns the repos and overlays. Look it up with the chainguard_group data source."
  type        = string
}

variable "repos" {
  description = <<-EOT
    Image repos to add to the organization, keyed by repo name. Each repo syncs
    from a catalog source and may carry overlays, keyed by overlay name, that are
    bound to that repo only. An overlay applies to every tag unless it sets
    either tags (exact tag names) or variant (e.g. DEV for "-dev" tags).
  EOT

  type = map(object({
    source = string
    overlays = optional(map(object({
      packages     = optional(list(string), [])
      environment  = optional(map(string), {})
      annotations  = optional(map(string), {})
      run_as       = optional(string)
      certificates = optional(map(string), {}) # name => PEM content
      tags         = optional(list(string))
      variant      = optional(string)
    })), {})
  }))

  validation {
    condition = alltrue(flatten([
      for r in values(var.repos) : [
        for o in values(r.overlays) :
        length(o.packages) + length(o.environment) + length(o.annotations) + length(o.certificates) > 0 || o.run_as != null
      ]
    ]))
    error_message = "Each overlay must set at least one of packages, environment, annotations, run_as or certificates."
  }

  validation {
    condition = alltrue(flatten([
      for r in values(var.repos) : [
        for o in values(r.overlays) : !(o.tags != null && o.variant != null)
      ]
    ]))
    error_message = "An overlay may set tags or variant, not both."
  }
}

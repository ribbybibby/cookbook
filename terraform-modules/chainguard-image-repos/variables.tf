variable "parent_id" {
  description = "UIDP of the Chainguard organization that owns the repos and overlays. Look it up with the chainguard_group data source."
  type        = string
}

variable "repos" {
  description = "Image repos keyed by repo name, each with a catalog source and optional overlays. Overlay fields and validation are those of modules/image-repo."

  # Typed rather than any so that repos with differently shaped overlays
  # still unify into one map.
  type = map(object({
    source = string
    overlays = optional(map(object({
      packages     = optional(list(string), [])
      environment  = optional(map(string), {})
      annotations  = optional(map(string), {})
      run_as       = optional(string)
      certificates = optional(map(string), {})
      tags         = optional(list(string))
      variant      = optional(string)
    })), {})
  }))
}

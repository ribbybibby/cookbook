variable "parent_id" {
  description = "UIDP of the Chainguard organization that owns the repos and overlays. Look it up with the chainguard_group data source."
  type        = string
}

variable "repos" {
  description = "Image repos, each with a name, a catalog source and an optional custom_overlay applied to every tag. Overlay fields and validation are those of modules/image-repo."

  type = list(object({
    name   = string
    source = string
    custom_overlay = optional(object({
      packages     = optional(list(string), [])
      environment  = optional(map(string), {})
      annotations  = optional(map(string), {})
      run_as       = optional(string)
      certificates = optional(map(string), {})
    }))
  }))

  validation {
    condition     = length(distinct(var.repos[*].name)) == length(var.repos)
    error_message = "Repo names must be unique."
  }
}

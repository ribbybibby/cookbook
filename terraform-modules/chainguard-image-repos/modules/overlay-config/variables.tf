variable "overlay" {
  description = "An overlay in this module's flattened shape, converted to the chainguard_image_overlay packages or config argument."

  # Keep in step with modules/image-repo/variables.tf and repos/schema.json.
  type = object({
    packages              = optional(list(string), [])
    runtime_repositories  = optional(list(string), [])
    runtime_keyring       = optional(map(string), {}) # key filename => PEM public key
    environment           = optional(map(string), {})
    annotations           = optional(map(string), {})
    run_as                = optional(string)
    users                 = optional(map(object({ uid = optional(number), gid = optional(number), group_name = optional(string), shell = optional(string), home_dir = optional(string) })), {})
    groups                = optional(map(object({ gid = optional(number), members = optional(list(string), []) })), {})
    certificates          = optional(map(string), {}) # name => PEM certificate
    certificate_providers = optional(list(string), [])
  })

  # The API rejects an overlay whose only customization is run_as.
  validation {
    condition = anytrue([
      length(var.overlay.packages) > 0, length(var.overlay.runtime_repositories) > 0,
      length(var.overlay.runtime_keyring) > 0, length(var.overlay.environment) > 0,
      length(var.overlay.annotations) > 0, length(var.overlay.users) > 0, length(var.overlay.groups) > 0,
      length(var.overlay.certificates) > 0, length(var.overlay.certificate_providers) > 0,
    ])
    error_message = "An overlay must set at least one field other than run_as."
  }

  validation {
    condition     = alltrue([for k in keys(var.overlay.environment) : !startswith(k, "CHAINGUARD_")])
    error_message = "Environment variable names may not start with CHAINGUARD_."
  }

  validation {
    condition     = alltrue([for k in keys(var.overlay.annotations) : !startswith(k, "dev.chainguard.") && !startswith(k, "org.opencontainers.")])
    error_message = "Annotation keys may not start with dev.chainguard. or org.opencontainers."
  }
}

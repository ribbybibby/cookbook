variable "parent_id" {
  description = "UIDP of the Chainguard organization or folder that owns the repo."
  type        = string
}

variable "name" {
  description = "Name of the repo in your registry."
  type        = string
}

variable "overlay_parent_id" {
  description = "UIDP of the organization that owns the repo's overlays. The API only accepts overlays on an organization, so set this when parent_id is a folder. Defaults to parent_id."
  type        = string
  default     = null
}

variable "overlay_name" {
  description = "Name of the repo's overlay, which the dev and tag overlays' names build on. Must be unique in the organization and contain no spaces. Defaults to name."
  type        = string
  default     = null

  validation {
    condition     = var.overlay_name == null ? true : !strcontains(var.overlay_name, " ")
    error_message = "overlay_name must not contain spaces."
  }
}

variable "catalog_source" {
  description = "Catalog image the repo syncs from, e.g. python or go-fips."
  type        = string
}

# The overlay type is repeated in each variable below; Terraform has no type
# aliases. Keep the three in step with each other and with repos/schema.json.

variable "overlays" {
  description = "Overlays merged in order into one overlay applied to every tag. Lists are combined; for maps, later overlays win key by key, and a later run_as wins."

  type = list(object({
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
  }))
  default = []

  validation {
    condition = alltrue([
      for o in var.overlays : anytrue([
        length(o.packages) > 0, length(o.runtime_repositories) > 0, length(o.runtime_keyring) > 0,
        length(o.environment) > 0, length(o.annotations) > 0, o.run_as != null, length(o.users) > 0,
        length(o.groups) > 0, length(o.certificates) > 0, length(o.certificate_providers) > 0,
      ])
    ])
    error_message = "Each overlay must set at least one field."
  }
}

variable "dev_overlays" {
  description = "Overlays merged the same way into one overlay applied only to the repo's \"-dev\" tags, on top of overlays."

  type = list(object({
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
  }))
  default = []

  validation {
    condition = alltrue([
      for o in var.dev_overlays : anytrue([
        length(o.packages) > 0, length(o.runtime_repositories) > 0, length(o.runtime_keyring) > 0,
        length(o.environment) > 0, length(o.annotations) > 0, o.run_as != null, length(o.users) > 0,
        length(o.groups) > 0, length(o.certificates) > 0, length(o.certificate_providers) > 0,
      ])
    ])
    error_message = "Each dev overlay must set at least one field."
  }
}

variable "tag_overlays" {
  description = "Overlays keyed by exact tag, each applied to that tag only, on top of overlays and dev_overlays."

  type = map(object({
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
  }))
  default = {}

  validation {
    condition = alltrue([
      for o in values(var.tag_overlays) : anytrue([
        length(o.packages) > 0, length(o.runtime_repositories) > 0, length(o.runtime_keyring) > 0,
        length(o.environment) > 0, length(o.annotations) > 0, o.run_as != null, length(o.users) > 0,
        length(o.groups) > 0, length(o.certificates) > 0, length(o.certificate_providers) > 0,
      ])
    ])
    error_message = "Each tag overlay must set at least one field."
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

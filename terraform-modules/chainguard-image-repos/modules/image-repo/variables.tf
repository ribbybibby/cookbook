variable "parent_id" {
  description = "UIDP of the Chainguard organization or folder that owns the repo."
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

variable "shared_overlay_ids" {
  description = "UIDPs of shared overlays to bind to every tag, keyed by a stable name. They must not conflict with each other or with overlay."
  type        = map(string)
  default     = {}
}

variable "shared_dev_overlay_ids" {
  description = "UIDPs of shared overlays to bind to the \"-dev\" tags, keyed by a stable name. They must not conflict with each other or with dev_overlay."
  type        = map(string)
  default     = {}
}

# The overlay type is repeated below and in modules/overlay-config, which
# validates it; Terraform has no type aliases. Keep them in step with each
# other and with repos/schema.json.

variable "overlay" {
  description = "The repo's own overlay, applied to every tag. Omit for none."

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
  default = null
}

variable "dev_overlay" {
  description = "The repo's own overlay for its \"-dev\" tags, applied on top of overlay. Omit for none."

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
  default = null
}

variable "tag_overlays" {
  description = "Overlays keyed by exact tag, each applied to that tag only, on top of the others."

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
    condition     = alltrue([for t in keys(var.tag_overlays) : can(regex("^[A-Za-z0-9_][A-Za-z0-9._-]{0,127}$", t))])
    error_message = "tag_overlays keys must be valid OCI tags."
  }

  # Overlay names are lowercase, so tags differing only by case would clash.
  validation {
    condition     = length(distinct([for t in keys(var.tag_overlays) : lower(t)])) == length(var.tag_overlays)
    error_message = "tag_overlays keys must not differ only by case."
  }
}

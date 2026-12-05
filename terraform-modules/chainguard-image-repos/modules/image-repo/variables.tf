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

variable "delete_on_destroy" {
  description = "Delete the repo with chainctl when it's removed from the configuration; the provider's own delete is a no-op. Needs chainctl, authenticated with permission to delete repos, wherever Terraform applies."
  type        = bool
  default     = false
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

variable "shared_tag_overlay_ids" {
  description = "UIDPs of shared overlays to bind to exact tags: tag => stable name => UIDP. Those on one tag must not conflict with each other or with that tag's entry in tag_overlays."
  type        = map(map(string))
  default     = {}

  validation {
    condition     = alltrue([for t in keys(var.shared_tag_overlay_ids) : can(regex("^[A-Za-z0-9_][A-Za-z0-9._-]{0,127}$", t))])
    error_message = "shared_tag_overlay_ids keys must be valid OCI tags."
  }
}

# Overlays are passed through untyped and checked by modules/overlay-config,
# the only place the overlay type is declared. Typing them here as well would
# repeat it three times, since Terraform has no type aliases.

variable "overlay" {
  description = "The repo's own overlay, applied to every tag, in the API's CustomOverlay shape. Omit for none."
  type        = any
  default     = null
}

variable "dev_overlay" {
  description = "The repo's own overlay for its \"-dev\" tags, applied on top of overlay. Omit for none."
  type        = any
  default     = null
}

variable "tag_overlays" {
  description = "Overlays keyed by exact tag, each applied to that tag only, on top of the others."
  type        = any
  default     = {}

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

output "repo_ids" {
  description = "Repo UIDPs, keyed by path under repos/, e.g. custom/team/python."
  value       = { for k, r in module.repo : k => r.id }

  precondition {
    condition     = length(local.unknown_keys) == 0
    error_message = "Unknown keys: ${join(", ", local.unknown_keys)}. See repos/schema.json."
  }

  precondition {
    condition     = length(local.unquoted_tags) == 0
    error_message = "Quote number-like tags in tag_overlays and tag_bindings, e.g. \"3.10\": rather than 3.10:, or YAML reads them as numbers. Found, as YAML read them: ${join(", ", local.unquoted_tags)}."
  }

  precondition {
    condition     = length(local.bad_bindings) == 0
    error_message = "bindings:, dev_bindings: and tag_bindings: must list names of files in overlays/: ${join(", ", local.bad_bindings)}."
  }

  precondition {
    condition     = length(local.too_deep) == 0
    error_message = "Repos may be nested at most ${local.max_depth} folders deep: ${join(", ", local.too_deep)}."
  }

  precondition {
    condition     = length(local.invalid_names) == 0
    error_message = "Repo, folder and overlay file names must be lowercase letters and digits separated by single '.', '_' or '-': ${join(", ", local.invalid_names)}."
  }

  precondition {
    condition     = length(local.reserved) == 0
    error_message = "These folders already exist outside this configuration (var.reserved_folders): ${join(", ", local.reserved)}."
  }

  precondition {
    condition     = length(local.duplicate_bindings) == 0
    error_message = "An overlay can be bound to a repo only once: ${join("; ", local.duplicate_bindings)}."
  }

  precondition {
    condition     = length(local.conflicts) == 0
    error_message = "Overlays bound to the same tags must not set the same key to different values; the API rejects the binding: ${join("; ", local.conflicts)}."
  }
}

output "folder_ids" {
  description = "Folder UIDPs, keyed by path under repos/."
  value       = local.folder_ids
}

output "shared_overlay_ids" {
  description = "UIDPs of the overlays in overlays/, keyed by name."
  value       = { for n, o in chainguard_image_overlay.shared : n => o.id }
}

output "effective_overlays" {
  description = "Per repo path and selector (all, dev, or tag <tag>), what the images get from all overlays bound with that selector combined, and which files they come from. dev and tag selectors layer on top of all."
  value       = local.effective
}

output "overlay_ids" {
  description = "Overlay UIDPs, keyed by repo path, for repos with an overlay."
  value       = { for k, r in module.repo : k => r.overlay_id if r.overlay_id != null }
}

output "dev_overlay_ids" {
  description = "Dev overlay UIDPs, keyed by repo path, for repos with a dev_overlay."
  value       = { for k, r in module.repo : k => r.dev_overlay_id if r.dev_overlay_id != null }
}

output "tag_overlay_ids" {
  description = "Per-tag overlay UIDPs, keyed by repo path and then tag, for repos with tag_overlays."
  value       = { for k, r in module.repo : k => r.tag_overlay_ids if length(r.tag_overlay_ids) > 0 }
}

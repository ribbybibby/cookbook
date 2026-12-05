output "repo_ids" {
  description = "Repo UIDPs, keyed by repo name."
  value       = { for k, r in module.repo : k => r.id }

  precondition {
    condition     = length(local.unknown_keys) == 0
    error_message = "Unknown keys in repos/: ${join(", ", local.unknown_keys)}. See repos/schema.json."
  }

  precondition {
    condition     = length(local.unquoted_tags) == 0
    error_message = "Quote number-like tags in tag_overlays, e.g. \"3.10\": rather than 3.10:, or YAML reads them as numbers. Found, as YAML read them: ${join(", ", local.unquoted_tags)}."
  }
}

output "overlay_ids" {
  description = "Overlay UIDPs, keyed by repo name, for repos with an overlay."
  value       = { for k, r in module.repo : k => r.overlay_id if r.overlay_id != null }
}

output "dev_overlay_ids" {
  description = "Dev overlay UIDPs, keyed by repo name, for repos with a dev_overlay."
  value       = { for k, r in module.repo : k => r.dev_overlay_id if r.dev_overlay_id != null }
}

output "tag_overlay_ids" {
  description = "Per-tag overlay UIDPs, keyed by repo name and then tag, for repos with tag_overlays."
  value       = { for k, r in module.repo : k => r.tag_overlay_ids if length(r.tag_overlay_ids) > 0 }
}

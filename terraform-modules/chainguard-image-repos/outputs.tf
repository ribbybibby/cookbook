output "repo_ids" {
  description = "Repo UIDPs, keyed by repo name."
  value       = { for k, r in module.repo : k => r.id }

  precondition {
    condition     = length(local.unknown_keys) == 0
    error_message = "Unknown keys in repos/: ${join(", ", local.unknown_keys)}. See repos/schema.json."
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

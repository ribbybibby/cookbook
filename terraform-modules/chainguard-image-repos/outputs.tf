output "repo_ids" {
  description = "Repo UIDPs, keyed by repo name."
  value       = { for k, r in module.repo : k => r.id }
}

output "overlay_ids" {
  description = "Overlay UIDPs, keyed by repo name, for repos with a custom_overlay."
  value       = { for k, r in module.repo : k => r.overlay_id if r.overlay_id != null }
}

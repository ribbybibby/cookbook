output "repo_ids" {
  description = "Repo UIDPs, keyed by repo name."
  value       = { for k, r in module.repo : k => r.id }
}

output "overlay_ids" {
  description = "Overlay UIDPs, keyed by \"<repo>/<overlay>\"."
  value = merge([
    for repo, r in module.repo : { for name, id in r.overlay_ids : "${repo}/${name}" => id }
  ]...)
}

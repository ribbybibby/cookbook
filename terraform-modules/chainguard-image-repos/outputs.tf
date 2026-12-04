output "repo_ids" {
  description = "Repo UIDPs, keyed by repo name."
  value       = { for k, r in chainguard_image_repo.this : k => r.id }
}

output "overlay_ids" {
  description = "Overlay UIDPs, keyed by \"<repo>/<overlay>\"."
  value       = { for k, o in chainguard_image_overlay.this : k => o.id }
}

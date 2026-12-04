output "id" {
  description = "UIDP of the repo."
  value       = chainguard_image_repo.this.id
}

output "overlay_ids" {
  description = "Overlay UIDPs, keyed by overlay name."
  value       = { for k, o in chainguard_image_overlay.this : k => o.id }
}

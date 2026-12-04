output "id" {
  description = "UIDP of the repo."
  value       = chainguard_image_repo.this.id
}

output "overlay_id" {
  description = "UIDP of the repo's overlay, or null if custom_overlay is unset."
  value       = one(chainguard_image_overlay.this[*].id)
}

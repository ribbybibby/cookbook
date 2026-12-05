# The provider accepts exactly one of packages or config.

output "packages" {
  description = "Value for chainguard_image_overlay.packages, or null when config is used."
  value       = local.packages_only ? local.o.contents.packages : null
}

output "config" {
  description = "Value for chainguard_image_overlay.config, or null when packages is used."
  value       = local.packages_only ? null : jsonencode(local.api_config)
}

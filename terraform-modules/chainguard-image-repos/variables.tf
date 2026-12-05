variable "organization" {
  description = "Verified Chainguard organization name, e.g. example.com."
  type        = string
}

variable "reserved_folders" {
  description = "Top-level folders that already exist in the organization outside this configuration, such as the charts folder Chainguard uses for Helm charts. Directories in repos/ may not use these names."
  type        = list(string)
  default     = ["charts", "iamguarded-charts"]
}

variable "delete_removed_repos" {
  description = "Delete a repo, and its images, when its file is removed from repos/, renamed or moved. Off by default because the provider deliberately never deletes repos. Needs chainctl, authenticated with permission to delete repos, wherever Terraform applies. Changing this setting never deletes anything by itself."
  type        = bool
  default     = false
}

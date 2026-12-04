# Chainguard image repos with Custom Assembly overlays — Terraform example

Adds container image repos to a Chainguard organization. Each repo syncs from
a catalog source and can set a Custom Assembly overlay that applies to every
tag of that repo.

`main.tf` holds the list of repos and a module block that creates each one
with `modules/image-repo`:

```hcl
locals {
  repos = [
    {
      name   = "nginx"
      source = "nginx"
    },
    {
      name   = "python"
      source = "python"
      custom_overlay = {
        packages = ["curl", "jq"]
      }
    },
  ]
}

module "repo" {
  source   = "./modules/image-repo"
  for_each = { for r in local.repos : r.name => r }

  parent_id      = data.chainguard_group.org.id
  name           = each.value.name
  catalog_source = each.value.source
  custom_overlay = lookup(each.value, "custom_overlay", null)
}
```

Edit `local.repos` to add, remove or change repos.

The provider's `chainguard_image_repo` has no overlay argument, so when
`custom_overlay` is set the submodule creates a `chainguard_image_overlay`
named after the repo and a `chainguard_image_overlay_binding` that applies it
to all of the repo's tags.

## Overlay fields

`custom_overlay` sets at least one of:

| Field | Description |
|---|---|
| `packages` | Packages to add to the image |
| `environment` | Environment variables |
| `annotations` | Image annotations |
| `run_as` | User the image runs as |
| `certificates` | Map of certificate name to PEM content |

An overlay that only sets `packages` uses the provider's `packages` argument;
anything else is sent as a JSON `config`.

## Usage

```bash
chainctl auth login
terraform init
terraform apply -var organization=example.com
```

## Testing

`tests/` runs the submodule against a mocked provider, so it needs no
credentials:

```bash
terraform init
terraform test
```

## Known gaps

- Deleting a `chainguard_image_repo` is a no-op in the provider. Removing a
  repo destroys its overlay and binding but leaves the repo; delete it with
  `chainctl images repos delete <repo> --parent <organization>`.
- `active_tags`, `bundles`, `tier`, `readme` and `description` are ignored
  after creation because the catalog sync manages them.

## `modules/image-repo`

| Variable | Description |
|---|---|
| `parent_id` | UIDP of the organization that owns the repo and overlay |
| `name` | Repo name in your registry |
| `catalog_source` | Catalog image to sync from; `source` is reserved in module blocks |
| `custom_overlay` | Overlay applied to every tag, as above; omit for none |

| Output | Description |
|---|---|
| `id` | Repo UIDP |
| `overlay_id` | Overlay UIDP, or null without `custom_overlay` |

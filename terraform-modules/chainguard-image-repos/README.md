# Chainguard image repos with Custom Assembly overlays — Terraform example

Adds container image repos to a Chainguard organization. Each repo syncs from
a catalog source and can set two Custom Assembly overlays: `overlay` for every
tag and `dev_overlay` for the `-dev` tags only.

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
      overlay = {
        packages = ["curl", "jq"]
      }
      dev_overlay = {
        packages = ["strace", "gdb"]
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
  overlay        = lookup(each.value, "overlay", null)
  dev_overlay    = lookup(each.value, "dev_overlay", null)
}
```

Edit `local.repos` to add, remove or change repos.

The provider's `chainguard_image_repo` has no overlay argument, so for each
overlay that is set the submodule creates a `chainguard_image_overlay` and a
`chainguard_image_overlay_binding`. `overlay` is named after the repo and
bound to all tags; `dev_overlay` is named `<repo>-dev` and bound to the `DEV`
variant. On `-dev` tags the dev overlay layers on top of `overlay`.

## Overlay fields

Each overlay sets at least one of:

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
  repo destroys its overlays and bindings but leaves the repo; delete it with
  `chainctl images repos delete <repo> --parent <organization>`.
- `active_tags`, `bundles`, `tier`, `readme` and `description` are ignored
  after creation because the catalog sync manages them.

## `modules/image-repo`

| Variable | Description |
|---|---|
| `parent_id` | UIDP of the organization that owns the repo and overlays |
| `name` | Repo name in your registry |
| `catalog_source` | Catalog image to sync from; `source` is reserved in module blocks |
| `overlay` | Overlay applied to every tag; omit for none |
| `dev_overlay` | Overlay applied to `-dev` tags only; omit for none |

| Output | Description |
|---|---|
| `id` | Repo UIDP |
| `overlay_id` | UIDP of `overlay`, or null if unset |
| `dev_overlay_id` | UIDP of `dev_overlay`, or null if unset |

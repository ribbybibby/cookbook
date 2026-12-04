# Chainguard image repos with Custom Assembly overlays — Terraform module

Adds container image repos to a Chainguard organization. Each repo syncs from
a catalog source and can set a Custom Assembly overlay that applies to every
tag of that repo.

`modules/image-repo` manages one repo and its overlay. Call it once per repo:

```hcl
module "python" {
  source = "./modules/image-repo"

  parent_id      = data.chainguard_group.org.id
  name           = "python"
  catalog_source = "python"

  custom_overlay = {
    packages    = ["curl", "jq"]
    environment = { TZ = "UTC" }
  }
}
```

The top-level module takes a list of repos and calls the submodule for each:

```hcl
module "image_repos" {
  source = "./"

  parent_id = data.chainguard_group.org.id

  repos = [
    { name = "nginx", source = "nginx" },
    {
      name           = "python"
      source         = "python"
      custom_overlay = { packages = ["curl", "jq"] }
    },
  ]
}
```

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

## Examples

- `examples/modules` calls the submodule once per repo.
- `examples/list` passes a list of repos to the top-level module.

```bash
chainctl auth login
cd examples/modules
terraform init
terraform apply -var organization=example.com
```

## Testing

`tests/` runs against a mocked provider, so it needs no credentials:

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

## Inputs

`modules/image-repo`:

| Variable | Description |
|---|---|
| `parent_id` | UIDP of the organization that owns the repo and overlay |
| `name` | Repo name in your registry |
| `catalog_source` | Catalog image to sync from; `source` is reserved in module blocks |
| `custom_overlay` | Overlay applied to every tag, as above; omit for none |

Top-level module:

| Variable | Description |
|---|---|
| `parent_id` | UIDP of the organization |
| `repos` | List of `{ name, source, custom_overlay }`; names must be unique |

## Outputs

| Module | Output | Description |
|---|---|---|
| `modules/image-repo` | `id` | Repo UIDP |
| `modules/image-repo` | `overlay_id` | Overlay UIDP, or null without `custom_overlay` |
| top-level | `repo_ids` | Repo UIDPs keyed by repo name |
| top-level | `overlay_ids` | Overlay UIDPs keyed by repo name, for repos with an overlay |

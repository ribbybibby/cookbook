# Chainguard image repos with Custom Assembly overlays — Terraform module

Adds container image repos to a Chainguard organization. Each repo syncs from
a catalog source and can declare Custom Assembly overlays that are bound to
that repo only.

`modules/image-repo` manages one repo and its overlays. Call it once per repo:

```hcl
module "python" {
  source = "./modules/image-repo"

  parent_id      = data.chainguard_group.org.id
  name           = "python"
  catalog_source = "python"

  overlays = {
    # Every tag.
    tools = { packages = ["curl", "jq"] }
    # Only "-dev" tags.
    debug = { variant = "DEV", packages = ["strace", "gdb"] }
    # Only these tags.
    corp = { tags = ["3.13"], environment = { TZ = "UTC" } }
  }
}
```

The top-level module takes a map of repos and calls the submodule for each,
so the same configuration can live in a data file:

```yaml
python:
  source: python
  overlays:
    tools:
      packages: [curl, jq]
```

For each repo the submodule creates a `chainguard_image_repo` with
`sync_config.source`. For each overlay, it creates a
`chainguard_image_overlay` named `<repo>-<overlay>` and a
`chainguard_image_overlay_binding` that attaches it to the repo. Overlays are
not shared between repos, because the API allows an overlay to be bound to a
given repo only once.

## Overlay fields

Each overlay sets at least one of the content fields and, optionally, one
selector field.

| Field | Description |
|---|---|
| `packages` | Packages to add to the image |
| `environment` | Environment variables |
| `annotations` | Image annotations |
| `run_as` | User the image runs as |
| `certificates` | Map of certificate name to PEM content |
| `tags` | Apply only to these exact tags (`EXACT`) |
| `variant` | Apply only to tags of this variant, e.g. `DEV` (`VARIANT`) |

With neither `tags` nor `variant` the overlay applies to every tag (`ALL`).
When several bindings match a tag they layer in the order ALL, VARIANT, EXACT.
An overlay that only sets `packages` uses the provider's `packages` argument;
anything else is sent as a JSON `config`.

## Examples

- `examples/modules` calls the submodule once per repo.
- `examples/yaml` loads a map from `repos.yaml` into the top-level module.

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
  repo destroys its overlays and bindings but leaves the repo; delete it with
  `chainctl images repos delete <repo> --parent <organization>`.
- `active_tags`, `bundles`, `tier`, `readme` and `description` are ignored
  after creation because the catalog sync manages them.

## Inputs

`modules/image-repo`:

| Variable | Description |
|---|---|
| `parent_id` | UIDP of the organization that owns the repo and overlays |
| `name` | Repo name in your registry |
| `catalog_source` | Catalog image to sync from; `source` is reserved in module blocks |
| `overlays` | Map of overlay name to overlay, as above |

Top-level module:

| Variable | Description |
|---|---|
| `parent_id` | UIDP of the organization |
| `repos` | Map of repo name to `{ source, overlays }` |

## Outputs

| Module | Output | Description |
|---|---|---|
| `modules/image-repo` | `id` | Repo UIDP |
| `modules/image-repo` | `overlay_ids` | Overlay UIDPs keyed by overlay name |
| top-level | `repo_ids` | Repo UIDPs keyed by repo name |
| top-level | `overlay_ids` | Overlay UIDPs keyed by `<repo>/<overlay>` |

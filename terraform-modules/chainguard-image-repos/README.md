# Chainguard image repos with Custom Assembly overlays — Terraform module

Adds container image repos to a Chainguard organization from a single
configuration map. Each repo syncs from a catalog source and can declare
Custom Assembly overlays that are bound to that repo only.

```yaml
python:                 # repo name in your registry
  source: python        # catalog image it syncs from
  overlays:
    tools:              # every tag
      packages: [curl, jq]
    debug:              # only "-dev" tags
      variant: DEV
      packages: [strace, gdb]
    corp:               # only these tags
      tags: ["3.13", "3.13-dev"]
      environment:
        TZ: UTC
```

For each repo the module creates a `chainguard_image_repo` with
`sync_config.source`. For each overlay under it, it creates a
`chainguard_image_overlay` named `<repo>-<overlay>` and a
`chainguard_image_overlay_binding` that attaches it to that repo. Overlays are
not shared between repos, because the API allows an overlay to be bound to a
given repo only once and a per-repo overlay keeps each repo's customizations
independent.

## Schema

`repos` is a map keyed by repo name.

| Field | Required | Description |
|---|---|---|
| `source` | yes | Catalog image to sync from, e.g. `python` or `go-fips` |
| `overlays` | no | Map of overlay name to overlay, below |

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

## Usage

`example/` reads the map from `repos.yaml`:

```hcl
data "chainguard_group" "org" {
  name = var.organization
}

module "image_repos" {
  source = "../"

  parent_id = data.chainguard_group.org.id
  repos     = yamldecode(file("${path.module}/repos.yaml"))
}
```

```bash
chainctl auth login
cd example
terraform init
terraform apply -var organization=example.com
```

The same map can be passed as HCL in a `.tfvars` file or a `locals` block.

## Testing

`tests/` plans the example against a mocked provider, so it needs no
credentials:

```bash
terraform init
terraform test
```

## Known gaps

- Deleting a `chainguard_image_repo` is a no-op in the provider. Removing a
  repo from the map destroys its overlays and bindings but leaves the repo;
  delete it with `chainctl images repos delete <repo> --parent <organization>`.
- `active_tags`, `bundles`, `tier`, `readme` and `description` are ignored
  after creation because the catalog sync manages them.

## Inputs

| Variable | Description |
|---|---|
| `parent_id` | UIDP of the organization that owns the repos and overlays |
| `repos` | Map of repo name to source and overlays, as above |

## Outputs

| Output | Description |
|---|---|
| `repo_ids` | Repo UIDPs keyed by repo name |
| `overlay_ids` | Overlay UIDPs keyed by `<repo>/<overlay>` |

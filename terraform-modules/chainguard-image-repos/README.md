# Chainguard image repos with Custom Assembly overlays — Terraform example

A layout for a platform team that manages a Chainguard organization's image
repos in Terraform and lets developers add and customize images without
writing any.

```
repos/                # developers: one YAML file per repo
  go-fips.yaml
  haproxy.yaml
  nginx-internal.yaml # source: nginx
  perl.yaml
  python-ci.yaml      # source: python
  schema.json
main.tf               # platform team: loads repos/ and calls the submodule
modules/image-repo/   # platform team: one repo and its overlays
```

## Adding or customizing an image

Add a file to `repos/` named after the repo. An empty file syncs the catalog
image of the same name:

```yaml
# repos/haproxy.yaml
# yaml-language-server: $schema=./schema.json
```

Set `overlay` or `dev_overlay` to customize it:

```yaml
# repos/perl.yaml
# yaml-language-server: $schema=./schema.json
overlay:              # every tag
  packages: [curl, jq]
dev_overlay:          # "-dev" tags only, on top of overlay
  packages: [strace, gdb]
```

Set `source` when the repo name differs from the catalog image, for example
to keep several differently customized repos built from the same image:

```yaml
# repos/python-ci.yaml
# yaml-language-server: $schema=./schema.json
source: python
overlay:
  packages: [git, make, build-base]
```

Set `tag_overlays` to customize individual tags, on top of `overlay` and
`dev_overlay`. Quote tags that look like numbers: YAML reads an unquoted
`3.10` as the number 3.1, so `terraform plan` rejects it.

```yaml
tag_overlays:
  "3.10":
    packages: [py3.10-pip]
  "3.13":
    packages: [py3.13-pip]
```

Each overlay sets at least one of:

| Field | Description |
|---|---|
| `packages` | Packages to add to the image |
| `environment` | Environment variables |
| `annotations` | Image annotations |
| `run_as` | User the image runs as |
| `certificates` | Map of certificate name to PEM content |

The `yaml-language-server` comment points editors with YAML language support
at `schema.json`, so fields autocomplete and typos are flagged as you type.
Unknown keys also fail `terraform plan`, because Terraform would otherwise
drop them silently.

## Workflow

Developers change files in `repos/` through pull requests. CI runs
`terraform plan` on the pull request and `terraform apply` on merge, so
developers need no Chainguard credentials or local Terraform. A CODEOWNERS
entry per file or team keeps `main.tf` and `modules/` with the platform team.

To run it by hand:

```bash
chainctl auth login
terraform init
terraform apply -var organization=example.com
```

## How it works

`main.tf` reads every `repos/*.yaml`, uses the filename as the repo name and
calls `modules/image-repo` for each. The submodule creates a
`chainguard_image_repo` that syncs from `source`. The provider's repo resource
has no overlay argument, so each overlay that is set becomes a
`chainguard_image_overlay` and a `chainguard_image_overlay_binding`:

| Field | Overlay name | Bound to |
|---|---|---|
| `overlay` | `<repo>` | all tags |
| `dev_overlay` | `<repo> dev` | the `DEV` variant |
| `tag_overlays` | `<repo> tag <tag>` | that exact tag |

Where several match a tag they layer in that order. Overlay names must be
unique in the organization; repo names are OCI names and never contain a
space, so the dev and tag overlay names can't collide with another repo's.
Overlay names are lowercase, so tags differing only by case are rejected.

An overlay that only sets `packages` uses the provider's `packages` argument;
anything else is sent as a JSON `config`.

## Testing

`tests/` runs the submodule against a mocked provider, so it needs no
credentials:

```bash
terraform init
terraform test
```

## Known gaps

- Deleting a `chainguard_image_repo` is a no-op in the provider. Deleting a
  file from `repos/` destroys the repo's overlays and bindings but leaves the
  repo; delete it with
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
| `tag_overlays` | Map of exact tag to overlay |

| Output | Description |
|---|---|
| `id` | Repo UIDP |
| `overlay_id` | UIDP of `overlay`, or null if unset |
| `dev_overlay_id` | UIDP of `dev_overlay`, or null if unset |
| `tag_overlay_ids` | UIDPs of `tag_overlays`, keyed by tag |

# Chainguard image repos with Custom Assembly overlays — Terraform example

A layout for a platform team that manages a Chainguard organization's image
repos in Terraform and lets developers add and customize images without
writing any.

```
repos/                  # developers: one YAML file per repo
  custom/team/python.yaml
  custom-images/python.yaml
  go-fips.yaml
  haproxy.yaml
  nginx-internal.yaml   # source: nginx
  perl.yaml
  python-ci.yaml        # source: python
  schema.json
overlays/               # platform team: common overlays repos subscribe to
  common.yaml           # organization defaults most repos subscribe to
  debug-tools.yaml
  schema.json
repos.tf                # platform team: loads and validates repos/
folders.tf              # platform team: creates folders for directories
main.tf                 # platform team: calls the submodule per repo
modules/image-repo/     # platform team: one repo and its overlays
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

For packages named after a language version, write `{{major}}` and
`{{minor}}` in the package name. Chainguard fills them in from each tag's
version when it builds the tag, so one overlay covers every version. Quote
the name, because braces are YAML syntax inside `[...]`. A tag whose version
has no matching package fails to build.

```yaml
# repos/python-ci.yaml
overlay:
  packages: ["py{{major}}.{{minor}}-pytest"]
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

## Folders

Directories under `repos/` become folders in the organization, and a file in
a directory becomes a repo in that folder:

| File | Repo |
|---|---|
| `repos/perl.yaml` | `cgr.dev/<organization>/perl` |
| `repos/custom-images/python.yaml` | `cgr.dev/<organization>/custom-images/python` |
| `repos/custom/team/python.yaml` | `cgr.dev/<organization>/custom/team/python` |

Folders scope access: a pull token or role-binding created at a folder covers
that folder and those inside it, and nothing above or beside it. Pulls,
mirrors and Dockerfiles must include the folder path.

Repos can be nested at most three folders deep. Repo and folder names are
lowercase letters and digits separated by single `.`, `_` or `-`.

Terraform creates every folder it finds and can't adopt one that already
exists, so `var.reserved_folders` lists top-level folders that exist outside
this configuration and `terraform plan` rejects directories with those names.
It defaults to `charts` and `iamguarded-charts`, which Chainguard uses for
Helm charts; add your organization's other folders, which
`chainctl iam folders list <organization>` shows.

## Common overlays

`overlays/<name>.yaml` holds an overlay that repos subscribe to by name.
Each file becomes one overlay, named `_<name>`, and each subscription a
binding: `overlays:` binds to every tag, and `dev_overlays:` to the `-dev`
tags. Nothing applies unless a repo subscribes, so a repo with no overlays is
the catalog image unchanged.

`overlays/common.yaml` holds the organization's defaults, such as the
corporate CA certificate and the internal APK mirror, so most repos need only
`overlays: [common]`. Its certificate and mirror settings are commented out
because they are specific to each organization; fill them in with real
values.

```yaml
# overlays/debug-tools.yaml
packages: [strace, gdb]
```

```yaml
# repos/perl.yaml
overlays: [common]
dev_overlays: [debug-tools]
overlay:
  packages: [curl, jq]
```

A repo's own `overlay` and the overlays it subscribes to are separate
bindings on the same tags, so the API requires them to combine the same way
in any order. Packages and runtime repositories add up, and the same key set
to the same value is fine, but a key set to different values is rejected, so
a repo can't override what a common overlay sets: either accept it or don't
subscribe. `terraform plan` reports such conflicts, and a repo listing an
overlay twice, before the API does.

Changing a common overlay replaces that one overlay and its bindings, so the
plan lists every repo that subscribes to it. The `effective_overlays` output
shows what each repo gets from all its bound overlays combined, and from
which files.

## Overlay fields

Each overlay sets at least one of the following other than `run_as`, which
the API doesn't accept on its own. They cover the API's `CustomOverlay` apart
from `contents.exclude`, which isn't available to every organization, and the
Guarded Entrypoint fields, which are in beta.

| Field | API field |
|---|---|
| `packages` | `contents.packages` |
| `runtime_repositories` | `contents.runtime_repositories` |
| `runtime_keyring` | `contents.runtime_keyring`, as key filename to PEM |
| `environment` | `environment` |
| `annotations` | `annotations` |
| `run_as` | `accounts.run_as` |
| `users` | `accounts.users`, keyed by username |
| `groups` | `accounts.groups`, keyed by group name |
| `certificates` | `certificates.additional`, as name to PEM |
| `certificate_providers` | `certificates.providers` |

`runtime_repositories` and `runtime_keyring` only change what the image uses
at runtime; Custom Assembly always resolves packages from Chainguard at build
time. The API rejects environment variables starting with `CHAINGUARD_` and
annotations starting with `dev.chainguard.` or `org.opencontainers.`, so
`terraform plan` does too.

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

`repos.tf` reads every `repos/**/*.yaml`, using the filename as the repo name
and the directory as its folder. `folders.tf` creates each folder as a
`chainguard_group`, one resource per level because Terraform can't nest a
`for_each` resource under its own instances. `main.tf` calls
`modules/image-repo` for each repo with its folder, or the organization, as
the parent. The submodule creates a
`chainguard_image_repo` that syncs from `source`. The provider's repo resource
has no overlay argument, so each overlay that is set becomes a
`chainguard_image_overlay` and a `chainguard_image_overlay_binding`:

| Field | Overlay name | Bound to |
|---|---|---|
| `overlay` | `<path>` | all tags |
| `dev_overlay` | `<path> dev` | the `DEV` variant |
| `tag_overlays` | `<path> tag <tag>` | that exact tag |

Where several match a tag they layer in that order, after any common
overlays bound with the same selector. The API only accepts
overlays on the organization, even for repos in folders, so overlay names must
be unique across the whole organization. `<path>` is the repo's path under
`repos/` with folders joined by `..`, so `custom/team/python` becomes
`custom..team..python`. No OCI path component contains `..` or a space, so no
two repos' overlay names can collide. Overlay names are lowercase, so tags
differing only by case are rejected.

`modules/overlay-config` builds each overlay's arguments, creating no
resources itself: an overlay that only sets `packages` uses the provider's
`packages` argument, and anything else is sent as a JSON `config`.

## Testing

`tests/` runs the submodules against a mocked provider, so it needs no
credentials:

```bash
terraform init
terraform test
```

## Known gaps

- Deleting a `chainguard_image_repo` is a no-op in the provider. Deleting a
  file from `repos/` destroys the repo's overlays and bindings but leaves the
  repo; delete it with
  `chainctl images repos delete <repo> --parent <organization>/<folder>`.
- A folder can't be deleted while it contains repos, so removing a
  directory's last file fails to destroy the folder until its repos are
  deleted as above.
- `active_tags`, `bundles`, `tier`, `readme` and `description` are ignored
  after creation because the catalog sync manages them.

## `modules/image-repo`

| Variable | Description |
|---|---|
| `parent_id` | UIDP of the organization or folder that owns the repo |
| `overlay_parent_id` | UIDP of the organization that owns the overlays; defaults to `parent_id` |
| `overlay_name` | Name of the repo's overlay, without spaces; defaults to `name` |
| `name` | Repo name in your registry |
| `catalog_source` | Catalog image to sync from; `source` is reserved in module blocks |
| `overlay` | The repo's own overlay, applied to every tag |
| `dev_overlay` | The repo's own overlay for `-dev` tags |
| `tag_overlays` | Map of exact tag to overlay |
| `shared_overlay_ids` | Shared overlays to bind to every tag, by name |
| `shared_dev_overlay_ids` | Shared overlays to bind to `-dev` tags, by name |

| Output | Description |
|---|---|
| `id` | Repo UIDP |
| `overlay_id` | UIDP of `overlay`, or null if unset |
| `dev_overlay_id` | UIDP of `dev_overlay`, or null if unset |
| `tag_overlay_ids` | UIDPs of `tag_overlays`, keyed by tag |

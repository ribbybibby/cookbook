# Chainguard image repos with Custom Assembly overlays — Terraform example

A layout for a platform team that manages a Chainguard organization's image
repos in Terraform and lets developers add and customize images without
writing any. The platform team defines common overlays once; developers add a
file per repo that subscribes to them, with a dedicated overlay only where a
repo needs something of its own.

```
overlays/               # platform team: common overlays repos subscribe to
  common.yaml           # organization defaults most repos subscribe to
  debug-tools.yaml
  schema.json
repos/                  # developers: one YAML file per repo
  custom/team/python.yaml
  custom-images/python.yaml
  go-fips.yaml
  haproxy.yaml
  nginx-internal.yaml   # source: nginx
  perl.yaml
  python-ci.yaml        # source: python
  schema.json
repos.tf                # loads and validates repos/ and overlays/
folders.tf              # creates folders for directories under repos/
main.tf                 # creates common overlays, calls the submodule per repo
modules/image-repo/     # one repo, its own overlays and its bindings
modules/overlay-config/ # validates an overlay and builds its API arguments
```

Overlays are written in the API's `CustomOverlay` shape, the same shape
`chainctl images overlays create -f` accepts.

## 1. Define common overlays

Each file in `overlays/` is one overlay. `overlays/common.yaml` holds the
organization's defaults, such as the corporate CA certificate and the internal
APK mirror, so most repos need nothing else:

```yaml
# overlays/common.yaml
# yaml-language-server: $schema=./schema.json
environment:
  TZ: UTC
annotations:
  com.example/org: example-corp
certificates:
  additional:
    - name: corp-root-ca
      content: |
        -----BEGIN CERTIFICATE-----
        ...
contents:
  runtime_repositories:
    - https://artifactory.example.com/artifactory/api/apk/chainguard
```

The certificate and mirror are commented out in the example file because
they are specific to each organization; fill them in with real values. Add
further files for other shared needs, such as `overlays/debug-tools.yaml`:

```yaml
contents:
  packages: [strace, gdb]
```

## 2. Subscribe repos to them

Add a file to `repos/` named after the repo, and list the common overlays it
takes. `overlays:` applies them to every tag, and `dev_overlays:` to the
`-dev` tags only:

```yaml
# repos/perl.yaml
# yaml-language-server: $schema=./schema.json
overlays: [common]
dev_overlays: [debug-tools]
```

Nothing applies unless a repo subscribes, so an empty file syncs the catalog
image of the same name unchanged:

```yaml
# repos/haproxy.yaml
# yaml-language-server: $schema=./schema.json
```

Set `source` when the repo name differs from the catalog image, for example
to keep several differently customized repos built from the same image.

## 3. Add repo-specific configuration

For something only one repo needs, give it a dedicated overlay in its own
file: `overlay` for every tag, `dev_overlay` for the `-dev` tags, and
`tag_overlays` for individual tags. They apply alongside the common overlays
it subscribes to.

```yaml
# repos/python-ci.yaml
# yaml-language-server: $schema=./schema.json
source: python
overlays: [common]
overlay:
  contents:
    packages: [git, make, build-base, "py{{major}}.{{minor}}-pytest"]
tag_overlays:
  "3.10":
    contents:
      packages: [py3.10-pip]
```

For packages named after a language version, write `{{major}}` and
`{{minor}}` in the package name. Chainguard fills them in from each tag's
version when it builds the tag, so 3.12 tags get `py3.12-pytest`. Quote the
name, because braces are YAML syntax inside `[...]`. A tag whose version has
no matching package fails to build.

Quote tags that look like numbers in `tag_overlays`: YAML reads an unquoted
`3.10` as the number 3.1, so `terraform plan` rejects it.

## Combining overlays

A repo's common overlays and its own `overlay` are separate bindings on the
same tags, so the API requires them to combine the same way in any order.
Packages and runtime repositories add up, and the same key set to the same
value is fine, but a key set to different values is rejected. A repo can't
override what a common overlay sets: it either takes the common overlay or
doesn't subscribe. `terraform plan` reports such conflicts, and a repo
listing an overlay twice, before the API does.

Where overlays of different kinds match a tag they layer in order: those
bound to every tag, then `-dev`, then the exact tag.

Changing a common overlay replaces that one overlay and its bindings, so the
plan lists every repo that subscribes to it. The `effective_overlays` output
shows what each repo gets from all its bound overlays combined, and from
which files.

## Overlay fields

An overlay sets at least one of the following besides `accounts.run_as`,
which the API doesn't accept on its own. They cover the API's
`CustomOverlay` apart from `contents.exclude`, which isn't available to every
organization, and the Guarded Entrypoint fields, which are in beta.

| Field | Contents |
|---|---|
| `contents.packages` | Packages to add |
| `contents.runtime_repositories` | APK repositories for the image at runtime, replacing the defaults |
| `contents.runtime_keyring` | `name` and `content` of APK signing keys for those repositories |
| `environment` | Environment variables |
| `annotations` | Image annotations |
| `accounts.run_as` | User the image runs as |
| `accounts.users` | Users, each with a `username` |
| `accounts.groups` | Groups, each with a `groupname` |
| `certificates.additional` | `name` and `content` of PEM certificates |
| `certificates.providers` | Packages that provide certificates |

Runtime repositories and keys only change what the image uses at runtime;
Custom Assembly always resolves packages from Chainguard at build time. The
API rejects environment variables starting with `CHAINGUARD_`, annotations
starting with `dev.chainguard.` or `org.opencontainers.`, and duplicate names
within a list, so `terraform plan` does too.

The `yaml-language-server` comment points editors with YAML language support
at `schema.json`, so fields autocomplete and typos are flagged as you type.
Unknown keys also fail `terraform plan`, because Terraform would otherwise
drop them silently.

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

Repos can be nested at most three folders deep. Repo, folder and common
overlay names are lowercase letters and digits separated by single `.`, `_`
or `-`.

Terraform creates every folder it finds and can't adopt one that already
exists, so `var.reserved_folders` lists top-level folders that exist outside
this configuration and `terraform plan` rejects directories with those names.
It defaults to `charts` and `iamguarded-charts`, which Chainguard uses for
Helm charts; add your organization's other folders, which
`chainctl iam folders list <organization>` shows.

## Workflow

Developers change files in `repos/` through pull requests. CI runs
`terraform plan` on the pull request and `terraform apply` on merge, so
developers need no Chainguard credentials or local Terraform. A CODEOWNERS
entry per file or team keeps `overlays/`, the Terraform files and `modules/`
with the platform team.

To run it by hand:

```bash
chainctl auth login
terraform init
terraform apply -var organization=example.com
```

## How it works

`repos.tf` reads every `repos/**/*.yaml`, using the filename as the repo name
and the directory as its folder, and every `overlays/*.yaml`. `folders.tf`
creates each folder as a `chainguard_group`, one resource per level because
Terraform can't nest a `for_each` resource under its own instances.
`main.tf` creates each common overlay once and calls `modules/image-repo` for
each repo, which creates the `chainguard_image_repo`, the repo's own
overlays, and a `chainguard_image_overlay_binding` for each:

| Overlay | Name | Bound to |
|---|---|---|
| `overlays/<name>.yaml` | `_<name>` | every subscribing repo |
| `overlay` | `<path>` | all tags |
| `dev_overlay` | `<path> dev` | the `DEV` variant |
| `tag_overlays` | `<path> tag <tag>` | that exact tag |

The API only accepts overlays on the organization, even for repos in
folders, so overlay names must be unique across the whole organization.
`<path>` is the repo's path under `repos/` with folders joined by `..`, so
`custom/team/python` becomes `custom..team..python`. No OCI path component
contains `..` or a space or starts with `_`, so no two overlays' names can
collide. Overlay names are lowercase, so tags differing only by case are
rejected.

`modules/overlay-config` declares the overlay type, validates it and builds
the provider arguments, creating no resources itself: an overlay that only
sets `contents.packages` uses the provider's `packages` argument, and
anything else is sent as a JSON `config`.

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
- The provider replaces an overlay whenever its content changes, and every
  binding to it with it, so even a small edit to a common overlay touches
  each subscribing repo in the plan.
- `active_tags`, `bundles`, `tier`, `readme` and `description` are ignored
  after creation because the catalog sync manages them.

## `modules/image-repo`

| Variable | Description |
|---|---|
| `parent_id` | UIDP of the organization or folder that owns the repo |
| `name` | Repo name in your registry |
| `catalog_source` | Catalog image to sync from; `source` is reserved in module blocks |
| `overlay_parent_id` | UIDP of the organization that owns the overlays; defaults to `parent_id` |
| `overlay_name` | Name of the repo's overlay, without spaces; defaults to `name` |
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

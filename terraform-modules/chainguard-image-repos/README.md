# Chainguard image repos with Custom Assembly overlays — Terraform example

An example of using Terraform to manage the provisioning and customization of
images in your Chainguard organization. Images and their customizations are
declared in YAML files, so adding or changing one is a pull request rather
than a Terraform change.

```
.
├── modules
│   ├── image-repo              # one image repo, its own overlays and its bindings
│   └── overlay-config          # validates an overlay and builds its API arguments
├── overlays                    # shared overlays that images bind
│   ├── common.yaml             # configuration common to most images
│   ├── debug-tools.yaml
│   ├── pip.yaml
│   └── schema.json
├── repos                       # one YAML file per image
│   ├── custom
│   │   └── team
│   │       └── python.yaml
│   ├── custom-images
│   │   └── python.yaml
│   ├── go-fips.yaml
│   ├── haproxy.yaml
│   ├── memcached.yaml
│   ├── nginx-internal.yaml     # source: nginx
│   ├── perl.yaml
│   ├── python-ci.yaml          # source: python
│   └── schema.json
├── tests
│   └── plan.tftest.hcl
├── folders.tf                  # creates folders for directories under repos/
├── main.tf                     # creates overlays, calls the submodule per image
├── outputs.tf
├── repos.tf                    # loads and validates repos/ and overlays/
└── variables.tf
```

## Adding images

Add a YAML file under `repos/` named after the image. It syncs the catalog
image of the same name, and most images also bind the `common`
overlay, which [Customizing images](#customizing-images) explains:

```yaml
# repos/memcached.yaml
# yaml-language-server: $schema=./schema.json
bindings:
  - common
```

An empty file, such as `repos/haproxy.yaml`, syncs the catalog image
unchanged.

For a custom-named image, set `source` to the catalog image it syncs from.
This lets you keep several differently customized images built from the same
one:

```yaml
# repos/python-ci.yaml
source: python
```

### Folders

Images can be nested in folders up to three levels deep. Each directory under
`repos/` becomes a folder in the organization, and the image's path includes
it:

| File | Image |
|---|---|
| `repos/perl.yaml` | `cgr.dev/<organization>/perl` |
| `repos/custom-images/python.yaml` | `cgr.dev/<organization>/custom-images/python` |
| `repos/custom/team/python.yaml` | `cgr.dev/<organization>/custom/team/python` |

The folder names `charts/` and `iamguarded-charts/` are reserved, because
Chainguard uses them for Helm charts; Terraform can't take over a folder that
already exists. Add any other existing top-level folders in your organization,
which `chainctl iam folders list <organization>` shows, to
`var.reserved_folders`. Image and folder names are lowercase letters and
digits separated by single `.`, `_` or `-`.

Folders also scope access: a pull token or role-binding created at a folder
covers that folder and those inside it, and nothing above or beside it.
Pulls, mirrors and Dockerfiles must include the folder path.

## Deleting images

The Chainguard Terraform provider doesn't support deleting repos. Its delete
deliberately fails with "Image repos cannot be deleted through Terraform", so
that an image, and everything pulling it, can't disappear by accident, and it
keeps the repo in state until the repo is deleted some other way. Removing an
image is therefore never a single clean apply.

In this module, you remove an image by deleting its file. Renaming or moving
a file removes the image at the old path too. What happens next depends on
`delete_removed_repos`.

By default it's off, and the apply after you remove a file fails with the
provider's error until you delete the repo yourself:

```bash
chainctl images repos delete <repo> --parent <organization>[/<folder>]
```

Then apply again: Terraform finds the repo gone, drops it from state, and
removes its folder if the folder is now empty.

With it on, Terraform deletes the repo for you:

```bash
terraform apply -var organization=example.com -var delete_removed_repos=true
```

The apply that removes the file destroys the image's overlay bindings and
deletes the repo with `chainctl`. The plan shows this as
`terraform_data.delete_on_destroy will be destroyed` under the image. The
apply still ends with the provider's error, and the next apply completes the
removal, folder included.

The tradeoffs of turning it on:

- Removing a file deletes the repo and its images, and anything pulling them
  breaks. That's the accident the provider guards against, so review plans
  that show `delete_on_destroy` being destroyed.
- Wherever Terraform applies needs `chainctl`, authenticated as an identity
  that can delete repos.
- Removal still takes two applies, the first reporting an error.

Turning the setting on or off never deletes anything by itself; it only
decides what happens when an image is later removed.

## Customizing images

Images are customized with Custom Assembly overlays.

### Define overlays

Define shared overlays in `overlays/`, one per file. `overlays/common.yaml`
holds the configuration that should be common to most images, such as the
corporate CA certificate and the internal APK mirror:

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
they are specific to each organization; fill them in with real values. Other
files cover narrower needs, such as `overlays/debug-tools.yaml`:

```yaml
contents:
  packages:
    - strace
    - gdb
```

### Bind overlays to images

List the shared overlays an image takes in its file, by filename.
`bindings:` binds them to every tag, and `dev_bindings:` to the `-dev` tags
only:

```yaml
# repos/perl.yaml
bindings:
  - common
dev_bindings:
  - debug-tools
```

`tag_bindings:` binds them to individual tags:

```yaml
# repos/python-ci.yaml
tag_bindings:
  "3.10":
    - pip
```

An overlay can be bound to an image only once, so the same name can't appear
in more than one of these. Nothing applies unless an image binds it, so an
image with no bindings is the catalog image unchanged.

### Repo-specific configuration

For something only one image needs, define a repo-specific overlay in its own
file: `overlay` for every tag, `dev_overlay` for the `-dev` tags, and
`tag_overlays` for individual tags. They apply alongside the shared overlays
bound with the same selector.

```yaml
# repos/python-ci.yaml
source: python
bindings:
  - common
overlay:
  contents:
    packages:
      - git
      - make
      - build-base
      - py{{major}}.{{minor}}-pytest
tag_overlays:
  "3.13":
    contents:
      packages:
        - py3.13-pip
```

For packages named after a language version, write `{{major}}` and
`{{minor}}` in the package name. Chainguard fills them in from each tag's
version when it builds the tag, so 3.12 tags get `py3.12-pytest`. A tag
whose version has no matching package fails to build. In a `[...]` list the
name needs quoting, because braces are YAML syntax there.

Quote tags that look like numbers in `tag_overlays` and `tag_bindings`: YAML
reads an unquoted `3.10` as the number 3.1, so `terraform plan` rejects it.

### How overlays combine

An image's shared overlays and its own `overlay` are separate bindings on the
same tags, so the API requires them to combine the same way in any order.
Packages and runtime repositories add up, and the same key set to the same
value is fine, but a key set to different values is rejected. An image can't
override what a shared overlay sets: it either takes the overlay or doesn't
bind it. `terraform plan` reports such conflicts, and an overlay bound to an
image twice, before the API does.

Where overlays of different kinds match a tag they layer in order: those
bound to every tag, then `-dev`, then the exact tag.

Changing a shared overlay replaces that one overlay and its bindings, so the
plan lists every image that binds it. The `effective_overlays`
output shows what each image gets from all its bound overlays combined, and
from which files.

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
`main.tf` creates each shared overlay once and calls `modules/image-repo` for
each image, which creates the `chainguard_image_repo`, the image's own
overlays, and a `chainguard_image_overlay_binding` for each:

| Overlay | Name | Bound to |
|---|---|---|
| `overlays/<name>.yaml` | `_<name>` | every image that binds it |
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

- The provider can't delete repos, so removing an image takes `chainctl` and
  a second apply; see [Deleting images](#deleting-images).
- The provider replaces an overlay whenever its content changes, and every
  binding to it with it, so even a small edit to a shared overlay touches
  each image that binds it in the plan.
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
| `shared_tag_overlay_ids` | Shared overlays to bind to exact tags: tag, then name |
| `delete_on_destroy` | Delete the repo with `chainctl` when it's removed; defaults to false |

| Output | Description |
|---|---|
| `id` | Repo UIDP |
| `overlay_id` | UIDP of `overlay`, or null if unset |
| `dev_overlay_id` | UIDP of `dev_overlay`, or null if unset |
| `tag_overlay_ids` | UIDPs of `tag_overlays`, keyed by tag |

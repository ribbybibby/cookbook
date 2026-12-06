# image-repo

Creates one Chainguard image repo that syncs from a catalog image, the repo's
own overlays, and bindings for its own and any shared overlays.

The repo's own overlays are named `<overlay_name>`, `<overlay_name> dev` and
`<overlay_name> tag <tag>`, and bound to all tags, the `DEV` variant and each
exact tag. Overlays are validated and converted by
[`overlay-config`](../overlay-config).

## Inputs

| Variable | Description |
|---|---|
| `parent_id` | UIDP of the organization or folder that owns the repo |
| `name` | Repo name in your registry |
| `catalog_source` | Catalog image to sync from; `source` is reserved in module blocks |
| `overlay_parent_id` | UIDP of the organization that owns the overlays, which the API requires when `parent_id` is a folder; defaults to `parent_id` |
| `overlay_name` | Name of the repo's overlay, unique in the organization and without spaces; defaults to `name` |
| `overlay` | The repo's own overlay, applied to every tag |
| `dev_overlay` | The repo's own overlay for `-dev` tags |
| `tag_overlays` | Map of exact tag to overlay |
| `shared_overlay_ids` | Shared overlays to bind to every tag: name to UIDP |
| `shared_dev_overlay_ids` | Shared overlays to bind to `-dev` tags: name to UIDP |
| `shared_tag_overlay_ids` | Shared overlays to bind to exact tags: tag, then name to UIDP |
| `delete_on_destroy` | Delete the repo with `chainctl` when it's removed, since the provider can't; defaults to false |

Overlays bound to the same tags must not set the same key to different
values, or the API rejects the binding.

## Outputs

| Output | Description |
|---|---|
| `id` | Repo UIDP |
| `overlay_id` | UIDP of `overlay`, or null if unset |
| `dev_overlay_id` | UIDP of `dev_overlay`, or null if unset |
| `tag_overlay_ids` | UIDPs of `tag_overlays`, keyed by tag |

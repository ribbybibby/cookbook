locals {
  # One file per repo. Directories are folders and the filename is the repo
  # name, so repos/custom/team/python.yaml is cgr.dev/<org>/custom/team/python.
  # A file with no content other than comments is valid and means "sync the
  # catalog image of the same name", but yamldecode rejects it, hence the regex.
  repo_files = {
    for f in fileset("${path.module}/repos", "**/*.yaml") :
    trimsuffix(f, ".yaml") => file("${path.module}/repos/${f}") if f != "_overlays.yaml"
  }

  # repos/_overlays.yaml holds an overlay and dev_overlay merged into every
  # repo's own, so they apply to every repo managed here and no others.
  root_overlays_file    = "${path.module}/repos/_overlays.yaml"
  root_overlays_content = fileexists(local.root_overlays_file) ? file(local.root_overlays_file) : ""
  root_overlays         = yamldecode(length(regexall("(?m)^[ \\t]*[^#\\s]", local.root_overlays_content)) == 0 ? "{}" : local.root_overlays_content)

  # overlays/<name>.yaml holds a common overlay that repos subscribe to by
  # name with overlays: or dev_overlays:.
  common_overlays = {
    for f in fileset("${path.module}/overlays", "*.yaml") :
    trimsuffix(f, ".yaml") => yamldecode(
      length(regexall("(?m)^[ \\t]*[^#\\s]", file("${path.module}/overlays/${f}"))) == 0 ? "{}" : file("${path.module}/overlays/${f}")
    )
  }
  subscriptions = {
    for p, r in local.repos : p => {
      overlays     = try(tolist(r.overlays), [])
      dev_overlays = try(tolist(r.dev_overlays), [])
    }
  }
  bad_subscriptions = flatten([
    for p, r in local.repos : [
      for k in ["overlays", "dev_overlays"] : (
        can(tolist(r[k])) ? [for n in r[k] : "repos/${p}.yaml: ${k}: ${n}" if !contains(keys(local.common_overlays), n)] : ["repos/${p}.yaml: ${k} must be a list of names"]
      ) if contains(keys(r), k)
    ]
  ])

  repos = {
    for path, content in local.repo_files :
    path => yamldecode(length(regexall("(?m)^[ \\t]*[^#\\s]", content)) == 0 ? "{}" : content)
  }
  repo_meta = {
    for path in keys(local.repo_files) : path => {
      name   = basename(path)
      folder = dirname(path) == "." ? "" : dirname(path)
      depth  = length(split("/", path)) - 1
    }
  }

  # Every folder a repo sits in, plus each of its parents.
  folder_paths = distinct(flatten([
    for m in values(local.repo_meta) : m.folder == "" ? [] : [
      for i in range(1, length(split("/", m.folder)) + 1) : join("/", slice(split("/", m.folder), 0, i))
    ]
  ]))

  # Terraform can't nest a for_each resource under its own instances, so
  # folders.tf has one resource per level and depth is capped.
  max_depth = 3
  too_deep  = [for p, m in local.repo_meta : "repos/${p}.yaml" if m.depth > local.max_depth]

  # Repo and folder names are OCI path components. The overlay naming in
  # modules/image-repo relies on them never containing a space.
  invalid_names = concat(
    [for p, m in local.repo_meta : "repos/${p}.yaml" if !can(regex("^[a-z0-9]+([._-][a-z0-9]+)*$", m.name))],
    [for f in local.folder_paths : "repos/${f}/" if !can(regex("^[a-z0-9]+([._-][a-z0-9]+)*$", basename(f)))],
  )
  reserved = [for f in local.folder_paths : "repos/${f}/" if !strcontains(f, "/") && contains(var.reserved_folders, f)]

  # Object type conversion silently drops unknown attributes, so a misspelled
  # key would otherwise be ignored rather than rejected.
  repo_keys = ["source", "overlays", "dev_overlays", "overlay", "dev_overlay", "tag_overlays"]
  overlay_keys = [
    "packages", "runtime_repositories", "runtime_keyring", "environment", "annotations",
    "run_as", "users", "groups", "certificates", "certificate_providers",
  ]
  user_keys  = ["uid", "gid", "group_name", "shell", "home_dir"]
  group_keys = ["gid", "members"]
  overlay_blocks = concat(
    flatten([
      for p, r in local.repos : concat(
        [for o in ["overlay", "dev_overlay"] : { at = "repos/${p}.yaml: ${o}.", value = r[o] } if contains(keys(r), o)],
        [for t, v in try(r.tag_overlays, {}) : { at = "repos/${p}.yaml: tag_overlays.${t}.", value = v }],
      )
    ]),
    [for o in ["overlay", "dev_overlay"] : { at = "repos/_overlays.yaml: ${o}.", value = local.root_overlays[o] } if contains(keys(local.root_overlays), o)],
    [for n, o in local.common_overlays : { at = "overlays/${n}.yaml: ", value = o }],
  )
  unknown_keys = concat(
    [for k in keys(local.root_overlays) : "repos/_overlays.yaml: ${k}" if !contains(["overlay", "dev_overlay"], k)],
    flatten([for p, r in local.repos : [for k in keys(r) : "repos/${p}.yaml: ${k}" if !contains(local.repo_keys, k)]]),
    flatten([for b in local.overlay_blocks : [for k in keys(b.value) : "${b.at}${k}" if !contains(local.overlay_keys, k)]]),
    flatten([for b in local.overlay_blocks : [for u, d in try(b.value.users, {}) : [for k in keys(d) : "${b.at}users.${u}.${k}" if !contains(local.user_keys, k)]]]),
    flatten([for b in local.overlay_blocks : [for g, d in try(b.value.groups, {}) : [for k in keys(d) : "${b.at}groups.${g}.${k}" if !contains(local.group_keys, k)]]]),
  )

  # YAML reads an unquoted 3.10 as a number, which yamldecode turns into the
  # key "3.1", silently binding the overlay to the wrong tag. Number-like
  # keys must therefore appear quoted in the file.
  unquoted_tags = flatten([
    for p, r in local.repos : [
      for t in keys(try(r.tag_overlays, {})) : "repos/${p}.yaml: ${t}"
      if can(regex("^[0-9][0-9._]*([eE][-+]?[0-9]+)?$", t)) &&
      !strcontains(local.repo_files[p], "\"${t}\"") &&
      !strcontains(local.repo_files[p], "'${t}'")
    ]
  ])
}

locals {
  # One file per repo. Directories are folders and the filename is the repo
  # name, so repos/custom/team/python.yaml is cgr.dev/<org>/custom/team/python.
  # A file with no content other than comments is valid and means "sync the
  # catalog image of the same name", but yamldecode rejects it, hence the regex.
  repo_files = {
    for f in fileset("${path.module}/repos", "**/*.yaml") :
    trimsuffix(f, ".yaml") => file("${path.module}/repos/${f}")
  }

  # overlays/<name>.yaml holds a shared overlay that repos bind by name with
  # bindings:, dev_bindings: or tag_bindings:.
  common_overlays = {
    for f in fileset("${path.module}/overlays", "*.yaml") :
    trimsuffix(f, ".yaml") => yamldecode(
      length(regexall("(?m)^[ \\t]*[^#\\s]", file("${path.module}/overlays/${f}"))) == 0 ? "{}" : file("${path.module}/overlays/${f}")
    )
  }
  bindings = {
    for p, r in local.repos : p => {
      all = try(tolist(r.bindings), [])
      dev = try(tolist(r.dev_bindings), [])
      tag = { for t, names in try(r.tag_bindings, {}) : t => try(tolist(names), []) }
    }
  }
  bad_bindings = flatten([
    for p, r in local.repos : concat(
      flatten([
        for k in ["bindings", "dev_bindings"] : (
          can(tolist(r[k])) ? [for n in r[k] : "repos/${p}.yaml: ${k}: ${n}" if !contains(keys(local.common_overlays), n)] : ["repos/${p}.yaml: ${k} must be a list of names"]
        ) if contains(keys(r), k)
      ]),
      flatten([
        for t, names in try(r.tag_bindings, {}) : (
          can(tolist(names)) ? [for n in names : "repos/${p}.yaml: tag_bindings.${t}: ${n}" if !contains(keys(local.common_overlays), n)] : ["repos/${p}.yaml: tag_bindings.${t} must be a list of names"]
        )
      ]),
    )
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
    [for n in keys(local.common_overlays) : "overlays/${n}.yaml" if !can(regex("^[a-z0-9]+([._-][a-z0-9]+)*$", n))],
  )

  # An overlay can be bound to a given repo only once, across all of
  # bindings, dev_bindings and tag_bindings.
  duplicate_bindings = flatten([
    for p, b in local.bindings : [
      for n in distinct(concat(b.all, b.dev, flatten(values(b.tag)))) :
      "repos/${p}.yaml: ${n} is bound more than once"
      if length([for x in concat(b.all, b.dev, flatten(values(b.tag))) : x if x == n]) > 1
    ]
  ])

  # Overlays bound with the same selector must merge commutatively: the API
  # rejects a binding that sets a key another sets to a different value, and
  # doesn't say which run_as wins. members holds, per repo and selector, every
  # overlay that will be bound, so these checks run at plan time.
  #
  # Every overlay that can be bound, keyed by where it's defined, with the
  # API's named lists turned into maps keyed by name so all keyed fields can
  # be compared the same way.
  overlay_sources = merge(
    { for n, o in local.common_overlays : "overlays/${n}.yaml" => o },
    merge([
      for p, r in local.repos : {
        for k, v in {
          "repos/${p}.yaml overlay"     = try(r.overlay, null)
          "repos/${p}.yaml dev_overlay" = try(r.dev_overlay, null)
        } : k => v if v != null
      }
    ]...),
    merge([
      for p, r in local.repos : { for t, o in try(r.tag_overlays, {}) : "repos/${p}.yaml tag_overlays.${t}" => o }
    ]...),
  )
  normalized = {
    for at, x in local.overlay_sources : at => {
      packages             = try(x.contents.packages, [])
      runtime_repositories = try(x.contents.runtime_repositories, [])
      providers            = try(x.certificates.providers, [])
      run_as               = try(x.accounts.run_as, null)
      keyed = {
        environment                = { for k, v in try(x.environment, {}) : k => jsonencode(v) }
        annotations                = { for k, v in try(x.annotations, {}) : k => jsonencode(v) }
        "contents.runtime_keyring" = { for e in try(x.contents.runtime_keyring, []) : try(e.name, "") => jsonencode(e)... }
        "accounts.users"           = { for e in try(x.accounts.users, []) : try(e.username, "") => jsonencode(e)... }
        "accounts.groups"          = { for e in try(x.accounts.groups, []) : try(e.groupname, "") => jsonencode(e)... }
        "certificates.additional"  = { for e in try(x.certificates.additional, []) : try(e.name, "") => jsonencode(e)... }
      }
    }
  }
  members = {
    for p, r in local.repos : p => merge(
      {
        all = concat(
          [for n in distinct(local.bindings[p].all) : "overlays/${n}.yaml" if contains(keys(local.common_overlays), n)],
          can(r.overlay) ? ["repos/${p}.yaml overlay"] : [],
        )
        dev = concat(
          [for n in distinct(local.bindings[p].dev) : "overlays/${n}.yaml" if contains(keys(local.common_overlays), n)],
          can(r.dev_overlay) ? ["repos/${p}.yaml dev_overlay"] : [],
        )
      },
      {
        for t in distinct(concat(keys(try(r.tag_overlays, {})), keys(local.bindings[p].tag))) : "tag ${t}" => concat(
          [for n in distinct(try(local.bindings[p].tag[t], [])) : "overlays/${n}.yaml" if contains(keys(local.common_overlays), n)],
          contains(keys(try(r.tag_overlays, {})), t) ? ["repos/${p}.yaml tag_overlays.${t}"] : [],
        )
      },
    )
  }
  conflicts = flatten([
    for p, sel in local.members : [
      for kind, m in sel : concat(
        flatten([
          for f in keys(local.normalized[m[0]].keyed) : [
            for key in distinct(flatten([for at in m : keys(local.normalized[at].keyed[f])])) :
            "repos/${p}.yaml ${kind}: ${f} ${key} differs between ${join(" and ", [for at in m : at if contains(keys(local.normalized[at].keyed[f]), key)])}"
            if length(distinct([for at in m : jsonencode(local.normalized[at].keyed[f][key]) if contains(keys(local.normalized[at].keyed[f]), key)])) > 1
          ]
        ]),
        length(distinct([for at in m : local.normalized[at].run_as if local.normalized[at].run_as != null])) > 1 ? [
          "repos/${p}.yaml ${kind}: accounts.run_as differs between ${join(" and ", [for at in m : at if local.normalized[at].run_as != null])}"
        ] : [],
      ) if length(m) > 1
    ]
  ])

  # What each repo's images get from their bound overlays, per selector, for
  # review: all tags, -dev tags, and each tag with its own bindings, which
  # layer on top of the first two.
  effective = {
    for p, sel in local.members : p => {
      for kind, m in sel : kind => {
        packages             = distinct(flatten([for at in m : local.normalized[at].packages]))
        runtime_repositories = distinct(flatten([for at in m : local.normalized[at].runtime_repositories]))
        environment          = merge([for at in m : { for k, v in local.normalized[at].keyed.environment : k => jsondecode(v) }]...)
        annotations          = merge([for at in m : { for k, v in local.normalized[at].keyed.annotations : k => jsondecode(v) }]...)
        certificates         = distinct(flatten([for at in m : keys(local.normalized[at].keyed["certificates.additional"])]))
        run_as               = try([for at in m : local.normalized[at].run_as if local.normalized[at].run_as != null][0], null)
        from                 = m
      } if length(m) > 0
    }
  }
  reserved = [for f in local.folder_paths : "repos/${f}/" if !strcontains(f, "/") && contains(var.reserved_folders, f)]

  # Object type conversion silently drops unknown attributes, so a misspelled
  # key would otherwise be ignored rather than rejected.
  # The allowed keys mirror the overlay type in modules/overlay-config.
  repo_keys    = ["source", "bindings", "dev_bindings", "tag_bindings", "overlay", "dev_overlay", "tag_overlays"]
  overlay_keys = ["contents", "environment", "annotations", "accounts", "certificates"]
  section_keys = {
    contents     = ["packages", "runtime_repositories", "runtime_keyring"]
    accounts     = ["run_as", "users", "groups"]
    certificates = ["additional", "providers"]
  }
  entry_keys = {
    "contents.runtime_keyring" = ["name", "content"]
    "accounts.users"           = ["username", "uid", "gid", "group_name", "shell", "home_dir"]
    "accounts.groups"          = ["groupname", "gid", "members"]
    "certificates.additional"  = ["name", "content"]
  }
  overlay_blocks = concat(
    flatten([
      for p, r in local.repos : concat(
        [for o in ["overlay", "dev_overlay"] : { at = "repos/${p}.yaml: ${o}.", value = r[o] } if contains(keys(r), o)],
        [for t, v in try(r.tag_overlays, {}) : { at = "repos/${p}.yaml: tag_overlays.${t}.", value = v }],
      )
    ]),
    [for n, o in local.common_overlays : { at = "overlays/${n}.yaml: ", value = o }],
  )
  unknown_keys = concat(
    flatten([for p, r in local.repos : [for k in keys(r) : "repos/${p}.yaml: ${k}" if !contains(local.repo_keys, k)]]),
    flatten([for b in local.overlay_blocks : [for k in keys(b.value) : "${b.at}${k}" if !contains(local.overlay_keys, k)]]),
    flatten([
      for b in local.overlay_blocks : [
        for s, allowed in local.section_keys : [
          for k in try(keys(b.value[s]), []) : "${b.at}${s}.${k}" if !contains(allowed, k)
        ]
      ]
    ]),
    flatten([
      for b in local.overlay_blocks : [
        for path, allowed in local.entry_keys : [
          for i, e in try(b.value[split(".", path)[0]][split(".", path)[1]], []) : [
            for k in try(keys(e), []) : "${b.at}${path}[${i}].${k}" if !contains(allowed, k)
          ]
        ]
      ]
    ]),
  )

  # YAML reads an unquoted 3.10 as a number, which yamldecode turns into the
  # key "3.1", silently binding the overlay to the wrong tag. Number-like
  # keys must therefore appear quoted in the file.
  unquoted_tags = flatten([
    for p, r in local.repos : [
      for t in distinct(concat(keys(try(r.tag_overlays, {})), keys(try(r.tag_bindings, {})))) : "repos/${p}.yaml: ${t}"
      if can(regex("^[0-9][0-9._]*([eE][-+]?[0-9]+)?$", t)) &&
      !strcontains(local.repo_files[p], "\"${t}\"") &&
      !strcontains(local.repo_files[p], "'${t}'")
    ]
  ])
}

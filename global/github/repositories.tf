# The app repositories of catalog/products.yaml, one per product, created from their templates
# (ADR 0038, 11-onboarding.md section 4.3). Each stamp whose apps[].repo names
# a repository deploys from it. A worker (a shared service on Cloudflare
# Workers) has template: none until tl-template-worker exists: it gets an empty
# repository with only a first commit on main, which its team fills.

locals {
  org     = "TrislabCompany"
  tenants = yamldecode(file("${path.module}/../../catalog/products.yaml")).tenants

  # The owner codes of 07 section 9, as the stamps and the landing-zone module
  # read them: a product with a code, and a client tenant (every tenant that
  # has a code; trislab has none).
  owners = concat(
    flatten([
      for t in local.tenants : [
        for p in t.products : { slug = p.slug, kind = "product", code = p.code, state = p.state == "active" ? "active" : "retired" }
        if try(p.code, null) != null
      ]
    ]),
    [for t in local.tenants : { slug = t.slug, kind = "customer", code = t.code, state = t.state } if try(t.code, null) != null],
  )

  # One per active product, by repository name. team is the product's GitHub
  # team, <tenant>-<product>, so two tenants can each have a corporate-site.
  repos = merge([
    for t in local.tenants : {
      for p in t.products : p.repo => {
        name         = p.repo
        tenant       = t.slug
        product      = p.slug
        team         = "${t.slug}-${p.slug}"
        template     = p.template
        maintainers  = p.maintainers
        state        = p.state
        environments = try(p.environments, [])
        # A shared service on Cloudflare Workers (workers.tf), and whether it
        # is the sites' form endpoint, which gets their Turnstile secrets.
        worker = contains(["none", "tl-template-worker"], p.template)
        forms  = try(p.forms, false)
        # The v3 merge rules (below); off unless the product says so.
        factory_rules = try(p.factory_rules, false)
      } if p.state == "active"
    }
  ]...)

  # trislab-verifier, the only bypass actor of the v3 merge rules (tl-product-ideas
  # docs/v3/cutover.md, the apps of C3.1), and the checks they require.
  verifier_app_id = 6287762
  factory_checks  = ["ci / ci", "acceptance / acceptance", "verify-gate / verify-gate", "merge-gate / merge-gate", "pr-title / pr-title"]

  # stamp.yaml by stamp folder, <lz>/<folder>.
  stamp_files = {
    for f in fileset("${path.module}/../../stamps", "*/*/stamp.yaml") :
    trimsuffix(f, "/stamp.yaml") => yamldecode(file("${path.module}/../../stamps/${f}"))
  }

  stamps = {
    for folder, s in local.stamp_files : folder => {
      lz          = s.lz
      environment = s.environment
      prod        = strcontains(s.lz, "-prod-")

      # <owner-code>-<product-code>-<environment>[-<number>]
      # (06-stamp-templates.md section 3.2).
      code = join("-", compact([
        startswith(s.lz, "products-") ? "shr" : startswith(s.lz, "cust-") ? split("-", s.lz)[1] : "",
        one([for o in local.owners : o.code if o.slug == s.product]),
        s.environment,
        try(tostring(s.number), ""),
      ]))

      # The environment, or <customer>-<environment> in a customer landing
      # zone (06-stamp-templates.md section 3.1, 11-onboarding.md section 2.2).
      app_environment = try(s.app_environment, null) != null ? s.app_environment : startswith(s.lz, "cust-") ? "${one([for o in local.owners : o.slug if o.code == split("-", s.lz)[1]])}-${s.environment}" : s.environment

      # minreplicas is 2 with zone redundancy, 0 otherwise (06 section 6.5).
      min_replicas = try(s.zone_redundant, false) == true ? 2 : 0
      apps         = s.apps
    }
  }

  # One per repository and stamp that deploys from it, with the stamp's apps
  # from that repository.
  deployments = merge([
    for folder, s in local.stamps : {
      for repo in distinct([for a in s.apps : a.repo if contains(keys(local.repos), try(a.repo, ""))]) :
      "${repo}/${folder}" => {
        repo  = repo
        stamp = folder
        apps  = [for a in s.apps : a if try(a.repo, "") == repo]
      }
    }
  ]...)

  # The repositories each landing zone's stamps deploy from.
  lz_repos = {
    for lz in distinct([for d in local.deployments : local.stamps[d.stamp].lz]) :
    lz => distinct([for d in local.deployments : d.repo if local.stamps[d.stamp].lz == lz])
  }
}

resource "github_repository" "this" {
  for_each   = local.repos
  name       = each.key
  visibility = "public"

  # The app workflow opens an issue when main fails (job main-failure-issue),
  # and the provider turns issues off unless this says otherwise. Not ignored
  # below, so the apply also turns them on in the repositories created before.
  has_issues = true

  # Secret scanning and push protection, free for public repositories, which
  # all of these are. Not ignored below, so the apply also switches them on in
  # the repositories created before, and a repository that switches one off
  # shows in the plan. advanced_security stays unset: GitHub refuses to set it
  # on a public repository.
  security_and_analysis {
    secret_scanning {
      status = "enabled"
    }
    secret_scanning_push_protection {
      status = "enabled"
    }
  }

  # A merged PR's branch is deleted, so a PR stacked on it moves to main
  # instead of merging into a branch nothing deploys from. Set only when the
  # repository is created (ignored below, ADR 0038); a repository created
  # before it was switched on by hand once.
  delete_branch_on_merge = true

  # Renovate and the template update put their PRs on auto-merge: a PR merges
  # once a person approves it and the required checks pass (tl-product-ideas
  # ADR-023). Set, like delete_branch_on_merge, only when the repository is
  # created; a repository created before it was switched on by hand once.
  allow_auto_merge = true

  # Without a template the repository needs a first commit, so that main
  # exists for CODEOWNERS and the ruleset below.
  auto_init = each.value.template == "none"

  dynamic "template" {
    for_each = each.value.template == "none" ? [] : [each.value.template]
    content {
      owner      = local.org
      repository = template.value
    }
  }

  # The template is read only when the repository is created (07 section 11).
  # tl-github-plan can't read the merge settings, so they would always show as
  # changing; the repository keeps GitHub's defaults (ADR 0038), except
  # delete_branch_on_merge and allow_auto_merge above, or what its team sets
  # in its settings.
  lifecycle {
    ignore_changes = [
      template,
      auto_init,
      allow_merge_commit,
      allow_rebase_merge,
      allow_squash_merge,
      merge_commit_title,
      merge_commit_message,
      squash_merge_commit_title,
      squash_merge_commit_message,
      delete_branch_on_merge,
      allow_auto_merge,
    ]
  }
}

# Written before the ruleset, which would refuse a direct commit. The product
# team owns the file afterwards and keeps the devops lines (ADR 0038,
# Technical details, CODEOWNERS).
resource "github_repository_file" "codeowners" {
  for_each            = local.repos
  repository          = github_repository.this[each.key].name
  branch              = "main"
  file                = ".github/CODEOWNERS"
  commit_message      = "CODEOWNERS for the team ${each.value.team} (ADR 0038)"
  overwrite_on_create = true
  content             = <<-EOT
    * @${local.org}/${each.value.team}
    /.github/ @${local.org}/${each.value.team} @${local.org}/devops
    /platform.yaml @${local.org}/${each.value.team} @${local.org}/devops
    /.trivyignore @${local.org}/${each.value.team} @${local.org}/devops
  EOT

  lifecycle {
    ignore_changes = [content, commit_message]
  }
}

# The rules on main. With factory_rules off (the default) a pull request needs
# one approval and the check ci / ci. With it on, the v3 rules of tl-product-ideas
# docs/v3/cutover.md (C3.12): the checks of the tl-platform workflows, a code
# owner's approval and no other, the merge queue, and trislab-verifier as the
# only bypass actor, in the mode pull_request. Turn it on only after the product's
# adoption pull request has merged (it brings the workflows and the generated
# CODEOWNERS); turned on before, every pull request waits for checks that do not
# exist. Turning it off again is the way back.
resource "github_repository_ruleset" "main" {
  for_each    = local.repos
  name        = "main"
  repository  = github_repository.this[each.key].name
  target      = "branch"
  enforcement = "active"

  conditions {
    ref_name {
      include = ["~DEFAULT_BRANCH"]
      exclude = []
    }
  }

  # Only trislab-verifier (GitHub App id 6287762) may bypass, and only through
  # a pull request: it cannot push to main directly.
  dynamic "bypass_actors" {
    for_each = each.value.factory_rules ? [1] : []
    content {
      actor_id    = local.verifier_app_id
      actor_type  = "Integration"
      bypass_mode = "pull_request"
    }
  }

  rules {
    deletion         = true
    non_fast_forward = true

    pull_request {
      # With the switch on, the code owners' review is the only approval asked.
      required_approving_review_count = each.value.factory_rules ? 0 : 1
      require_code_owner_review       = each.value.factory_rules
    }

    # The job ci of the repository's ci.yml, calling the job ci of app-ci.yml
    # (11-onboarding.md section 4.3); with the switch on, also the checks of the
    # tl-platform workflows, each as <caller job> / <called job>.
    required_status_checks {
      dynamic "required_check" {
        for_each = each.value.factory_rules ? local.factory_checks : ["ci / ci"]
        content {
          context        = required_check.value
          integration_id = 15368 # GitHub Actions
        }
      }
    }

    dynamic "merge_queue" {
      for_each = each.value.factory_rules ? [1] : []
      content {
        # One commit per pull request, titled by it, as release-please reads it.
        # The provider's default would make a merge commit.
        merge_method = "SQUASH"
      }
    }
  }

  lifecycle {
    precondition {
      condition     = !each.value.factory_rules || each.value.template == "tl-product-saas" || each.value.template == "tl-product-webapp"
      error_message = "factory_rules is for a product repository from tl-product-saas or tl-product-webapp, never a website or a worker (cutover C3.12)."
    }
  }

  depends_on = [github_repository_file.codeowners]
}

# Read access to the repository gives the GHCR machine user read access to its
# private images, which the stamps pull with its token (ADR 0026, ADR 0038).
resource "github_repository_collaborator" "ghcr_reader" {
  for_each   = local.repos
  repository = github_repository.this[each.key].name
  username   = "tl-ghcr-reader"
  permission = "pull"
}

# Environment -> app -> caps, as on each app's SizingCaps tag, so ci.yml checks
# platform.yaml with no sign-in (06-stamp-templates.md section 6.5).
resource "github_actions_variable" "sizing_caps" {
  for_each      = local.repos
  repository    = github_repository.this[each.key].name
  variable_name = "SIZING_CAPS"
  value = jsonencode({
    for d in local.deployments : local.stamps[d.stamp].app_environment => {
      for a in d.apps : a.name => {
        cpu          = a.caps.cpu
        memory       = a.caps.memory
        min_replicas = local.stamps[d.stamp].min_replicas
        max_replicas = a.caps.max_replicas
        profiles     = try(a.caps.profiles, null) != null ? a.caps.profiles : [a.profile]
      }
    } if d.repo == each.key
  })
}

# The stamps' federated credentials trust each repository by its numeric ID
# (ADR 0038, Technical details, Repository IDs for the stamps).
resource "github_actions_environment_variable" "app_repo_ids" {
  for_each      = local.lz_repos
  repository    = "tl-cloud-infrastructure"
  environment   = "lz-${each.key}"
  variable_name = "APP_REPO_IDS"
  value         = jsonencode({ for r in each.value : r => github_repository.this[r].repo_id })
}

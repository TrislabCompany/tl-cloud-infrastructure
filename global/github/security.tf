# The security settings of every active product repository, from its creation;
# secret scanning is on the repository itself (repositories.tf). An archived
# product leaves local.repos, so its resources here go with it.
#
# tl-github-plan must be able to read each of them: the apply plans this root
# again and refuses when the two identities read something else. The packages
# secret needs the organization's "Secrets" permission, read for tl-github-plan
# and read and write for tl-github-apply; the rest needs the repository's
# "Administration".

locals {
  # The repositories from these two templates restore the platform's packages
  # and are released by tags.
  package_repos = {
    for repo, r in local.repos : repo => r
    if contains(["tl-product-saas", "tl-product-webapp"], r.template)
  }
}

# Dependabot alerts, so that a weakness in a package is heard of. Its security
# updates are not set here: the factory makes the patches itself.
resource "github_repository_vulnerability_alerts" "this" {
  for_each   = local.repos
  repository = github_repository.this[each.key].name
  enabled    = true
}

# A workflow's own token only reads unless the workflow asks for more, and it
# can't approve a pull request.
resource "github_workflow_repository_permissions" "this" {
  for_each                         = local.repos
  repository                       = github_repository.this[each.key].name
  default_workflow_permissions     = "read"
  can_approve_pull_request_reviews = false
}

# Adds one repository to the organization's secret and leaves the others as they
# are. Never github_actions_organization_secret_repositories: it replaces the
# whole list, and the framework and the starters would lose the secret. The
# secret's value is neither read nor set here.
resource "github_actions_organization_secret_repository" "packages_read" {
  for_each      = local.package_repos
  secret_name   = "PACKAGES_READ_TOKEN"
  repository_id = github_repository.this[each.key].repo_id
}

# As for the sites (pages.tf): a release tag vX.Y.Z is never moved or deleted.
# Making one stays allowed, because factory release does it.
resource "github_repository_ruleset" "release_tags" {
  for_each    = local.package_repos
  name        = "release tags"
  repository  = github_repository.this[each.key].name
  target      = "tag"
  enforcement = "active"

  conditions {
    ref_name {
      include = ["refs/tags/v*"]
      exclude = []
    }
  }

  rules {
    deletion         = true
    update           = true
    non_fast_forward = true
  }
}

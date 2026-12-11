# tl-cloud-infrastructure

> The live infrastructure of the Trislab platform: the platform's own Azure resources, the landing zones, the stamps and the edge, each described by files here and applied by the pipeline from a PR. The modules and stamp templates it pins live in `tl-platform`.

This file is the guide for every AI coding tool (Claude Code, Cursor, Codex, …). `CLAUDE.md` only imports it: edit the conventions here. The platform spec (`docs/spec/v2/`) is git-ignored and is not in a fresh clone, so this file and the skills carry the rules they need. Where the spec is named, ask a member of `devops` for it when you don't have the local copy.

## Role

The same block starts the `AGENTS.md` of every Trislab repository, so an agent in any of them knows where a change belongs.

- **For:** the live cloud of the Trislab platform. Every resource is described by a file here and applied by the pipeline from a PR.
- **Contains:**
  - the registers in `catalog/` (`products.yaml`, `domains.yaml` and the others);
  - the platform's own Azure resources, the landing zones and the stamps, including the sandbox stamps of the starters `tl-product-saas` and `tl-product-webapp`;
  - the Cloudflare edge;
  - the app repositories with their teams, Environments and secrets (`global/github`);
  - the platform spec in `docs/spec/v2/`, which is local and never pushed.
- **Never contains:** app code; reusable modules, stamp templates or app workflows; product plans or decisions; secrets or personal data.
- **A change goes elsewhere when it is:**
  - a reusable module, stamp template, building block or app workflow: `tl-platform`;
  - a framework building block or reusable module: `tl-framework`;
  - starter scaffolding: `tl-product-saas` (not created yet), `tl-product-webapp` or `tl-template-website`;
  - a product's own code: its product repository;
  - a product idea, plan, decision or hand-off plan: `tl-product-ideas` (private).
- **Repositories:** this is the only place a product repository is created, by an onboarding PR and then `/apply`. The exception is the factory repositories (`tl-framework`, `tl-product-saas`, `tl-product-webapp`), which are renamed or created once with `gh`, outside this repository.
- **Released as:** not released. Each PR is applied with `/apply` before it merges.
- **Skills:** `.agents/skills/`, listed under [Skills](#skills).
- **Scripts:** the helpers in `.agents/skills/_shared/` (`ipam.py`, `check-catalog.py`, `check-skills.py`). Each skill names the one it uses.
  - Add a script there when the same kind of work comes back and a script makes it faster and cheaper in tokens. Write none for one-off work.
  - A script prints a summary and the errors, not a dump.

## Repository map

| Path | What | Layer, Environment |
| --- | --- | --- |
| `platform/azure/<root>/` | The platform's own resources: `state`, `governance` (management groups, policy, the allowed regions), `identity` (groups, including `grp-cust-<code>-admins` of every active client tenant, and pipeline identities), `management`, `connectivity` (one `hub-<code>.tf` per region) | `platform`, Environment `platform` |
| `landing-zones/<lz>.yaml` | One file per landing zone. `landing-zones/_root/` calls the `tl-platform` module `landing-zone` once per file, with the file name as the state key | `landingzones`, Environment `landingzones` |
| `stamps/<lz>/<folder>/` | One stamp: `stamp.yaml`, a generated `main.tf` and `.terraform.lock.hcl`, nothing else | `stamps`, Environment `lz-<lz>` |
| `global/edge/` | Cloudflare: zones, the stamps' DNS records, origin certificates, Access applications, redirects, and the Pages projects of the products with `environments` in `catalog/products.yaml` with their hostnames, records and Access applications. `global/edge/records/<zone>/*.yaml` holds the records that are not stamps (mail, verification, sites outside the platform) | `global`, Environment `global` |
| `global/github/` | The app repositories (one per product), their GitHub teams `<tenant>-<product>`, Environments and variables, from `catalog/products.yaml`; for a Pages site also its Cloudflare deploy token, written as the Environments' secret, and its release tag ruleset | `global`, Environment `global` |
| `catalog/` | `regions.yaml`, `ipam.yaml`, `products.yaml` (tenants and their products), `domains.yaml` (domains and `stamp_tenants`), `cloudflare-ips.yaml`: the registers every layer reads | Whichever roots read the changed entry |
| `policy/` | The rego rules the PR's plan runs (`catalog`, `naming`, `regions`, `tags`, `trusted-code`) and their unit tests | — |
| `.github/workflows/`, `.github/scripts/` | The pipeline: plan on every PR, `/apply`, drift, stamp check | — |
| `renovate.json` | Renovate: tl-platform's default preset, plus OpenTofu, the providers and the `tl-platform` modules. A module bump waits on the Dependency Dashboard until a `devops` member ticks it; stamps are never touched, a stamp PR moves them | — |
| `.markdownlint-cli2.jsonc` | The rules for changed Markdown, checked by the plan's `lint markdown` job | — |
| `.agents/skills/` | The skills below; the only place skills are written. `.agents/skills/_shared/` holds the steps and scripts every skill uses | — |
| `.claude/rules/` | The coding rules, loaded by path (below) | — |
| `.claude/skills/` | One pointer per skill, with the same front matter, so that Claude Code lists it | — |

## How a change is applied

- **Every change is a PR** to `main`. The PR's plan runs for each root it touches and posts the plan. The required checks are `plan`, `conftest`, `prowler`, `stamp-check` and `applied`.
- **Apply before merge.** On an approved PR from a branch of this repository, a writer comments `/apply`. The roots are applied layer by layer, each in its Environment. A `devops` member approves each run, and nobody approves their own. When every root is applied, `applied` turns green and the workflow merges the PR.
- **`global/github` is planned again at apply** with the write identity, because the plan identity can't read a repository's merge settings. It is applied only when it changes what the reviewed plan changes (`.github/scripts/same_changes.py`); otherwise re-run the PR's plan.
- **Layer order:**
  1. `platform` (`state` → `governance` → `identity` → `management` → `connectivity`)
  2. `landingzones`
  3. `stamps`
  4. `global` (`edge` → `github`)
  5. `stamps` again, to bind hostnames once `global` has written their records and certificates.
- **One step per PR when an order is needed.** A landing zone comes in one PR and its stamps in a second, because a stamp needs the Environment `lz-<lz>` that the landing zone's apply creates. A PR that depends on another says `Depends on #<n>` in its description, and is re-planned automatically when that one is applied.
- **Rebase before `/apply`** when `main` has changed the PR's roots since its plan. After a rebase, `git diff --stat origin/main...HEAD` lists only the PR's own files; rebuild the branch rather than keep a commit that takes out what another PR now owns ([`_shared/pr.md`](.agents/skills/_shared/pr.md#update-a-pr)).
- **Removing a root** (a stamp folder, a landing zone file) is planned with `-destroy` from `main`'s copy.

## Working in c:\tl

How agent sessions and subagents work across the Trislab repositories (D-49, `c:\tl\tl-product-ideas\docs\decisions\d-49-agent-work-across-repositories.md`, explained in `c:\tl\tl-product-ideas\docs\v1\agents.md#working-in-ctl`). This repository's own rules below still say how to write its code.

**Before you change a file** (every agent, in every session and worktree):

1. Read this `AGENTS.md`.
2. Read each file in `.claude/rules/` whose `paths:` front matter matches a file you will change, and each rule without `paths:`.
3. When the task matches a skill in `.agents/skills/`, read its `SKILL.md` and follow it.
4. Read them from your worktree, not from memory or another repository: each repository has its own.
5. A rule or skill that no longer matches the code is fixed in the same pull request. If another repository has the same rule, say so in the pull request.

**Before you open a pull request,** and before you push to one that is open, run this repository's own precheck in your worktree: `python .github/scripts/precheck.py`. It runs what this repository's CI runs on your changes without building or testing them, Markdown lint included. Fix every failure, also an older one in a file you touched, because CI checks the whole file. Then run this repository's tests. Anything it reports as not run, run another way or name in the pull request. When CI gains or changes a check of this kind, change the precheck in the same pull request.

| Topic | Rule |
| --- | --- |
| Sessions | One orchestrator session per roadmap step, started in `tl-product-ideas` and ended when the step's pull requests are merged. The next step starts a fresh session; its state is in `tl-product-ideas` `docs/v1/factory-handoff.yaml`, set with `handoff-set`. |
| Orchestrator | Plans, starts workers, reviews and records. It never builds code itself, so it stays small. It offers one plan per step, with all of its pull requests, after the open questions are answered in the chat. |
| Workers | One `builder` per pull request, in its own worktree. It reads the target repository's rules and skills as above, uses that repository's scripts, runs the affected tests, pushes and opens the pull request. |
| Reviews | One `reviewer` per pull request, read-only. This repository has no review agents: the reviewer applies the rules of this file and `.claude/rules/`. |
| Models | Sonnet for builders and reviewers, Haiku for searches, Opus only for the orchestrator and hard design questions. Never a `fork` subagent. |
| Machine budget | At most two heavy runs at once: .NET integration tests, Playwright suites, image builds, `docker compose up --build`. Unit tests, lint and type checks run freely. Never repeat a run without an edit in between. |
| Docker | This repository runs no containers locally. |
| Worktrees | One per session and pull request: `c:\tl\<repo>-<topic>` on branch `<topic>`, named for its step or feature and locked while in use: `git worktree add --lock --reason "<topic>: session working" -b <topic> ../<repo>-<topic> origin/main`. The main clone stays on `main`, so parallel waves never switch each other's files. An existing branch or folder belongs to another session: pick another topic, never force it. |
| Cleanup | As soon as the pull request is merged, without being asked: `python c:/tl/tl-product-ideas/scripts/product.py worktrees --remove <your worktree folders>` removes the worktree and its local and GitHub branches and updates `main`. It keeps unmerged commits, changes and other sessions' locked worktrees: report them. Never `rm -rf` a worktree. |
| Status | `python c:/tl/tl-product-ideas/scripts/product.py prs` before every summary and every "status?" answer: the live state of every open pull request, in one table. |
| Waiting | Wait for CI with `gh pr checks <n> --watch` in the background or a monitor, never with `sleep`. |

The user-level agents `builder` and `reviewer` live in `~/.claude/agents/` on each developer machine, so they load from any folder. `~/.claude/settings.json` blocks `fork`.

## Coding rules

The rules for writing code are in `.claude/rules/`. Each has `paths:` front matter, so Claude Code loads it when you touch a matching file; other tools: read the rule before working in that area. Each rule says which check enforces it; the prose is what review has to catch.

| Working on… | Read |
| --- | --- |
| A root, a landing zone file or a stamp: what is hand-written, data-driven `for_each`, layers, tags, pins | `coding-hcl.md` |
| `catalog/`, `landing-zones/*.yaml`, `stamp.yaml`, edge records: the schema in the header, change only by adding | `catalog.md` |
| `policy/`: one package per concern, unit tests, deny messages | `policy.md` |
| The Python helpers in `.agents/skills/_shared/` | `coding-python.md` |
| `.github/`: workflows, pins, permissions, logging in a run, scripts | `workflows.md` |

## Git and review

- Branch from `main` with a short kebab-case topic. One step per PR when an order is needed; a workflow change in its own PR.
- **Worktrees and cleanup** follow [Working in c:\tl](#working-in-ctl): one locked worktree per pull request, removed with its branches as soon as it is merged.
- The PR title is a plain sentence with the lifecycle verb (`Create the landing zone products-prod-neu`), 72 characters or fewer; the body follows `_shared/pr.md`. The workflow merges it after `/apply`.
- A review checks: the plan (no unexpected destroy or replace), the catalog rules, tags, pins, a unit test for each new rego rule, no secrets or personal data. Nobody approves their own.

## Rules

- **The skills write the files and open the PR.** They use the signed-in user's own `gh` and `az`. They never approve, `/apply` or merge: that is a second person in `devops`, by design.
- **Nothing is applied by hand.** No `tofu apply`, `az … create/delete` or portal changes. `az` is used only to read.
- **Workflow changes go in their own PR.** A PR that touches `.github/**` together with a root fails.
- **Generated files are never hand-edited.** A stamp's `main.tf` comes from `tl-platform/stamps/<template>/generate.ps1` at the template's pinned tag.
- **Registers keep their entries.** No entry is removed from `products.yaml` or `regions.yaml`: a tenant and a region are retired (`state: retired`), a product and its repository are archived (`state: archived`). Owner codes, region codes and `-<nn>` numbers are never reused.
- **Ranges.** A range is reserved by being in `catalog/ipam.yaml`, and freed when its entry is deleted. The pools never change without an ADR.
- **No AI attribution.** No `Co-Authored-By:` trailer and no "generated with" line in a commit, PR title or description.
- **The repository is public.** No secrets, no personal data (group members are added by hand in Entra ID), no client contracts or prices.
- **Commit with your Trislab account** (the trislab.com address), never a personal one or another employer's. Check `git config user.email` in a new clone.
- **Decisions during planning.** While spec v2 is being planned, an accepted ADR is edited in place, with its date updated; never write a superseding ADR. A changed decision still needs the owner's yes.
- **Startup phase.** Build only what the pilots need: pick the simplest option that still tests the real process, and list the bigger ones with their cost and the trigger that brings them back (ADR 0054).
- **Writing.** Write "section N", never "§". Name a change set in full (`CS-04-kit-hardening-and-tenant-isolation`), never the bare `CS-04`, in files, commits and PRs.

## Lifecycle verbs

Use these verbs and only these, in files, commits, PRs and answers (spec 03 section 12):

| Object | Start | End |
| --- | --- | --- |
| Region (with its hub) | register | retire (`state: retired`) |
| Landing zone | create | decommission, then cancel (`active` → `decommissioned` → `cancelled`) |
| Subscription | create | cancel |
| Stamp | create | destroy (its folder is deleted) |
| Hostname, DNS record, Environment | create | delete |
| Customer, product (the whole process) | onboard | offboard |
| App repository | create | archive |

*Provision*, *deprovision* and *tear down* are not used. A landing zone is never *retired*, and a stamp is never *removed*.

## Address plan

| Pool | Range | Takes |
| --- | --- | --- |
| Hubs | `10.0.0.0/12`: Azure from `10.0.0.0/13`, GCP from `10.8.0.0/13` | One /20 per region's hub, the next free one in its cloud's half. The hub's `GatewaySubnet` is the /27 at its start |
| Prod | `10.16.0.0/12` | One /20 per prod landing zone, the next free one |
| Sandbox | `10.32.0.0/12` | One /20 per sandbox landing zone, the next free one |
| Stamp | Inside its landing zone's /20 | The lowest free block aligned to its size: a /27 when every app is `Consumption` |

`python .agents/skills/_shared/ipam.py` computes each of these from `catalog/ipam.yaml`.

## Names

| Thing | Form | Example |
| --- | --- | --- |
| Region code | 2–4 lowercase letters and digits, unique across both clouds, not a reserved token | `neu`, `itn`, `euw8` |
| Hub | `vnet-hub-<code>` (Azure), `snet-hub-<code>` (GCP), in `rg-hub-<code>` | `vnet-hub-neu` |
| Landing zone | `<scope>-<envtype>-<region code>[-<nn>]`, where `<scope>` is `products`, `cust-<code>` or `prdt-<code>` and `<envtype>` is `prod` or `sandbox`. `-<nn>` starts at `02` | `products-prod-neu` |
| Experiment landing zone | `exp-<topic>` | `exp-test` |
| Subscription | `sub-<lz>` | `sub-products-prod-neu` |
| Stamp folder | `<product>-<environment>`, `<product>` alone in prod | `corporate-site-dev`, `corporate-site` |
| Stamp code | `<owner code>-<product code>-<environment>[-<nn>]`, where `<owner code>` is `shr` in `products-*` | `shr-web-prod` |
| Default hostname | `<environment>-<product>[-<customer>][-<nn>].trislab.com`, one label below `trislab.com` | `prod-corporate-site.trislab.com` |

Reserved tokens, never a code: `root platform landingzones lz products cust prdt shr prod sandbox sb dev test uat perf demo staging experiment exp global standard regulated experiments decommissioned`.

## Checks before a PR

Run the ones that are installed. The PR's plan runs all of them anyway.

```bash
tofu fmt -check -recursive
python .agents/skills/_shared/check-catalog.py       # the catalog rules, as the plan runs them (needs conftest)
python .agents/skills/_shared/check-skills.py        # every skill has its .claude/skills pointer, with the same front matter
ruff check . && ruff format --check .                 # when a .py file changed (settings in ruff.toml)
python .github/scripts/precheck.py                    # before a pull request: the lint jobs, on what changed
python .github/scripts/check-pins.py                  # when .github/ changed: every uses: pinned by full SHA
conftest verify --policy policy                       # when policy/ changed (needs conftest)
tofu -chdir=<root> init -backend=false && tofu -chdir=<root> validate   # each changed .tf root
```

## Skills

Skills live only in `.agents/skills/<name>/SKILL.md`. When a task matches a skill, read that file and follow it. Claude Code finds skills only in `.claude/skills/`, so each skill also has a pointer `.claude/skills/<name>/SKILL.md`, with the same front matter and a body that sends the agent to the real file. Add one with every new skill; `_shared/check-skills.py` checks the pair. Every skill follows [the shared steps](.agents/skills/_shared/pr.md) and ends with an open PR. The skills that destroy, retire, cancel or delete carry `disable-model-invocation: true`: start one only when the user names it (`/stamp-destroy`), never on your own.

`.claude/settings.json` denies `tofu apply`, `terraform`, the `az` verbs that change resources, merging and approving PRs, and editing a stamp's generated `main.tf` and lock file: the rules above, enforced.

| Skill | Use when |
| --- | --- |
| [`infra-status`](.agents/skills/infra-status/SKILL.md) | Asking what exists: regions, hubs, landing zones, stamps, hostnames, free ranges, open infrastructure PRs. Reads only |
| [`region-register`](.agents/skills/region-register/SKILL.md) | Allowing a new region and building its hub, or building the hub of a region that is registered without one |
| [`region-retire`](.agents/skills/region-retire/SKILL.md) | Deleting a region's hub and retiring the region, once no landing zone uses it |
| [`landing-zone-create`](.agents/skills/landing-zone-create/SKILL.md) | Creating a landing zone (prod, sandbox or experiment) in a region with a hub |
| [`landing-zone-decommission`](.agents/skills/landing-zone-decommission/SKILL.md) | Decommissioning a landing zone with a hold, once its stamps are destroyed |
| [`landing-zone-cancel`](.agents/skills/landing-zone-cancel/SKILL.md) | Cancelling a landing zone after its hold or without one, and the clean-up PR after Azure has deleted the subscription |
| [`stamp-create`](.agents/skills/stamp-create/SKILL.md) | Creating a stamp, with its range, its tenant and its default hostname |
| [`stamp-destroy`](.agents/skills/stamp-destroy/SKILL.md) | Destroying a stamp: its folder, range and tenant |
| [`hostname-create`](.agents/skills/hostname-create/SKILL.md) | Adding a custom hostname to a stamp, including moving a domain's apex from an outside host to a stamp |
| [`hostname-delete`](.agents/skills/hostname-delete/SKILL.md) | Deleting a custom hostname from a stamp |

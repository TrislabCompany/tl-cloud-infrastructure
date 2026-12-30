# Constraints

What every change to the live infrastructure has to stay within. This page only points to the rules and files that hold
the detail; where it disagrees with one of them, they are right.

## Security

- A change is applied only from a reviewed pull request, by a second person: [Rules](../AGENTS.md#rules).
- Workflow permissions and pinned actions: [`workflows.md`](../.claude/rules/workflows.md). A workflow change has its own
  pull request.
- Every plan is judged by the rules in `policy/`: [`policy.md`](../.claude/rules/policy.md).
- The `prowler` check on every pull request: `.github/workflows/pull-request-security-scan.yml`.
- The repository is public: no secrets, client contracts or prices.

## Privacy

- No personal data in the repository; group members are added by hand in Entra ID ([Rules](../AGENTS.md#rules)).

## Cost

- Build only what the pilots need: the simplest option that still tests the real process
  ([Rules](../AGENTS.md#rules)).
- Every landing zone has a monthly budget: `budget.monthly_eur` in its file in `landing-zones/`. A higher budget is a
  decision of a person.

## Performance budgets

None are set here. What an app must reach is decided in the app's repository.

## Accessibility

Not applicable: there is no user interface here.

## Supported versions

| What | Version | Set in |
| --- | --- | --- |
| OpenTofu | 1.13.13 | `.opentofu-version` |
| Providers | Pinned by each lock file | `versions.tf`, `.terraform.lock.hcl` |
| Python in the pipeline | 3.13 | `.github/workflows/` |
| Modules and stamp templates | A release tag of `tl-platform` | Where used |

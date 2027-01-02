# What this repository lets you do

This page is for people who ask for, approve or decide about something in Trislab's cloud. It says what can be done, not how. Every pull request that changes that updates it. How it works is in [architecture](../architecture.md).

Everything the platform runs is described in files here. Nothing is changed by hand in the cloud.

## What can be asked for

| You need | What you get |
| --- | --- |
| A repository for a new product | The repository made from its starter, with its team, rules and alerts about vulnerable packages. A product app's released versions cannot be moved or deleted |
| A website | Hosting on Cloudflare, with its environments and addresses; test environments are closed to outsiders |
| An environment for an app | Its own space to run in, with development, test or production rules |
| A web address | A domain or subdomain, its records and certificate |
| A space for a group of products | A separate part of the cloud with its own access and monthly budget |
| To remove an environment, an address or a group's space | The same way, with the same approvals |

## How a change happens

1. Someone opens a pull request that describes the change.
2. The pipeline shows what would change and checks it against the rules and for security problems.
3. A person approves the pull request and comments `/apply`.
4. A member of the operations team approves each run; nobody approves their own.
5. Once everything is applied, the pull request merges by itself.

Every night the pipeline compares the files with the real cloud and reports differences.

## What it does not hold

- App code: that is in each product's repository.
- The reusable building parts: those are in `tl-platform`.
- Secrets or personal data.

#!/usr/bin/env python3
"""Whether two plans of one root make the same changes. Reads only.

    python .github/scripts/same_changes.py <reviewed.json> <fresh.json>

Both files are `tofu show -json` of a saved plan. shared-apply.yml runs it for
global/github, where it applies a plan made with the apply identity in place of
the reviewed one. Compared: each changed resource and output, its actions, and
the value of every attribute it changes. Not compared: attributes a plan leaves
as they are, which the plan identity may read differently (the merge settings of
a repository, ADR 0038). The plan identity can't read a ruleset's bypass actors
at all, so its plan adds them every time: that addition counts as no change when
the fresh plan shows exactly those actors already in place. Prints addresses and
attribute names, never values.
Exit codes: 0 the same changes, 1 they differ, 2 a file can't be read.
Needs the standard library only.
"""

import argparse
import json
import sys

UNKNOWN = "(known after apply)"
# Attributes the plan identity reads as empty, by resource type.
HIDDEN_FROM_PLAN = {"github_repository_ruleset": ("bypass_actors",)}


def _any_true(value: object) -> bool:
    """Whether an after_unknown value marks anything as unknown."""
    if isinstance(value, dict):
        return any(_any_true(v) for v in value.values())
    if isinstance(value, list):
        return any(_any_true(v) for v in value)
    return value is True


def _attributes(change: dict) -> dict:
    """The attributes a change touches, each with what it goes from and to."""
    before = change.get("before")
    after = change.get("after")
    if change["actions"] == ["delete"]:
        # Everything in `before` goes, merge settings read per identity included:
        # which object is deleted is what counts.
        return {"id": (before or {}).get("id")}
    if not isinstance(before, dict | None) or not isinstance(after, dict | None):
        return {"value": (before, after, change.get("after_unknown"))}
    before = before or {}
    after = after or {}
    unknown = change.get("after_unknown")
    unknown = unknown if isinstance(unknown, dict) else {}
    touched = {}
    for key in set(before) | set(after) | set(unknown):
        if _any_true(unknown.get(key)):
            # The old value of a computed attribute (an etag) may differ by identity.
            touched[key] = (UNKNOWN, after.get(key), unknown[key])
        elif before.get(key) != after.get(key):
            touched[key] = (before.get(key), after.get(key))
    return touched


def changes(plan: dict) -> dict:
    """Address -> what the plan does to it, for everything it changes."""
    found = {}
    for resource in plan.get("resource_changes") or []:
        change = resource["change"]
        moved = resource.get("previous_address")
        importing = change.get("importing")
        if change["actions"] in (["no-op"], ["read"]) and not moved and not importing:
            continue
        address = resource["address"]
        if resource.get("deposed"):
            address = f"{address} (deposed {resource['deposed']})"
        found[address] = {
            "actions": change["actions"],
            "previous_address": moved,
            "importing": importing,
            "attributes": _attributes(change),
        }
    for name, change in (plan.get("output_changes") or {}).items():
        if change["actions"] != ["no-op"]:
            found[f"output.{name}"] = {"actions": change["actions"], "attributes": _attributes(change)}
    return found


def without_hidden(reviewed: dict, fresh: dict) -> dict:
    """The reviewed plan, without its additions of hidden attributes that are already in place."""
    live = {r["address"]: r["change"] for r in fresh.get("resource_changes") or [] if not r.get("deposed")}
    resources = []
    for resource in reviewed.get("resource_changes") or []:
        change = resource["change"]
        now = live.get(resource["address"])
        if change["actions"] == ["update"] and now and not resource.get("deposed"):
            before, after = change["before"], change["after"]
            for name in HIDDEN_FROM_PLAN.get(resource.get("type"), ()):
                if not before.get(name) and after.get(name) and (now.get("before") or {}).get(name) == after[name]:
                    before = {**before, name: after[name]}
            if before != change["before"]:
                change = {**change, "before": before}
                # Nothing is left but computed values, and there is nothing to apply.
                if now["actions"] == ["no-op"] and all(v[0] == UNKNOWN for v in _attributes(change).values()):
                    change = {**change, "actions": ["no-op"]}
                resource = {**resource, "change": change}
        resources.append(resource)
    return {**reviewed, "resource_changes": resources}


def differences(reviewed: dict, fresh: dict) -> list[str]:
    """One line per address whose changes differ; empty when both plans do the same."""
    old, new = changes(without_hidden(reviewed, fresh)), changes(fresh)
    lines = []
    for address in sorted(set(old) | set(new)):
        if address not in new:
            lines.append(f"{address}: in the reviewed plan only")
        elif address not in old:
            lines.append(f"{address}: new, not in the reviewed plan")
        elif old[address] != new[address]:
            a, b = old[address]["attributes"], new[address]["attributes"]
            names = sorted(k for k in set(a) | set(b) if a.get(k) != b.get(k))
            lines.append(f"{address}: differs in {', '.join(names) or 'its actions'}")
    return lines


def main() -> int:
    parser = argparse.ArgumentParser(description="Compare the changes of two plans.")
    parser.add_argument("reviewed")
    parser.add_argument("fresh")
    args = parser.parse_args()
    plans = []
    for path in (args.reviewed, args.fresh):
        try:
            with open(path, encoding="utf-8") as file:
                plans.append(json.load(file))
        except (OSError, ValueError) as error:
            print(f"::error::can't read the plan {path}: {type(error).__name__}", file=sys.stderr)
            return 2
    lines = differences(*plans)
    for line in lines:
        print(f"::error::{line}. Re-run the PR's plan, review it, then /apply", file=sys.stderr)
    if not lines:
        print(f"same changes as the reviewed plan: {len(changes(plans[0]))}")
    return 1 if lines else 0


if __name__ == "__main__":
    sys.exit(main())

#!/usr/bin/env python3
"""Tests of same_changes.py. Run: python -m unittest discover -s .github/scripts"""

import unittest

from same_changes import differences


def repo(actions=("update",), before=None, after=None, unknown=None, name="a", **extra):
    change = {"actions": list(actions), "before": before, "after": after, "after_unknown": unknown or {}}
    return {"address": f'github_repository.this["{name}"]', "change": change, **extra}


def plan(*resources):
    return {"resource_changes": list(resources)}


def issues_on(merge):
    """has_issues turned on, with the merge settings as one identity reads them."""
    return repo(
        before={"has_issues": False, "allow_merge_commit": merge},
        after={"has_issues": True, "allow_merge_commit": merge},
    )


ACTORS = [{"actor_id": 1, "actor_type": "Integration", "bypass_mode": "pull_request"}]


def ruleset(actors_before, queue_before, actions=("update",), actors_after=ACTORS):
    """A ruleset that gets a merge queue and bypass actors, as one identity reads it."""
    change = {
        "actions": list(actions),
        "before": {"bypass_actors": actors_before, "queue": queue_before, "etag": "one"},
        "after": {"bypass_actors": actors_after, "queue": True},
        "after_unknown": {"etag": True},
    }
    if actions == ("no-op",):
        change["after"] = dict(change["before"])
        change["after_unknown"] = {}
    return {"address": 'github_repository_ruleset.main["a"]', "type": "github_repository_ruleset", "change": change}


class SameChanges(unittest.TestCase):
    def test_bypass_actors_already_in_place_are_no_change(self):
        reviewed = plan(ruleset([], False))
        self.assertEqual(differences(reviewed, plan(ruleset(ACTORS, False))), [])
        unapplied = differences(reviewed, plan(ruleset(ACTORS, True, ("no-op",))))
        self.assertIn("reviewed plan only", unapplied[0])
        only_actors = plan(ruleset([], True))
        self.assertEqual(differences(only_actors, plan(ruleset(ACTORS, True, ("no-op",)))), [])

    def test_other_bypass_actors_differ(self):
        others = [{**ACTORS[0], "actor_id": 2}]
        fresh = plan(ruleset(others, False))
        self.assertIn("bypass_actors", differences(plan(ruleset([], False)), fresh)[0])
        self.assertTrue(differences(plan(ruleset([], True)), plan(ruleset(others, True, ("no-op",), others))))

    def test_unchanged_attributes_may_differ_by_identity(self):
        self.assertEqual(differences(plan(issues_on(False)), plan(issues_on(True))), [])

    def test_another_value_differs(self):
        other = repo(before={"has_issues": False}, after={"has_issues": False, "visibility": "private"})
        self.assertIn("has_issues, visibility", differences(plan(issues_on(False)), plan(other))[0])

    def test_extra_and_missing_resources_differ(self):
        two = plan(issues_on(True), repo(("create",), None, {"name": "b"}, name="b"))
        self.assertIn("new, not in", differences(plan(issues_on(False)), two)[0])
        self.assertIn("reviewed plan only", differences(two, plan(issues_on(True)))[0])

    def test_actions_differ(self):
        replace = repo(("delete", "create"), {"has_issues": False}, {"has_issues": True})
        self.assertTrue(differences(plan(issues_on(False)), plan(replace)))

    def test_no_op_and_read_are_ignored(self):
        quiet = plan(repo(("no-op",), {"x": 1}, {"x": 1}), repo(("read",), None, {"x": 2}, name="b"))
        self.assertEqual(differences(quiet, plan()), [])

    def test_move_counts(self):
        moved = repo(("no-op",), {"x": 1}, {"x": 1}, previous_address="github_repository.old")
        self.assertTrue(differences(plan(moved), plan()))

    def test_delete_compares_the_object_not_its_settings(self):
        def gone(merge, ident="a"):
            return plan(repo(("delete",), {"id": ident, "allow_merge_commit": merge}, None))

        self.assertEqual(differences(gone(False), gone(True)), [])
        self.assertTrue(differences(gone(False), gone(True, "other")))

    def test_old_value_of_an_unknown_attribute_is_ignored(self):
        def tagged(etag):
            return plan(repo(before={"etag": etag}, after={}, unknown={"etag": True}))

        self.assertEqual(differences(tagged("one"), tagged("two")), [])

    def test_outputs_count(self):
        out = {"output_changes": {"ids": {"actions": ["update"], "before": 1, "after": 2}}}
        self.assertEqual(differences(out, out), [])
        self.assertTrue(differences(out, plan()))


if __name__ == "__main__":
    unittest.main()

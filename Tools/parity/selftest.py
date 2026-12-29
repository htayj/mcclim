#!/usr/bin/env python3
"""Checks of the comparison rules and of a finished ledger.

Usage: Tools/parity/selftest.py FRANZ-CLIM2-CHECKOUT [LEDGER.json]"""
import json
import os
import sys
import unittest

import ledger
import spec
from compare import lambda_issues

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
FRANZ = None
LEDGER = os.path.join(ROOT, "Documentation/Fork/parity/mechanical/ledger.json")


def issues(wanted, actual, **more):
    return lambda_issues(spec.lambda_facts(spec.read_arglist(wanted)),
                         spec.lambda_facts(spec.read_arglist(actual)), **more)


class Comparison(unittest.TestCase):
    def assert_kinds(self, wanted, actual, breaks, unnamed, adds, **more):
        found = issues(wanted, actual, **more)
        self.assertEqual([bool(part) for part in found], [breaks, unnamed, adds], found)

    def test_equal(self):
        for arglist in ("", "a b", "a &optional b", "a &rest b", "(a &key b) &body c"):
            self.assert_kinds(arglist, arglist, False, False, False)

    def test_rest_with_named_keywords_is_equal(self):
        self.assert_kinds("a &key b", "a &rest args &key b", False, False, False)

    def test_extra_required_argument_breaks(self):
        self.assert_kinds("a b", "a b c", True, False, False)

    def test_missing_optional_argument_breaks(self):
        self.assert_kinds("a &optional b c", "a &optional b", True, False, False)

    def test_added_optional_argument_extends(self):
        self.assert_kinds("a", "a &optional b", False, False, True)

    def test_optional_argument_before_keywords_breaks(self):
        self.assert_kinds("a &key c", "a &optional b &key c", True, False, False)

    def test_missing_keyword_breaks(self):
        self.assert_kinds("a &key b c", "a &key b", True, False, False)

    def test_absorbed_keyword_is_unnamed(self):
        self.assert_kinds("a &key b c", "a &key b &allow-other-keys", False, True, False)
        self.assert_kinds("a &key b", "a &rest args", False, True, False)

    def test_keyword_of_a_method_counts(self):
        self.assert_kinds("a &key b", "a &key &allow-other-keys", False, False, False,
                          extra_keys=["b"])

    def test_optional_names_with_rest_extend(self):
        self.assert_kinds("a b", "&optional a b &rest c", False, False, True)
        self.assert_kinds("a b", "&optional a &rest c", False, True, False)

    def test_nested_list(self):
        self.assert_kinds("(a &key b) &body c", "(a &key) &body c", True, False, False)
        self.assert_kinds("(a) &body c", "a &body c", True, False, False)


class Ledger(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        with open(LEDGER) as stream:
            cls.ledger = json.load(stream)

    def test_every_entry_has_one_known_status_per_side(self):
        entries = self.ledger["entries"]
        wanted = spec.inventory(os.path.join(ROOT, "Documentation/Specification"),
                                os.path.join(FRANZ, "specs"))
        self.assertEqual(len(entries), 1512)
        self.assertEqual([row["id"] for row in entries],
                         [f"{e['file']}:{e['line']}" for e in wanted])
        for row in entries:
            for side in ("mcclim", "franz"):
                self.assertIn(row[side]["status"], self.ledger["statuses"])
                self.assertEqual(row[side]["status"] == "conforms", not row[side]["issues"])

    def test_commented_out_silica_block(self):
        inside = [row for row in self.ledger["entries"] if row["id"].startswith("silica.tex:")
                  and 1867 < int(row["id"].split(":")[1]) < 2112]
        self.assertEqual(len(inside), 20)
        for row in inside:
            self.assertEqual({row[side]["status"] for side in ("mcclim", "franz")},
                             {"not-in-published-text"})

    def test_genera_decides_only_where_mcclim_has_its_arguments(self):
        rows = {}
        for row in self.ledger["entries"]:
            name = f"(setf {row['name']})" if row.get("setf") else row["name"]
            rows.setdefault(name, []).append(row["mcclim"])
        for name in self.ledger["genera_arguments"]:
            with self.subTest(name):
                self.assertTrue({row["status"] for row in rows[name]}
                                & {"genera-agrees", "keywords-unnamed"})
        self.assertNotIn("genera-agrees", {row["franz"]["status"]
                                           for row in self.ledger["entries"]})
        entry = {"name": "medium-draw-rectangles*"}
        tool = ledger.Implementation({}, None, set(), {}, None, (), ledger.GENERA_ARGUMENTS)
        for arglist, same in (("medium position-seq filled", True), ("medium position-seq", False)):
            found = {"lambda": spec.lambda_facts(spec.read_arglist(arglist))}
            self.assertEqual(tool.same_as_genera(entry, found), same)

    def test_additions_are_split_between_genera_and_the_fork(self):
        tool = ledger.Implementation({}, None, set(), {}, None, (), {"f": "a &key b timeout"})
        entry = {"name": "f", "form": spec.read_arglist("a &key b c")}
        for arglist, shared, own in (
                ("a &key b c timeout", ["extra keywords: timeout"], []),
                ("a &key b c timeout x", ["extra keywords: timeout"], ["extra keywords: x"]),
                ("a &key b c x", [], ["extra keywords: x"])):
            found = {"lambda": spec.lambda_facts(spec.read_arglist(arglist))}
            adds = lambda_issues(spec.lambda_facts(entry["form"]), found["lambda"])[2]
            self.assertEqual(tool.shared_with_genera(entry, found, adds), (shared, own))

    def test_arguments_that_genera_leaves_out(self):
        for wanted, genera, arglist, shared, own in (
                ("a b", "a", "a &optional b", ["requires only 1 of 2 arguments"], []),
                ("a", "a b", "a &optional b", ["takes 1 more optional arguments"], []),
                ("a b", "a", "a &optional b c", ["requires only 1 of 2 arguments"],
                 ["takes 1 more optional arguments"])):
            tool = ledger.Implementation({}, None, set(), {}, None, (), {"f": genera})
            entry = {"name": "f", "form": spec.read_arglist(wanted)}
            found = {"lambda": spec.lambda_facts(spec.read_arglist(arglist))}
            adds = lambda_issues(spec.lambda_facts(entry["form"]), found["lambda"])[2]
            self.assertEqual(tool.shared_with_genera(entry, found, adds), (shared, own))

    def test_original_text_decides(self):
        rows = {row["name"]: row for row in self.ledger["entries"]}
        self.assertIn("&optional x-offset", rows["augment-draw-set"]["arglist"])
        self.assertNotIn("x-offset", rows["augment-draw-set"]["edited"]["arglist"])
        self.assertIsNone(rows["standard-frame-manager"]["original_id"])

    def test_keyword_macros_are_expanded(self):
        rows = {row["name"]: row for row in self.ledger["entries"]}
        self.assertIn("ink clipping-region transformation", rows["draw-line"]["arglist"])

    def test_implausible_facts_stop_the_run(self):
        packages = ["clim-internals", *ledger.MCCLIM_PUBLIC]
        symbols = [{"name": f"s{i}", "package": "clim-internals", "function": {},
                    "external_in": ledger.MCCLIM_PUBLIC} for i in range(10)]
        ledger.check_plausible({"packages": packages, "symbols": symbols})
        with self.assertRaises(SystemExit):
            ledger.check_plausible({"packages": ["clim-lisp"], "symbols": symbols})
        for symbol in symbols[:5]:
            del symbol["function"]
        with self.assertRaises(SystemExit):
            ledger.check_plausible({"packages": packages, "symbols": symbols})

    def test_every_export_has_a_row(self):
        counts = self.ledger["export_counts"]["mcclim"]
        self.assertEqual(len(self.ledger["mcclim_exports"]),
                         sum(counts[p] for p in ("clim", "clim-sys", "clim-extensions",
                                                 "clim-backend", "clim-silica")))

    def test_reviewed_stubs_are_still_marked(self):
        marked = self.ledger["text_pass"]["counts"]["mcclim_stub_marker_on_spec_symbol"]
        reviewed = self.ledger["stub_markers_reviewed"]
        self.assertEqual(marked, len(reviewed["stubs"]) + len(reviewed["not_stubs"]))


if __name__ == "__main__":
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    FRANZ = sys.argv.pop(1)
    if len(sys.argv) > 1 and sys.argv[1].endswith(".json"):
        LEDGER = sys.argv.pop(1)
    unittest.main()

#!/usr/bin/env python3
"""Tests for Tools/family/drift.py and Tools/family/manifest.json (Buffy #89).

    python3 tests/test_family_manifest.py

The real manifest is validated against this checkout. The report runs against small local
repositories (Buffy, one consumer, LibGroupBuffs), never the network.
"""
import copy
import io
import json
import os
import shutil
import subprocess
import sys
import tempfile
import unittest

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(ROOT, "Tools", "family"))
import drift  # noqa: E402

ISSUE = "https://github.com/Spotnick2/Buffy/issues/1"
PR = "https://github.com/Spotnick2/Wildly/pull/2"


def run(cwd, *args):
    r = subprocess.run(list(args), cwd=cwd, capture_output=True, text=True)
    if r.returncode != 0:
        raise AssertionError("%s: %s" % (" ".join(args), r.stderr))
    return r.stdout.strip()


def commit(repo, files, msg):
    for path, text in files.items():
        full = os.path.join(repo, path)
        os.makedirs(os.path.dirname(full), exist_ok=True)
        with open(full, "w", encoding="utf-8", newline="\n") as f:
            f.write(text)
    run(repo, "git", "add", "-A")
    run(repo, "git", "commit", "-q", "-m", msg)
    return run(repo, "git", "rev-parse", "HEAD")


def new_repo(path):
    os.makedirs(path)
    run(path, "git", "init", "-q", "-b", "main")
    run(path, "git", "config", "user.email", "t@example.invalid")
    run(path, "git", "config", "user.name", "t")
    run(path, "git", "config", "core.autocrlf", "false")


PKGMETA = """externals:
  Libs/LibGlass-1.0:
    url: https://github.com/Spotnick2/LibGlass
    tag: r13
  Libs/LibGroupBuffs-1.0:
    url: https://github.com/Spotnick2/LibGroupBuffs
    tag: %s
"""


class RealManifest(unittest.TestCase):
    def test_valid(self):
        m = drift.load_json(drift.MANIFEST)
        self.assertEqual(drift.validate(m, ROOT), [])
        if os.path.exists(drift.REVIEWED):
            self.assertEqual(drift.validate_reviewed(drift.load_json(drift.REVIEWED), m), [])

    def test_check_command(self):
        r = subprocess.run([sys.executable, os.path.join(ROOT, "Tools", "family", "drift.py"), "--check"],
                           capture_output=True, text=True)
        self.assertEqual(r.returncode, 0, r.stderr)


class Validate(unittest.TestCase):
    def setUp(self):
        self.m = drift.load_json(drift.MANIFEST)

    def errors(self, mutate):
        m = copy.deepcopy(self.m)
        mutate(m)
        return drift.validate(m, ROOT)

    def test_every_consumer_has_every_capability(self):
        def f(m):
            del m["adoption"]["Wildly"]["restock"]
        self.assertTrue(any("adoption.Wildly.restock: missing" in e for e in self.errors(f)))

    def test_unknown_capability_and_consumer(self):
        def f(m):
            m["adoption"]["Wildly"]["nope"] = {"state": "n/a", "reason": "x"}
            m["adoption"]["Nobody"] = {}
        e = self.errors(f)
        self.assertTrue(any("adoption.Wildly.nope: not a capability" in x for x in e))
        self.assertTrue(any("adoption.Nobody: not a consumer" in x for x in e))

    def test_adopted_needs_pr_and_commit(self):
        def f(m):
            m["adoption"]["Wildly"]["recipe"] = {"state": "adopted", "pr": ISSUE, "commit": "abc"}
        e = self.errors(f)
        self.assertTrue(any("merged PR's link" in x for x in e))
        self.assertTrue(any("full commit" in x for x in e))

    def test_planned_and_excluded_need_an_issue_and_reason(self):
        def f(m):
            m["adoption"]["Wildly"]["restock"] = {"state": "planned"}
            m["adoption"]["Magely"]["restock"] = {"state": "excluded", "issue": ISSUE}
            m["adoption"]["Priestly"]["restock"] = {"state": "n/a"}
        e = self.errors(f)
        self.assertTrue(any("Wildly.restock: planned needs an issue link" in x for x in e))
        self.assertTrue(any("Magely.restock: excluded needs a reason" in x for x in e))
        self.assertTrue(any("Priestly.restock: n/a needs a reason" in x for x in e))

    def test_unknown_state(self):
        def f(m):
            m["adoption"]["Wildly"]["restock"]["state"] = "done"
        self.assertTrue(any("state 'done'" in x for x in self.errors(f)))

    def test_since_must_be_on_this_history(self):
        def f(m):
            m["capabilities"]["restock"]["since"] = "0" * 40
        self.assertTrue(any("restock: since 0000000 is not an ancestor" in x for x in self.errors(f)))

    def test_capability_fields(self):
        def f(m):
            c = m["capabilities"]["restock"]
            c["behaviour"] = ""
            c["pointers"] = []
            c["issue"] = "Buffy#130"
            del c["files"]
            m["capabilities"]["recipe"]["files"] = ["Family/Nope.lua", "Tools/x.sh"]
        e = self.errors(f)
        for want in ("behaviour missing", "pointers missing", "issue must be", "restock: files missing",
                     "Family/Nope.lua isn't in Buffy's HEAD", "'Tools/x.sh' is not a Family/*.lua path"):
            self.assertTrue(any(want in x for x in e), want)

    def test_an_invalid_manifest_is_never_interpreted(self):
        # Codex P3 on #144: a capability set to null is a validation error, and the report
        # must stop there, before any clone, instead of dereferencing it.
        m = copy.deepcopy(self.m)
        m["capabilities"]["restock"] = None
        tmp = tempfile.mkdtemp(prefix="drift-bad-")
        try:
            path = os.path.join(tmp, "m.json")
            with open(path, "w", encoding="utf-8") as f:
                json.dump(m, f)
            old_err = sys.stderr
            sys.stderr = open(os.devnull, "w")
            try:
                code = drift.main(["--manifest", path, "--reviewed", os.path.join(tmp, "r.json"),
                                   "--remote-base", "file:///nonexistent/"])
            finally:
                sys.stderr.close()
                sys.stderr = old_err
            self.assertEqual(code, 1)
        finally:
            shutil.rmtree(tmp, ignore_errors=True)

    def test_check_reports_an_invalid_manifest_before_the_snapshot(self):
        # Codex P3 on #144 (second round): with reviewed.json present, "consumers": null is
        # reported as a manifest error; validate_reviewed() never runs on it.
        m = copy.deepcopy(self.m)
        m["consumers"] = None
        tmp = tempfile.mkdtemp(prefix="drift-bad-")
        try:
            path = os.path.join(tmp, "m.json")
            with open(path, "w", encoding="utf-8") as f:
                json.dump(m, f)
            old_err, err = sys.stderr, io.StringIO()
            sys.stderr = err
            try:
                code = drift.main(["--check", "--manifest", path, "--reviewed", drift.REVIEWED])
            finally:
                sys.stderr = old_err
            self.assertEqual(code, 1)
            self.assertIn("consumers", err.getvalue())
        finally:
            shutil.rmtree(tmp, ignore_errors=True)

    def test_no_value_of_the_wrong_type_raises(self):
        # Codex P3 on #144 (three rounds of one kind): the validator must report, never raise.
        # Every node of the real manifest, in turn, is replaced by each JSON type.
        def paths(node, path=()):
            yield path
            if isinstance(node, dict):
                for k, v in node.items():
                    yield from paths(v, path + (k,))
            elif isinstance(node, list):
                for i, v in enumerate(node):
                    yield from paths(v, path + (i,))
        n = 0
        for path in list(paths(self.m))[1:]:
            for bad in ([], {}, None, 1, True, "", [[]], {"x": []}):
                m = copy.deepcopy(self.m)
                node = m
                for k in path[:-1]:
                    node = node[k]
                node[path[-1]] = bad
                try:
                    drift.validate(m, None)
                except Exception as e:  # noqa: BLE001
                    self.fail("%s = %r raised %s: %s" % ("/".join(map(str, path)), bad, type(e).__name__, e))
                n += 1
        self.assertGreater(n, 500)
        # A non-object manifest, too.
        for bad in ([], None, 1, "x"):
            self.assertEqual(drift.validate(bad, None), ["schema: expected 1"])

    def test_no_snapshot_value_of_the_wrong_type_raises(self):
        r = drift.load_json(drift.REVIEWED)
        self.assertEqual(drift.validate_reviewed(r, self.m), [])

        def paths(node, path=()):
            yield path
            if isinstance(node, dict):
                for k, v in node.items():
                    yield from paths(v, path + (k,))
        n = 0
        for path in list(paths(r))[1:]:
            for bad in ([], {}, None, 1, True, "", [[]]):
                x = copy.deepcopy(r)
                node = x
                for k in path[:-1]:
                    node = node[k]
                node[path[-1]] = bad
                try:
                    drift.validate_reviewed(x, self.m)
                except Exception as e:  # noqa: BLE001
                    self.fail("%s = %r raised %s: %s" % ("/".join(map(str, path)), bad, type(e).__name__, e))
                n += 1
        self.assertGreater(n, 100)
        for bad in ([], None, 1, "x"):
            self.assertEqual(drift.validate_reviewed(bad, self.m), ["reviewed.json: expected an object with repos"])

    def test_list_valued_acceptance_fields_are_reported(self):
        def f(m):
            m["acceptance"][0]["repo"] = []
            m["acceptance"][1]["capability"] = []
        e = self.errors(f)
        self.assertTrue(any("acceptance[0]: repo [] is not Buffy" in x for x in e), e)
        self.assertTrue(any("acceptance[1]: capability [] unknown" in x for x in e), e)

    def test_check_reports_an_unreadable_snapshot(self):
        # Codex P3 on #144 (a512f8d): --check reads reviewed.json through the live report's reader.
        tmp = tempfile.mkdtemp(prefix="drift-bad-")
        try:
            path = os.path.join(tmp, "r.json")
            for broken, want in (("{not json", "reviewed.json: can't be read"),
                                 ("[]", "reviewed.json: expected an object with repos")):
                with open(path, "w", encoding="utf-8") as f:
                    f.write(broken)
                old_err, err = sys.stderr, io.StringIO()
                sys.stderr = err
                try:
                    code = drift.main(["--check", "--reviewed", path])
                finally:
                    sys.stderr = old_err
                self.assertEqual(code, 1)
                self.assertIn(want, err.getvalue())
        finally:
            shutil.rmtree(tmp, ignore_errors=True)

    def test_acceptance_entries(self):
        def f(m):
            m["acceptance"].append({"repo": "Elsewhere", "capability": "x", "state": "done",
                                    "scope": "", "evidence": "run #1"})
        e = self.errors(f)
        for want in ("repo 'Elsewhere'", "capability 'x'", "passed or pending", "scope missing", "evidence must"):
            self.assertTrue(any(want in x for x in e), want)


class Parsing(unittest.TestCase):
    def test_pkgmeta_by_path(self):
        text = PKGMETA % "r49"
        self.assertEqual(drift.pkgmeta_pin(text, "Libs/LibGroupBuffs-1.0"), "tag r49")
        self.assertEqual(drift.pkgmeta_pin(text, "Libs/LibGlass-1.0"), "tag r13")
        self.assertIsNone(drift.pkgmeta_pin(text, "Libs/Other"))

    def test_pin_value_last_line_and_comment(self):
        self.assertEqual(drift.pin_value("sha=a # old\nsha=b  # new\n", "sha"), "b")

    def test_export_files_follow_export_sh(self):
        _, s, f = drift.export_files(["Family/Family.lua", "Family/Druid.lua", "Family/Settings.lua"])
        self.assertTrue(s)
        self.assertEqual(f, ["Family/Family.lua", "Family/Druid.lua", "Family/Settings.lua", "Family/ClassSheet.lua"])
        c, s, f = drift.export_files(["Family/Family.lua", "Family/Mage.lua"])
        self.assertEqual((c, s, f), (["MAGE"], False, ["Family/Family.lua", "Family/Instances.lua", "Family/Mage.lua"]))


class Report(unittest.TestCase):
    """Local repositories under <tmp>/Spotnick2/<name>, fetched as <base>Spotnick2/<name>.git."""

    def setUp(self):
        self.tmp = tempfile.mkdtemp(prefix="drift-test-")
        owner = os.path.join(self.tmp, "Spotnick2")
        self.buffy = os.path.join(owner, "Buffy.git")
        new_repo(self.buffy)
        verifier = "#!/usr/bin/env bash\necho verify\n"
        self.b1 = commit(self.buffy, {"Family/Family.lua": "-- 1\n", "Family/Druid.lua": "-- druid\n",
                                      "Tools/family/verify_family.sh": verifier, ".pkgmeta": PKGMETA % "r49",
                                      "tests/kit.pin": "sha=%s\nbuild=71037\n" % ("a" * 40)}, "b1")
        run(self.buffy, "git", "tag", "v1.0.0")
        self.b2 = commit(self.buffy, {"Family/Mage.lua": "-- mage\n"}, "b2: a file the Druid doesn't carry")
        self.b3 = commit(self.buffy, {"Family/Family.lua": "-- 2\n"}, "b3: Family.lua changes")

        self.wildly = os.path.join(owner, "Wildly.git")
        new_repo(self.wildly)
        pin = "sha=%s\nfiles=Family/Family.lua Family/Druid.lua\n" % self.b1
        self.w1 = commit(self.wildly, {"family.pin": pin, ".pkgmeta": PKGMETA % "r48",
                                       "tests/kit.pin": "sha=%s\nbuild=70959\n" % ("b" * 40)}, "w1")
        # The same tag name as Buffy's, on another history: each repo keeps its own.
        run(self.wildly, "git", "tag", "v1.0.0")
        self.w2 = commit(self.wildly, {"Wildly.lua": "-- 2\n"}, "w2")

        self.lgb = os.path.join(owner, "LibGroupBuffs.git")
        new_repo(self.lgb)
        commit(self.lgb, {"tests/consumers.txt": "# name repo commit classes\n"
                          "Buffy Spotnick2/Buffy %s PRIEST\nWildly Spotnick2/Wildly %s DRUID\n" % (self.b3, self.w1)},
               "consumers")
        self.base = "file:///" + self.tmp.replace("\\", "/").lstrip("/") + "/"
        self.m = {
            "schema": 1,
            "consumers": {"Wildly": {"repo": "Spotnick2/Wildly"}},
            "capabilities": {
                "recipe": {"behaviour": "r", "pointers": ["F.recipes"], "files": ["<class>"],
                           "since": self.b1, "issue": ISSUE},
                "newer": {"behaviour": "n", "pointers": ["F.X"], "files": ["Family/Family.lua"],
                          "since": self.b3, "issue": ISSUE},
            },
            "adoption": {"Wildly": {
                "recipe": {"state": "adopted", "pr": PR, "commit": self.w1},
                "newer": {"state": "planned", "issue": ISSUE},
            }},
            "acceptance": [{"repo": "Wildly", "capability": "recipe", "state": "pending", "scope": "s",
                            "evidence": ISSUE}],
        }

    def tearDown(self):
        shutil.rmtree(self.tmp, ignore_errors=True)

    def report(self, m=None, reviewed=None):
        return drift.report(m or self.m, self.base, reviewed)

    def test_report_three_parts(self):
        lines, bad, incomplete, snap = self.report()
        text = "\n".join(lines)
        self.assertEqual((bad, incomplete), ([], []), text)
        self.assertIn("| Wildly | tag r48 (Buffy: tag r49) | tag r13 | bbbbbbb, build 70959 | %s, behind main by 1 |"
                      % self.w1[:7], text)
        self.assertIn("| Buffy | tag r49 | tag r13 | aaaaaaa, build 71037 | %s, current |" % self.b3[:7], text)
        self.assertIn("family.pin %s, 2 commits behind Buffy main." % self.b1[:7], text)
        self.assertIn("Changed since its pin: Family/Family.lua.", text)
        self.assertIn("bash Tools/family/export.sh ../Wildly DRUID --sha %s" % self.b3, text)
        self.assertIn("| recipe | yes | adopted | %s |" % PR, text)
        self.assertIn("| newer | no: its pin predates %s | planned | %s |" % (self.b3[:7], ISSUE), text)
        # Each repo's own v1.0.0: Buffy's has 2 commits after it, Wildly's 1.
        self.assertIn("| Buffy | v1.0.0 | %s | 2 |" % self.b1[:7], text)
        self.assertIn("| Wildly | v1.0.0 | %s | 1 |" % self.w1[:7], text)
        self.assertEqual(snap["repos"]["Wildly"]["family"], self.b1)
        self.assertEqual(snap["repos"]["Buffy"]["release"], {"tag": "v1.0.0", "commit": self.b1})

    def test_sha_only_advance_needs_no_export(self):
        commit(self.buffy, {"Family/Mage.lua": "-- mage 2\n"}, "b4: only a file the Druid doesn't carry")
        commit(self.wildly, {"family.pin": "sha=%s\nfiles=Family/Family.lua Family/Druid.lua\n" % self.b3}, "w3")
        text = "\n".join(self.report()[0])
        self.assertIn("1 commits behind", text)
        self.assertIn("No file it carries changed since its pin: no export needed.", text)
        self.assertNotIn("export.sh", text)

    def test_a_changed_verifier_needs_an_export(self):
        commit(self.buffy, {"Tools/family/verify_family.sh": "#!/usr/bin/env bash\necho v2\n"}, "b4")
        text = "\n".join(self.report()[0])
        self.assertIn("Tools/family/verify_family.sh", text)

    def test_carried_needs_the_file_too(self):
        # Codex P2 on #144: the pin descends from `since`, but the consumer's export never
        # copied the file the behaviour lives in (a Druid and Family/Instances.lua).
        commit(self.buffy, {"Family/Instances.lua": "-- registry\n"}, "b4: the registry")
        b4 = run(self.buffy, "git", "rev-parse", "HEAD")
        commit(self.wildly, {"family.pin": "sha=%s\nfiles=Family/Family.lua Family/Druid.lua\n" % b4}, "w3")
        m = copy.deepcopy(self.m)
        m["capabilities"]["registry"] = {"behaviour": "i", "pointers": ["F.instances"],
                                         "files": ["Family/Instances.lua"], "since": b4, "issue": ISSUE}
        m["adoption"]["Wildly"]["registry"] = {"state": "n/a", "reason": "no instance list"}
        lines, bad, _, _ = self.report(m)
        text = "\n".join(lines)
        self.assertEqual(bad, [])
        self.assertIn("| registry | no: family.pin doesn't list Family/Instances.lua | n/a |", text)
        self.assertIn("| recipe | yes | adopted |", text)
        m["adoption"]["Wildly"]["registry"] = {"state": "adopted", "pr": PR, "commit": self.w1}
        _, bad, _, _ = self.report(m)
        self.assertTrue(any("registry is adopted, but it isn't carried (family.pin doesn't list" in x
                            for x in bad), bad)

    def test_adopted_before_its_source_is_a_contradiction(self):
        m = copy.deepcopy(self.m)
        m["adoption"]["Wildly"]["newer"] = {"state": "adopted", "pr": PR, "commit": self.w2}
        _, bad, _, _ = self.report(m)
        self.assertTrue(any("newer is adopted, but it isn't carried (its pin predates" in x for x in bad), bad)

    def test_adoption_commit_off_main_is_a_contradiction(self):
        m = copy.deepcopy(self.m)
        m["adoption"]["Wildly"]["recipe"]["commit"] = "c" * 40
        _, bad, _, _ = self.report(m)
        self.assertTrue(any("adoption commit ccccccc is not on its main" in x for x in bad), bad)

    def test_pin_off_buffy_main_is_a_contradiction(self):
        run(self.buffy, "git", "checkout", "-q", "-b", "topic")
        side = commit(self.buffy, {"Family/Family.lua": "-- side\n"}, "side")
        run(self.buffy, "git", "checkout", "-q", "main")
        commit(self.wildly, {"family.pin": "sha=%s\nfiles=Family/Family.lua Family/Druid.lua\n" % side}, "w3")
        _, bad, _, _ = self.report()
        self.assertTrue(any("is not on Buffy's main" in x for x in bad), bad)

    def test_a_missing_repo_is_incomplete_not_a_contradiction(self):
        m = copy.deepcopy(self.m)
        m["consumers"]["Magely"] = {"repo": "Spotnick2/Magely"}
        m["adoption"]["Magely"] = {"recipe": {"state": "n/a", "reason": "x"}, "newer": {"state": "n/a", "reason": "x"}}
        lines, bad, incomplete, snap = self.report(m)
        self.assertEqual(bad, [])
        self.assertTrue(any(x.startswith("Magely: can't clone") for x in incomplete), incomplete)
        self.assertIsNone(snap)
        self.assertIn("## Not read", lines)

    def test_a_missing_buffy_keeps_the_partial_report(self):
        # Codex P2 on #144: with Buffy unreadable, the report of the rest is still written
        # and the run is incomplete (3), not a crash.
        os.rename(self.buffy, self.buffy + ".gone")
        lines, bad, incomplete, snap = self.report()
        text = "\n".join(lines)
        self.assertEqual(bad, [])
        self.assertTrue(any(x.startswith("Buffy: can't clone") for x in incomplete), incomplete)
        self.assertIsNone(snap)
        self.assertIn("| Buffy | unavailable | | | |", text)
        self.assertIn("Buffy unavailable.", text)
        self.assertIn("| Wildly | v1.0.0 | %s | 1 |" % self.w1[:7], text)

    def test_a_broken_snapshot_is_reported_not_compared(self):
        _, _, _, snap = self.report()
        path = os.path.join(self.tmp, "reviewed.json")
        for broken in ("{not json", json.dumps({"repos": {"Buffy": {"main": [], "release": "v1"}}})):
            with open(path, "w", encoding="utf-8") as f:
                f.write(broken)
            lines, bad, incomplete, snap2 = self.report(reviewed=path)
            self.assertIn("Not compared: reviewed.json is invalid (see Contradictions).", "\n".join(lines))
            self.assertTrue(bad and all(x.startswith("reviewed.json:") for x in bad), bad)
            self.assertEqual(incomplete, [])
            self.assertEqual(snap2["repos"].keys(), snap["repos"].keys())   # --snapshot can repair it

    def test_a_buffy_without_main_is_incomplete_not_contradictory(self):
        # Codex P2 on #144 (second round): the clone succeeds, but refs/heads/main is missing.
        # That is an unread Buffy (exit 3), not every `since` off a main that isn't there.
        run(self.buffy, "git", "branch", "-m", "main", "trunk")
        lines, bad, incomplete, snap = self.report()
        self.assertEqual(bad, [], "\n".join(lines))
        self.assertTrue(any(x.startswith("Buffy:") for x in incomplete), incomplete)
        self.assertIsNone(snap)
        self.assertIn("Buffy unavailable.", "\n".join(lines))

    def test_movement_since_the_snapshot(self):
        _, _, _, snap = self.report()
        path = os.path.join(self.tmp, "reviewed.json")
        with open(path, "w", encoding="utf-8") as f:
            json.dump(snap, f)
        self.assertEqual(snap["repos"]["LibGroupBuffs"]["main"], run(self.lgb, "git", "rev-parse", "HEAD"))
        text = "\n".join(self.report(reviewed=path)[0])
        self.assertIn("Nothing moved.", text)
        # Codex P3 on #144: a change to consumers.txt alone moves the library's revision.
        old_lgb = snap["repos"]["LibGroupBuffs"]["main"]
        new_lgb = commit(self.lgb, {"tests/consumers.txt": "# moved\n"}, "consumers moved")
        text = "\n".join(self.report(reviewed=path)[0])
        self.assertIn("LibGroupBuffs main: %s -> %s" % (old_lgb[:7], new_lgb[:7]), text)
        w3 = commit(self.wildly, {"family.pin": "sha=%s\nfiles=Family/Family.lua Family/Druid.lua\n" % self.b3}, "w3")
        text = "\n".join(self.report(reviewed=path)[0])
        self.assertIn("Wildly main: %s -> %s" % (self.w2[:7], w3[:7]), text)
        self.assertIn("Wildly family: %s -> %s" % (self.b1[:7], self.b3[:7]), text)

    def test_exit_codes(self):
        path = os.path.join(self.tmp, "m.json")
        with open(path, "w", encoding="utf-8") as f:
            json.dump(self.m, f)
        args = ["--manifest", path, "--reviewed", os.path.join(self.tmp, "r.json"), "--remote-base", self.base]
        devnull = open(os.devnull, "w")
        old = sys.stdout
        sys.stdout = devnull
        try:
            self.assertEqual(drift.main(args), 0)
            self.m["adoption"]["Wildly"]["newer"] = {"state": "adopted", "pr": PR, "commit": self.w2}
            with open(path, "w", encoding="utf-8") as f:
                json.dump(self.m, f)
            self.assertEqual(drift.main(args), 1)
            self.m["consumers"]["Magely"] = {"repo": "Spotnick2/Magely"}
            self.m["adoption"]["Wildly"]["newer"] = {"state": "planned", "issue": ISSUE}
            self.m["adoption"]["Magely"] = {"recipe": {"state": "n/a", "reason": "x"},
                                            "newer": {"state": "n/a", "reason": "x"}}
            with open(path, "w", encoding="utf-8") as f:
                json.dump(self.m, f)
            self.assertEqual(drift.main(args + ["--snapshot"]), 3)
            self.assertFalse(os.path.exists(os.path.join(self.tmp, "r.json")))
        finally:
            sys.stdout = old
            devnull.close()


if __name__ == "__main__":
    unittest.main(verbosity=1)

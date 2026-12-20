#!/usr/bin/env python3
"""drift.py - The family's drift report, and the check of its manifest (Buffy #89).

    python3 Tools/family/drift.py                    the report (reads every repo's main)
    python3 Tools/family/drift.py --summary FILE     ...also appended to FILE (CI's job summary)
    python3 Tools/family/drift.py --snapshot         ...and writes Tools/family/reviewed.json
    python3 Tools/family/drift.py --check            the manifest only, offline, against this checkout

docs/FAMILY.md, "The family manifest", explains it. Tools/family/manifest.json records what the
repos can't tell: each consumer's adoption of each shared behaviour, the in-game acceptance and
approved exceptions. Everything else is read live, at one commit of each repo's main: family.pin,
the .pkgmeta library pins, tests/kit.pin, the latest stable release tag, and LibGroupBuffs'
tests/consumers.txt (the host commits its candidate CI tests). reviewed.json holds the revisions
reviewed last; movement since then is information, never a failure.

The report has three parts, kept apart on purpose: library compatibility, source adoption (what
Family/ revision a consumer carries, and which behaviours its adapter uses) and live acceptance.
A green library comparison proves nothing about the other two.

Each repository is cloned into its own scratch repository (blobless, full history), so two
addons' tags of the same name never meet. Exit status: 0 no contradiction; 1 a contradiction
(the manifest disagrees with the repos, or a manifest error); 3 incomplete (a repository
couldn't be read: the report holds what could); 2 usage. Lag alone never fails.
"""
import argparse
import datetime
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
MANIFEST = os.path.join(HERE, "manifest.json")
REVIEWED = os.path.join(HERE, "reviewed.json")
BUFFY_REPO = "Spotnick2/Buffy"
LIBRARY_REPO = "Spotnick2/LibGroupBuffs"

HEX40 = re.compile(r"^[0-9a-f]{40}$")
LINK = re.compile(r"^https://github\.com/Spotnick2/[A-Za-z0-9_.-]+/(issues|pull)/\d+(#[A-Za-z0-9_-]+)?$")
PR_LINK = re.compile(r"^https://github\.com/Spotnick2/[A-Za-z0-9_.-]+/pull/\d+$")
BLOB = re.compile(r"^https://github\.com/Spotnick2/[A-Za-z0-9_.-]+/blob/[0-9a-f]{40}/[^\s#]+(#[A-Za-z0-9_-]+)?$")
STABLE = re.compile(r"^v(\d+)\.(\d+)\.(\d+)$")
STATES = ("adopted", "planned", "excluded", "n/a")
CLASS_FILES = {"PRIEST": "Family/Priest.lua", "MAGE": "Family/Mage.lua", "DRUID": "Family/Druid.lua"}
LIBS = (("LibGroupBuffs", "Libs/LibGroupBuffs-1.0"), ("LibGlass", "Libs/LibGlass-1.0"))
VERIFIER = "Tools/family/verify_family.sh"
CLASS_TOKEN = "<class>"   # in a capability's files: the consumer's own class recipe


class Incomplete(Exception):
    """A repository or a file in it couldn't be read."""


def git(repo, *args, check=True):
    r = subprocess.run(["git", "-C", repo, *args], capture_output=True, text=True,
                       encoding="utf-8", errors="replace")
    if check and r.returncode != 0:
        raise Incomplete("git %s: %s" % (" ".join(args), r.stderr.strip() or r.returncode))
    return r.stdout if check else (r.returncode, r.stdout)


def is_ancestor(repo, a, b):
    code, _ = git(repo, "merge-base", "--is-ancestor", a, b, check=False)
    return code == 0


def has_commit(repo, sha):
    code, _ = git(repo, "cat-file", "-e", sha + "^{commit}", check=False)
    return code == 0


# --- the manifest --------------------------------------------------------------------------

def load_json(path):
    with open(path, encoding="utf-8") as f:
        return json.load(f)


def validate(m, buffy_git):
    """The manifest's own rules, offline. buffy_git: a repository holding Buffy's history,
    for each capability's `since`. Returns a list of errors."""
    errs = []
    if not isinstance(m, dict) or m.get("schema") != 1:
        return ["schema: expected 1"]
    consumers = m.get("consumers")
    caps = m.get("capabilities")
    if not isinstance(consumers, dict) or not consumers:
        errs.append("consumers: none")
        consumers = {}
    if not isinstance(caps, dict) or not caps:
        errs.append("capabilities: none")
        caps = {}
    for name, c in consumers.items():
        if not isinstance(c, dict) or not re.match(r"^Spotnick2/[A-Za-z0-9_.-]+$", str(c.get("repo", ""))):
            errs.append("consumers.%s: repo must be Spotnick2/<name>" % name)
    for cid, c in caps.items():
        where = "capabilities.%s" % cid
        if not isinstance(c, dict):
            errs.append(where + ": not an object")
            continue
        if not isinstance(c.get("behaviour"), str) or not c["behaviour"].strip():
            errs.append(where + ": behaviour missing")
        if not isinstance(c.get("pointers"), list) or not c["pointers"]:
            errs.append(where + ": pointers missing")
        elif not all(isinstance(p, str) and p.strip() for p in c["pointers"]):
            errs.append(where + ": pointers must be names")
        files = c.get("files")
        if not isinstance(files, list) or not files:
            errs.append(where + ": files missing (the Family/ files a consumer must carry, or <class>)")
        else:
            for f in files:
                if f == CLASS_TOKEN:
                    continue
                if not isinstance(f, str) or not re.match(r"^Family/[A-Za-z]+\.lua$", f):
                    errs.append(where + ": files: %r is not a Family/*.lua path or %s" % (f, CLASS_TOKEN))
                elif buffy_git and git(buffy_git, "cat-file", "-e", "HEAD:" + f, check=False)[0] != 0:
                    errs.append(where + ": files: %s isn't in Buffy's HEAD" % f)
        if not LINK.match(str(c.get("issue", ""))):
            errs.append(where + ": issue must be a GitHub issue or PR link")
        since = str(c.get("since", ""))
        if not HEX40.match(since):
            errs.append(where + ": since must be a full commit")
        elif buffy_git and not is_ancestor(buffy_git, since, "HEAD"):
            errs.append(where + ": since %s is not an ancestor of Buffy's HEAD" % since[:7])
    adoption = m.get("adoption")
    if not isinstance(adoption, dict):
        errs.append("adoption: missing")
        adoption = {}
    for name in adoption:
        if name not in consumers:
            errs.append("adoption.%s: not a consumer" % name)
    for name in consumers:
        row = adoption.get(name)
        if not isinstance(row, dict):
            errs.append("adoption.%s: missing" % name)
            continue
        for cid in row:
            if cid not in caps:
                errs.append("adoption.%s.%s: not a capability" % (name, cid))
        for cid in caps:
            e = row.get(cid)
            where = "adoption.%s.%s" % (name, cid)
            if not isinstance(e, dict):
                errs.append(where + ": missing (adopted, planned, excluded or n/a)")
                continue
            state = e.get("state")
            if not isinstance(state, str) or state not in STATES:
                errs.append(where + ": state %r is not one of %s" % (state, ", ".join(STATES)))
                continue
            if state == "adopted":
                if not PR_LINK.match(str(e.get("pr", ""))):
                    errs.append(where + ": adopted needs the merged PR's link")
                if not HEX40.match(str(e.get("commit", ""))):
                    errs.append(where + ": adopted needs the consumer's full commit")
            elif state in ("planned", "excluded"):
                if not LINK.match(str(e.get("issue", ""))):
                    errs.append(where + ": %s needs an issue link" % state)
                if "pr" in e and not PR_LINK.match(str(e["pr"])):
                    errs.append(where + ": pr is not a PR link")
            if state in ("excluded", "n/a") and not str(e.get("reason", "")).strip():
                errs.append(where + ": %s needs a reason" % state)
    repos = set(consumers) | {"Buffy"}
    acc = m.get("acceptance")
    if not isinstance(acc, list):
        errs.append("acceptance: must be a list")
        acc = []
    for i, a in enumerate(acc):
        where = "acceptance[%d]" % i
        if not isinstance(a, dict):
            errs.append(where + ": not an object")
            continue
        # A value is type-checked before any set or dict lookup: a list there would raise.
        if not isinstance(a.get("repo"), str) or a["repo"] not in repos:
            errs.append(where + ": repo %r is not Buffy or a consumer" % a.get("repo"))
        if not isinstance(a.get("capability"), str) or a["capability"] not in caps:
            errs.append(where + ": capability %r unknown" % a.get("capability"))
        if not isinstance(a.get("state"), str) or a["state"] not in ("passed", "pending"):
            errs.append(where + ": state must be passed or pending")
        if not str(a.get("scope", "")).strip():
            errs.append(where + ": scope missing")
        ev = str(a.get("evidence", ""))
        if not (LINK.match(ev) or BLOB.match(ev)):
            errs.append(where + ": evidence must be an issue, PR or pinned-file link")
    return errs


def validate_reviewed(r, m):
    """reviewed.json's shape, against a manifest validate() accepted. Returns a list of errors;
    like validate(), it reports a value of the wrong type and never raises on it."""
    if not isinstance(r, dict) or not isinstance(r.get("repos"), dict):
        return ["reviewed.json: expected an object with repos"]
    errs = []
    repos = ["Buffy"] + list(m.get("consumers", {}))
    for name in repos:
        e = r["repos"].get(name)
        if not isinstance(e, dict):
            errs.append("reviewed.json: %s missing" % name)
            continue
        if not HEX40.match(str(e.get("main", ""))):
            errs.append("reviewed.json: %s.main is not a full commit" % name)
        if name != "Buffy" and not HEX40.match(str(e.get("family", ""))):
            errs.append("reviewed.json: %s.family is not a full commit" % name)
        rel = e.get("release")
        if not isinstance(rel, dict) or not isinstance(rel.get("tag"), (str, type(None))):
            errs.append("reviewed.json: %s.release must be {tag, commit}" % name)
    lgb = r["repos"].get("LibGroupBuffs")
    if not isinstance(lgb, dict) or not HEX40.match(str(lgb.get("main", ""))):
        errs.append("reviewed.json: LibGroupBuffs.main (the consumers.txt revision) is not a full commit")
    return errs


def read_reviewed(path, m):
    """Reads and checks reviewed.json: (snapshot or None, errors). One reader for --check and
    the live report, so neither raises on a file that is missing a field or isn't JSON."""
    if not path or not os.path.exists(path):
        return None, []
    try:
        r = load_json(path)
    except (OSError, ValueError) as e:
        return None, ["reviewed.json: can't be read: %s" % e]
    errs = validate_reviewed(r, m)
    return (None if errs else r), errs


# --- reading the repositories --------------------------------------------------------------

def clone(work, name, url):
    """A blobless bare clone of one repository, in its own folder: its tags stay its own."""
    dest = os.path.join(work, name)
    r = subprocess.run(["git", "clone", "-q", "--bare", "--filter=blob:none", url, dest],
                       capture_output=True, text=True)
    if r.returncode != 0:
        raise Incomplete("can't clone %s: %s" % (url, r.stderr.strip()))
    return dest


def show(repo, sha, path):
    code, out = git(repo, "show", "%s:%s" % (sha, path), check=False)
    return out if code == 0 else None


def pin_value(text, key):
    """tests/kit.pin and family.pin: a trailing ' # comment' is dropped, the LAST line counts."""
    val = None
    for line in text.splitlines():
        line = re.sub(r"\s+#.*$", "", line).strip()
        mt = re.match(r"^%s\s*=\s*(.*)$" % re.escape(key), line)
        if mt:
            val = mt.group(1).strip()
    return val


def pkgmeta_pin(text, path):
    """'tag r49' for an external, from .pkgmeta's YAML block under `path:`."""
    lines = text.splitlines()
    for i, line in enumerate(lines):
        if line.strip() == path + ":":
            indent = len(line) - len(line.lstrip())
            for nxt in lines[i + 1:]:
                if not nxt.strip() or nxt.lstrip().startswith("#"):
                    continue
                if len(nxt) - len(nxt.lstrip()) <= indent:
                    break
                mt = re.match(r"^\s*(tag|commit|branch)\s*:\s*(\S+)", nxt)
                if mt:
                    return "%s %s" % (mt.group(1), mt.group(2))
    return None


def release(repo, sha):
    tags = git(repo, "tag", "--merged", sha, "--list", "v*").split()
    stable = [t for t in tags if STABLE.match(t)]
    if not stable:
        return {"tag": None, "commit": None, "since": int(git(repo, "rev-list", "--count", sha).strip())}
    tag = max(stable, key=lambda t: tuple(int(x) for x in STABLE.match(t).groups()))
    target = git(repo, "rev-parse", tag + "^{commit}").strip()
    ahead = int(git(repo, "rev-list", "--count", "%s..%s" % (target, sha)).strip())
    return {"tag": tag, "commit": target, "since": ahead}


def read_repo(repo, sha, consumer):
    """What one repository says about itself at one commit."""
    info = {"main": sha, "release": release(repo, sha), "libs": {}, "kit": None}
    pkg = show(repo, sha, ".pkgmeta")
    for lib, path in LIBS:
        info["libs"][lib] = pkgmeta_pin(pkg, path) if pkg else None
    kit = show(repo, sha, "tests/kit.pin")
    if kit:
        info["kit"] = {"sha": pin_value(kit, "sha"), "build": pin_value(kit, "build")}
    if consumer:
        pin = show(repo, sha, "family.pin")
        if pin is None:
            raise Incomplete("no family.pin at %s" % sha[:7])
        info["family"] = pin_value(pin, "sha")
        info["files"] = (pin_value(pin, "files") or "").split()
    return info


def export_files(files):
    """The files export.sh would write for the classes and --settings a pin implies."""
    classes = [c for c, f in CLASS_FILES.items() if f in files]
    settings = "Family/Settings.lua" in files
    out = ["Family/Family.lua"]
    instanced = any(c in classes for c in ("PRIEST", "MAGE"))
    if instanced:
        out.append("Family/Instances.lua")
    out += [CLASS_FILES[c] for c in ("DRUID", "PRIEST", "MAGE") if c in classes]
    if settings:
        out += ["Family/Settings.lua", "Family/ClassSheet.lua"]
        if instanced:
            out.append("Family/InstancePicker.lua")
    return classes, settings, out


def blob(repo, sha, path):
    out = git(repo, "ls-tree", sha, "--", path).split()
    return out[2] if len(out) >= 3 else None


def carried_by(buffy, c, pin, files):
    """Does a consumer carry a behaviour: its pin contains the behaviour's `since`, AND its
    family.pin lists every file the behaviour needs. Ancestry alone isn't enough: a Druid's
    pin can descend from the instance registry without carrying Family/Instances.lua."""
    since = c.get("since", "")
    if not (HEX40.match(since) and has_commit(buffy, since) and is_ancestor(buffy, since, pin)):
        return False, "its pin predates %s" % short(since)
    for f in c.get("files", []):
        if f == CLASS_TOKEN:
            if not any(cf in files for cf in CLASS_FILES.values()):
                return False, "it carries no class recipe"
        elif f not in files:
            return False, "family.pin doesn't list %s" % f
    return True, ""


def consumers_txt(text):
    rows = {}
    for line in text.splitlines():
        line = line.split("#", 1)[0].split()
        if len(line) >= 3 and HEX40.match(line[2]):
            rows[line[0]] = {"repo": line[1], "commit": line[2]}
    return rows


# --- the report ----------------------------------------------------------------------------

def short(sha):
    return sha[:7] if sha else "none"


def report(m, base, snapshot_path=None):
    """Returns (lines, contradictions, incomplete, snapshot)."""
    out, bad, incomplete = [], [], []
    work = tempfile.mkdtemp(prefix="family-drift-")
    try:
        names = {"Buffy": BUFFY_REPO}
        names.update({n: c["repo"] for n, c in m["consumers"].items()})
        names["LibGroupBuffs"] = LIBRARY_REPO
        repos, state = {}, {}
        for name, slug in names.items():
            try:
                repos[name] = clone(work, name, base + slug + ".git")
                sha = git(repos[name], "rev-parse", "refs/heads/main").strip()
                if name != "LibGroupBuffs":
                    state[name] = read_repo(repos[name], sha, name != "Buffy")
                else:
                    state[name] = {"main": sha}
            except Incomplete as e:
                incomplete.append("%s: %s" % (name, e))
        # Buffy counts as read only once its main resolved: a clone without refs/heads/main is
        # incomplete (exit 3), never a list of contradictions against a main that isn't there.
        b = state.get("Buffy")
        buffy = repos["Buffy"] if b else None
        if buffy:
            for e in validate(m, None):
                bad.append("manifest: " + e)
            for cid, c in m["capabilities"].items():
                if HEX40.match(c.get("since", "")) and not is_ancestor(buffy, c["since"], b["main"]):
                    bad.append("manifest: capabilities.%s.since %s is not on Buffy's main" % (cid, c["since"][:7]))
        consumers = [n for n in m["consumers"] if n in state]

        out.append("# Family drift report")
        out.append("")
        out.append("Read %s UTC. Buffy main %s." % (
            datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%d %H:%M"),
            short(b["main"]) if b else "unavailable"))
        out.append("")

        # 1. Library compatibility
        out.append("## 1. Library compatibility")
        out.append("")
        out.append("A pin difference is only a pin difference. consumers.txt names the host commit LibGroupBuffs' "
                   "candidate CI tests; it doesn't say the current host passes.")
        out.append("")
        out.append("| Repo | LibGroupBuffs | LibGlass | WowTestKit | consumers.txt commit vs main |")
        out.append("|---|---|---|---|---|")
        tested = {}
        lgb = repos.get("LibGroupBuffs")
        if lgb and "LibGroupBuffs" in state:
            text = show(lgb, state["LibGroupBuffs"]["main"], "tests/consumers.txt")
            if text is None:
                incomplete.append("LibGroupBuffs: no tests/consumers.txt")
            else:
                tested = consumers_txt(text)
        for name in ["Buffy"] + consumers:
            s = state.get(name)
            if not s:
                out.append("| %s | unavailable | | | |" % name)
                continue
            cells = []
            for lib, _ in LIBS:
                v = s["libs"].get(lib) or "none"
                if name != "Buffy" and b and v != b["libs"].get(lib):
                    v += " (Buffy: %s)" % (b["libs"].get(lib) or "none")
                cells.append(v)
            kit = s["kit"]
            cells.append("%s, build %s" % (short(kit["sha"]), kit["build"]) if kit else "none")
            t = tested.get(name)
            if not lgb:
                cells.append("unavailable")
            elif not t:
                cells.append("not listed")
            elif t["commit"] == s["main"]:
                cells.append("%s, current" % short(t["commit"]))
            elif not has_commit(repos[name], t["commit"]):
                cells.append("%s, unavailable (not in %s's history)" % (short(t["commit"]), name))
            elif is_ancestor(repos[name], t["commit"], s["main"]):
                n = git(repos[name], "rev-list", "--count", "%s..%s" % (t["commit"], s["main"])).strip()
                cells.append("%s, behind main by %s" % (short(t["commit"]), n))
            else:
                cells.append("%s, diverged from main" % short(t["commit"]))
            out.append("| %s | %s |" % (name, " | ".join(cells)))
        out.append("")

        # 2. Source adoption
        out.append("## 2. Source adoption")
        out.append("")
        for name in consumers:
            s = state[name]
            pin = s["family"]
            out.append("### %s" % name)
            out.append("")
            if not buffy or not b:
                out.append("Buffy unavailable.")
                out.append("")
                continue
            if not pin or not HEX40.match(pin) or not has_commit(buffy, pin):
                bad.append("%s: family.pin sha %r isn't a Buffy commit" % (name, pin))
                out.append("family.pin sha %r isn't a Buffy commit." % pin)
                out.append("")
                continue
            if not is_ancestor(buffy, pin, b["main"]):
                bad.append("%s: family.pin %s is not on Buffy's main" % (name, short(pin)))
            behind = git(buffy, "rev-list", "--count", "%s..%s" % (pin, b["main"])).strip()
            classes, settings, want = export_files(s["files"])
            changed = []
            if sorted(want) != sorted(s["files"]):
                changed.append("the file list (%s)" % " ".join(sorted(set(want) ^ set(s["files"]))))
            for f in sorted(set(want) | set(s["files"])) + [VERIFIER]:
                if blob(buffy, pin, f) != blob(buffy, b["main"], f):
                    changed.append(f)
            out.append("family.pin %s, %s commits behind Buffy main." % (short(pin), behind))
            if changed:
                cmd = "bash Tools/family/export.sh ../%s %s%s --sha %s" % (
                    m["consumers"][name]["repo"].split("/", 1)[1], " ".join(classes),
                    " --settings" if settings else "", b["main"])
                out.append("Changed since its pin: %s. The update PR starts with:" % ", ".join(changed))
                out.append("")
                out.append("    " + cmd)
            elif behind != "0":
                out.append("No file it carries changed since its pin: no export needed.")
            out.append("")
            out.append("| Behaviour | Carried | State | Link |")
            out.append("|---|---|---|---|")
            for cid, c in m["capabilities"].items():
                e = m["adoption"].get(name, {}).get(cid, {})
                carried, why = carried_by(buffy, c, pin, s["files"])
                st = e.get("state", "missing")
                link = e.get("pr") if st == "adopted" else (e.get("pr") or e.get("issue") or e.get("reason", ""))
                if st == "adopted":
                    if not carried:
                        bad.append("%s: %s is adopted, but it isn't carried (%s)" % (name, cid, why))
                    commit = e.get("commit", "")
                    if not has_commit(repos[name], commit) or not is_ancestor(repos[name], commit, s["main"]):
                        bad.append("%s: %s's adoption commit %s is not on its main" % (name, cid, short(commit)))
                out.append("| %s | %s | %s | %s |" % (cid, "yes" if carried else "no: " + why, st, link))
            out.append("")

        # 3. Live acceptance
        out.append("## 3. Live acceptance")
        out.append("")
        out.append("Only an in-game check counts. An offline run or a merged PR is not acceptance.")
        out.append("")
        out.append("| Repo | Behaviour | State | Scope | Evidence |")
        out.append("|---|---|---|---|---|")
        for a in m.get("acceptance", []):
            out.append("| %s | %s | %s | %s | %s |" % (a.get("repo"), a.get("capability"), a.get("state"),
                                                     a.get("scope"), a.get("evidence")))
        out.append("")
        out.append("| Repo | Latest release | Its commit | Commits on main since |")
        out.append("|---|---|---|---|")
        for name in [n for n in ["Buffy"] + consumers if n in state]:
            r = state[name]["release"]
            out.append("| %s | %s | %s | %s |" % (name, r["tag"] or "none", short(r["commit"]), r["since"]))
        out.append("")

        # Movement since the reviewed snapshot
        snap = {"read": datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%d"), "repos": {}}
        # LibGroupBuffs' main: the revision whose tests/consumers.txt part 1 compared against.
        if "LibGroupBuffs" in state:
            snap["repos"]["LibGroupBuffs"] = {"main": state["LibGroupBuffs"]["main"]}
        for name in [n for n in ["Buffy"] + consumers if n in state]:
            s = state[name]
            e = {"main": s["main"], "release": {"tag": s["release"]["tag"], "commit": s["release"]["commit"]},
                 "libs": s["libs"], "kit": s["kit"]}
            if name != "Buffy":
                e["family"] = s["family"]
            snap["repos"][name] = e
        old, old_errs = read_reviewed(snapshot_path, m)
        if old_errs:
            # A broken snapshot is reported, never compared; --snapshot can still rewrite it.
            bad += old_errs
            out.append("## Since the reviewed snapshot")
            out.append("")
            out.append("Not compared: reviewed.json is invalid (see Contradictions).")
            out.append("")
        elif old is not None:
            out.append("## Since the reviewed snapshot (%s)" % old.get("read", "?"))
            out.append("")
            moved = []
            for name, e in snap["repos"].items():
                o = old.get("repos", {}).get(name)
                if o is None:
                    moved.append("%s: not in the snapshot" % name)
                    continue
                for k in ("main", "family"):
                    if e.get(k) != o.get(k):
                        moved.append("%s %s: %s -> %s" % (name, k, short(o.get(k)), short(e.get(k))))
                if name == "LibGroupBuffs":
                    continue
                if e["release"] != o.get("release"):
                    moved.append("%s release: %s -> %s" % (name, o["release"].get("tag"),
                                                           e["release"]["tag"]))
                if e["libs"] != o.get("libs"):
                    moved.append("%s libraries: %s -> %s" % (name, o.get("libs"), e["libs"]))
                if e["kit"] != o.get("kit"):
                    moved.append("%s kit: %s -> %s" % (name, o.get("kit"), e["kit"]))
            out += ["- " + x for x in moved] or ["Nothing moved."]
            out.append("")

        if bad:
            out.append("## Contradictions")
            out.append("")
            out += ["- " + x for x in bad]
            out.append("")
        if incomplete:
            out.append("## Not read")
            out.append("")
            out += ["- " + x for x in incomplete]
            out.append("")
        return out, bad, incomplete, (snap if not incomplete else None)
    finally:
        shutil.rmtree(work, ignore_errors=True)


def main(argv=None):
    ap = argparse.ArgumentParser(description=__doc__.split("\n", 1)[0])
    ap.add_argument("--manifest", default=MANIFEST)
    ap.add_argument("--reviewed", default=REVIEWED)
    ap.add_argument("--check", action="store_true", help="validate the manifest offline, against this checkout")
    ap.add_argument("--snapshot", action="store_true", help="write the revisions read to --reviewed")
    ap.add_argument("--summary", help="also append the report to this file")
    ap.add_argument("--remote-base", default="https://github.com/",
                    help="where owner/repo.git is fetched from (tests use a local folder)")
    args = ap.parse_args(argv)
    try:
        m = load_json(args.manifest)
    except (OSError, ValueError) as e:
        print("drift: can't read %s: %s" % (args.manifest, e), file=sys.stderr)
        return 1
    if args.check:
        top = git(HERE, "rev-parse", "--show-toplevel").strip()
        errs = validate(m, top)
        # The snapshot is checked against the manifest, so only against a valid one.
        if not errs:
            errs += read_reviewed(args.reviewed, m)[1]
        for e in errs:
            print("drift --check: " + e, file=sys.stderr)
        if not errs:
            print("drift --check: the manifest is valid (%d consumers, %d behaviours)" % (
                len(m["consumers"]), len(m["capabilities"])))
        return 1 if errs else 0
    # A manifest the validator rejects is never interpreted: exit 1 before any clone.
    errs = validate(m, None)
    if errs:
        for e in errs:
            print("drift: manifest: " + e, file=sys.stderr)
        return 1
    lines, bad, incomplete, snap = report(m, args.remote_base, args.reviewed)
    text = "\n".join(lines) + "\n"
    sys.stdout.write(text)
    if args.summary:
        with open(args.summary, "a", encoding="utf-8") as f:
            f.write(text)
    if args.snapshot:
        if snap is None:
            print("drift: not every repository was read; reviewed.json left unchanged", file=sys.stderr)
        else:
            with open(args.reviewed, "w", encoding="utf-8", newline="\n") as f:
                json.dump(snap, f, indent=2)
                f.write("\n")
            print("drift: wrote %s" % args.reviewed, file=sys.stderr)
    if bad:
        return 1
    return 3 if incomplete else 0


if __name__ == "__main__":
    sys.exit(main())

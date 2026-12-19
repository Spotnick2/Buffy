#!/usr/bin/env bash
# tests/test_family_tools.sh - Tools/family/export.sh and verify_family.sh against
# throwaway repositories: a Buffy with a remote (main and a topic branch) and a
# standalone. No network.  bash tests/test_family_tools.sh
set -uo pipefail

here=$(cd "$(dirname "$0")/.." && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
pass=0; failed=0
ok()   { pass=$((pass + 1)); }
bad()  { failed=$((failed + 1)); echo "  FAIL: $*"; }
g()    { git -c user.name=t -c user.email=t@t -c init.defaultBranch=main -c core.autocrlf=false "$@"; }

# Buffy: its remote is a bare repository, as GitHub is.
g init -q --bare "$work/buffy.git"
g init -q "$work/buffy"
mkdir -p "$work/buffy/Family" "$work/buffy/Tools/family"
printf '## Interface: 16001\n' > "$work/buffy/Buffy.toc"
printf 'local _, ns = ...\n' > "$work/buffy/Family/Family.lua"
printf 'local _, ns = ...\n-- druid\n' > "$work/buffy/Family/Druid.lua"
cp "$here/Tools/family/verify_family.sh" "$here/Tools/family/export.sh" "$work/buffy/Tools/family/"
g -C "$work/buffy" add -A && g -C "$work/buffy" commit -qm main1
g -C "$work/buffy" remote add origin "$work/buffy.git"
g -C "$work/buffy" push -q origin main
main1=$(g -C "$work/buffy" rev-parse HEAD)
# A topic branch whose Family/ blobs are identical to main's: only another file changes.
g -C "$work/buffy" switch -q -c topic
printf 'x\n' > "$work/buffy/README.md"
g -C "$work/buffy" add -A && g -C "$work/buffy" commit -qm topic
g -C "$work/buffy" push -q origin topic
topic=$(g -C "$work/buffy" rev-parse HEAD)
g -C "$work/buffy" switch -q main

# The standalone.
g init -q "$work/wildly"
printf '## Interface: 16001\n' > "$work/wildly/Wildly.toc"
printf 'Family/*.lua text eol=lf\n' > "$work/wildly/.gitattributes"
mkdir -p "$work/wildly/Family"
printf 'stale\n' > "$work/wildly/Family/Old.lua"
g -C "$work/wildly" add -A && g -C "$work/wildly" commit -qm base

export BUFFY_REPO="$work/buffy.git"
export_() { (cd "$work/buffy" && bash Tools/family/export.sh "$@") >"$work/out" 2>&1; }
verify() { bash "$work/wildly/tests/verify_family.sh" "$work/wildly" >"$work/out" 2>&1; }
commit() { g -C "$work/wildly" add -A >/dev/null && g -C "$work/wildly" commit -qm "$1" >/dev/null; }
expect_fail() { # <label> <pattern>
    if verify; then bad "$1: verify passed"; else
        grep -q "$2" "$work/out" && ok || bad "$1: wrong reason: $(cat "$work/out")"; fi
}

# 1. Export, commit, verify.
if export_ "$work/wildly" DRUID; then ok; else bad "export failed: $(cat "$work/out")"; fi
[ ! -e "$work/wildly/Family/Old.lua" ] && ok || bad "export left a stale Family/ file"
cmp -s "$work/wildly/Family/Druid.lua" "$work/buffy/Family/Druid.lua" && ok || bad "exported bytes differ"
grep -q "^sha=$main1\$" "$work/wildly/family.pin" && ok || bad "pin sha"
grep -q "^files=Family/Family.lua Family/Druid.lua\$" "$work/wildly/family.pin" && ok || bad "pin files"
commit export
good=$(g -C "$work/wildly" rev-parse HEAD)
if verify; then ok; else bad "verify failed on a clean export: $(cat "$work/out")"; fi
reset() { g -C "$work/wildly" reset -q --hard "$good"; }

# 2. Edited file.
printf '\n-- local edit\n' >> "$work/wildly/Family/Druid.lua"; commit edit
expect_fail "edited" "doesn't match"; reset
# 3. Missing file.
g -C "$work/wildly" rm -q Family/Druid.lua; commit missing
expect_fail "missing" "doesn't match"; reset
# 4. Extra file.
printf 'x\n' > "$work/wildly/Family/Extra.lua"; commit extra
expect_fail "extra" "doesn't match"; reset
# 5. A sha that can't be fetched.
sed -i.bak "s/^sha=.*/sha=0123456789abcdef0123456789abcdef01234567/" "$work/wildly/family.pin"; commit unfetchable
expect_fail "unfetchable" "can't be fetched"; reset
# 6. A fetchable sha off main, whose Family/ blobs match.
sed -i.bak "s/^sha=.*/sha=$topic/" "$work/wildly/family.pin"; commit offmain
expect_fail "off main" "not on Buffy's main"; reset
# 7. A malformed pin.
sed -i.bak "s/^sha=.*/sha=${main1:0:7}/" "$work/wildly/family.pin"; commit short
expect_fail "short sha" "40 lowercase hex"; reset
sed -i.bak "s#^files=.*#files=Family/Family.lua ../Druid.lua#" "$work/wildly/family.pin"; commit badpath
expect_fail "bad path" "not a Family"; reset
# 8. Uncommitted edits aren't what CI sees: the check reads HEAD.
printf '\n-- not committed\n' >> "$work/wildly/Family/Druid.lua"
if verify; then ok; else bad "verify read the working tree, not HEAD"; fi; reset
# 8b. The pin too: a committed bad pin fixed only in the working tree still fails,
# and a good committed pin broken only in the working tree still passes.
cp "$work/wildly/family.pin" "$work/pin.good"
sed -i.bak "s/^sha=.*/sha=${main1:0:7}/" "$work/wildly/family.pin"; commit badpin
cp "$work/pin.good" "$work/wildly/family.pin"
expect_fail "committed bad pin, fixed in the working tree" "40 lowercase hex"; reset
sed -i.bak "s/^sha=.*/sha=${main1:0:7}/" "$work/wildly/family.pin"
if verify; then ok; else bad "verify read the working-tree pin, not HEAD's: $(cat "$work/out")"; fi; reset

# 9. export refuses a sha off main, and a class Buffy hasn't moved yet.
if export_ "$work/wildly" DRUID --sha "$topic"; then bad "export took an off-main sha"
else grep -q "not on Buffy's main" "$work/out" && ok || bad "export off-main reason: $(cat "$work/out")"; fi
if export_ "$work/wildly" MAGE; then bad "export took a class with no Family/ file"
else grep -q "no Family/Mage.lua" "$work/out" && ok || bad "export missing-class reason: $(cat "$work/out")"; fi

# 10. export refuses Buffy as the destination: this checkout, and another worktree
# of it. An uncommitted edit to Buffy's own Family/ survives.
printf '\n-- uncommitted in Buffy\n' >> "$work/buffy/Family/Druid.lua"
cp "$work/buffy/Family/Druid.lua" "$work/druid.edited"
if export_ . DRUID; then bad "export wrote into Buffy itself"
else grep -q "is Buffy itself" "$work/out" && ok || bad "export into Buffy reason: $(cat "$work/out")"; fi
cmp -s "$work/buffy/Family/Druid.lua" "$work/druid.edited" && [ ! -e "$work/buffy/family.pin" ] && ok \
    || bad "export into Buffy changed its files"
g -C "$work/buffy" checkout -q -- Family/Druid.lua
g -C "$work/buffy" worktree add -q --detach "$work/buffy-wt"
if export_ "$work/buffy-wt" DRUID; then bad "export wrote into a Buffy worktree"
else grep -q "is Buffy itself" "$work/out" && ok || bad "export into a Buffy worktree reason: $(cat "$work/out")"; fi

# 11. From a single-branch clone tracking a topic branch, export still pins main:
# a plain `fetch origin main` would leave origin/main missing there.
g clone -q --single-branch -b topic "$work/buffy.git" "$work/buffy-sb"
if (cd "$work/buffy-sb" && bash Tools/family/export.sh "$work/wildly" DRUID) >"$work/out" 2>&1; then
    grep -q "^sha=$main1\$" "$work/wildly/family.pin" && ok || bad "single-branch export pinned $(grep '^sha=' "$work/wildly/family.pin")"
else bad "single-branch export failed: $(cat "$work/out")"; fi
reset

# 12. Priest and Mage carry the instance registry (#87), once, right after
# Family.lua; a Druid-only export doesn't. A Buffy whose main has no registry
# is refused for Priest or Mage.
printf 'local _, ns = ...\n-- priest\n' > "$work/buffy/Family/Priest.lua"
printf 'local _, ns = ...\n-- mage\n' > "$work/buffy/Family/Mage.lua"
g -C "$work/buffy" add -A && g -C "$work/buffy" commit -qm "priest and mage" && g -C "$work/buffy" push -q origin main
if export_ "$work/wildly" MAGE; then bad "export took Mage without Family/Instances.lua"
else grep -q "no Family/Instances.lua" "$work/out" && ok || bad "missing-registry reason: $(cat "$work/out")"; fi
printf 'local _, ns = ...\n-- instances\n' > "$work/buffy/Family/Instances.lua"
g -C "$work/buffy" add -A && g -C "$work/buffy" commit -qm "instances" && g -C "$work/buffy" push -q origin main
g init -q "$work/magely"
printf '## Interface: 16001\n' > "$work/magely/Magely.toc"
printf 'Family/*.lua text eol=lf\n' > "$work/magely/.gitattributes"
g -C "$work/magely" add -A && g -C "$work/magely" commit -qm base
if export_ "$work/magely" PRIEST MAGE; then ok; else bad "Priest and Mage export failed: $(cat "$work/out")"; fi
grep -q "^files=Family/Family.lua Family/Instances.lua Family/Priest.lua Family/Mage.lua\$" "$work/magely/family.pin" \
    && ok || bad "Priest and Mage pin files: $(grep '^files=' "$work/magely/family.pin")"
cmp -s "$work/magely/Family/Instances.lua" "$work/buffy/Family/Instances.lua" && ok || bad "registry bytes differ"
g -C "$work/magely" add -A >/dev/null && g -C "$work/magely" commit -qm export >/dev/null
if bash "$work/magely/tests/verify_family.sh" "$work/magely" >"$work/out" 2>&1; then ok
else bad "verify failed on the Priest and Mage export: $(cat "$work/out")"; fi
if export_ "$work/wildly" DRUID; then
    grep -q "^files=Family/Family.lua Family/Druid.lua\$" "$work/wildly/family.pin" && [ ! -e "$work/wildly/Family/Instances.lua" ] \
        && ok || bad "Druid export took the registry: $(grep '^files=' "$work/wildly/family.pin")"
else bad "Druid export failed: $(cat "$work/out")"; fi

# 13. --settings (#127): the shared settings layer after the recipes, in Buffy's TOC
# order. InstancePicker.lua only with Priest or Mage. Refused while Buffy's main
# lacks a file; a re-export without it removes the files.
if export_ "$work/magely" MAGE --settings; then bad "export took --settings with no settings files on main"
else grep -q "no Family/Settings.lua (--settings)" "$work/out" && ok || bad "missing-settings reason: $(cat "$work/out")"; fi
for f in Settings ClassSheet InstancePicker; do printf 'local _, ns = ...\n-- %s\n' "$f" > "$work/buffy/Family/$f.lua"; done
g -C "$work/buffy" add -A && g -C "$work/buffy" commit -qm "settings layer" && g -C "$work/buffy" push -q origin main
if export_ "$work/magely" PRIEST MAGE --settings; then ok; else bad "Priest and Mage --settings export failed: $(cat "$work/out")"; fi
grep -q "^files=Family/Family.lua Family/Instances.lua Family/Priest.lua Family/Mage.lua Family/Settings.lua Family/ClassSheet.lua Family/InstancePicker.lua\$" "$work/magely/family.pin" \
    && ok || bad "Priest and Mage --settings pin files: $(grep '^files=' "$work/magely/family.pin")"
for f in Settings ClassSheet InstancePicker; do
    cmp -s "$work/magely/Family/$f.lua" "$work/buffy/Family/$f.lua" && ok || bad "$f.lua bytes differ"
done
g -C "$work/magely" add -A >/dev/null && g -C "$work/magely" commit -qm "export settings" >/dev/null
if bash "$work/magely/tests/verify_family.sh" "$work/magely" >"$work/out" 2>&1; then ok
else bad "verify failed on the --settings export: $(cat "$work/out")"; fi
# Each class alone too (Codex P3 on #129): Mage and Priest each take the registry and
# the picker exactly once, in order.
for cls in MAGE PRIEST; do
    case "$cls" in MAGE) rec=Mage ;; PRIEST) rec=Priest ;; esac
    if export_ "$work/magely" "$cls" --settings; then
        grep -q "^files=Family/Family.lua Family/Instances.lua Family/$rec.lua Family/Settings.lua Family/ClassSheet.lua Family/InstancePicker.lua\$" "$work/magely/family.pin" \
            && ok || bad "$cls --settings pin files: $(grep '^files=' "$work/magely/family.pin")"
    else bad "$cls --settings export failed: $(cat "$work/out")"; fi
done
if export_ "$work/wildly" DRUID --settings; then
    grep -q "^files=Family/Family.lua Family/Druid.lua Family/Settings.lua Family/ClassSheet.lua\$" "$work/wildly/family.pin" \
        && [ ! -e "$work/wildly/Family/InstancePicker.lua" ] && [ ! -e "$work/wildly/Family/Instances.lua" ] \
        && ok || bad "Druid --settings export: $(grep '^files=' "$work/wildly/family.pin")"
else bad "Druid --settings export failed: $(cat "$work/out")"; fi
if export_ "$work/magely" PRIEST MAGE; then
    grep -q "^files=Family/Family.lua Family/Instances.lua Family/Priest.lua Family/Mage.lua\$" "$work/magely/family.pin" \
        && [ ! -e "$work/magely/Family/Settings.lua" ] && [ ! -e "$work/magely/Family/ClassSheet.lua" ] \
        && [ ! -e "$work/magely/Family/InstancePicker.lua" ] && ok \
        || bad "re-export without --settings kept them: $(ls "$work/magely/Family")"
    g -C "$work/magely" add -A >/dev/null && g -C "$work/magely" commit -qm "drop settings" >/dev/null
    bash "$work/magely/tests/verify_family.sh" "$work/magely" >"$work/out" 2>&1 && ok \
        || bad "verify failed after dropping --settings: $(cat "$work/out")"
else bad "re-export without --settings failed: $(cat "$work/out")"; fi

echo "-- test_family_tools.sh family tools: $pass passed, $failed failed"
[ "$failed" -eq 0 ]

#!/usr/bin/env bash
# export.sh - Copy Buffy's Family/ files into a standalone, at one commit on Buffy's main.
# (docs/FAMILY.md, #86.) The only way a standalone's Family/ changes.
#
#   bash Tools/family/export.sh <standalone-root> <CLASS>... [--settings] [--sha <sha>]
#   bash Tools/family/export.sh ../Wildly DRUID
#   bash Tools/family/export.sh ../Magely MAGE --settings
#
# Run from Buffy's repository. It:
#   * resolves the sha (default: origin/main after a fetch) and refuses one that
#     isn't on Buffy's main;
#   * writes Family/Family.lua and Family/<Class>.lua for each CLASS, plus
#     Family/Instances.lua (the instance registry, #87) once when PRIEST or MAGE
#     is among them, as the committed blobs at that sha (LF, byte for byte);
#   * with --settings (#127), the shared settings layer too: Family/Settings.lua
#     and Family/ClassSheet.lua, plus Family/InstancePicker.lua when PRIEST or
#     MAGE is among the classes (a Druid has no instance list). Without it, a
#     re-export removes them, as any file the export doesn't name;
#   * removes any other Family/*.lua in the standalone;
#   * writes family.pin (sha=, files=) and tests/verify_family.sh, the checker the
#     standalone's CI runs, from the same sha.
# It commits nothing: the standalone's own PR reviews the change. BUFFY_REMOTE
# overrides the remote that holds main (default origin).
set -euo pipefail

usage() { echo "usage: bash Tools/family/export.sh <standalone-root> <CLASS>... [--settings] [--sha <sha>]" >&2; exit 2; }
fail() { echo "export: $*" >&2; exit 1; }

[ $# -ge 2 ] || usage
dest="$1"; shift
sha=""
settings=0
classes=()
while [ $# -gt 0 ]; do
    case "$1" in
        --sha) [ $# -ge 2 ] || usage; sha="$2"; shift 2 ;;
        --settings) settings=1; shift ;;
        DRUID|PRIEST|MAGE) classes+=("$1"); shift ;;
        *) fail "unknown class or option: $1 (DRUID, PRIEST, MAGE)" ;;
    esac
done
[ ${#classes[@]} -gt 0 ] || usage
[ -d "$dest" ] || fail "no directory $dest"
[ -f "$dest/family.pin" ] || [ -n "$(ls "$dest"/*.toc 2>/dev/null)" ] || fail "$dest has no TOC: not an addon root"

buffy=$(git rev-parse --show-toplevel)
[ -f "$buffy/Buffy.toc" ] || fail "run this from Buffy's repository"
# Never into Buffy: its own Family/ is the source, and an export would overwrite
# uncommitted edits there and remove the classes not named. Refuse this checkout
# (or a folder in it) and any other Buffy checkout or worktree.
dest_top=$(git -C "$dest" rev-parse --show-toplevel 2>/dev/null || true)
if [ -f "$dest/Buffy.toc" ] \
    || { [ -n "$dest_top" ] && [ "$(cd "$dest_top" && pwd -P)" = "$(cd "$buffy" && pwd -P)" ]; }; then
    fail "$dest is Buffy itself: export writes into a standalone (Priestly, Magely, Wildly)"
fi
remote="${BUFFY_REMOTE:-origin}"
# An explicit destination: a single-branch clone tracking a topic branch would
# otherwise fetch main into FETCH_HEAD only, and leave $remote/main absent or stale.
git -C "$buffy" fetch -q "$remote" "+refs/heads/main:refs/remotes/$remote/main" || fail "can't fetch $remote main"
main=$(git -C "$buffy" rev-parse "refs/remotes/$remote/main")
if [ -z "$sha" ]; then sha="$main"; fi
sha=$(git -C "$buffy" rev-parse --verify -q "$sha^{commit}") || fail "no commit $sha in Buffy"
git -C "$buffy" merge-base --is-ancestor "$sha" "$main" || fail "$sha is not on Buffy's main"

class_files=""
for c in "${classes[@]}"; do
    case "$c" in
        DRUID) f="Family/Druid.lua" ;;
        PRIEST) f="Family/Priest.lua" ;;
        MAGE) f="Family/Mage.lua" ;;
    esac
    git -C "$buffy" cat-file -e "$sha:$f" 2>/dev/null || fail "Buffy at ${sha:0:7} has no $f (not moved to Family/ yet)"
    class_files="$class_files $f"
done
files="Family/Family.lua"
# The instance registry, once, right after Family.lua: the classes with
# instance lists build them from it (#87). Not for a Druid-only export.
case " ${classes[*]} " in
    *" PRIEST "*|*" MAGE "*)
        git -C "$buffy" cat-file -e "$sha:Family/Instances.lua" 2>/dev/null \
            || fail "Buffy at ${sha:0:7} has no Family/Instances.lua"
        files="$files Family/Instances.lua" ;;
esac
files="$files$class_files"
# The settings layer after the recipes, in Buffy's TOC order: it reads a
# recipe's data only when a page is built.
if [ "$settings" = 1 ]; then
    settings_files="Family/Settings.lua Family/ClassSheet.lua"
    case " ${classes[*]} " in
        *" PRIEST "*|*" MAGE "*) settings_files="$settings_files Family/InstancePicker.lua" ;;
    esac
    for f in $settings_files; do
        git -C "$buffy" cat-file -e "$sha:$f" 2>/dev/null || fail "Buffy at ${sha:0:7} has no $f (--settings)"
    done
    files="$files $settings_files"
fi
git -C "$buffy" cat-file -e "$sha:Tools/family/verify_family.sh" 2>/dev/null \
    || fail "Buffy at ${sha:0:7} has no Tools/family/verify_family.sh"

mkdir -p "$dest/Family" "$dest/tests"
for old in "$dest"/Family/*.lua; do
    [ -e "$old" ] || continue
    case " $files " in *" Family/$(basename "$old") "*) ;; *) rm -f "$old"; echo "removed Family/$(basename "$old")" ;; esac
done
for f in $files; do
    git -C "$buffy" cat-file blob "$sha:$f" > "$dest/$f"
done
git -C "$buffy" cat-file blob "$sha:Tools/family/verify_family.sh" > "$dest/tests/verify_family.sh"
cat > "$dest/family.pin" <<EOF
# Buffy's Family/ files this repository carries (Buffy docs/FAMILY.md).
# Written by Buffy's Tools/family/export.sh: never edit by hand, nor the files it names.
sha=$sha
files=$files
EOF
echo "exported Buffy ${sha:0:7} to $dest: $files, family.pin, tests/verify_family.sh"
echo "the standalone's TOC must list: $files (Family/Family.lua first)"

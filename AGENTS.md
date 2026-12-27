# Buffy agent instructions

Buffy combines Priestly, Wildly, and Magely for WoW: Forever 1.60.1, Interface 16001.
Author: Spotnick. CurseForge project: 1760483. Lua 5.1 only; Vanilla content on Retail APIs.

## Architecture

- **Buffy leads the addon family** (Priestly, Magely, Wildly): [docs/FAMILY.md](docs/FAMILY.md) is
  the ownership decision (#85). Class behaviour and the common host policy are authored here
  first, in `Family/`, which Priestly, Magely and Wildly hold as a pinned, verified copy
  (`Tools/family/manifest.json` records what each adopted). A class fix found in a standalone is
  filed or made here. A class's data and rules stay
  in its recipe, its restock and preview-footer data included (`C.restock`,
  `C.previewFooterItems`). Buffy's own controls and their integration (the test preview, the
  merchant purchase itself, Personal buffs #92) stay outside `Family/`; what a vendor visit buys
  is planned by the shared `F.PlanRestock`. `Family/` files never create or
  write an addon-owned global or saved variables. Calling the client's API (`UnitExists`,
  `UnitGroupRolesAssigned`) is fine.
- BuffyCompat.lua is the only library bootstrap and reporter. It requires the LibGroupBuffs minor `NEEDS_MINOR` names, which equals the `.pkgmeta` pin's tag (tests/test_manifest.lua checks it).
- Family/Druid.lua (#86), Family/Mage.lua (Magely #92) and Family/Priest.lua (priestly #151) contain definitions, defaults, instance
  recommendations, targeting rules, spec appearance, and reagent data adapted from the original
  addons. Family/Instances.lua (#87) is the instance registry both instance lists are built from:
  a stable `key` (the saved choice's key, never changed), an optional display `label`, and the
  `mapID` matched against `GetInstanceInfo()`'s 8th value.
  Family/ files are factories registered in the addon's private table (Family/Family.lua,
  `F.API`); BuffyFamily.lua builds Buffy's host (`Get`, `IsBuffEnabled`, `API`, `title`,
  `ReadAura`, `WantsOpen`, `UnknownInstance`), checks the recipes and rules it uses exist, and
  fills `B.classes` from them, under the rule on globals and saved variables in the first bullet
  (docs/FAMILY.md). Family/Family.lua also holds the shared visibility rule (`F.ShowRule`, which
  `B.IsVisible` calls; it includes the battleground setting a class names in `C.bgKeys`, the
  Priest's `shadowInBG`), the reopen gate (`F.AuraMayReopen`, #96) and what an aura change
  means for the window (`F.AuraAction`, #128; the host contract is in docs/FAMILY.md, "Host
  events"). There is no `Classes/`
  folder any more: every supported class is a recipe.
- Buffy.lua selects one class at ADDON_LOADED, creates exactly one engine/UI/visibility
  controller for supported classes, and owns the event dispatcher and /buffy command.
- BuffyConfig.lua owns every saved write. BuffyAccountDB.classes stores profiles by class
  token, including learned durations. BuffyDB stores per-character position and visibility.
  Do not import or write PriestlyDB, WildlyDB, or MagelyDB.
- The settings (#116):
  - **Shared with the standalones** (`docs/FAMILY.md`, "The shared settings layer"):
    `Family/Settings.lua` holds the widgets (a column, a bordered panel of rows, checkbox,
    dropdown, slider, button, a locked row for a setting another addon manages, and a page).
    `Family/ClassSheet.lua` builds a class's Buffs sheet from its recipe's data, and
    `Family/InstancePicker.lua` is the instance dialog. Like every `Family/` file, they read
    only their `host`: no `Buffy`, no saved variable, no frame name.
  - **BuffyOptions.lua** is Buffy's adapter. It holds:
    - the host (`Get`, `SetConfig`, `SetInstance`, `Stores`, `title`, `scope`, `icon`);
    - the overview page;
    - the class sheet's page;
    - the registration: "Buffy", then "<Class> buffs" (only the current class's sheet: it
      reads the character's spells), then "Casting & Reagents", then "Window". Each is its own canvas, and none
      redirects with `Settings.OpenToCategory`, which wipes pending changes;
    - `B.OpenConfig`, in place with `SettingsPanel:SelectCategory` when Settings is open.
  - **BuffyOptionsSheets.lua** builds Buffy's own pages: Casting & Reagents (the group-buff
    choice as radio cards, text-only example clicks from the recipe's `C.groupReagent()`, vendor
    restocking; it reads no unit or aura and never casts or buys) and Window, with its picture of
    the window (Buffy's own textures from `B.ui:Appearance()`, never the library's window, no
    secure frame).
- BuffyAppearance.lua asks GlassUI.Suite API 1 after saved variables load, before creating
  material. Theme/look changes require reload. Never mutate LibGroupBuffs' shared material.
- Buff engine, aura handling, secure click mappings, UI, and visibility policy belong in
  LibGroupBuffs. Do not copy its implementation into Buffy.

## Client evidence and safety

Read ../References/Docs/PORTING-TBC-TO-FOREVER.md before touching an unfamiliar API. Use the
newest ../References/Forever/api/forever-api-<version>.<build>.md (70532 at initialization).
The dump proves API presence, not rendering, taint safety, or persistence. Check Blizzard's
shipped code in ../wow-ui-source and measurements in ../Priestly/docs/FOREVER-PROBE.md.
Owner acceptance covers Priest, Mage, and Druid Mark of the Wild; see docs/ACCEPTANCE.md.
A new client build with the same Interface is not a re-check: Buffy records and announces no
build (#72), and a name that build's API diff removed or changed comes as its own issue. Only an
Interface bump re-runs the in-game checks (docs/ACCEPTANCE.md, "At an Interface bump"). Keep each
finding's build beside the finding, and never claim a measurement from offline tests or general
acceptance feedback.

All moved APIs go through Buffy.API at call time. Never capture library implementation
functions: LibStub upgrades in place. Aura secrecy can throw on comparisons; keep raw aura
handling in the library. Never move, hide, resize, create, or rewrite attributes on secure
frames in combat. Let the library defer the operation. Register events through Buffy.RegisterEvents.

## Validation

Libraries are sibling checkouts or explicit paths, never committed in Libs/. Run at the
`.pkgmeta` pins through the shared `Use-LibAt.ps1`, which sets `$env:LIBGROUPBUFFS` and
`$env:LIBGLASS` for the command (a sibling checkout may be on another session's branch):

```powershell
$t = 'C:\Projects\WoW\References\Tools\Use-LibAt.ps1'
pwsh -NoProfile -File $t -Repo $PWD -Pin -Run 'pwsh -NoProfile -File tests/run.ps1'
pwsh -NoProfile -File $t -Repo $PWD -Pin -Run 'pwsh -NoProfile -File Tools/package.ps1'
```

Family/'s copy tooling (docs/FAMILY.md): `bash Tools/family/export.sh <standalone> <CLASS>...
[--settings]` writes a standalone's Family/, family.pin and tests/verify_family.sh from a commit
on Buffy's main (`--settings`, #127: the shared settings layer too); the standalone's CI runs verify_family.sh. Both are tested by tests/test_family_tools.sh
(run.ps1 and CI run it). Never edit Family/ in a standalone.

The family manifest (#89, docs/FAMILY.md "The family manifest"): `Tools/family/manifest.json`
records which shared behaviour each standalone adopted, the in-game acceptance and the exceptions;
`Tools/family/reviewed.json` the revisions reviewed last. A new shared behaviour in Family/ adds
its `capabilities` entry and a state for every consumer in the same PR; a consumer's merged
adoption is recorded in a later Buffy PR. `python3 Tools/family/drift.py` reports the drift
(`--check`: the manifest alone, offline); tests/test_family_manifest.py tests both, and the
`Family drift` workflow runs the report on main and weekly.

Maintaining the family (owner, 2026-12-27, after the audit #84):
- **Buffy first.** A change to shared behaviour starts in Buffy's `Family/` or in LibGroupBuffs,
  whichever owns it (docs/FAMILY.md), and the standalones take it from there.
- **Read the drift report before a coordinated release.** Run `python3 Tools/family/drift.py` before
  the release-prep PRs. Fix an unexpected difference first, and name an intentional one, with its
  reason, in Buffy's release-prep PR.
- **Review each PR on its own.** Another full family audit is for a major architectural change, a
  client API transition, or a regression that keeps coming back across the addons.

The companion changes are merged (LibGroupBuffs #69 and #70, GlassUI #160). Use-LibAt's copies
sit at the declared pins; any checkout at those pins will do, and the runner
reports whether each library matches its pin. tests/check_package.py (#88) checks a staged
directory or a zip from either packager against git at `--ref`: the exact file set (the TOC's
files, tests/package.txt's extras, each library's files and LICENSE), the TOC equal to the source
with only `@project-version@` filled in (one line ending, no BOM), own bytes, library bytes,
library roots at their pins, a ZIP layout that extracts (no repeated name, no directory entry
named like a file, no file under a file), and the packaged LibGroupBuffs finding every texture it
draws in the packaged LibGlass. Priestly, Magely and Wildly copy it unchanged; tests/package.txt is
the per-addon part. tests/test_check_package.py tests it (run.ps1 and CI). The normal runner syntax-checks the TOC
and runs every tests/test_*.lua. Extend strict stubs only after checking the current API dump.

The test scaffolding is WowTestKit (`C:\Projects\WoW\WowTestKit`; its README is the reference),
at the commit and client build `tests\kit.pin` names. `tests\run.ps1` puts that commit in
`%LOCALAPPDATA%\WowTestKit\<sha>` and hands off to the kit's runner; CI fetches it with
`tests\fetch_kit.sh`. `tests\kit.lua`, `kit.ps1` and `fetch_kit.sh` are the kit's bootstrap
copies: never edit them here. Buffy has no stub of its own: the mock is LibGroupBuffs' shared
`tests/wow_stubs.lua` (r35 and later build it on the kit, from Buffy's `kit.pin`), and
`tests/harness.lua` adds Buffy's globals. A kit need is an issue on WowTestKit, worked around in
the harness with a `-- WowTestKit #N:` comment meanwhile. `tests\run.ps1 -KitDev` runs against the
`..\WowTestKit` working copy instead of the pin. `tests/test_methods.lua` checks every widget method
Buffy's frames call against the pinned build (`Kit.checkMethods`).
A kit pin bump first copies the kit's three bootstrap files at the new sha. It then runs
`pwsh tests/kit.ps1 -Compare HEAD -Snapshot <script.lua>` (WowTestKit's README, "Comparing two
pins"), with `$env:LIBGROUPBUFFS` and `$env:LIBGLASS` naming copies at the pins, since `-Compare`
passes no `-Library`. The snapshot script is a throwaway (WowTestKit's `docs/ADOPTING.md`,
section 1), loading each class through `H.load`.
For a library change, run its suite and Priestly/Wildly/Magely against the modified checkout.
Document baseline failures without changing unrelated repositories.

Use $wow-addon-review for requested WoW code reviews; post completed PR reviews on the PR
under the standing user authorization. This is implementation guidance, not a review request.
For a separate architecture or risk consult, the `codex-consult` skill
(`.claude/skills/codex-consult`) can run Codex headlessly. `$wow-addon-review` remains
authoritative for the WoW code-review method and verdict.

## Packaging and release

.pkgmeta embeds LibGlass r13 (`5b2c9ab`) and LibGroupBuffs r55 (6677560, minor 55). Pin tags only:
v0.1.1-alpha1 and -alpha2 pinned the same library commit by `commit:`, and CurseForge's tag
webhook built no file for either, so a library pilot gets a tag first. v0.1.0 shipped on r32,
v1.0.0-beta1 on r33, v1.0.0 and v1.0.1 on r34. v1.0.0 and v1.0.1 shipped LibGlass r11; main pins
LibGlass r13 since 2026-11-18. It pinned LibGroupBuffs r39 (refusal memory, #97) from #68, after
its in-game pilot on that commit (r37 and r38 were never tagged), and r40 (no build check,
LibGroupBuffs#101) from #78, after its pilot on 52b6f9e on 2026-11-28, r41 (the preview over a minimized window, LibGroupBuffs#106) from 2026-12-09, after its in-game check on 9a0ef9c, r42 (the preview title on one line, LibGroupBuffs#114) from 2026-12-10, after its in-game check on bdb23ec, r44 (the group form over single-only holders when it lasts longer, refresh at will with the Buff Duration option, the single form solo: LibGroupBuffs#121, #123) from 2026-12-14, after its in-game check on 6e61a5a (the later fixes in 094a6c1 and 1acf8ce not rechecked in game), r45 (groupMin, when a group buff's reagent may be spent: LibGroupBuffs#126) from 2026-12-14, r46 (a test preview shows above the Settings panel, so the overview's test buttons are back: LibGroupBuffs#131) from 2026-12-18, after its in-game check on 093b409, and r47 (our own cast as evidence: a remembered MISS turns into "?" after the player's own cast, and is drawn muted: LibGroupBuffs#130) since 2026-12-18, after its in-game check on 0dc91c4 (fe7a1e3's tooltip and guard fixes not rechecked in game), and r48 (a raid-wide group form's reach read from its single form, since group spells read no range on Forever: LibGroupBuffs#138) since 2026-12-19, after the owner's in-game click of the group minimum on d707643 (Arcane Brilliance, Gift of the Wild, the Buff Duration refresh and upgrade not checked in game), and r49 (merchant facts for restocking: `API.Money` nil on a secret, `API.BagRoom`, `API.MerchantItemMaxStack`, LibGroupBuffs#144) since 2026-12-19, for #130 step 4 (its in-game check is the restock probe on r49), and r50 (a test preview never moves or saves the live window: LibGroupBuffs#154) since 2026-12-21 (not checked in game), and r51 (a muted timer estimated from the player's own cast while auras are unreadable, LibGroupBuffs#155) since 2026-12-21 (not checked in game; the check is a Shadow Protection cast between fights in Lower Blackrock Spire after Mor Grayhoof), and r52 (a single-buff click goes to a member never read before one with only an estimate, LibGroupBuffs#163; the reagent count hook, LibGroupBuffs#159, answered by the recipes' `C.groupReagentCount`, #18) since 2026-12-22 (not checked in game), and r55 (dead and revived members told apart, LibGroupBuffs#166 (r53); the rank that lands on a low-level member, from the recipes' `snglRanks` and `grpRanks`, LibGroupBuffs#169 (r54); in combat, the right click goes to a member revived in the fight, LibGroupBuffs#168) since 2026-12-27, after the owner's play on 6677560 in groups of 2 and 5 (a revival in combat, the exact level limit and a group cast on somebody too low not checked in game; released before the first on the owner's word). r51 was pinned only on the branch, never on main; r53 was never tagged and r54 never pinned.
Never use latest.
Include dependency licenses. Exclude tests, Tools, docs, .work, and the source PNG from packages.

Releases follow ../References/Docs/RELEASING.md. The repository is public and CurseForge project
1760483 has a tag webhook: pushing a tag makes CurseForge build its own file from .pkgmeta (the
tag name decides release/beta/alpha), while the tag's CI run publishes the checked ZIP and
release.json on GitHub and uploads the same ZIP to Wago project QNl4o8Ne
(https://addons.wago.io/addons/QNl4o8Ne; WAGO_API_TOKEN secret). Check CurseForge's ZIP afterwards, from main
with the libraries at the tag's pins: `python tests/check_package.py <zip> --ref <tag> --version
<tag>` (add `--extras tests/package.txt` for a tag older than that file). CI proves only the
BigWigs build. README.curseforge.md is the CurseForge description: tracked, and never packaged
(`.pkgmeta` ignores it).
A release tag (`vX.Y.Z`, not an alpha or beta) updates README.md and README.curseforge.md in
its prep PR so both describe that release (RELEASING.md §3); the PR says whether
README.curseforge.md changed, since the owner pastes it into CurseForge and Wago afterwards.

Remote creation, PRs, release tags, publishing, and game-folder deployment are separate actions.
Do not deploy just to validate packaging; use a staging folder. Preserve original sibling work.
Tools/deploy.ps1 targets the live `_forever_` client; pass `-AddOnsPath` for another folder. It deploys
the libraries at their `.pkgmeta` pins by default (#83): `Use-LibAt.ps1 -Pin -KeepSet -PassThru`
returns clean cached copies and prints their commits, a pin it can't resolve stops the deploy, a
`$env:LIBGROUPBUFFS`/`$env:LIBGLASS` already set is kept, and `-Library`/`-LibGlass` win. Only
`-SiblingLibs` deploys the sibling checkouts as they are, to try local library work.
`-Probe` also deploys ForeverProbe and BuffyProbe (`/fp bf`), through ForeverProbe's own
`Tools/deploy.ps1 -Module Tools/BuffyProbe` (it checks the module, stamps its TOC with the commit
and lints its globals). It runs after Buffy's package is built and before Buffy is copied, so a
probe it refuses leaves Buffy untouched; a ForeverProbe checkout without `-Module` is refused first. BuffyProbe's `/fp steps bf pin` is the in-game check of a library pin; see docs/FOREVER-PROBE.md. Its test (`tests/test_probe.lua`) runs
locally only, as ForeverProbe is private: CI sets `FOREVERPROBE_OPTIONAL=1`.
docs/PLAN.md is the first milestone's plan, kept as history; the current architecture is this
file and docs/FAMILY.md. Finish the current milestone and report tests and remaining
in-game acceptance before starting another milestone.

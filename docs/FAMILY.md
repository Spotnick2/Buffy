# The addon family: what Buffy owns, and how the standalones get it

Decision record for [#85](https://github.com/Spotnick2/Buffy/issues/85), under the family audit
[#84](https://github.com/Spotnick2/Buffy/issues/84). Status: **accepted**: the owner merged it on
2026-12-09 (PR #90). The code moved in the milestones under "The pilot and the PRs", starting with
#86; all of them are done, and #84 closed on 2026-12-20. What each standalone adopted is in
`Tools/family/manifest.json` ("The family manifest").

## Why

Buffy, Priestly, Magely and Wildly share LibGroupBuffs, so the engine, aura reads, secure clicks
and the window are written once. Everything above the library is still written four times: the
buff definitions, defaults, targeting rules, instance lists, reagents, and the event handling that
decides when the window should reconsider itself. Fixes made in one addon don't reach the others.
The audit found two that never left Buffy: a detect-mode window that never reopens
(priestly#150, Magely#91), and the candle for each Prayer (priestly#49). A library pin bump
can't carry them, because the bugs aren't in the library.

## Who owns what

| Layer | Owner | Holds | Never holds |
|---|---|---|---|
| Engine and UI | **LibGroupBuffs** | compat API, aura reads, buff engine, secure click mapping, window, popovers, preview, visibility controller, settings write mechanics | anything that knows a class, a spell list or an addon's saved data, except protocol data: the assignment slot table (`SLOTS`, `lib.ASSIGN_SLOTS`) names classes and spells, and stays in the library, identical in every copy, so any host can draw and edit another class's slot (LibGroupBuffs #110) |
| Class behaviour | **Buffy**, in `Family/` | per class: definitions, defaults, targeting (`membersFor`, tank lists, pet rules), instance registry, reagents (footer, restock), spec appearance, the flags the host reads (`reopenForAura`, `enabledKeys`, `modeKeys`, ...) | saved variables, slash commands, product names, chat text, anything Buffy-only |
| Common host policy | **Buffy**, in `Family/` (second milestone) | event routing that every host repeats: aura → visibility with the combat latch, roster and talent forgetting, spell refresh | storage, options layout |
| Shared settings | **Buffy**, in `Family/` (#116) | the settings widgets (`Family/Settings.lua`), the class sheet built from a recipe's data (`Family/ClassSheet.lua`), the instance picker (`Family/InstancePicker.lua`), and the generic labels they show | page registration and order, overview pages, product names, scope wording, storage, any write's effects |
| Product | **each addon** (its adapter) | TOC, identity (title, CurseForge/Wago ids), slash commands, saved-data schema and every saved write, migrations, options pages (which pages, their order, the overview, and the host the shared settings call), reporter text, declared product differences | its own copy of class behaviour or of the shared settings |

Class-specific behaviour doesn't move into LibGroupBuffs just to remove duplication: the library
stays class-agnostic.

## How the code is shared: a pinned copy

**Chosen:** each standalone carries a **byte-for-byte copy** of Buffy's `Family/` files. A pin
file names the Buffy commit the copy came from, and CI proves the copy matches that commit.

```
Wildly/
  Family/Family.lua      -- copied from Buffy, never edited here
  Family/Druid.lua       -- copied from Buffy, never edited here
  family.pin             -- sha=<40-hex Buffy commit>, files=Family/Family.lua Family/Druid.lua
```

A Priest or Mage export also carries `Family/Instances.lua`, once, right after `Family/Family.lua`:
the instance registry (#87). It holds identity only: each entry's `key` (the saved choice's key
and the checkbox label, never changed), an optional display `label`, and its `mapID`, the 8th
value of `GetInstanceInfo()`, from the client's Map table. Each class keeps its own
recommendations and tooltips, keyed by `key`. A Druid-only export doesn't carry it.

- **Update:** one Buffy-owned script copies the chosen classes' files from a Buffy commit and
  writes `family.pin`. It's the only way the copy changes. Each consumer PR is a pin bump plus
  whatever its adapter needs. The pin names a commit merged on Buffy's `main`.
- **Verify:** a consumer CI step fetches Buffy at the pinned sha (the way `tests/fetch_kit.sh`
  fetches WowTestKit). For **exactly** the files the pin lists, it compares the git blob ids at
  the pin with the consumer's committed ones. A missing, extra or edited file fails, and so does a
  sha that can't be fetched (a history rewrite, lost access), with that reason. Both the export
  script and the consumer check also require the sha to be an ancestor of Buffy's `main` (fetched
  with its history, not at depth 1): a commit from a topic branch that was closed, or squash-merged
  with other content, is refused even when its blobs match. Blob ids rather
  than working-tree bytes, because Windows checkouts convert line endings (`Classes/Druid.lua` is
  `i/lf w/crlf` here today). Both repos also add `Family/*.lua text eol=lf` to `.gitattributes`.
  Installed copies are unaffected by any of this: it's a repository check.
- **Package and deploy:** the consumer's package check (#88) compares the packaged `Family/`
  files with the verified sources, under the packager's existing line-ending allowance.
  `family.pin` is repository metadata, excluded in `.pkgmeta`. Deploy helpers that copy only
  root-level `*.lua` (Wildly's `Tools/deploy.ps1:126`) must follow the TOC's paths instead.
  That's part of each consumer's adoption PR, tested against a staging folder.
- **Provenance:** `family.pin` holds the Buffy commit. `Family/Family.lua` holds `FAMILY_API`, an
  integer that changes only when the recipe interface breaks. The sha already identifies it, so
  the pin doesn't repeat it. The adapter refuses to start on an API it doesn't know, and says so,
  like `NEEDS_MINOR` does for the library.

**Rejected:**
- **Building every addon's ZIP from Buffy.** Every repo already has its own release workflow,
  CurseForge/Wago project, tag webhook, changelog and issue tracker. Moving packaging to Buffy
  rewrites all four release paths, and couples releases that should keep their own pace.
- **A `.pkgmeta` external pointing at Buffy.** CurseForge's packager builds no file for a
  `commit:` pin (Buffy v0.1.1-alpha1/-alpha2, see `.pkgmeta`), so it would need a Buffy tag for
  every change. It would fetch the whole Buffy repo, and CurseForge's packager ignores the
  fetched repo's own ignore list (Priestly v2.0.6 shipped 46 library files instead of 7). The
  shipped bytes would also never appear in the consumer's own diff.
- **A LibStub library ("LibBuffyFamily").** LibStub loads one copy per client: the newest minor
  wins. With Buffy and Wildly both installed, Wildly would then run Buffy's newer Druid rules,
  or the reverse, unreviewed. Class rules aren't a generic library.

## The recipe interface

A `Family/` file registers a **factory** in the private table the client gives each addon, never
in a global:

```lua
local _, ns = ...
local F = ns.family            -- created by Family/Family.lua, loaded first
if not F or type(F.recipes) ~= "table" then return end   -- Family.lua missing (#101)

F.recipes.DRUID = function(host)
    -- host.Get(key), host.IsBuffEnabled(id), host.API (LibGroupBuffs' compat table)
    local DEFS = { ... }       -- built fresh on every call
    local C = {}
    ...
    return C                   -- the table Buffy's Classes/Druid.lua builds today
end
```

- **No shared recipe state.** The client passes each addon its own `ns` (the same table to every
  file of that addon, a different one to each addon). So Buffy's copy and Wildly's copy are
  separate closures even at different revisions. Each factory call builds new `DEFS`, defaults,
  caches and callbacks. The engine keeps `host.defs` and writes into its entries when spells
  refresh, so two hosts must never share them. The test gives two Druid factories different
  hosts, refreshes one engine, and checks that the other's nested definitions and cached
  targeting still give their own results. This covers **recipe-owned** state only. The library is
  one LibStub copy and its `lib.API` is shared (`rankUnreadable`, for one). That stays
  LibGroupBuffs' to keep correct, under its #107 coexistence tests. Recipes look API methods up
  at call time.
- **The host interface is what Buffy's class files use today:** `Get`, `IsBuffEnabled` and `API`
  (counted in `Classes/*.lua` at b55379f). Anything new goes through `host` too, and raises
  `FAMILY_API` if an existing field changes meaning. The Mage milestone added, without raising it:
  - `host.title`, the product name the Mage window title shows (optional; the spec colours it);
  - `host.ReadAura(unit, names)`, `host.WantsOpen()` and `host.UnknownInstance(name, mapID)`, for
    the shared rules below. They're late-bound: the engine and the visibility controller exist
    only after the recipe is built. `UnknownInstance` words the message; the rule decides when.

  The Priest milestone (priestly #151) added nothing to the host.
- **Shared rules, not recipes:** `Family/Family.lua` also holds what every class with modes uses,
  as functions on `F`:
  - `F.Mode(host, C, def)`: the buff's mode, an invalid saved value read as the class default;
  - `F.ShowRule(host, C)`: the engine's `isVisible` (always, detected on the group, or the ticked
    instances by map ID), with its own once-per-name set of reported unknown instances. A buff
    named in `C.bgKeys` (the Priest's Shadow Protection: `shadowInBG`) also shows in every
    battleground when `host.Get` of that key is `true`, whatever its mode. A host that doesn't
    store the key returns nil for it, so nothing changes there. In detect mode a read the client
    refuses says nothing new (#163): the rule keeps its last readable answer for this group, and
    shows the buff when it has none. The player's own cast counts as detected while the reads stay
    closed, when the host has the optional `host.BuffRem(unit, def)` (its engine's `BuffRem`, read
    instead of `host.ReadAura`), until its estimate ends: `host.ScheduleRefresh()` (its window's)
    then asks for the rebuild. It also returns `forget(key)`, which the host calls with every
    setting that changed: a mode switched away and back in combat, or a buff
    turned off and on, drops the last answer. A buff
    the engine remembers and that hasn't run out counts as a readable yes (priestly #180). Known
    limit: with the window visible, a buff somebody else gave in the 0.35 s before the reads close is
    only seen when they open again. So is one gained while the player kept the window closed;
  - `F.AuraMayReopen(host, C, unit)`: the hidden-window reopen gate (#96). It is false for a
    recipe without `C.reopenForAura` (Druid), without asking the host anything, and for a read
    the client refuses (#163). For a buff hidden on an old answer, or whose event couldn't be
    read, any member who reads again asks for one rebuild (Magely #126, Codex on #168);
  - `F.AuraMayReopen`'s one condition: a single buff must be learned, enabled and in detect mode,
    and also be on the unit. A detect buff that's absent doesn't count because another, disabled
    buff is present;
  - `F.AuraAction(host, C, unit, visible, inCombat)` (#128): what a relevant aura change means for
    the window. See "Host events" below;
  - `F.CastAction(host, C, unit, spellID, visible, inCombat)` (#163): what the player's own cast
    means for a hidden window. See "Host events" below.

  All of them read the mode through `F.Mode`, so they never disagree about it.
- **A host checks what it uses.** New recipes and rules are added without raising `FAMILY_API`, so
  an older `Family/Family.lua` still says API 1. Each host checks the recipes and rules it calls
  exist, and names a missing one in its own words (Buffy: `BuffyFamily.lua`; Wildly checks
  `F.recipes.DRUID`).
- **No saved data in a recipe.** A recipe returns defaults and pure rules (for example
  `C.normalize(key, value)`, Thorns' enabled rule), and reads settings through `host.Get`. Where
  they're stored, when a repair is written back, their scope and their migrations stay the
  adapter's: BuffyAccountDB by class, PriestlyDB account-wide with legacy character adoption,
  MagelyDB and WildlyDB per character. An adapter seeds **only the keys it already stores**. Buffy's
  extra Druid defaults (`autoBuyGift`, `giftTarget`, `growDirection`, `showReagents`,
  `frameScale`) don't appear in WildlyDB through adoption.
- **Text is the adapter's.** A recipe gives data, and the adapter words it. The title
  (the Mage recipe colours `host.title`: `Buffy`, or `Magely` in the same spec colour) and the unknown-instance and spell warnings: the shared rule reports the
  name and map id once, and the adapter writes the sentence. A class's own labels and reagent
  descriptions (the restock label, "group Prayers", "Holy Candles") travel with the recipe, like
  the Mage's: they describe the class, not the product. So does `C.groupReagent()` (#116 step
  3): `{ name, icon, note }`, the reagent a group cast spends, for a host's settings. The icon is
  a texture from the recipe's `ItemIcon`; the Druid's follows the Gift's rank, read when it's
  called, and an unknown rank is said generically. Buffy's Casting & Reagents examples read it;
  a standalone doesn't have to.
- **`C.groupReagentCount(def)`** (#18) answers LibGroupBuffs r52's UI host function of the same
  name: how many of the reagent this def's group form spends are in the bags. A host passes it as
  it is (`groupReagentCount = C.groupReagentCount`) and calls `ui:RefreshFooter()` directly from
  `BAG_UPDATE`, and right after `ui:OnCombatEnd()` when the window is shown: the library's own
  rebuild comes 0.2 s later, and a pull before it would keep the old spell (#161). Exactly 0 casts the single form. It answers `nil` (no change) for a def with no
  learned group form, for a rank that isn't certain (Fortitude and the Gift, by the same check as
  restocking), and with Reagent Economy (`F.ReagentFree`, whose spell check isn't measured).
  The library asks several times a rebuild, so `C.refresh()` picks the item and the count only reads
  the bags: a new rank or the perk counts from the host's next `C.refresh()` (`SPELLS_CHANGED`).
  The footer's items use that same stored rank (`C.footerItems`, the Priest's `C.candleItems`), so
  a host, or a test that teaches a rank, calls `C.refresh()` before reading them.
- **Allowed differences are declared, not forked.** A product difference is either an option
  the recipe reads through `host` with a declared default, or a row in the table below with its
  issue. Anything else is drift, and the byte check stops it at the source.
- **A partial install fails in the host's words.** The client runs every TOC file, so a recipe
  runs even when `Family/Family.lua` is missing. It then returns without registering anything,
  and the host's own check names the missing recipe (#101; `tests/test_family.lua` loads each
  recipe alone). The Mage and Priest recipes carry the same guard.
- **The tests load a TOC the way the client does.** `tests/harness.lua` passes a new `{}` to every
  file today. It must pass one table per addon, or `Family/` can't work under test. That's the
  pilot's first change.

## The shared settings layer (#116, amended 2026-12-14)

The owner's decision on #116 (issuecomment-7711885158, Codex consult issuecomment-7712242741):
each class's settings sheet is shared, so Priestly, Magely and Wildly show the same sheet Buffy
does. It amends the matrix above. The options *content* for class settings moves to `Family/`;
navigation, storage and wording stay each product's.

- **`Family/Settings.lua`:** `F.Settings(host)` returns a fresh widget set for one host. The
  widgets are columns, bordered panels with row lines, checkboxes, dropdowns, sliders, a locked
  row, buttons and pages (a Settings canvas, hidden at creation, built on its first show). The
  set holds that host's own controls and pages. Frames are anonymous, so two addons' copies
  never collide.
- **`Family/ClassSheet.lua`:** `F.ClassSheet(O, host, C, opts)` builds a class's Buffs sheet from
  its recipe's data, with no per-class layout code:
  - tracked buffs (`enabledKeys` without `modeKeys`);
  - a panel per buff with a mode (its Track box, when it appears, its instances with "Edit
    instances", and the battleground row from `C.bgKeys`);
  - Thorns' targets (`thornsModes`);
  - eligible pets, with the buffs pets never take (`C.petFiltered`).

  `opts.extra(col, list)` is the adapter's own rows under it. Buffy used it for its casting
  and restock rows until its Casting & Reagents page (#116 step 3) and no longer passes it;
  the option stays for a standalone.
- **`Family/InstancePicker.lua`:** `F.InstancePicker(O, host, C, canvas)`, the dialog for a
  buff's instances.
  - It reads `C.instances`, the class's list with its recommendations and notes, never the
    registry alone.
  - It stages the choices and writes only the changes, on Save.
  - It never registers with the game menu's Escape (`RegisterGameMenuEscHandler`): an
    addon's registration taints every Escape after it, and the game refused
    `SpellStopCasting`, `SpellStopTargeting` and `ClearTarget` (#121). A bare Escape is the
    game's and closes Settings; the canvas hiding discards the stage. Cancel, the X and the
    search box's own Escape close the picker alone.

**The host adds**, with no `FAMILY_API` change (nothing existing changes meaning):
- `SetConfig(key, value)` and `SetInstance(id, key, on)`. Each is a complete write: the
  adapter does what it needs after it (Wildly's rebuild, Priestly's `playerChose`).
- `Stores(key)`: whether the addon saves that key. It's the adapter's own explicit answer,
  never a truth test on `Get` and never only its defaults table. A control whose key isn't
  stored is left out: Priestly doesn't store `shadowInBG`.
- `title` (in each page's title), `scope` (the sentence under it, in the product's words) and
  optionally `icon` (the header's logo; a standalone may leave it out).

**Each product keeps:**
- which pages it registers and in what order (Buffy: the overview "Buffy", then
  "<Class> buffs" for the class being played, then Window);
- its overview page and every product name and message.

Buffy registers only the current class's sheet: a sheet reads that character's spells.

**Export (#127):** one opt-in, `--settings`, independent of the recipe selection
(`bash Tools/family/export.sh <standalone> <CLASS>... --settings`). The files come after the
recipes, in Buffy's TOC order, and `family.pin`'s `files=` lists them, so `verify_family.sh`
checks them like the recipe:
- a Druid takes `Settings.lua` and `ClassSheet.lua`;
- a Mage or a Priest also takes `InstancePicker.lua`, besides `Instances.lua` under its
  existing rule.

A re-export without `--settings` removes them, like any file the export doesn't name.

**A standalone adopting the settings** (in its own r48 adoption PR: Wildly #93, Magely #107,
priestly #162):
1. Export with `--settings` from a Buffy commit on main, and list the files in its TOC in the
   order the exporter prints (`Family/Family.lua` first).
2. Give the host the settings fields above: `SetConfig`, `SetInstance` (Mage and Priest),
   `Stores`, `title`, `scope`, optionally `icon`. `Stores` answers only for the keys the
   product saves, so a key it doesn't support gets no control even if old saved data holds it.
3. Build its own pages with `F.Settings(host)`, `F.ClassSheet(O, host, C, opts)` and, for a
   Mage or a Priest, `F.InstancePicker`. Navigation, the overview, product wording and its
   own rows (through `opts.extra`) stay the product's. Never copy `BuffyOptions.lua` or
   Buffy's own pages (Casting & Reagents, Window).
4. Test it the way `tests/test_class_sheet.lua` does for a standalone-shaped host: keys it
   doesn't store have no control, writes reach only that host, and the picker's search-box
   Escape closes only its own picker with Buffy loaded too.

**Tests** (`tests/test_class_sheet.lua`): the same files loaded into a second namespace with a
standalone-shaped host, with Buffy's global removed while they build, checking:
- keys the host doesn't store have no control;
- writes reach only that host;
- Buffy and a Mage-shaped standalone in one client each close their own picker from its
  search box's Escape, and neither registers with the game menu's Escape (#121).

## What differed at the audit

A snapshot, kept as the audit's record: the current adoption is in the manifest. Read at Buffy b55379f, Wildly c29f92a, Magely 07fc580 and Priestly 4e299cf (#84's audited mains).
The Druid part comes from the Wildly session's read
([Wildly#75 comment](https://github.com/Spotnick2/Wildly/issues/75#issuecomment-7559555577)).

### Class rules that weren't in `Classes/` at the audit

Buffy's class files weren't the whole class then. These rules sat in Buffy's host and moved into
`Family/` with their class, or with the host-policy module:

| Rule | Today | Moves to |
|---|---|---|
| always / detect / instance visibility, with the unknown-instance message | **moved** (Mage milestone): `Family/Family.lua` (`F.ShowRule`); the message's wording is the host's (`host.UnknownInstance`) | done |
| Amplify/Dampen instance defaults | **moved**: data on each `Family/Mage.lua` row (`entry.amplify`, `entry.dampen`); a host seeds `<def.id>Instances[entry.key]` from `entry[def.id]`, else `entry.default` (Priest) | done |
| `thornsMode` repair; Thorns on unless `"disabled"` | **moved** (Druid pilot): `Family/Druid.lua` (`C.normalize.thornsMode`, `C.buffEnabled`) | done |
| Shadow in battlegrounds (`shadowInBG`) | **moved** (Priest milestone): `F.ShowRule` reads the key `Family/Priest.lua` names in `C.bgKeys`, through `host.Get`; the setting's storage is the host's (Priestly doesn't store it) | done |
| Spell name and rank warnings | each host's own (`WarnSpells` in `Buffy.lua`), from the library's `SpellReport` | not moved: the wording is the adapter's |
| Reopen a hidden window for an aura: only when a learned, detect-mode, enabled buff is now on the unit whose aura changed, after `vis:WantsOpen()`; the combat latch rechecks at `PLAYER_REGEN_ENABLED` (#96, as priestly#152) | **moved**: `Family/Family.lua` (`F.AuraMayReopen`, and the routing in `F.AuraAction`, #128); the latch stays each host's | done; adopted by all three (the manifest's `aura-routing`: priestly #167, Magely #111, Wildly #103) |

So the host interface grows by milestone: `Get`, `IsBuffEnabled`, `API` for the Druid pilot, then
`title`, `ReadAura`, `WantsOpen` and `UnknownInstance` with the Mage and the visibility rule.

### Class code: the same nearly everywhere

The definitions, targeting, spec icons, appearance, footer reagents and instance tables of all three
standalones matched Buffy's then `Classes/` files (empty diffs for `DEFS`, `INSTANCE_DB`, `SPECS`, the
pet filters), apart from how they reach their settings. The exceptions:
- **Priest candles:** Priestly shows one candle chosen by the Fortitude rank only (priestly#49);
  Buffy chooses per Prayer. Fixed in step 1 of #84, before any migration.
- **Druid Thorns:** Wildly repairs an invalid `thornsMode` when reading it. Buffy repairs it once
  at init. The result is the same after init.

**What Priestly takes on with `Family/Priest.lua`** (priestly #151, read at Priestly 431d444; its
31 instance rows, their keys, order, defaults and tooltips already match):
- **`grpDuration = 1200`** on Shadow Protection, the one Prayer that outlasts its single. Priestly
  pins LibGroupBuffs r42, which ignores the field: the duration-aware offer needs r43 or later.
- **The footer says "group Prayers"**, Priestly's "the group Prayers".
- **The rank is read even with Fortitude untracked** (`C.refresh`), where Priestly skips the read.
  The candles chosen are the same. Priestly's adapter keeps its own rule that the rank warning
  stays quiet while Fortitude is untracked, and `/priestly help` still reports the rank. Its tests
  call `GetPrayerRank` directly (`tests/test_frames.lua`). `C.refresh()` returns nothing, so they
  assert the candles chosen (`C.candleItems()`) and the library's rank diagnostics after a refresh
  instead (Codex on Buffy #124).
- **An invalid `shadowMode` reads as `detect`** (`F.Mode`), where Priestly hid the row.
- **Priestly's `host.Get` must return nil for a key Priestly doesn't support**, `shadowInBG`
  included, even when an old saved table still holds it. Otherwise a leftover value would turn the
  battleground setting on in Priestly, which doesn't offer it.

### Host behaviour

Which shared behaviour each standalone has adopted is recorded in `Tools/family/manifest.json` and
reported by `Tools/family/drift.py` (see "The family manifest" below). This table keeps the
differences that are the product's, and points to the manifest for the rest.

| | Buffy | Priestly | Magely | Wildly | Column |
|---|---|---|---|---|---|
| Reopen a hidden window for a detected aura, combat latch | `F.AuraAction` (#128) | `F.AuraAction` (priestly #167) | `F.AuraAction` (Magely #111): latches only when it says so, for a learned, enabled buff in detect mode | `F.AuraAction` (Wildly #103): refresh only, no detect mode | the decision is `Family/`'s, the latch each host's. Adoption: the manifest's `aura-routing` |
| Saved scope of settings | account, by class | account (and **`pos`** account-wide), legacy adoption | per character | per character | intentionally different |
| Learned-duration key | Interface | Interface | Interface | Interface | done: `GetBuildInfo()`'s 4th value in each (`PriestlyConfig.lua`, `MagelyConfig.lua`, `WildlyConfig.lua`) |
| Settings repair at init | every default's type (`B.InitConfig`), the modes, the recipe's `normalize`, the left-click and restock ranges | `Repair` of the modes, left-click and candle settings | `Repair` of the left-click and powder settings | each rule's `valid` for the left-click and restock settings; `thornsMode` through the recipe's `normalize` | intentionally different: each host checks the settings it chose. Only Buffy checks every default's type, so an out-of-range `frameAlpha` is reset by Buffy and kept by Wildly |
| Test preview, merchant restock, `showReagents`, `growDirection`, `frameScale`, GlassUI look | yes, **pending acceptance** (#7-#11: no Druid purchase was due on 70959). Restock over the vendor's limit checked on a Priest (runs #899, #907), planned by `F.PlanRestock` (#130) | `frameScale` (0.70-2.00); restock (priestly#166); the test preview (`/priestly test`) and `growDirection` (priestly#172). No `showReagents` | restock (Magely #114) | restock (Wildly #103) | restock: the manifest's `restock`. The preview and `growDirection` in Buffy and Priestly only; no issue asks for them in Magely or Wildly |
| Druid Mark of the Wild in game | confirmed on 70532; the five Thorns modes and Gift **pending acceptance** | | | in use | `docs/ACCEPTANCE.md` |
| Instance matching | `mapID` from `Family/Instances.lua` (all 31 entries); name only for an entry still awaiting its ID (none), per check | the registry (priestly #164) | the registry (Magely #108) | n/a | done; the manifest's `instance-registry` |
| Instances tab: select/deselect all, reset | no | yes | reset | n/a | intentionally different, for now |
| Slash: `opt` alias, detailed `pos`, live click legend in help, unknown word toggles | no | yes | yes | yes | product (adapter) |
| Green `settingsLoaded` filter | no (the comment at `BuffyCompat.lua:37` says it should) | yes | yes | yes | product |
| Class gate (nothing on another class, no event either) | yes; no event after login (#148) | yes (priestly #168, #163): events registered at login | yes; events at login in Magely #117 | yes; events at login in Wildly #109 | Codex on priestly #168: a class without a recipe isn't called for any gameplay event |
| Opacity slider | 0-1 by 0.01 | 0.20-1 by 0.05 | same | same | product |

### Host events (#128)

Each host registers its own events and runs its own handler. `Family/` shares one decision,
`F.AuraAction`; the rest is a contract every host keeps:

- **`UNIT_AURA`:** call the engine's `AuraEventIsRelevant(unit, info)` first, whatever the window
  does. It also clears remembered cast refusals (LibGroupBuffs r48), and it keeps the aura payload
  inside the library. When it says yes, act on
  `F.AuraAction(host, C, unit, ui:IsVisible(), InCombatLockdown())`:
  - `"refresh"`: `ui:ScheduleRefresh()`;
  - `"latch"`: set the host's own boolean. A later `nil` doesn't clear it;
  - `"reopen"`: `vis:ContentChanged()`;
  - `nil`: nothing.

  In combat it latches only while a learned, enabled buff is in detect mode, and reads no aura.
  Anything else that could make a hidden window open during a fight rebuilds it already: a spell
  learned, a setting changed, a zone, a group joined, solo shown. The library also keeps a show
  that combat blocked.
- **`UNIT_SPELLCAST_SUCCEEDED`** (#163), after `ui:RefusalEvent`: act on
  `F.CastAction(host, C, unit, spellID, ui:IsVisible(), InCombatLockdown())` the same way
  (`"latch"`, `"reopen"` or `nil`), except in a host's test mode. While the client refuses the aura
  reads, the player's own cast is the only sign of the buff, and the library refreshes only a
  visible window.
- **A setting changed** (#163): call `F.ShowRule`'s `forget(key)` with every key.
- **`PLAYER_REGEN_ENABLED`:** `ui:OnCombatEnd()` first, then, if the latch is set, clear it and call
  `vis:ContentChanged()` once. Buffy runs its preview's deferred exit before `OnCombatEnd`, and its
  refresh after it.
- **Spells and talents** (`SPELLS_CHANGED`, `PLAYER_TALENT_UPDATE`,
  `ACTIVE_TALENT_GROUP_CHANGED`): refresh the spell data, `ui:ApplyAppearance()`, then
  `ui:RefreshFooter()` if the window is shown in combat, otherwise `vis:ContentChanged()`.
- **Roster** (`GROUP_ROSTER_UPDATE`, `RAID_ROSTER_UPDATE`): clear the host's own caches (Druid's
  tanks), `engine:PruneCache()`, `vis:RosterChanged()`. `UNIT_PET` is `PruneCache` and
  `ScheduleRefresh` only, and `GROUP_JOINED` is `vis:GroupJoined()`.
- **Zones** (`PLAYER_ENTERING_WORLD`, `ZONE_CHANGED_NEW_AREA`), for a class with instance rows:
  `vis:ContentChanged()` on each. They give one rebuild or two on entering an instance: the library
  merges only open requests that overlap, and the order of the two events isn't measured.
  Both stay.
- **`READY_CHECK`, `BAG_UPDATE`, the refusal events:** the same three lines in every host.

The hosts differ, on purpose, in where these run. Magely and Priestly handle zones in their
settings frame. Buffy has its preview and its spell warnings; every host has its own restock. Wildly
has Thorns' role events and no aura reopen.

### Restocking at a vendor (#130)

`Family/` decides what a visit buys; each host does the buying. `F.PlanRestock(visit)` is pure:
it reads nothing, buys nothing and keeps no state (its header in `Family/Family.lua` has the
fields).

- **What to buy** is the recipe's `C.restock.items()`. A reagent that depends on a spell's rank
  (the Druid's Gift, the Priest's Fortitude candle) is bought only for a confirmed rank: the
  spellbook's text read it (`API.GetSpellRank`'s `"read"`), and the highest rank known by its own
  spell ID is the same rank (each rank is its own spell, and a lower one stays known: measured).
  `"unranked"` answers 1 for a spell with no rank text, and r49 reads 1 from a "Rank 1" entry
  beside an empty one; either could be a rank 2 (Codex P2s on Wildly #103 and Buffy #146). The
  footer and the settings examples spend nothing and use the rank as read (the footer, as
  `C.refresh()` stored it); a purchase reads it live.
- **The host gathers,** on `MERCHANT_SHOW`, for each item it wants and isn't already waiting for:
  the vendor's index and item info (`API.MerchantItem`), the count in the bags, the bag room's
  parts (`API.BagRoom`), and the vendor's per-purchase limit (`API.MerchantItemMaxStack`). It adds
  its target and its gold (`API.Money`, nil when the client hides it), all from LibGroupBuffs r49.
- **The plan** is a list of items, each with the `BuyMerchantItem` quantities:
  - every call is at most the limit (or the stack size without one), in whole packs. One call over
    the limit buys nothing; several calls up to it in one visit all deliver (Buffy ACCEPTANCE,
    runs #892, #895, #899);
  - gold and the empty slots are spent across the items in vendor order, so two reagents can't
    both count the same slot;
  - unknown gold or unknown room buys nothing.
- **The host then:**
  - makes the calls, and stops an item's calls at a Lua error;
  - keeps one pending record per item, `{ before, requested }`, with its own timeout, which is
    also the guard against a second purchase;
  - says what the bags gained since the purchase, `Restock: <N> more <item> in your bags.`, the
    same words in all four: the client doesn't say which purchase an item came from (Codex on
    Magely #114).
- **Coexistence (owner, 2026-12-19): Buffy always.** When Buffy is loaded
  (`C_AddOns.IsAddOnLoaded("Buffy")`), a standalone's restock stays quiet, even with Buffy's
  restock off. All three standalones have it: priestly #166, Magely #114 and Wildly #103.

### Loading them together

- LibStub runs one LibGroupBuffs: the newest loaded. With Buffy installed, the three
  standalones run the newest library any of them embeds, not necessarily their own pin. Shared library tables such as
  `API.rankUnreadable` are keyed by spell name, so Buffy and Priestly both write Prayer of
  Fortitude there. That's the library's to keep correct (LibGroupBuffs #107's coexistence tests).
- No global names collide. Each standalone defines `X_*` functions; Buffy defines none.
- If a standalone loaded Buffy's class files as they were before `Family/` (`Classes/*.lua`), it would reuse the global `Buffy`
  table (`BuffyCompat.lua:22` does `Buffy = Buffy or {}`), and overwrite `Buffy.classes.<CLASS>`
  in the real Buffy. That's why a `Family/` file never creates or writes an addon-owned global
  (it still calls the client's API, such as `UnitExists`).
- Each addon pins its libraries in its own `.pkgmeta`; the drift report's first table compares
  them.

## Running Buffy and a standalone together

- Both load their own copy into their own `ns`, and each creates its own library instance
  (`lib:New`). Each window is separate, as today. Coexistence doesn't change visibility policy.
- Neither reads or writes the other's saved variables. Buffy's rule against importing
  PriestlyDB, WildlyDB or MagelyDB stays.
- Mixed `Family/` revisions are expected (Buffy ahead, a standalone pinned behind) and harmless,
  because no recipe state is shared. What the library shares (one LibStub copy, `lib.API`) is
  covered by the library's own upgrade fixtures and its coexistence check (LibGroupBuffs #107).

## Adopting it, and rolling back

- A consumer adopts `Family/` in one PR with **no change to saved data**: the adapter maps its
  existing keys onto what the recipe reads. Rollback is reverting that PR. Released data stays
  readable both ways, and the parity tests prove it.
- A change that does touch saved data (a standalone moving its name-keyed instance choices onto
  the registry's keys under #87, the Interface-keyed duration cache) is its own PR, with an
  idempotent migration that keeps the old keys for at least one release. Buffy's own #87 change
  touched none: its saved keys are the registry's keys.
- **Rolling back an adoption** reverts the consumer's adoption PR whole: the adapter, the TOC, the
  library pins and `Family/` together. Re-exporting an older Buffy commit alone is right only for
  a PR that changed nothing but the pin; otherwise the adapter could call a function the older
  `Family/` doesn't have, or the TOC list a file the export removed. A rollback that can't be a
  plain revert restores the matching adapter, TOC and dependency changes in the same PR. The
  consumer's family, adapter and package checks pass before it merges, and the saved-data rules
  above still apply. Then a Buffy PR moves the behaviour back to `planned` in the manifest, with
  the rollback PR or a follow-up issue as its link.

## The family manifest (#89)

`Tools/family/manifest.json` is the family's reviewed record. It holds only what the repos can't
tell:
- **`capabilities`:** the shared behaviours, each with the `Family/` functions or data it covers
  (`pointers`), the files a consumer must carry for it (`files`; `<class>` is its own recipe), the
  Buffy commit from which those files have it (`since`) and its issue.
  A behaviour is what a host adopts, not a symbol: `F.AuraAction` also refreshes a visible window,
  which concerns Wildly even though nothing there reopens.
- **`adoption`:** for every consumer and every behaviour, one state. `adopted` names the merged
  consumer PR and the commit it produced; `planned` an issue (and the open PR, once there is one);
  `excluded` a reason and an issue; `n/a` a reason, scoped to the behaviour. `planned` is Buffy's
  last reviewed state, so an open consumer PR, or one merged but not recorded yet, is ordinary
  lag. Several adoptions go into one Buffy PR.
- **`acceptance`:** the in-game checks, passed or pending, each with its scope (which addon, class
  and case) and a link to its evidence: an issue, a PR, or `docs/ACCEPTANCE.md` at a commit.
  Nothing offline counts as one.

`Tools/family/reviewed.json` holds the revisions reviewed last: each repo's main, its latest
stable release and that tag's commit, its LibGroupBuffs and LibGlass pins, its WowTestKit pin, and
each consumer's `family.pin` commit, and LibGroupBuffs' main (the `consumers.txt` the report
compared against). `drift.py --snapshot` writes it, from the same reads as the
report, at an explicit review point (a Buffy PR, like the one that added the manifest).

Everything else is read live, never copied into the manifest: `family.pin`, `.pkgmeta`,
`tests/kit.pin`, the release tags, and LibGroupBuffs' `tests/consumers.txt`.

**The drift report** (`python3 Tools/family/drift.py`; CI: `.github/workflows/family-drift.yml` on
a push to main that touches `Family/` or the family tools, weekly, and by hand) reads every repo's
main at one commit, each in its own scratch clone, and has three parts that prove different things:
1. **Library compatibility:** each repo's library and WowTestKit pins against Buffy's, and how far
   the host commit LibGroupBuffs' candidate CI tests (`consumers.txt`) is behind each main. A pin
   difference is only a pin difference.
2. **Source adoption:** each consumer's `family.pin` against Buffy's main, the files it carries
   that changed since its pin, and each behaviour: carried (its pin contains `since` and its
   `family.pin` lists the behaviour's `files`) or not, with why, and its manifest state. When a
   carried file or the verifier changed, it prints the `export.sh` command the update PR starts
   with; a pin that only moved past commits touching nothing it carries needs no export.
3. **Live acceptance:** the manifest's checks, and each repo's latest release with the commits on
   main since.
It ends with what moved since `reviewed.json`. Lag never fails the job. It fails on a
contradiction (exit 1): a behaviour recorded `adopted` that the consumer doesn't carry, an
adoption commit not on the consumer's main, a `family.pin` that isn't on Buffy's main, or a
manifest error (checked before anything is cloned). A repository it couldn't read is exit 3, with the report of the rest.
`drift.py --check` validates the manifest offline, and `tests/test_family_manifest.py` (CI and
`tests/run.ps1`) runs it and the report against local repositories.

**Updating a consumer** (no step here tags, publishes or deploys):
1. A behaviour is merged in Buffy (`Family/`, with its test). If it's a new behaviour, the same PR
   adds it to `capabilities` and gives every consumer a state.
2. The drift report shows each consumer's lag and the export command.
3. The consumer's session runs it in its own PR, with the adapter change, its tests and its
   coexistence check. That PR names its merge order when it depends on another.
4. After it merges, a Buffy PR records it: `adopted`, with the PR and the commit. Several go into
   one PR. An in-game check, once done, moves its `acceptance` entry to `passed` with its evidence.

## The contribution path

1. A class or host-policy fix starts in Buffy: `Family/`, with its test, reviewed and merged.
2. Each consumer bumps `family.pin` in its own PR, which can lag on purpose. The lag shows in the
   drift report, and what each consumer adopted is recorded in the manifest ("The family manifest").
3. A consumer never edits `Family/`. A fix found in a standalone is filed on Buffy, or made there
   first.

Each addon's AGENTS.md points to this document once it's adopted (the five small PRs in #85's
acceptance list).

## The pilot and the PRs

All done (the history of #84's migrations; the manifest links each consumer's PR).

The pilot is **Druid/Wildly**: the smallest saved data (per character, no legacy adoption), and no
instance list.

1. **Buffy, #86 part 1:** `Family/Family.lua` (`FAMILY_API = 1`, `ns.family`), then
   `Classes/Druid.lua` becomes `Family/Druid.lua` as a factory. The Druid rules still in
   Buffy's host move into it (`thornsMode` repair, Thorns enabled). Buffy calls it with its own
   host. It includes the harness fix (one `ns` per addon), the test that two calls share nothing,
   and no change in behaviour: the existing suite passes unchanged. Priest and Mage stay in
   `Classes/` until their own milestones.
2. **Buffy, #86 part 2:** the export script and the consumer verifier (a bootstrap copy, like
   WowTestKit's), with negative tests: a missing file, an extra file, an edited file, a sha that
   can't be fetched, and a fetchable sha off Buffy's `main` whose blobs match.
3. **Wildly #75:** `Family/` at the pinned sha, the storage adapter (Thorns normalization at its
   existing write points; its read fallback kept), the deploy helper following the TOC, the
   package check covering `Family/`, and parity tests from an existing `WildlyDB` fixture,
   including reading it back after a rollback. The coexistence test loads Buffy and Wildly into
   **one** mock client: Buffy's `H.load` resets `LibStub` on each call, so calling it twice tests
   nothing.
4. **Buffy, Magely #92 part 1:** `Classes/Mage.lua` becomes `Family/Mage.lua`, and the visibility
   rule and reopen gate move into `Family/Family.lua` (`F.Mode`, `F.ShowRule`,
   `F.AuraMayReopen`). Buffy's Priest, still in `Classes/`, runs the same shared rule through
   `B.IsVisible`, after its `shadowInBG` case. Then **Magely #92**: its adapter calls
   `F.recipes.MAGE`, `F.ShowRule` (dropping its per-zone cache and name match) and
   `F.AuraMayReopen`, and keeps MagelyDB and its words.
5. **Buffy, priestly #151 part 1:** `Classes/Priest.lua` becomes `Family/Priest.lua`, and the
   `shadowInBG` case moves from `B.IsVisible` into `F.ShowRule`, through `C.bgKeys`. No new host
   field, and the existing suite passes unchanged. `Classes/` is gone. Then **priestly #151**:
   its adapter calls `F.recipes.PRIEST`, `F.ShowRule` and `F.AuraMayReopen`, keeps PriestlyDB,
   its legacy adoption and its words, and takes on the differences listed under "Class code".
   The common event routing (Codex's item 4 on #84) waits until both have used the interface.

Each PR changes one repo. Bug fixes, assignments (#65), new features, releases and deploys stay
out of these PRs.

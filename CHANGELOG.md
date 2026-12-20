# Changelog

## Unreleased

- Changed: on a class Buffy has no buffs for, it now stops listening to the game's events once you
  log in. It already showed no window and no settings; it was still called for every aura, cast,
  bag and vendor event (the family's class gate, priestly #168).
- Fixed: an error while adding Buffy's settings page no longer stops the login before the window is
  built. The error is reported, and the window works (priestly #168).
- Changed: after a vendor purchase, Buffy says "Restock: 60 more Holy Candles in your bags."
  instead of "Bought 60 Holy Candles.". It counts what your bags gained, and the game doesn't say
  which purchase an item came from: candles you bought by hand in the meantime count too, so
  "Bought" could claim more than Buffy bought. Priestly, Magely and Wildly say it the same way (#130).
- Fixed: vendor restocking buys a rank-dependent reagent (Wild Berries, Holy Candles) only when
  Buffy is sure of the spell's rank: the spellbook shows it, and the game knows no higher rank of
  Gift of the Wild or Prayer of Fortitude. An unshown rank could have spent gold on the wrong
  reagent. The footer still shows it (#130).
- Fixed: vendor restocking could buy two reagents (Holy and Sacred Candles) for the same empty bag
  slot, and then one of them didn't fit. Each empty slot is now counted once across both (#130).
- Fixed: vendor restocking no longer raises a Lua error when the game hides your gold. It buys
  nothing then (#130).
- Embeds LibGroupBuffs r49.
- Changed: the Casting & Reagents page and `/buffy help` now say that a group buff whose single
  form you haven't learned is always cast as the group buff, for a reagent, even with "Single
  buffs only" or below the set minimum. Buffy has always done this; the page said otherwise.
- Fixed: vendor restocking bought nothing when it asked for more than a vendor sells in one
  purchase (20 Sacred Candles, for example). Buffy asks for your shortfall, limited by bag room,
  gold and the vendor's stock: with the default target of 80 and room and gold to spare, that's
  whenever you had fewer than 60. The game refused the purchase, and Buffy said nothing. Buffy now buys in purchases of
  up to the vendor's limit, in one visit (#130).
- Fixed: vendor restocking could buy the same reagent twice. If your bags changed for another
  reason before a purchase arrived, Buffy forgot it was waiting, so a second visit to the vendor
  bought again. The purchase message could also go missing or count short. Each purchase now
  waits until all of it has arrived, or 10 seconds, and reports what arrived (#130).
- Fixed: right after you cast a buff in combat, Buffy no longer shows the people you just buffed
  as missing it. Buffs can't be read in combat, so the row now shows "?" until they can be read
  again. A "missing" Buffy only remembers from before combat is drawn muted, and its tooltip says
  so (LibGroupBuffs r47, #130). Buffy now needs LibGroupBuffs r47.
- The Buffy settings page has its Show 5 groups, Show 8 groups and End test window buttons again.
  The test window now opens above Options instead of behind it, and goes back under your bags and
  panels when it ends (LibGroupBuffs r46, #131). Buffy now needs LibGroupBuffs r46.
- Changed: the settings are now four pages under Buffy in Esc > Options > AddOns (#116). The
  first is **Window**: visibility, the member list side and growth as dropdowns, scale and opacity
  as sliders with steppers, and a picture of the window in your colours, for 5 or 8 groups. Each
  section's settings sit in a bordered panel, and Opacity shows a lock ("Managed by Glass UI")
  while Buffy follows Glass UI. The picture's footer counts the reagents your window counts, from your bags. Next to it, the **Buffy** page is now an overview (where settings are saved, Glass UI, the test window and the other commands), and **<Class> buffs** ("Priest buffs") holds the buffs: what is tracked, when a situational buff appears and in which instances (a searchable list with the recommended ones a click away, saved only when you press Save), Thorns' targets and pets. **Casting & Reagents** holds when a group buff's left click spends a reagent (Prefer the group buff, Group buff at a set minimum, Single buffs only, and Skip unnecessary group recasts), with example clicks for your class's buff that follow your choice, and vendor restocking, whose target shows only while restocking is on. `/buffy config` (and
  Glass UI's Settings button for Buffy) now switches to Buffy in place when Options is already
  open, so a pending change such as a graphics setting waiting for Apply is no longer lost.
- New: choose when the group buffs that cost a reagent are used (a player's request), on the
  Casting & Reagents page: Prefer the group buff (the default), Single buffs only, or Group buff
  at a set minimum, when at least a number of members you set (3 by default) need the buff;
  below that the left click casts the single buff, without a reagent (LibGroupBuffs r45, #126).
  Members count when they're within the single buff's range: on Forever a group spell has no
  range to a target (LibGroupBuffs r48, #138). Buffy now needs LibGroupBuffs r48.
- Changed: the left click on a group buff row (Prayer of Fortitude, Arcane Brilliance, Gift of the
  Wild, ...) now always casts the group spell in a group, so you can recast it whenever you like,
  as with PallyPower. Each cast spends a reagent. The new "Skip unnecessary group recasts" option (PallyPower's "Buff Duration"), off by
  default, goes back to casting only when someone is missing the buff or the group buff has under
  10 minutes left. Solo, the left click now casts the single spell: on Forever both last an hour,
  so the group spell only cost a reagent and twice the mana (LibGroupBuffs r44). The exception is
  Prayer of Shadow Protection, which lasts 20 minutes to the single's 10: solo it can still cast
  the Prayer, for a candle, when the group buffs setting allows it.
- With "Skip unnecessary group recasts" on, the left click also offers Prayer of Shadow Protection (20 minutes) when
  the group only has the single Shadow Protection (10 minutes). It's the only group buff that
  outlasts its single; for the others, someone with the single counts as buffed.
- Buffy's Mage rules, and when Amplify Magic, Dampen Magic and Shadow Protection show, are now code
  Buffy shares with Magely, which takes it in its next update. Nothing changes in game, and your
  settings are kept (Magely #92).
- Buffy's Priest rules, Shadow Protection's "always in battlegrounds" setting included, are now
  shared code too, which Priestly takes in its next update. Nothing changes in game, and your
  settings are kept (priestly #151).
- While the window is closed because it has nothing to show, an aura changing on a group member
  no longer rebuilds it. Before, any aura gained, refreshed or lost by anyone (food, procs,
  debuffs) rebuilt the closed window and read the whole group's buffs again, out of combat. It
  still reopens when someone gains a buff set to show "When detected" (#96).

## v1.1.0 - 2026-12-10

- Changed: new defaults for the two Forever raids, from the damage players took over three raid
  nights logged on Warcraft Logs (one in The Barrow Deeps, two in Hyjal Summit; The Wild King was
  attempted, not killed). Shadow Protection is no longer pre-ticked for The Barrow Deeps, where
  those logs show no Shadow damage on any encounter, and stays ticked for Hyjal Summit (Kathris the
  Haunted, Anara Chillwind). Dampen Magic is now pre-ticked for both. The tooltips name the
  encounters. Settings are shared by your characters of the same class, so these only fill in a
  class Buffy has no settings for yet on your account. If you've played that class with Buffy
  before, your ticks are kept: to follow the new advice, untick Shadow Protection for The Barrow
  Deeps or tick Dampen Magic for both raids in the options' instance list.
- Fixed: a Priest whose Prayer of Spirit or Prayer of Shadow Protection rank couldn't be read lost
  the Sacred Candle from the reagent counter and from restocking. Knowing the Prayer is enough now,
  since both use Sacred Candles at every rank, and their rank is no longer reported as unreadable
  (#91).
- Fixed: a buff set to show "In selected instances" never showed in The Deadmines, The Stockade,
  The Temple of Atal'Hakkar, Krol'Dok Stronghold or Shaper's Terrace, even when ticked: the game
  names them differently from Buffy's list. Instances now match by their ID, which also makes them
  work on a client in another language. Your ticked instances are kept (#87).
- Embeds LibGroupBuffs r42: `/buffy test` now shows the full preview window even when the window
  was minimized, and leaving the preview minimizes it again (LibGroupBuffs #106, r41). The
  preview's "[Test]" title now stays on one line (LibGroupBuffs #114, r42).
- Buffy's Druid rules are now code it shares with Wildly, and its instance list is shared code
  that Priestly and Magely will take with their own updates. A fix there reaches each addon when
  that addon updates. Nothing changes in game, and your settings are kept (#85, #86, #87).

## v1.0.5 - 2026-11-28

- Buff durations Buffy learned are now kept when the game updates, and relearned only when the
  game's Interface version changes. Until now every client build, about twice a week, made Buffy
  learn them again. After this update they are relearned once.
- A development copy no longer prints a "Client build" line at login or saves the build it saw
  (#72). Released copies did neither.
- Embeds LibGroupBuffs r40, which no longer checks the game build at login (#78). Nothing changes
  in game.

## v1.0.4 - 2026-11-25

- When the game refuses a single-target buff with "A more powerful spell is already active" (a
  world buff such as Might of Stormwind or Warchief's Blessing, or Camp Benefits) out of combat,
  the row's single-target click now skips that member instead of trying them again: the left
  click, or the right click once you know the group form (Prayer of Fortitude, which is
  unchanged). This works whether the refused cast came from the window, an action bar or a
  macro. The skip lasts up to 30 seconds; entering combat or a change to their buffs ends it
  sooner. If everyone left has been refused, the click casts nothing. You can still pick a
  skipped member yourself from the member list. Checked in game on a Priest.
- LibGroupBuffs r39 (was r36), which adds this refusal memory (#97). LibGlass is still r13.

## v1.0.3 - 2026-11-22

- Priest: hunter and warlock pets no longer count as missing Divine Spirit or Shadow Protection,
  or appear as their targets, as with Fortitude. On Forever these pets scale from their master.
  Other pet types are unchanged.
- Same libraries as v1.0.2: LibGroupBuffs r36 and LibGlass r13. This change has passed offline
  tests; its in-game check follows this release.

## v1.0.2 - 2026-11-18

- LibGlass r13 (was r11). Buffy's window draws its glass with it. Nothing is meant to look
  different.
- LibGroupBuffs r36 (was r34). The window's text uses the font LibGlass picks for the client's
  language, so Korean and Chinese clients should get letters instead of boxes (not yet checked on
  those clients). English and Russian clients keep the same font.
- `/buffy help` and the `/buffy test` usage line print their `|` separators correctly. A bare `|`
  started an escape sequence in chat, which could garble the line.
- The window, the previews, growth, the reagent footer and combat behaviour were checked on the
  live client with LibGroupBuffs r34 and LibGlass r13, and the window's text with r36.
  Battleground Shadow Protection and vendor restocking are still being checked in game.

## v1.0.1 - 2026-11-04

- Druid: hunter and warlock pets no longer count as missing Mark of the Wild or appear as its
  targets. Forever does not allow that buff on them. Other pet types are unchanged.
- Druid: Thorns in Everyone mode now includes pets when Track eligible pets is on. Self and tank
  modes are unchanged.
- Mage: hunter and warlock pets no longer count as missing Arcane Intellect or appear as its
  targets. Amplify and Dampen Magic are unchanged.
- `/buffy help` explains the two `?` marks separately (spell range unknown, or buff state
  unreadable), and counts any spell name it could not read from the client.
- Same libraries as v1.0.0: LibGroupBuffs r34 and LibGlass r11. These changes have passed
  offline tests; their in-game checks follow this release.

## v1.0.0 - 2026-11-04

- First stable release of Buffy 1.0. Same addon code as v1.0.0-beta1, now built on
  LibGroupBuffs r34 (beta1 used r33) and LibGlass r11.
- Changes since v0.1.0:
  - Add a battleground option for Priest Shadow Protection.
  - Add up/down window growth and `/buffy test [5|8|off]` to preview group layouts.
  - Add a reagent footer visibility option for each class.
  - Add optional vendor restocking for Priest candles, Druid Gift reagents, and Mage Arcane
    Powder. It is off by default.
- These changes have passed offline tests and package validation. Their in-game checks on the
  live client follow this release.

## v1.0.0-beta1

- First beta of Buffy 1.0. Same addon code and libraries as v0.1.1-alpha3 (LibGroupBuffs r33,
  LibGlass r11), now on the beta channel.
- Changes since v0.1.0:
  - Add a battleground option for Priest Shadow Protection.
  - Add up/down window growth and `/buffy test [5|8|off]` to preview group layouts.
  - Add a reagent footer visibility option for each class.
  - Add optional vendor restocking for Priest candles, Druid Gift reagents, and Mage Arcane Powder.
- This beta has passed offline tests and package validation; the new behavior still needs
  in-game checks on the live client.

## v0.1.1-alpha3

- Same addon code as v0.1.1-alpha2, now built on the LibGroupBuffs r33 release tag (the
  same library code). This build is for CurseForge, which didn't publish the earlier alphas.
- Add a battleground option for Priest Shadow Protection.
- Add up/down window growth and `/buffy test [5|8|off]` to preview group layouts.
- Add a reagent footer visibility option for each class.
- Add optional vendor restocking for Priest candles, Druid Gift reagents, and Mage Arcane Powder.
- This alpha has passed offline tests and package validation; the new behavior still needs in-game checks.

## v0.1.1-alpha2

- Same addon code as v0.1.1-alpha1, which was published on GitHub only. This build also
  goes to CurseForge and Wago Addons.
- Add a battleground option for Priest Shadow Protection.
- Add up/down window growth and `/buffy test [5|8|off]` to preview group layouts.
- Add a reagent footer visibility option for each class.
- Add optional vendor restocking for Priest candles, Druid Gift reagents, and Mage Arcane Powder.
- This alpha has passed offline tests and package validation; the new behavior still needs in-game checks.

## v0.1.1-alpha1

- Add a battleground option for Priest Shadow Protection.
- Add up/down window growth and `/buffy test [5|8|off]` to preview group layouts.
- Add a reagent footer visibility option for each class.
- Add optional vendor restocking for Priest candles, Druid Gift reagents, and Mage Arcane Powder.
- This alpha has passed offline tests and package validation; the new behavior still needs in-game checks.

## v0.1.0

- Initial Forever addon with automatic Priest, Druid, and Mage selection.
- Shared class profiles, per-character position/visibility, learned durations, and common scale control.
- One settings page, `/buffy` commands, class buff rules, targeting modes, and reagent counters.
- Optional GlassUI appearance with reload-based theme/tint/accent changes and standalone Clean fallback.
- Original shield branding, embedded library packaging, Lua tests, and package validation.
- Recheck hidden aura-detected Priest and Mage rows after relevant aura changes and combat.

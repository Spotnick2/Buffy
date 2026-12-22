# In-game acceptance

## Owner feedback after development deployment

The owner reports that Buffy works well on **Priest and Mage**, and has confirmed
**Mark of the Wild works on Druid**.

This feedback follows the deployment recorded in IMPLEMENTATION.md (client 1.60.1.70532,
Buffy `dev`, LibGroupBuffs commit `13f637b68f337a3a4aac8d69c9c9c70b7ed42fd4`, LibGlass r11).
Individual checklist scenarios were not specified, so this records general successful use
on Priest and Mage and Mark of the Wild on Druid without marking every scenario below as verified.
Other Druid behavior, including Thorns modes and Gift of the Wild, was not specified.

On 2026-10-23, after LibGroupBuffs PR #69 merged and its merge commit
`b51d77573924b802b28561b028c4dc125fcdadbe` was tagged `r32`, the owner
reported that the in-game check works. No class, client build, or individual
steps were specified for this check, so the detailed scenarios below remain open.

## Detailed checklist

Not performed by offline tests. Use the exact pinned library revision. Disable the
matching original addon for the main pass.

- On Priest, Druid, and Mage, log in and verify only the matching buff rows/settings appear.
  Check an unsupported class has no buff window and `/buffy` explains why.
- Solo toggle, group join/leave, ready check, manual hide, reload, and learning a new spell
  should preserve visibility policy. Verify single-target fallback before learning group spells.
- Left/right clicks on rows and member popovers should cast the intended spells on eligible
  targets. Verify hunter/warlock pet exclusion for Fortitude, Divine Spirit, Shadow Protection,
  Mark of the Wild and Arcane Intellect (and that Forever refuses Shadow Protection on them), all five Thorns modes (Everyone includes tracked pets), role changes, and Mage
  Amplify/Dampen detection independently. Verify instance selections and a non-English locale.
- During combat, request show/hide, resize, reset, and minimize/restore. Confirm no blocked
  action/taint errors and that deferred changes apply when combat ends. Check aura unknown states.
- Inspect row, popover, header, reagent counter, tooltip, scale, and logo rendering. Drag the
  window, lock it, reset it, and check popover placement near screen edges.
- Change class settings and position; exit the entire client and restart. Verify settings
  persist. Check another character of the same class shares buff settings but has separate
  position/visibility, and a different class has its own profile. `/reload` alone is insufficient.

## At an Interface bump

A new client build with the same Interface (the 4th value of `GetBuildInfo()`) is not a re-check:
it is diffed centrally, and only a name the diff removed or changed comes to Buffy, as its own
issue. A new Interface (a new `## Interface:` for `Buffy.toc`) is the full check, even when the diff
is empty:

- Bump `## Interface:` in `Buffy.toc` and `build=` in `tests/kit.pin`, and run the tests.
- Run `/fp steps bf pin` ([FOREVER-PROBE.md](FOREVER-PROBE.md)) on the pinned libraries, with
  nothing skipped this time:
  - both growth directions;
  - close and minimize in combat;
  - a vendor visit where a restock purchase is due;
  - a second class;
  - a battleground's `?` marks.
- Read Bugsy (`!Bugsy.lua`) for any error from `AddOns/Buffy/`, and record the result here with
  the client build it ran on.
- Learned durations are relearned once on the new Interface (`BuffyConfig.lua`); that is expected.

## Pending checks for Buffy issues #5-#11

These changes were tested offline against local LibGroupBuffs commit
`dcf34b7c7ae8228dbfb6d096e09d0465252f7397` (minor 33), LibGroupBuffs #70's head,
merged into the library's `main` as `c7e2137` and tagged `r33` on 2026-10-24.
v0.1.1-alpha1 and -alpha2 pinned the commit; from alpha3 Buffy pins `tag: r33`.
Record the client build, Buffy version, vendor and item where relevant, before/after bag
counts and money, and the result for each check.

- Priest: enable the battleground Shadow override under each visibility mode. Confirm the
  row appears in a battleground, disappears according to the normal mode outside it, and
  does not change arena behavior.
- All three classes: grow the window down and up as rows appear or disappear. Verify old
  saved positions, dragging, reset, scale, minimize, combat deferral, and a full restart.
- All three classes: inspect `/buffy test 5`, `test 8`, and `test off` while solo and after
  the window was hidden. Try row and popover clicks; they must never cast in preview. Enter
  combat, request `test off`, and confirm the live roster returns afterward.
- All three classes: hide/show the reagent footer, including its divider and height. Test
  a combat-time change and a full restart; verify class settings stay separate.
- Priest: with auto-buy off, visit a candle vendor and confirm no purchase. With it on,
  check rank 1 Fortitude (Holy Candle), Shadow Prayer alongside rank 1 Fortitude (both),
  and rank 2 Fortitude or Spirit (Sacred Candle). Check target, stock, money, bag space,
  repeated visits, and the inventory-based purchase message. Confirm other vendors and
  extended-cost items are ignored.
- Druid: with auto-buy off and on, check Gift rank 1 buys Wild Berries and rank 2 buys
  Wild Thornroot. Confirm no purchase for an unlearned/unknown-rank Gift or disabled Mark.
- Mage: with auto-buy off and on, confirm Arcane Intellect alone buys no Powder; learned
  Arcane Brilliance buys it only while Intellect tracking is enabled.
- For Druid and Mage purchases, also check the target, limited stock, money, bag space,
  repeated visits, wrong vendors, extended costs, and inventory-based messages.
- All three classes: restock with a shortfall larger than one stack (e.g. the default
  target of 80 from an empty bag). Buffy asks for the whole shortfall in one
  `BuyMerchantItem` call and does not read `GetMerchantItemMaxStack`, while Blizzard's
  merchant UI never buys more than that limit at once. Record whether one visit buys the
  full amount, one stack, or nothing.

The owner chose an alpha release before these in-game checks because the beta is closing.
The v0.1.1 alphas ship that library revision without these checks. Do not mark these
scenarios as verified. `r33` was tagged before them to fix CurseForge packaging.

On 2026-11-03, the day before game access returns, the owner chose to ship the same code and
pins as v1.0.0-beta1, still without these checks. The plan then was for the stable v1.0.0
(formerly the planned v0.1.1) to wait for this checklist, run against the library pin it ships with.

On 2026-11-04, the day game access returned, the owner chose to ship the stable v1.0.0 before
these checks, on LibGroupBuffs `tag: r34` (`1ede1c1`, minor 34) and LibGlass r11. They now
run after the release, against r34, together with the r34 check in Buffy #35. Do not mark them
verified until they are run.

On 2026-11-18, after v1.0.1, main moved to LibGlass r13 (`5b2c9ab`). The checks that run from
then on run against r34 and r13, which is what the next release ships.

## LibGroupBuffs r34 on LibGlass r13 (#35), 2026-11-18

Run as BuffyProbe's guided procedure (`/fp steps bf pin`). The step-by-step results are in
[FOREVER-PROBE.md](FOREVER-PROBE.md). Client 1.60.1.70959, enUS, on a Druid then a Mage. Every measured check passed:
- the running minors (34 ready, LibGlass 13);
- the spell report on both classes, with 0 unresolved and 0 unknown names;
- preview on and off;
- a click-cast that landed on its target.

The owner confirmed every visual and behavioural step: the window, the 5 and 8 previews, both growth directions, the
tooltip and timer colours, close and minimize in combat, and a vendor visit. Bugsy logged no Lua
error or blocked action. The battleground step was skipped.

This covers some of the pending checks above only in part. The previews and growth were checked
solo, on one class, without a full restart. The vendor visit was on a Druid without Gift of the
Wild, so no restock purchase was due. Those scenarios stay open.

## LibGroupBuffs r36 on LibGlass r13, build 71037 (#58), 2026-11-21

A partial `/fp steps bf pin` on client 1.60.1.71037, enUS, on a Mage. The results are in
[FOREVER-PROBE.md](FOREVER-PROBE.md) (rev 3). Every measured check that ran passed: the running minors
(36 ready, LibGlass 13), the spell report with 0 unresolved and 0 unknown, and preview on and off. A
click-cast (Arcane Intellect) landed on its target. The owner confirmed the window, the 5 and 8 previews and
the tooltip colours. Bugsy logged no Lua error or blocked action.

Growth, combat, the vendor and a second class were skipped on this build; they passed on 70959
above. The battleground `?` marks were skipped on both builds and are still to check.

## Refusal memory, LibGroupBuffs 3fab1f9 = r39 (#68), 2026-11-25

The owner's check of Buffy #68 (b96495e, library `3fab1f9`, later tagged r39, LibGlass r13), on a
Priest, in a group with a priest and a mage. Fortitude on the priest was refused with "A more
powerful spell is already active", and the next click skipped them and buffed the mage.
Before that, the mage already had Fortitude (the owner: "the higher fortitude on my mage"), and
with nobody else needing it, a top-up click on the mage was refused too. The client's refusal names
neither the blocking aura nor its strength, so Buffy can't avoid that first cast. A separate library
run, #522, showed the row arms nothing after such a bounce. Nothing else misbehaved.
Bugsy logged no Buffy or LibGroupBuffs error. Only the single-target click was checked. Prayer of
Fortitude on a refused member, and an action-bar or macro bounce teaching the window, are
unmeasured in Buffy. The client build wasn't recorded.

## No build check, LibGroupBuffs 52b6f9e = r40 (#78), 2026-11-28

The r40 pilot (LibGroupBuffs#101): Buffy main 1422d2e with library `52b6f9e`, later tagged r40, and
LibGlass r13, on client 1.60.1.71139. The deployed library declared MINOR 40. Priestly, Magely and
Wildly still embedded r39, but LibStub keeps the highest minor. The owner did a full exit, a real
login and a `/reload` in both clients, and saw no "tested on game build" line ("it works").
Bugsy, read from both accounts after the reloads, had no problem in either session and none ever
from `AddOns/Buffy/`. Nothing else was checked on r40. #78 then dropped `measuredOnBuild` and the
`newBuild` filter, which r40 ignores and never sends.

After #78 (and #80), Buffy main f4f843f with r40 and LibGlass r13 was deployed with `-Probe` on the
same client, the first real deploy through ForeverProbe's `-Module` (#77). After a `/reload`
(account SPOTNICK2), BuffyProbe reported `deployed f4f843f` and `/fp bf` listed its commands.
Bugsy's session had no problem, and none from `AddOns/Buffy/` or `AddOns/BuffyProbe/`. This is
the v1.0.5 code. Durations kept across a client build (#72) are covered by tests only: the next
build is the first chance to see it.

## Preview over a minimized window, LibGroupBuffs 9a0ef9c = r41 (LibGroupBuffs #106), 2026-12-09

The r41 check, run by the LibGroupBuffs session: Buffy main with the library at `9a0ef9c` (MINOR
41), deployed so that its `LibGroupBuffs.lua` and `LibGroupBuffs-1.0.xml` matched that commit
apart from line endings. The owner minimized the window, then ran `/buffy test 5` and
`/buffy test 8`. Both showed the full window with every group ("it works"). The close and
minimize buttons stay hidden during a preview, as r41's own test expects. The client build wasn't
recorded. Bugsy, written after that session, had no problem from Buffy or its library. Leaving
the preview minimizes the window again: checked later the same day (next section). The pin bump
to r41 (Buffy #84, step 2) changes nothing else.

## The Druid recipe from Family/ (#86 part 1, #95) on r41, 2026-12-09

Buffy `aacbeeb` (main 788a473, with #95's `Family/Druid.lua` factory, plus the r41 pin of #98)
with LibGroupBuffs r41 (`9a0ef9c`, identical to the deployed file apart from line endings) and
LibGlass r13, deployed through `Use-LibAt.ps1 -Pin`. It ships the same runtime files as main
088ac55. Wildly was installed in the same client. On a Druid the owner reported that Buffy
works. They checked the Mark of the Wild and Thorns rows, switched Thorns through its modes in
the options (with Disabled hiding the row), and minimized the window, ran `/buffy test`, then
left the preview: the window returned to minimized. Bugsy (SPOTNICK3, written at 18:38 local
time, after the 15:10 deploy) had no problem from `AddOns/Buffy/` or `AddOns/Wildly/`. The client
build wasn't recorded. Not covered: which members each Thorns mode targets (the checklist's
"all five Thorns modes"), Gift of the Wild, and the restock.

## The preview title on one line, LibGroupBuffs 6f2fba7 = r42 (LibGroupBuffs #114), 2026-12-10

The r42 check, run by the LibGroupBuffs session: Buffy main d1d180b (the same runtime files as
088ac55) with the library at `bdb23ec`, whose `LibGroupBuffs.lua` is r42's (MINOR 42, window
layout version 4). The owner ran the preview at both sizes on a minimizable window: the title
"Buffy [Test]" stayed on one line, using the room its hidden close and minimize buttons leave
("it works"). Bugsy was not read: the game went down for maintenance before that session was
saved. The client build wasn't recorded. The pin bump to r42 (#84) changes nothing else.

## Group form rules and Buff Duration, LibGroupBuffs d4433ab = r44 (LibGroupBuffs #121, #123), 2026-12-13

Run by the owner, on Buffy main 537bc5e with the library from the LibGroupBuffs session's PR
builds (deployed by that session):
- **22c7e0f (r43's PR, #122):** in a party of two holding only the single Power Word: Fortitude,
  the Prayer row's left click cast Prayer of Fortitude (both at 59:52, candles from 16 to 15),
  then read "nothing to buff".
- **6e61a5a (r44's PR, #124):** solo, the left click cast Power Word: Fortitude; in a party, it
  cast Prayer of Fortitude ("it works"). Bugsy had no problem from `AddOns/Buffy/` in either
  account's last two sessions (SPOTNICK2 written 22:26, session 342; SPOTNICK3 21:49, session
  816).

That check also corrected #121's premise: on Forever, Power Word: Fortitude, Divine Spirit, Arcane
Intellect and Mark of the Wild last an hour, as their group forms do (the owner's tooltips, and
SpellDuration at 71346). Only Prayer of Shadow Protection outlasts its single, 20 minutes to 10,
hence `grpDuration = 1200` on the Priest's shadow def.

r44 is 094a6c1 (Codex's two fixes on 6e61a5a: solo is checked again at click time, and the refresh
aims at the lowest group form) plus 1acf8ce (the upgrade aims at a single holder in range). Not
re-checked in game: those two fixes, the Buff Duration option turned on, and the Shadow
Protection upgrade.

## Settings pages, step 1: navigation and the Window page (#116)

First run, 43f89eb (BuffyProbe `settings` rev 1, run #736, 2026-12-14, a Priest following Glass UI):
- **Passed:** Buffy and Buffs show the same page with no blank visit; `/buffy config` with Options
  open landed on Buffs (the probe's check); a pending graphics change survived Buffy, Buffs,
  Window, `/buffy config` and Glass UI's Buffy button; the dropdowns open and keep the pick; Scale
  moves 5% a click (Opacity greyed, following Glass UI); the page opens in combat.
- **Failed:** the picture of the window was never drawn, for 5 or 8 groups. Its holder frame had
  one anchor and no height, so the client couldn't place it. The fix gives it the picture's
  height, and a test now requires a height on every one-anchor frame on the page.
- **Bugsy:** one error, `BuffyOptions.lua:261: attempt to call a nil value`. A checkbox's
  `SetNormalTexture` fired the page's `OnSizeChanged` while the Buffs page was still building,
  before its layout existed. The fix guards it and tests a resize mid-build.
- **Not valid:** the large-UI-scale step, because UI Scale waits for Apply and rev 1 didn't ask
  for it (Codex on #117). Rev 2 asks.

Second run, fb34cec (rev 2, run #739, 2026-12-14, the same Priest following Glass UI): **all
16 steps passed**, and Bugsy has no problem for Buffy in that session or the one before.
- **G1, passed.** Buffy and Buffs show the Buffs page with no blank visit. A pending graphics
  change survived Buffy, Buffs, Window, `/buffy config` (the probe's check: page Buffs, in place)
  and Glass UI's Buffy button.
- **G2, passed.** Forever's `WowStyle1DropdownTemplate` and `MinimalSliderWithSteppersTemplate`
  both render and work: the dropdowns open and keep the pick, and Scale moves 5% a click. Opacity
  is greyed with the Glass UI note, since this character follows Glass UI.
- **G3, passed.** The picture of the window draws for 5 and for 8 groups, in Glass UI's colours,
  with the reagent footer.
- **G4, passed.** With a larger UI scale applied (Use UI Scale, Apply), the Window page still
  fits in two columns, with nothing past the edges.
- **G5, passed.** The page opens normally in combat, and Bugsy records no error and no blocked
  action.

Not checked: the narrow layout (the picture under the controls) in game, since the page stayed
wide at every scale tried; the tests cover it at width 200.

Third run, the polished look at 4be78cf (BuffyProbe `look` rev 1, run #744, 2026-12-14, the same
Priest following Glass UI): **all 6 questions yes**, and Bugsy has no problem for Buffy in that
session or the one before.
- The page is darker behind the text, and each section's rows sit in a bordered panel split by
  faint lines. With 5 groups the page fits, and there's no scroll bar.
- The picture draws rounded rows with the window's shine and boxed – and × buttons. Its footer
  shows the Priest's two reagents, 40 candles and 7 Light Feathers, the same counts as the live
  window beside it ("close enough", the owner's note on the overall likeness).
- Opacity shows the lock, "Managed by Glass UI" and its tooltip.
- With 8 groups the picture grows and the scroll bar appears, since the page no longer fits.
- The Buffs page shows its settings as before and still scrolls.

Not checked in game: the wrapped "Managed by Glass UI" note on a narrow page, and the footer
counts following a bag change while the page is open (both in `tests/test_options.lua`).

Fourth run, after the second critique at 08760c8 (BuffyProbe `look` rev 2, run #748, 2026-12-14,
the same Priest): **all 8 questions yes**, and Bugsy has no problem for Buffy in that session or
the one before.
- **8 groups now fit:** the whole picture, its footer and caption show with no scroll bar, now
  that no space is left after the last panel.
- **Frame:** the picture's frame is the window's soft rounded rim, not a square outline.
- **Labels:** "5 groups" and "8 groups" match the labels on the left.
- **Unchanged and still right:** panels, the preview's rows and buttons, the counts (40 candles,
  7 feathers, as the window shows), the Opacity lock, and the Buffs page scrolling.
- **The owner's note:** the Opacity tooltip's wrap split "/reload". Its last line is now "Then
  type /reload." on its own (not checked in game).

## Settings step 2 and the test window buttons on r46 (#116, LibGroupBuffs #131), 2026-12-18

BuffyProbe `buffs` rev 3, run #1188, client 1.60.1 build 71542, a level 57 Mage following Glass UI, Buffy from PR #120
(546d118) with LibGroupBuffs r46 (093b409). Bugsy has no problem for Buffy, its libraries or
the probe in that session.
- **The test window over Options, passed.** Show 8 groups showed "Buffy [Test]" with 8 sample
  groups on top of the Options panel (screenshot), and End test window ended it and greyed
  itself out.
- **Passed:** the overview (its three sections), the class page named "Mage buffs" and the moves
  between Buffy, Mage buffs and Window, `/buffy config` in place (page Buffs, the probe's
  check), a pending graphics change kept, and the Mage buffs page all there and readable.
- **Not run:** the instance picker (steps 10 to 14). The Appears dropdowns stayed on "When
  detected on a group member" (amplifyMode was still `detect` in the saved settings), so the
  instance panel had no reason to show. The combat steps were skipped.



## The game's Escape after Buffy's settings (#121), 2026-12-18

BuffyProbe `escape` rev 1, runs #828 to #831, client 1.60.1 build 71542, a Priest, on PR #122
merged with #120 and LibGroupBuffs PR #134 (0dc91c4). **All 8 questions yes**, and Bugsy (this
account's file, written at the run's last reload) has **no problem seen since the run began**:
no forbidden or blocked action named Buffy, against three of each in sessions 873 and 875
before the fix.
- After visiting the class buffs page and closing Options with Close, Escape stopped a cast and
  cleared the target.
- The search box's Escape closed only the list, with Options still open, and the tick was
  discarded. A bare Escape with the list open closed Options, and that tick was discarded too.
- After a Save and Options' Close (the path through `ExitWithCommit` and `ToggleGameMenu` that
  failed before), Escape still stopped a cast, and the saved change was there.
- In a session where the page was first built in combat, it showed normally with no error.
  **Not established by rev 1** (Codex on #122): whether the list itself was opened in combat.
  Rev 1 had "Appears" put back before that session, and on a default profile Edit instances
  is then hidden, so the step's "yes" may cover the page alone. Its cast question didn't
  require combat either. Rev 2 keeps the list's mode for that session, and the probe watches
  the list open and close in combat itself.
- Rev 1's cleanup pressed Use recommended and saved, which stages the recommendation for every
  instance of that buff: a tester's own choices for it were replaced. Rev 2 undoes only the
  one tick.

Rev 2, runs #835 to #837 and #849 to #852, 2026-12-18, client 1.60.1 build 71542, the same
Priest in a dungeon, on main with LibGroupBuffs r47. The first run skipped the combat part; the
second did it. Bugsy has no problem for Buffy or the probe since.
- **The answers as recorded:** the first run, 6 yes (steps 3 to 9). The second, 7 yes and one
  **unsure**: step 9, whether the saved change showed (the instance count moved by one). The
  owner's note says the step asked its question, then gave an instruction, so there was nothing
  plain to answer; it isn't a yes. The saved change itself was seen in the first run (step 9,
  yes), and after the second the saved instances show the tick undone as step 9 asked.
- **Established now:** in a session where the page was first built in combat, Edit instances
  opened and its Cancel closed it in combat, and the search box's Escape closed only the list
  with Options open, both seen by the probe in combat. Escape then stopped a cast in combat.
- **Escape after Options' Close goes to the Game Menu first** (screenshot): Close returns to the
  menu Options was opened from, so the first Escape closes the menu and the next clears the
  target. That's the game's own behaviour, not Buffy's.
- Rev 3 splits step 9's question from its undo, and says plainly what "Appears" goes back to:
  rev 2's step 17 pointed at "what you noted", which a run starting from a previous run's
  leftover setting noted as the test value.

## Settings step 3: the Casting & Reagents page (#116), 2026-12-18

BuffyProbe `casting` rev 1, run #846, client 1.60.1 build 71542, a Priest in a group, Buffy from
PR #125 (6abdf36) with LibGroupBuffs r47 (494c319) and LibGlass r13. **All 10 questions yes and
the 3 checks passed**, and Bugsy has no problem since the run began.
- **The page:** "Casting & Reagents" sits between "Priest buffs" and Window. Two columns at the
  owner's Options width: the three choices naming the candle, then Skip and the combat note on
  the left; Example clicks with the Prayer of Fortitude icon, the assumptions, the lines and the
  candle note on the right; Vendor restocking under both. Readable, nothing cut off
  (screenshots). The example lines wrap in the right column ("no / candle"), which reads fine.
- **Each choice shown at once:** at a minimum the member count appeared and the examples read
  "2 need it – Power Word: Fortitude, no candle" and "3 or more need it – Prayer of Fortitude,
  1 candle"; they followed the count at 1 and 40. Single buffs only hid the count and Skip and
  said "Always – Power Word: Fortitude, no candle", the combat note staying. Prefer the group
  buff with Skip on added "When nobody needs it – nothing to cast". Both tooltips were there.
- **Restocking:** the target appeared and went with the buy box; nothing was bought.
- **Combat:** choosing Single buffs only in combat took the choice with no error (the probe's
  check ran in combat). After the fight, the group buff row's left click cast the single buff,
  with no candle spent.
- **Put back:** the restore step matched every noted setting (groupMode always, count 3, Skip
  off, buy box off, target 40) before it went on.
- **Not run in game:** the narrow, stacked layout (offline only, as for Window), a Mage or a
  Druid (their wording is tested offline), and rev 2's restore across a `/reload` (Codex on
  #125, tested offline).

## The group minimum on LibGroupBuffs r48 (LibGroupBuffs #138), 2026-12-19

On Forever a group spell reads no range to a unit (`IsSpellInRange` nil beside the single form's
true, LibGroupBuffs run #862), so r45 to r47 counted nobody toward the minimum. r48 reads a
raid-wide group form's reach from its single form (30 yd). Client 1.60.1 build 71542, Buffy main
ebbbc5c with LibGroupBuffs d707643 (the code tagged r48, bfee100), deployed by the LibGroupBuffs
session.
- **Passed, by the owner's word** (relayed by the LibGroupBuffs session): Group buff at a set
  minimum, at 1, with a member missing the buff, cast the group buff. Bugsy has no Buffy problem
  in either account's last four sessions (read by this session).
- **Not checked in game:** Arcane Brilliance and Gift of the Wild (the same table targets, so
  predicted), the refresh and the Shadow Protection upgrade with Skip on, a full raid, and a
  member between 30 and 40 yards (not counted).

## Restocking: what one vendor purchase buys (#130), 2026-12-19

BuffyProbe `restock` rev 1, run #892, client 1.60.1 build 71542, a level 60 Priest (Prayer of
Fortitude rank 2, so Sacred Candles), Buffy main 03f4687 (#135) with LibGroupBuffs r48. The
vendor sold Sacred Candles at 810 copper each, in packs of 1. `GetMerchantItemMaxStack` returned
20, and `GetItemMaxStackSizeByID` 20. The probe had 269 in bag room and plenty of money, and the
stock was unlimited.

| One `BuyMerchantItem` call | Asked | Arrived | Spent | Events |
|---|---|---|---|---|
| one pack | 1 | 1, within 1 s | 810 | first `BAG_UPDATE_DELAYED` at 0.27 s, 1 `ITEM_PUSH`, 1 `MERCHANT_UPDATE` |
| the vendor's maximum | 20 | 20, within 1 s | 16200 | first `BAG_UPDATE_DELAYED` at 0.20 s (2 in all), 1 push, 1 merchant update |
| one over the maximum | 21 | **0** | 0 | none; `UI_ERROR_MESSAGE` "Internal Bag Error" |
| Buffy's own restock (shortfall 41) | 41 | **0** | 0 | none; "Internal Bag Error". Buffy said nothing |

- **On this vendor, a call for more than the maximum bought nothing.** The client refused 21 and 41
  with "Internal Bag Error", and took no money. It accepted 1 and 20.
- **What Buffy sends:** one call per reagent, of its shortfall trimmed to bag room, money and stock
  (`Buffy.lua`, `B.RestockReagents`). So **a restock whose trimmed request is over the vendor's
  maximum buys nothing**, silently. With room and money that's a target more than 20 above the
  count, for example the default 80 with fewer than 60 in the bags. A shortfall of 41 trimmed to
  room for 20 sends 20, which this vendor accepted.
  - It has been this way since restocking shipped in v1.0.0.
  - #135's report only says what arrived, so it stays quiet then too.
  - Measured on one vendor and reagent (Sacred Candles, maximum 20); the rule is the client's, and
    other vendors are assumed to follow it.
- A call up to the maximum delivers in full within a second, with one item push.
- **Several calls of up to the maximum, in one visit, deliver in full.** BuffyProbe `restock`
  rev 2, run #895, the same Priest and vendor: three calls in the same frame, for 20, 20 and 1.
  - All 41 arrived within 2.01 s. The first `BAG_UPDATE_DELAYED` came at 0.38 s, 2 in all, with 3
    item pushes and 3 merchant updates.
  - 33210 copper was spent (41 × 810), and there was no UI error; the owner saw none either.
  - So the fix is to split a request into calls of at most `GetMerchantItemMaxStack`.
- **The fix, checked in game: Buffy's own restock with #137** (BuffyProbe `restock` rev 3, run
  #899, the same Priest and vendor, Buffy main 7cd0010).
  - With 114 candles and a target of 155, opening the vendor made Buffy buy 41 in three calls, of
    20, 20 and 1. None was over the maximum.
  - All 41 arrived within 1.01 s, for 33210 copper, with no UI error.
  - Buffy said "Bought 41 Sacred Candles." once; the owner confirmed it, and no error message.
  - The setting and target were put back (restocking off, target 40), and the check passed.
    Bugsy had nothing from Buffy or the probe.
- **On LibGroupBuffs r49 and `F.PlanRestock` (#130 step 4, PR #141)** (BuffyProbe `restock`
  rev 4, run #907, the same Priest and vendor, Buffy a480003 with r49 e08b6d5).
  - **r49's merchant facts, beside the client's:**

    | r49 | It gave | The client |
    |---|---|---|
    | `API.MerchantItemMaxStack` | 20 | `GetMerchantItemMaxStack` 20: agrees |
    | `API.Money` | 2056037 | `GetMoney` 2056037, a plain number: agrees |
    | `API.BagRoom` | 6 in partial stacks + 13 empty slots × 20 | **not checked independently**: rev 4 compared its sum with r49's own `ItemRoom` (266), which is built from `BagRoom` (Codex P2 on #141). Rev 5 counts the bags itself |

    The secret path (`Money` nil) isn't reachable on this character.
  - **The purchase:** 120 candles left the bags between the reading and the arming (the room
    went from 266 to 386). With 34 in the bags and a target of 75, Buffy bought 41 in three
    calls of 20, 20 and 1, none over the maximum. All arrived within 1.01 s, for 33210 copper,
    with no UI error.
  - **The report:** Buffy said "Bought 41 Sacred Candles." once (the owner confirmed it).
  - **The restore:** the setting and target went back (restocking off, target 40). Bugsy had
    nothing from Buffy or the probe.
- In run #892, the probe's last step recorded a FAIL ("the start wasn't noted"). That was Codex's third P2 on
  #136, fixed after this run. The setting was put back (restocking off, target 40), as
  BuffyAccountDB shows.

## No reagent left (#18, LibGroupBuffs r52)

**Pending acceptance**, in normal play (offline tests only: `tests/test_reagent_count.lua`):
- in a group with none of the reagent, a group row's left click casts the single buff and its
  tooltip says why, naming the group spell ("No reagent for Arcane Brilliance in your bags.");
  buying some brings the group buff back;
- a pull right after the last one is spent: the row casts the single buff in the fight;
- **Reagent Economy** (the perk, spell 1225503): with it and no reagent, the left click still casts
  the group buff. `F.ReagentFree` assumes the perk, or one of its seven namesakes, reads as known.

## Instance IDs (#87), 2026-12-10

"In selected instances" matches by map ID, the 8th value of `GetInstanceInfo()`, from
`Family/Instances.lua`. Where the 31 IDs come from:
- **all 31:** the client's Map table at 1.60.1.71346 (wago.tools), each a dungeon or raid row,
  compared by name;
- **Ruins of Lordaeron (2999):** also measured live in Priestly (`docs/FOREVER-PROBE.md`), which
  is what ties the Map table's ID to `GetInstanceInfo()`.

**Pending acceptance:** one visit to an instance whose name in Buffy's list differs from the
game's: The Deadmines, The Stockade, The Temple of Atal'Hakkar, Krol'Dok Stronghold or Shaper's
Terrace. Set Amplify Magic or Shadow Protection to "In selected instances" with that instance
ticked, then enter it; the row should show. Before #87 it never did.

## GlassUI integration

GlassUI PR #160, the hub roster entry, merged on 2026-10-24 UTC. GlassUI itself is not
released yet (private repository, no tags), so players get the hub entry only once it ships.
These checks remain open and do not block a Buffy release:

- Test GlassUI absent, follow on/off, Pearl, clear/smoked/class tint, and gold/ice accent.
  Change each and reload. Confirm the hub shows pending reload and the effective appearance.
  Local opacity should be disabled while following and restored when follow is off.
- Enable the matching original addon once. Confirm Buffy can follow GlassUI while the original
  keeps its own material and opacity, regardless of library load order.

Record client build, addon/library revision, class, steps, and results before claiming runtime
acceptance or releasing. The newest API dump inspected during implementation was 1.60.1.70532.

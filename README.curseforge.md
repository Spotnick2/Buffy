# Buffy — every group buff, one window

![Buffy in action with Lord Kazzak in the background](https://media.forgecdn.net/attachments/2092/923/buffy-kazzak-gameplay-v1-gif.gif)

**The group buff manager built for World of Warcraft: Forever.** Play a Priest, a Druid or a
Mage, and Buffy shows who in your group or raid is missing your buffs, then casts them in one
click. It brings Priestly, Wildly and Magely together in one addon.

## Who's missing my buff?

![Buffy tracking Arcane Intellect across two groups and pets, with individual member buff status](https://media.forgecdn.net/attachments/2092/945/buffy-mage-raid-png.png)

One row per buff and per group, with the time left on it. **Left-click** a row to cast the group
buff in a group (whenever you like, as with PallyPower, or only when it's needed: your choice), or
the single one when you're solo and once you've learned it. **Right-click** buffs the first member still missing it.
**Hover** for every member and their own timer, and click one to buff just them.

## Made for your class

- **Priest:** Fortitude, Spirit and Shadow Protection. Show Shadow Protection always, when someone
  in the group has it, or only in the instances you pick, and always in battlegrounds if you like.
- **Druid:** Mark and Gift of the Wild, and Thorns on your tanks, yourself, everyone, picked for
  you, or not at all.
- **Mage:** Arcane Intellect and Brilliance, with Amplify and Dampen Magic each set its own way.

## Ready before the pull

- **Place it before the raid:** `/buffy test 5` or `/buffy test 8` previews five or eight full
  groups, so you can move and size the window.
- **Never short on reagents:** counters for the reagents your group buffs use, and
  optional restocking that buys them at the merchant, up to the amount you set.
- **Spend reagents your way:** always use the group buff, only when enough members need it, or
  single buffs only (a group buff whose single you haven't learned still costs a reagent).
- **Safe in combat:** window changes wait until the fight ends.
- **Fewer repeat refusals:** out of combat, when the game refuses your single-target buff
  because someone has a stronger one (a world buff, for example), the row skips them for up to
  30 seconds.

## New in 1.3.0

- **Lower ranks for low-level players:** when Buffy can read a player's level, it casts your single
  buff at the highest rank they should be able to take, and shows `LOW` for someone too low for all
  of them. Group buffs still use your highest rank.
- **See who is dead and who needs a buff:** the number beside each row is split by colour, red for
  alive and missing the buff, grey for dead, white for offline.
- **Rebuff someone revived mid-fight:** right-click their group's row, and the tooltip names who
  is next. Hunters and pets are left out.
- **Out of reagents?** When Buffy can confirm the reagent your group buff needs is missing, the left
  click casts the single buff instead, if you've learned it.
- **A grey timer instead of `?`:** when the game hides buffs, a buff you cast shows an estimated
  time until Buffy can read the real one.
- **Fewer rows at boss pulls:** Shadow Protection, Amplify and Dampen Magic set to *When detected on
  a group member* should stay hidden through the pull if Buffy had already seen that nobody has them.
- **Test window fixes:** it no longer moves your real window, and `/buffy` commands typed during a
  test act on the real one.

Not yet checked in game: the revived right-click, the boss pull fix, the out-of-reagent click, the
grey timer's accuracy, the exact level a rank stops landing at, and a group buff cast with someone
too low for it in the group. Please report how they go.

## Getting started

Install, log in on a Priest, Druid or Mage, and type **`/buffy`** for the window or
**`/buffy config`** for the options. Using Priestly, Wildly or Magely too? Disable the one for your
class, so you don't get two windows.

[Full guide and commands](https://github.com/Spotnick2/Buffy#readme) ·
[Report an issue](https://github.com/Spotnick2/Buffy/issues)

**Game:** World of Warcraft: Forever · **Interface:** 16001 · **Author:** Spotnick

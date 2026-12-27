# Buffy

A group buff manager for **World of Warcraft: Forever**, automatically choosing Priest,
Druid, or Mage behavior. Buffy combines Priestly, Wildly, and Magely through their shared
LibGroupBuffs engine and LibGlass window.

![Buffy in action with Lord Kazzak in the background](https://raw.githubusercontent.com/Spotnick2/Buffy/main/docs/screenshots/buffy-kazzak-gameplay-v1.gif)

| Class | Buffs |
| --- | --- |
| Priest | Fortitude, Spirit, Shadow Protection; instance and aura detection modes |
| Druid | Mark/Gift of the Wild; Thorns on tanks, yourself, everyone, automatically, or disabled |
| Mage | Intellect/Brilliance; independent Amplify and Dampen modes and instance selections |

Left-click a row to cast a group buff when learned, or a single buff otherwise. In a group, the
left click casts the group spell even when everyone has it, so you can recast it whenever you
like, as with PallyPower (see *Skip unnecessary group recasts* below). Solo it casts the single spell, which lasts
as long for less mana and no reagent. The exception is Shadow Protection: its Prayer lasts 20
minutes to the single's 10, so solo the left click can still cast Prayer of Shadow Protection,
for a candle, when your *Left-click in a group* choice allows it. Right-click casts a single buff on the first eligible
member missing it, else the one with the least time left. Hover for individual member
buttons. Reagent counters appear for the spells you know. Secure window changes wait until
combat ends. Unsupported classes create no buff window.

![Buffy tracking Arcane Intellect across two groups and pets, with individual member buff status](https://raw.githubusercontent.com/Spotnick2/Buffy/main/docs/screenshots/buffy-mage-raid.png)

## Commands and settings

`/buffy` toggles the window. Available commands: `show`, `hide`, `config`, `reset`, `pos`,
`test`, `help`, and `toggle`. Help includes localized spell names and dependency diagnostics, and flags any spell name
Buffy could not read from your client. Please include those lines when reporting a problem.

`/buffy test 5` or `/buffy test 8` previews the window with five or eight full groups, so you
can place and size it before a raid. Clicks never cast in the preview. `/buffy test off`, or any
other `/buffy` command, returns to your live group. The preview starts only out of combat, and
if you turn it off in combat the live group returns when combat ends. It also opens from a
minimized window, which minimizes again when the preview ends.

The settings are in **Esc > Options > AddOns > Buffy** (`/buffy config` opens them on your class's
buffs page, in place if Options is already open). They're on four pages (#116):

- **Buffy:** where your settings are saved, whether Buffy follows Glass UI, how to show the
  test window, and the commands and clicks.
- **<Class> buffs** ("Priest buffs" on a Priest): the buffs Buffy tracks; for a buff that only
  matters sometimes (Shadow Protection, Amplify and Dampen Magic), when it appears, and the
  instances it's tracked in, picked in a list you can search and filter, with the
  recommended ones a click away; Thorns' targets; and eligible pets.
- **Casting & Reagents:** when a group buff row's left click spends a reagent, with example
  clicks for your class's buff that change as you choose, and vendor restocking.
- **Window:** show while solo, lock the window, click hints, reagent counts at the foot of the
  window, the member list side, the growth (down keeps the header in place as rows appear, up
  keeps the footer in place), scale and opacity. While Buffy follows Glass UI, Opacity shows a
  lock: Glass UI sets it.
  The page has a picture of the window in your colours, for 5 or 8 groups; it never casts.

Among them:

- **Left-click in a group** (group buffs cost a reagent): *Prefer the group buff* (the default),
  *Group buff at a set minimum* (the number of members you set, 3 by default, must need the
  buff; below it the left click casts the single buff), or *Single buffs only* (no reagent). Only
  members within range of the single buff (30 yards) whose buffs can be read count, when they are missing the
  buff, have under 10 minutes of it left (single or group), or, for Shadow Protection, only have
  the shorter single. A click on a group buff whose single form you haven't learned casts the
  group buff whenever it casts, whatever you choose here (*Skip unnecessary group recasts* can
  still hold it back when nobody needs it). In combat, a change here reaches the buttons only after the
  fight: the game keeps the spell a button held when combat started.
- **Out of the reagent**, the left click casts the single buff, and the row's tooltip says why. It
  casts even when nobody needs the buff, with *Skip unnecessary group recasts* on too. In
  combat the game keeps the spell the button held, so running out then changes nothing until the
  fight ends. Buffy keeps the group buff when it can't tell which reagent your rank uses, when you
  haven't learned the single buff, or with the Reagent Economy perk (not checked in game yet).
- **Skip unnecessary group recasts** (off by default, PallyPower's *Buff Duration*): when on, a
  group buff row's left click casts only when someone is missing the buff or its group form has
  under 10 minutes left, and for Shadow Protection also when the group only has the 10-minute
  single (Prayer of Shadow Protection lasts 20). Off, every left click in a group casts the group
  spell, for a reagent, unless your choice above says otherwise. This covers only the row's own
  left click: a click on a member in a row's list doesn't use it. It casts on that member when
  they can take the buff, and spends a reagent when that cast is the group buff.
- **Priest:** *Always show Shadow Protection in battlegrounds*, whichever mode Shadow
  Protection otherwise uses.
- **Vendor restocking** (off by default): the reagents for the group buffs you know and track.
  Priests buy Holy or Sacred Candles for the Prayers they know (Sacred for Prayer of Spirit and
  Prayer of Shadow Protection at any rank, and for Prayer of Fortitude from rank 2), Druids the
  Gift of the Wild reagent for their rank, and Mages Arcane Powder once they know Arcane
  Brilliance. When you open a merchant who sells them for gold, Buffy buys up to the target you
  set, within your money, bag space and the merchant's stock, in purchases of up to what the
  merchant sells at once, and then says how many more are in your bags. A reagent that depends on
  a spell's rank (Holy Candles, the Gift reagent) is bought only when the spellbook shows the
  rank. When the game hides your gold, nothing is bought.

Settings are shared by characters of the same class. Position and visibility are per character.
Buffy starts with fresh settings and does not import settings from the original addons.
Disable the matching original addon when using Buffy to avoid duplicate buff windows. If you keep
it, it buys no reagents while Buffy is loaded: only Buffy restocks.

## Good to know

- Checked on the live client (a Druid and a Mage): the window, the 5- and 8-group preview (from
  a minimized window too), both growth directions, the reagent footer, switching the Druid's
  Thorns mode, and closing and minimizing in combat. Who each Thorns mode targets has passed
  offline tests only. Vendor restocking was checked in game on a Priest (41 Sacred Candles, in
  purchases of 20, 20 and 1); a Druid's and a Mage's restocking, and battleground Shadow
  Protection, have passed offline tests only. Version 1.3.0 was played in groups of 2 and 5, short of its
  final boss pull fix. Not checked in game yet: the left click once you're out of a reagent, a grey
  timer against the real one, a group buff cast on somebody too low for it, the exact level limit,
  the right click on somebody revived in combat, and *When detected on a group member* at a boss
  pull. Please report anything that misbehaves.
- The window's text uses the font your client's language uses. Korean and Chinese clients should
  now see names instead of empty boxes (not yet checked on those clients). English and Russian
  clients see no change.
- A `?` beside a member's class icon means the spell's range is unknown. A `?` instead of a
  timer means Buffy can't read that aura right now (the game hides buffs in combat) and has
  nothing to count down from. After you cast the buff on someone while Buffy can't read it, their
  timer turns **grey**: it's estimated from your cast, and the first real reading replaces it. It
  can be wrong, since a dispel can end the buff sooner. A remembered timer that would outlast your
  cast keeps counting down instead. Some bosses keep buffs hidden out of combat too until the group
  leaves the dungeon (Mor Grayhoof in Lower Blackrock Spire), and there the grey timers are all
  Buffy has. Between fights there, a click on the row that casts the single buff goes to a member
  still on `?` before one with a grey timer; a shorter remembered timer can still come first. In
  combat the row keeps the target it had when the fight began, so a second click can go to the
  same member. A single buff cast on a pet gives it no grey timer: after Thorns on a pet never read, it
  stays on `?`, and the row can keep choosing it.
- *When detected on a group member* (Shadow Protection, Amplify and Dampen Magic) goes by the last
  time Buffy could read the group's buffs. The game hides them as a boss fight begins: a row that was
  hidden stays hidden, and one that was shown stays shown. If you cast the buff yourself, its row can
  appear once Buffy can rebuild its window, after the fight; one somebody else gives meanwhile may
  only show once buffs can be read again. After a `/reload` in the middle of a fight, or for a group
  Buffy hasn't read yet, the rows show until then. Not checked at a boss pull yet.
- The number beside a row's icon counts the members without the buff: **red** when they're alive,
  muted red when Buffy only remembers it from before combat, **grey** when they're dead, white when
  they're offline. A row where everybody is dead says `DEAD`.
- When a player in a row's group dies and is revived during a fight, the row's right click casts the
  single buff on them, up to two clicks per revival. With several players revived, each gets a first
  click before anyone gets a second, and the row's tooltip names who is next. Hunters (Feign Death could look like a
  death) and pets are left out. Not checked in game yet.
- On a low-level player, Buffy casts the single buff at the highest rank you know that they can
  take: up to 10 levels above theirs, the classic limit (the exact limit isn't measured on Forever). The
  group buff always uses your highest rank, and so does the single when Buffy can't read their level. A player too low for every rank you know
  shows `LOW` and isn't counted as missing. When only low-level players are missing a buff, the
  left click casts the single buff on one of them within range, without a reagent. With all of them
  out of range, it can still cast the group buff, for a reagent, though everyone else has it; with
  *Skip unnecessary group recasts* on, it casts nothing then.
- Hunter and warlock pets don't count for Fortitude, Divine Spirit, Shadow Protection, Mark of
  the Wild or Arcane Intellect, and aren't offered as their targets. On Forever these pets scale
  from their master. Druid Thorns in *Everyone* mode includes pets when *Track eligible pets* is on.
- When the game refuses a single-target buff with "A more powerful spell is already active" (a
  world buff such as Might of Stormwind or Warchief's Blessing, or Camp Benefits) out of combat,
  any click on the row that casts the single buff skips that member for up to 30 seconds: the
  right click, and the left click whenever it casts the single buff (before you know the group
  form, solo, below your set minimum, or with *Single buffs only*). Entering combat forgets it, and so can a change to
  their buffs. Buffy can't tell in advance whose buff is stronger than yours, so the first cast on
  that member still fails, and when everyone left has been refused the click casts nothing. You
  can still pick them yourself from the member list.
- Buffy learns how long each buff lasts from the buffs it sees, and times a buff with that when
  the game doesn't report its length. What it learned is kept through game updates and relearned
  only when the game's Interface version changes. Updating from a version before 1.0.5 relearns
  them once.
- *In selected instances* (Priest Shadow Protection, Mage Amplify and Dampen Magic) recognizes
  the instance itself, not its name, so it works on a client in any language. Before 1.1.0, The
  Deadmines, The Stockade, The Temple of Atal'Hakkar, Krol'Dok Stronghold and Shaper's Terrace
  were never recognized, even when ticked. Your ticked instances are kept.
- The two Forever raids start with advice from logged raid nights: The Barrow Deeps showed no
  Shadow damage, so Shadow Protection isn't pre-ticked there, while Hyjal Summit's Kathris the
  Haunted and Anara Chillwind deal plenty. Dampen Magic is pre-ticked for both, which hit hard with
  magic. These defaults fill in a class Buffy has no settings for yet on your account; a class
  you've already played keeps its ticks. The tooltips in the instance list name the encounters.

## GlassUI

GlassUI is optional and not released yet; until it is, Buffy uses its Clean look. Once a
GlassUI version with the Buffy roster entry is available, Buffy appears in its hub while
loaded and follows its material, body tint/backing, and accent. Change its follow
switch or appearance in GlassUI, then `/reload`. Local opacity is disabled while following;
its saved value returns when following is off. Without a compatible suite, Buffy uses Clean.
Class/spec icons and buff-status colors retain their meaning.

## Development

This checkout needs the companion LibGroupBuffs implementation; see
[implementation status](https://github.com/Spotnick2/Buffy/blob/main/docs/IMPLEMENTATION.md). A source archive without embedded libraries
is not a game installation. Build a staged package using:

```powershell
# $lib and $glass: LibGroupBuffs and LibGlass checked out at the tags .pkgmeta pins
pwsh tests/run.ps1 -Library $lib -LibGlass $glass
pwsh Tools/package.ps1 -Library $lib -LibGlass $glass
$env:LIBGROUPBUFFS = $lib
$env:LIBGLASS = $glass
python tests/check_package.py .work/package --version dev --lua "C:\Program Files (x86)\Lua\5.1\lua.exe"
```

The check compares the staged files with the committed ones (`git show HEAD`), so commit first.
The package script requires a fresh destination. Pass `-Destination` for another staging
directory. `Tools/deploy.ps1` is a separate, explicit development deployment tool.

Offline validation does not establish in-game acceptance. Use the checklist in
[docs/ACCEPTANCE.md](https://github.com/Spotnick2/Buffy/blob/main/docs/ACCEPTANCE.md), including a full restart to verify persistence.

CurseForge project: **1760483**. Interface: **16001**. Author: **Spotnick**.

# Damage taken in the Forever raids

The evidence for the Shadow Protection and Amplify/Dampen Magic defaults of the two Forever raids
(`Classes/Priest.lua`, `Classes/Mage.lua`). Priestly and Magely use the same defaults.

## Source and method

- Three Warcraft Logs reports that the owner supplied on 2026-12-10, on build 1.60.1: one raid
  night in The Barrow Deeps, where every encounter was killed, and two in Hyjal Summit. The second
  Hyjal night covers Council of Thorns, Nythus the Dreambound (killed) and The Wild King (9
  pulls, not killed). Report codes and player names are not kept here.
- Read through the Warcraft Logs v2 API (`forever.warcraftlogs.com`): for each boss pull, the
  `DamageTaken` table for friendly units, by ability. The percentages are each boss's share of
  the damage players took. All pulls are summed, wipes included, since protection matters most
  while learning a fight.
- Left out as self-inflicted: Dark Rune, Demonic Rune, Goblin Sapper Charge, Hellfire, Shadow
  Word: Death's backlash (1309598, 1309636), and any ability with an id under 1,000,000. Those are
  players' own abilities, which an encounter turns on the raid.
- One raid team. Council of Thorns (27 pulls over two nights) weighs more than a boss killed on
  the first try. "Melee" is mostly on the tanks.

## The Barrow Deeps (10 player, map 3052)

No Shadow damage on any encounter in this sample (after the exclusions above). Every encounter is 52-85% magic.

| Encounter | Pulls | Magic | Main damage |
|---|---|---|---|
| Well of Sorrow | 5 | 75% | Frost: Power Overwhelming, Merciless Flood |
| Chillhowl | 3 | 85% | Frost: Blizzard, Stalagmite Upheaval, Rime Slam |
| Khalith the Dreadspinner | 6 | 66% | Nature: Ruinous Blight |
| Elder Tangleclaw | 3 | 52% | Fire: Flame Nova; Nature: Chain Lightning |
| Amethrax | 2 | 59% | Arcane: Geode Pulse, Unstable Amethyst |

Overall: Frost 41%, Physical 30%, Nature 20%, Arcane 5%, Fire 3%.

## Hyjal Summit (20 player, map 2981)

| Encounter | Pulls | Magic | Shadow | Main damage |
|---|---|---|---|---|
| Bandalar, Summit Guardian | 2 | 62% | 0% | Nature: Thorns Aura, Heaven's Wrath |
| Ancient of Decay | 5 | 69% | 0% | Nature: Mycosis, Spore Explosion |
| Time-Lost Battalion | 4 | 52% | 0.1% | Arcane: Phasic Rend; mixed: Chaotic Attack |
| Old Gloomlurker | 1 | 35% | 0% | Physical: Gruesome Wail; Nature: Writhing Agony |
| Gharalis the Abyssal | 1 | 22% | 8% | Physical: Boiling Scream; Shadow: Rotting Spit |
| Kathris the Haunted | 5 | 92% | 92% | Shadow: Malady, Haunt, Shadow Vent, Fractured Soul |
| Anara Chillwind | 7 | 87% | 21% | Arcane: Lunar Mark, Lunar Cascade; Shadow: Singularity |
| Elder Minderel | 5 | 58% | 0.5% | Arcane: Moonfire; Nature: Debilitate |
| Tracker Stillwind | 3 | 45% | 0% | Physical: Serrated Barb; Frost: Biting Chill |
| Sylvestris Dusksong | 1 | 24% | 0% | Physical: Ricochet, Shoot; Nature: Storm Leap |
| Council of Thorns | 17 + 10 | 35% / 36% | 0% | Physical: melee; Nature: Hurricane, Mass Insect Swarm |
| Nythus the Dreambound | 2 + 7 (1 kill) | 82% / 82% | 2% / 0.4% | Nature: Rootbound Agony, Crushing Brambles |
| The Wild King | 9 (no kill) | 83% | 0% | Nature: Dreamfall, Cosmic Wrath |

Where an encounter appears on both nights, the two figures are first night / second night.
Overall, first night: Physical 48%, Nature 20%, Arcane 15%, Shadow 9%, Fire 3%, Frost 3%.

## The defaults

| Raid | Shadow Protection | Amplify Magic | Dampen Magic |
|---|---|---|---|
| The Barrow Deeps | off (was on) | off | **on** (was off) |
| Hyjal Summit | on | off | **on** (was off) |

Settings live in the account's class profile (`BuffyAccountDB.classes[<class>]`), shared by every
character of that class. `B.InitConfig()` fills a raid's choice only when that profile has none, so
the new defaults reach a class with no Buffy profile yet on the account. Existing choices are kept.

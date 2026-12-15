local H = dofile("tests/harness.lua")
local B = H.load("DRUID")
local members = { { unit = "player", class = "DRUID" }, { unit = "party1", class = "WARRIOR" },
    { unit = "partypet1", class = "PET_HUNTER" } }
WoW.SetUnit("party1", { class = "WARRIOR", role = "TANK" })
WoW.groupMembers = 2
local def = B.class.defs[2]
B.SetConfig("thornsMode", "everyone")
H.eq(#B.engine:MembersFor(def, members), 3, "everyone thorns includes tracked pets")
B.SetConfig("trackPets", false)
H.eq(#B.engine:MembersFor(def, members), 2, "everyone thorns leaves pets out when pets are not tracked")
B.SetConfig("trackPets", true)
-- Mark/Gift: Forever refuses stat buffs on hunter and warlock pets; other pets keep it.
local mark = B.class.defs[1]
local petMix = { { unit = "player", class = "DRUID" }, { unit = "partypet1", class = "PET_HUNTER" },
    { unit = "partypet2", class = "PET_WARLOCK" }, { unit = "partypet3", class = "PET" } }
local markFor = B.engine:MembersFor(mark, petMix)
H.eq(#markFor, 2, "mark excludes hunter and warlock pets")
H.eq(markFor[2] and markFor[2].class, "PET", "mark keeps other pet types")
B.SetConfig("thornsMode", "self")
H.eq(B.engine:MembersFor(def, members)[1].unit, "player", "self targeting")
B.SetConfig("thornsMode", "tanks")
B.class.forgetRoster()
H.eq(B.engine:MembersFor(def, members)[1].unit, "party1", "tank targeting")
B.SetConfig("thornsMode", "default")
H.eq(B.class.effectiveMode(), "tanks", "automatic targets assigned tanks")
WoW.units.party1.role = "NONE"
WoW.dispatch("PLAYER_ROLES_ASSIGNED")
H.eq(B.class.effectiveMode(), "self", "role change invalidates tank cache")
B.SetConfig("thornsMode", "disabled")
H.eq(B.IsBuffEnabled("thorns"), false, "disabled thorns")

B.SetConfig("thornsMode", "self")
H.eq(#B.engine:MembersFor(def, members), 1, "self thorns never covers pets")
B.SetConfig("thornsMode", "tanks")
WoW.units.party1.role = "TANK"
WoW.dispatch("PLAYER_ROLES_ASSIGNED")
H.eq(#B.engine:MembersFor(def, members), 1, "tank thorns never covers pets")

B = H.load("MAGE")
local intellect, amplify = B.class.defs[1], B.class.defs[2]
local intFor = B.engine:MembersFor(intellect, petMix)
H.eq(#intFor, 2, "intellect excludes hunter and warlock pets")
H.eq(intFor[2] and intFor[2].class, "PET", "intellect keeps other pet types")
H.eq(#B.engine:MembersFor(amplify, petMix), 4, "amplify keeps every pet")

B = H.load("PRIEST")
local fort = B.class.defs[1]
H.eq(#B.engine:MembersFor(fort, members), 2, "fortitude excludes hunter pets")
local priestFor = B.engine:MembersFor(fort, petMix)
H.eq(#priestFor, 2, "fortitude excludes hunter and warlock pets")
H.eq(priestFor[2] and priestFor[2].class, "PET", "fortitude keeps other pet types")
local spiritFor = B.engine:MembersFor(B.class.defs[2], petMix)
H.eq(#spiritFor, 2, "spirit excludes hunter and warlock pets")
H.eq(spiritFor[2] and spiritFor[2].class, "PET", "spirit keeps other pet types")
local shadowFor = B.engine:MembersFor(B.class.defs[3], petMix)
H.eq(#shadowFor, 2, "shadow protection excludes hunter and warlock pets")
H.eq(shadowFor[2] and shadowFor[2].class, "PET", "shadow protection keeps other pet types")
local shadow = B.class.defs[3]
local groups, ord = { [1] = { { unit = "player", class = "PRIEST" } } }, { 1 }
H.eq(B.IsVisible(shadow, groups, ord), false, "detect hidden without aura")
H.eq(B.Get("shadowInBG"), false, "battleground override defaults off")
WoW.instanceName, WoW.instanceType = "Warsong Gulch", "pvp"
H.eq(B.IsVisible(shadow, groups, ord), false, "battleground retains detect when disabled")
B.SetConfig("shadowInBG", true)
for _, mode in ipairs({ "detect", "instance", "always" }) do
    B.SetConfig("shadowMode", mode)
    H.eq(B.IsVisible(shadow, groups, ord), true, "battleground override in " .. mode)
end
B.SetConfig("shadowMode", "detect")
WoW.instanceType = "arena"
H.eq(B.IsVisible(shadow, groups, ord), false, "arena is separate from battleground")
WoW.instanceType = "none"
H.eq(B.IsVisible(shadow, groups, ord), false, "leaving battleground restores detection")
WoW.SetAura("player", shadow.sngl, 600, 300, shadow.snglID)
H.eq(B.IsVisible(shadow, groups, ord), true, "detect visible with aura")
WoW.locale = "frFR"
WoW.DefineSpell(976, "Protection contre l'ombre")
WoW.Know(976, "Protection contre l'ombre")
WoW.dispatch("SPELLS_CHANGED")
WoW.ClearAuras("player")
WoW.SetAura("player", "Protection contre l'ombre", 600, 300, 976)
H.eq(B.IsVisible(shadow, groups, ord), true, "detect uses localized names")
B.SetConfig("shadowMode", "instance")
WoW.instanceName, WoW.instanceType, WoW.instanceMapID = "Localized Lordaeron", "party", 2999
B.SetInstance("shadow", "Ruins of Lordaeron", true)
H.eq(B.IsVisible(shadow, groups, ord), true, "priest instance map alias")
WoW.instanceType = "none"
H.eq(B.IsVisible(shadow, groups, ord), false, "outdoors is not an instance")
-- Raid defaults from full-clear logs: no Shadow damage in The Barrow Deeps, Kathris and Anara in Hyjal.
WoW.instanceName, WoW.instanceType, WoW.instanceMapID = "The Barrow Deeps", "raid", 3052
H.eq(B.IsVisible(shadow, groups, ord), false, "priest: Barrow Deeps not pre-ticked")
WoW.instanceName, WoW.instanceMapID = "Hyjal Summit", 2981
H.eq(B.IsVisible(shadow, groups, ord), true, "priest: Hyjal Summit pre-ticked")
WoW.instanceType = "none"
B.SetConfig("shadowMode", "detect")
WoW.inCombat, WoW.secret, WoW.auraReadsThrow = true, true, true
H.eq(B.IsVisible(shadow, groups, ord), true, "blocked aura does not remove row")

-- Refusal memory (LibGroupBuffs r39, #97): Buffy forwards the library's events,
-- so a cast the client refuses with "A more powerful spell is already active"
-- (from the window or anywhere else: no click is tracked) moves the row's
-- click-time target to the next member. The client's own
-- sequence, as the library measured it: SENT, FAILED with its castGUID, then
-- UI error 57 with SPELL_FAILED_AURA_BOUNCED.
B = H.load("PRIEST")
rawset(_G, "SPELL_FAILED_AURA_BOUNCED", "A more powerful spell is already active")
WoW.SetUnit("party1", { name = "Sten", class = "WARRIOR" })
WoW.SetUnit("party2", { name = "Mirel", class = "MAGE" })
WoW.groupMembers = 3
local fortDef = B.class.defs[1]
local trio = { { unit = "player" }, { unit = "party1" }, { unit = "party2" } }
WoW.SetAura("player", fortDef.sngl, 3600, 3000, fortDef.snglID)
H.eq(B.engine:PickTarget(trio, fortDef, false), "party1", "refusal: the first missing member before a refusal")
H.check(B.ui.RefusalEvents ~= nil, "refusal: the library has refusal memory (r39)")
if B.ui.RefusalEvents then
    WoW.dispatch("UNIT_SPELLCAST_SENT", "player", "Sten", "Cast-1", fortDef.snglID)
    WoW.dispatch("UNIT_SPELLCAST_FAILED", "player", "Cast-1", fortDef.snglID)
    WoW.dispatch("UI_ERROR_MESSAGE", 57, SPELL_FAILED_AURA_BOUNCED)
    H.check(B.engine:RefusalOf("party1", fortDef) ~= nil, "refusal: Buffy's forwarded events teach the library")
    H.eq(B.engine:PickTarget(trio, fortDef, false, nil, true), "party2", "refusal: the click-time pick moves past the refused member")
    H.eq(B.engine:PickTarget(trio, fortDef, false), "party1", "refusal: the aim wired between clicks does not (combat clears refusals)")
    H.eq(B.engine:GroupStat(trio, fortDef).nMiss, 2, "refusal: the refused member still counts as missing")
    WoW.dispatch("PLAYER_REGEN_DISABLED")
    H.eq(B.engine:RefusalOf("party1", fortDef), nil, "refusal: entering combat, forwarded too, forgets it")
    WoW.dispatch("PLAYER_REGEN_ENABLED")
end
-- A pet leaving prunes the engine, which drops its refusals (#97), so one back
-- within 30 s isn't skipped for a refusal it no longer has.
do
    local pruned, real = 0, B.engine.PruneCache
    B.engine.PruneCache = function(...) pruned = pruned + 1; return real(...) end
    WoW.dispatch("UNIT_PET", "party1")
    B.engine.PruneCache = real
    H.eq(pruned, 1, "UNIT_PET prunes the engine")
end
-- Test mode drops the aura updates that would clear a refusal, but refusals
-- are still learned (an action-bar cast), so leaving it forgets them all.
if B.ui.RefusalEvents then
    SlashCmdList.BUFFY("test 5")
    H.check(B.previewActive, "refusal: test mode is on")
    WoW.dispatch("UNIT_SPELLCAST_SENT", "player", "Sten", "Cast-2", fortDef.snglID)
    WoW.dispatch("UNIT_SPELLCAST_FAILED", "player", "Cast-2", fortDef.snglID)
    WoW.dispatch("UI_ERROR_MESSAGE", 57, SPELL_FAILED_AURA_BOUNCED)
    H.check(B.engine:RefusalOf("party1", fortDef) ~= nil, "refusal: learned during test mode")
    SlashCmdList.BUFFY("test off")
    H.check(not B.previewActive, "refusal: test mode is off")
    H.eq(B.engine:RefusalOf("party1", fortDef), nil, "refusal: leaving test mode forgets it")
end

B = H.load("MAGE")
local amplify, dampen = B.class.defs[2], B.class.defs[3]
B.SetConfig("amplifyMode", "always")
H.eq(B.IsVisible(amplify, groups, ord), true, "amplify always")
H.eq(B.IsVisible(dampen, groups, ord), false, "dampen independent detect")
B.SetConfig("dampenMode", "instance")
WoW.instanceName, WoW.instanceType, WoW.instanceMapID = "Onyxia's Lair", "raid", 249
H.eq(B.IsVisible(dampen, groups, ord), true, "dampen instance default preserved")
B.SetInstance("dampen", "Onyxia's Lair", false)
H.eq(B.IsVisible(dampen, groups, ord), false, "instance opt out")
-- Raid defaults from full-clear logs: Dampen pre-ticked for both Forever raids, Amplify for neither.
B.SetConfig("amplifyMode", "instance")
for _, raid in ipairs({ { "The Barrow Deeps", 3052 }, { "Hyjal Summit", 2981 } }) do
    WoW.instanceName, WoW.instanceType, WoW.instanceMapID = raid[1], "raid", raid[2]
    H.eq(B.IsVisible(dampen, groups, ord), true, "mage: " .. raid[1] .. " Dampen pre-ticked")
    H.eq(B.IsVisible(amplify, groups, ord), false, "mage: " .. raid[1] .. " Amplify not pre-ticked")
end
B.SetConfig("amplifyMode", "always")
WoW.instanceName, WoW.instanceType, WoW.instanceMapID = "Onyxia's Lair", "raid", 249

-- #87: instances match by map ID (Family/Instances.lua), whatever name the client returns.
H.eq(#B.class.instances, #H.ns.family.instances, "mage: every registry instance has a recommendation")
local ids = {}
for _, entry in ipairs(B.class.instances) do
    H.check(type(entry.mapID) == "number" and entry.mapID > 0, "mage: " .. entry.key .. " has a map ID")
    H.check(not ids[entry.mapID], "mage: map ID " .. tostring(entry.mapID) .. " is unique")
    ids[entry.mapID] = true
end
-- The five whose key isn't the client's name never matched by name; they do by ID now.
B.SetConfig("amplifyMode", "instance")
for _, case in ipairs({ { "The Deadmines", "Deadmines", 36 }, { "The Stockade", "Stormwind Stockade", 34 },
        { "The Temple of Atal'Hakkar", "Sunken Temple", 109 },
        { "Krol'Dok Stronghold", "Krol'dok Stronghold", 3039 },
        { "Shaper's Terrace", "The Shaper's Terrace", 3001 } }) do
    B.SetInstance("amplify", case[1], true)
    WoW.instanceName, WoW.instanceType, WoW.instanceMapID = case[2], "party", case[3]
    H.eq(B.IsVisible(amplify, groups, ord), true, "by ID: " .. case[1] .. " as the client names it")
end
-- A localized name: same ID, other text.
WoW.instanceName, WoW.instanceMapID = "Les Mortemines", 36
H.eq(B.IsVisible(amplify, groups, ord), true, "by ID: a localized name")
-- Amplify and Dampen keep independent choices for one instance.
B.SetInstance("dampen", "The Deadmines", false)
H.eq(B.IsVisible(dampen, groups, ord), false, "dampen's own choice for the same instance")
-- A familiar name with an ID the registry doesn't have is not a match, and is reported.
WoW.instanceName, WoW.instanceMapID = "The Deadmines", 99999
WoW.messages = {}
H.eq(B.IsVisible(amplify, groups, ord), false, "a known name with an unknown ID is not taken by name")
local said = false
for _, line in ipairs(WoW.messages) do if tostring(line):find("Unrecognized instance", 1, true) then said = true end end
H.check(said, "an unknown ID in a party is reported")
WoW.instanceName, WoW.instanceMapID = "Deadmines", 0
H.eq(B.IsVisible(amplify, groups, ord), false, "map ID 0 matches nothing")
WoW.instanceType, WoW.instanceMapID = "none", 36
H.eq(B.IsVisible(amplify, groups, ord), false, "outdoors is never an instance")

-- The saved key is entry.key, not the label (#87): a label that differs from
-- the key leaves an explicit false where it is and seeds nothing under the label.
local onyxia
for _, entry in ipairs(B.class.instances) do if entry.key == "Onyxia's Lair" then onyxia = entry end end
onyxia.label = "Onyxia's Lair (renamed)"
B.InitConfig()
B.InitConfig()
local savedDampen = B.Get("dampenInstances")
H.eq(savedDampen["Onyxia's Lair"], false, "relabelled: the explicit false stays under the key")
H.eq(savedDampen["Onyxia's Lair (renamed)"], nil, "relabelled: nothing seeded under the label")
WoW.instanceName, WoW.instanceType, WoW.instanceMapID = "Onyxia's Lair", "raid", 249
B.SetInstance("dampen", onyxia.key, true)
H.eq(B.IsVisible(dampen, groups, ord), true, "relabelled: a choice written by key is the one read")
-- The instance picker's row shows the label, and Save writes the key.
H.openSettings("Buffs")
local picker = B.optionsPanel.picker
picker.Open(dampen)
local cb
for _, row in ipairs(picker.shown) do if row.entry.key == "Onyxia's Lair" then cb = row end end
H.check(cb ~= nil, "relabelled: the picker's row is bound to the key")
H.eq(cb and cb.text:GetText(), "Onyxia's Lair (renamed)", "relabelled: the row shows the label")
if cb then
    cb:SetChecked(false)
    cb:GetScript("OnClick")(cb)
end
picker.Save()
H.eq(B.Get("dampenInstances")["Onyxia's Lair"], false, "relabelled: the checkbox writes the key")
H.eq(B.Get("dampenInstances")["Onyxia's Lair (renamed)"], nil, "relabelled: the checkbox writes nothing under the label")
H.done("classes")

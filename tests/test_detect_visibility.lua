local H = dofile("tests/harness.lua")

local priest = H.load("PRIEST")
priest.SetConfig("showSolo", true)
priest.SetConfig("trackFort", false)
priest.SetConfig("trackSpirit", false)
WoW.flushTimers()
H.eq(priest.ui:IsVisible(), false, "Priest hidden with only undetected Shadow Protection")
WoW.SetAura("player", "Shadow Protection", 600, 600)
WoW.dispatch("UNIT_AURA", "player")
WoW.flushTimers()
H.eq(priest.ui:IsVisible(), true, "Priest reopens when Shadow Protection appears")
priest.ui:Close(true)
WoW.dispatch("UNIT_AURA", "player")
WoW.flushTimers()
H.eq(priest.ui:IsVisible(), false, "detected aura respects manual close")

local mage = H.load("MAGE")
mage.SetConfig("showSolo", true)
mage.SetConfig("trackIntellect", false)
mage.SetConfig("trackDampen", false)
WoW.flushTimers()
H.eq(mage.ui:IsVisible(), false, "Mage hidden with only undetected Amplify Magic")
WoW.inCombat = true
WoW.auraReadsThrow = true
WoW.SetAura("player", "Amplify Magic", 600, 600)
WoW.dispatch("UNIT_AURA", "player")
WoW.flushTimers()
H.eq(mage.ui:IsVisible(), false, "Mage stays hidden while combat blocks aura reads")
WoW.auraReadsThrow = false
WoW.inCombat = false
WoW.dispatch("PLAYER_REGEN_ENABLED")
WoW.flushTimers()
H.eq(mage.ui:IsVisible(), true, "Mage reopens for aura added during combat")
H.eq(#WoW.combatWrites, 0, "detect visibility causes no secure writes in combat")

-- #96: a hidden window reopens for an aura only when a detect-mode buff is now
-- on the unit whose aura changed. An updated or removed aura can't be named
-- (AuraEventIsRelevant passes every one), and each ContentChanged on a hidden
-- window that still WantsOpen is a full rebuild 0.1 s later.
do
    local p = H.load("PRIEST")
    p.SetConfig("showSolo", true)
    p.SetConfig("trackFort", false)
    p.SetConfig("trackSpirit", false)
    WoW.flushTimers()
    H.eq(p.ui:IsVisible(), false, "#96: Priest hidden for want of rows")
    local updates, real = 0, p.ui.Update
    p.ui.Update = function(...) updates = updates + 1; return real(...) end
    for i = 1, 20 do
        WoW.dispatch("UNIT_AURA", "player", { removedAuraInstanceIDs = { i } })
        WoW.flushTimers()
    end
    H.eq(updates, 0, "#96: 20 aura changes that give no row rebuild nothing")
    H.eq(p.ui:IsVisible(), false, "#96: still hidden")
    -- A detected buff landing still reopens, with one rebuild.
    WoW.SetAura("player", "Shadow Protection", 600, 600)
    WoW.dispatch("UNIT_AURA", "player", { updatedAuraInstanceIDs = { 99 } })
    WoW.flushTimers()
    H.eq(p.ui:IsVisible(), true, "#96: a detected Shadow Protection reopens")
    H.eq(updates, 1, "#96: reopening is one rebuild")
    -- A manual close stops it before any aura read.
    p.ui:Close(true)
    updates = 0
    local reads, realRead = 0, p.engine.ReadAura
    p.engine.ReadAura = function(...) reads = reads + 1; return realRead(...) end
    WoW.dispatch("UNIT_AURA", "player", { updatedAuraInstanceIDs = { 100 } })
    WoW.flushTimers()
    p.engine.ReadAura = realRead
    H.eq(p.ui:IsVisible(), false, "#96: a manual close stays closed")
    H.eq(updates, 0, "#96: a manual close rebuilds nothing")
    H.eq(reads, 0, "#96: a manual close reads no aura")
    WoW.ClearAuras("player")
end

-- #96: a buff not in detect mode, or turned off, never reopens a hidden window.
do
    local m = H.load("MAGE")
    m.SetConfig("showSolo", true)
    m.SetConfig("trackIntellect", false)
    m.SetConfig("amplifyMode", "instance")
    m.SetConfig("trackDampen", false)
    WoW.flushTimers()
    H.eq(m.ui:IsVisible(), false, "#96: Mage hidden (Amplify by instance, outdoors)")
    local updates, real = 0, m.ui.Update
    m.ui.Update = function(...) updates = updates + 1; return real(...) end
    WoW.SetAura("player", "Amplify Magic", 600, 600)
    WoW.SetAura("player", "Dampen Magic", 600, 600)
    WoW.dispatch("UNIT_AURA", "player", { updatedAuraInstanceIDs = { 1 } })
    WoW.flushTimers()
    H.eq(updates, 0, "#96: Amplify by instance and Dampen off don't rebuild")
    H.eq(m.ui:IsVisible(), false, "#96: Mage stays hidden")
    WoW.ClearAuras("player")
end

-- #96 (Codex on #112): a detected buff the character hasn't learned gets no row
-- (LibGroupBuffs' ActiveDefs needs hasSingle or hasGroup), so another Mage's
-- Amplify on a member must not rebuild the hidden window for each later change.
do
    local m = H.load("MAGE")
    m.SetConfig("showSolo", true)
    m.SetConfig("trackIntellect", false)
    local amplify = m.class.defs[2]
    WoW.knownSpells[amplify.snglID] = nil
    WoW.dispatch("SPELLS_CHANGED")
    WoW.flushTimers()
    H.eq(amplify.hasSingle or amplify.hasGroup or false, false, "#96: Amplify Magic not learned")
    H.eq(m.ui:IsVisible(), false, "#96: Mage hidden (Dampen detected on nobody)")
    local updates, real = 0, m.ui.Update
    m.ui.Update = function(...) updates = updates + 1; return real(...) end
    WoW.SetAura("player", "Amplify Magic", 600, 600)
    for i = 1, 5 do
        WoW.dispatch("UNIT_AURA", "player", { updatedAuraInstanceIDs = { i } })
        WoW.flushTimers()
    end
    H.eq(updates, 0, "#96: an unlearned Amplify on a member rebuilds nothing")
    H.eq(m.ui:IsVisible(), false, "#96: Mage stays hidden")
    WoW.ClearAuras("player")
end

-- #128: in combat the host latches only while a learned, enabled buff is in
-- detect mode (F.AuraAction), and flushes once after the fight.
local function HiddenMage(amplifyMode)
    local m = H.load("MAGE")
    m.SetConfig("showSolo", true)
    m.SetConfig("trackIntellect", false)
    m.SetConfig("trackDampen", false)
    m.SetConfig("amplifyMode", amplifyMode)
    WoW.flushTimers()
    local counter = { updates = 0 }
    local real = m.ui.Update
    m.ui.Update = function(...) counter.updates = counter.updates + 1; return real(...) end
    return m, counter
end
local function AurasInCombat(n)
    WoW.inCombat = true
    WoW.auraReadsThrow = true
    WoW.SetAura("player", "Amplify Magic", 600, 600)
    for i = 1, n do
        WoW.dispatch("UNIT_AURA", "player", { updatedAuraInstanceIDs = { i } })
        WoW.flushTimers()
    end
end
local function EndCombat()
    WoW.auraReadsThrow = false
    WoW.inCombat = false
    WoW.dispatch("PLAYER_REGEN_ENABLED")
    WoW.flushTimers()
end

do -- Nothing in detect mode: no latch, so nothing to rebuild after the fight.
    local m, c = HiddenMage("instance")
    H.eq(m.ui:IsVisible(), false, "#128: Mage hidden (Amplify by instance, outdoors)")
    AurasInCombat(5)
    EndCombat()
    H.eq(c.updates, 0, "#128: no detect-mode buff, no rebuild after combat")
    H.eq(m.ui:IsVisible(), false, "#128: still hidden")
    WoW.ClearAuras("player")
end

do -- Several auras in combat: one rebuild after the fight, and the window opens.
    local m, c = HiddenMage("detect")
    H.eq(m.ui:IsVisible(), false, "#128: Mage hidden (Amplify in detect mode, nobody has it)")
    AurasInCombat(5)
    H.eq(c.updates, 0, "#128: nothing rebuilt in combat")
    EndCombat()
    H.eq(c.updates, 1, "#128: five auras in combat, one rebuild after it")
    H.eq(m.ui:IsVisible(), true, "#128: the window opens after combat")
    H.eq(#WoW.combatWrites, 0, "#128: no secure writes in combat")
    WoW.ClearAuras("player")
end

do -- A manual close during the fight wins over the latch.
    local m, c = HiddenMage("detect")
    AurasInCombat(2)
    m.ui:Close(true)
    EndCombat()
    H.eq(m.ui:IsVisible(), false, "#128: a manual close in combat stays closed after it")
    WoW.ClearAuras("player")
end

do -- Detect mode turned on in combat, after an aura that didn't latch: the
   -- setting's own rebuild opens the window after the fight (Codex on #128).
    local m, c = HiddenMage("instance")
    AurasInCombat(1)
    m.SetConfig("amplifyMode", "detect")
    WoW.flushTimers()
    EndCombat()
    H.eq(m.ui:IsVisible(), true, "#128: detect mode set in combat opens the window after it")
    WoW.ClearAuras("player")
end

-- #163: a boss encounter closes the aura reads just before the lockdown. A rebuild in
-- between keeps the rows as the last readable auras had them.
local function ShadowRow(B)
    for _, r in ipairs(B.ui.rows) do
        if r._active and r._def and r._def.id == "shadow" then return true end
    end
    return false
end
local function Party(setup)
    local p = H.load("PRIEST")
    WoW.SetUnit("player", { name = "Karuzo Elegia", guid = "P0", class = "PRIEST" })
    WoW.SetUnit("party1", { name = "Sten Thornbeard", guid = "P1", class = "WARRIOR" })
    WoW.groupMembers = 2
    if setup then setup() end
    WoW.dispatch("GROUP_ROSTER_UPDATE")
    WoW.flushTimers()
    SlashCmdList.BUFFY("show")
    WoW.flushTimers()
    return p
end
local function Close(closed)
    WoW.secret, WoW.auraReadsThrow = closed, closed
end

do -- Nobody has it: hidden through the pull and after it.
    local p = Party()
    H.eq(ShadowRow(p), false, "#163: nobody has Shadow Protection: no row")
    Close(true)
    p.ui:Update()
    H.eq(ShadowRow(p), false, "#163: the reads close before the lockdown: still no row")
    WoW.inCombat = true
    WoW.dispatch("UNIT_AURA", "party1", { updatedAuraInstanceIDs = { 1 } })
    WoW.flushTimers()
    WoW.inCombat = false
    WoW.dispatch("PLAYER_REGEN_ENABLED")
    WoW.flushTimers()
    H.eq(ShadowRow(p), false, "#163: out of combat with the reads still closed: still no row")
    -- The player's own cast then gives it a row, with the grey timer (LibGroupBuffs r51).
    local shadow = p.class.defs[3]
    WoW.dispatch("UNIT_SPELLCAST_SENT", "player", "Sten Thornbeard", "Cast-1", shadow.snglID)
    WoW.dispatch("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-1", shadow.snglID)
    WoW.dispatch("UNIT_AURA", "party1", { updatedAuraInstanceIDs = { 2 } })
    WoW.flushTimers()
    H.eq(ShadowRow(p), true, "#163: the player's own cast with the reads closed: a row")
    Close(false)
end

-- One successful cast of the player's own, as the client reports it.
local casts = 0
local function Cast(spellID, name)
    casts = casts + 1
    local guid = "Own-" .. casts
    WoW.dispatch("UNIT_SPELLCAST_SENT", "player", name, guid, spellID)
    WoW.dispatch("UNIT_SPELLCAST_SUCCEEDED", "player", guid, spellID)
end
local function Hidden()   -- only Shadow Protection tracked: no row, no window
    local p = Party()
    p.SetConfig("trackFort", false)
    p.SetConfig("trackSpirit", false)
    WoW.flushTimers(1)
    return p, p.class.defs[3]
end

do -- Codex on #165: a dispelled Prayer, read as gone when the row went, doesn't outlive the
   -- player's shorter cast.
    local p = Party(function() WoW.SetAura("party1", "Prayer of Shadow Protection", 1200, 1200) end)
    local shadow = p.class.defs[3]
    H.eq(ShadowRow(p), true, "#163: a Prayer on a member: a row")
    WoW.ClearAuras("party1")
    p.ui:Update()
    H.eq(ShadowRow(p), false, "#163: dispelled: no row")
    Close(true)
    Cast(shadow.snglID, "Sten Thornbeard")
    WoW.flushTimers(1)
    H.eq(ShadowRow(p), true, "#163: a new single after the dispel: a row")
    -- The estimate ends with no event: the row goes.
    WoW.flushTimers(700)
    WoW.flushTimers(1)
    H.eq(ShadowRow(p), false, "#163: the estimate over: no row again, without an event")
    Close(false)
end

do -- Codex on #165: a window closed for want of rows reopens for the player's own cast,
   -- with no aura event after it.
    local p, shadow = Hidden()
    H.eq(p.ui:IsVisible(), false, "#163: hidden, nobody has Shadow Protection")
    Close(true)
    Cast(p.class.defs[1].snglID, "Sten Thornbeard")
    WoW.flushTimers(1)
    H.eq(p.ui:IsVisible(), false, "#163: another spell doesn't reopen it")
    Cast(shadow.snglID, "Sten Thornbeard")
    WoW.flushTimers(1)
    H.eq(p.ui:IsVisible(), true, "#163: the player's own cast reopens it")
    Close(false)

    p, shadow = Hidden()
    Close(true)
    WoW.inCombat = true
    Cast(shadow.snglID, "Sten Thornbeard")
    WoW.flushTimers(1)
    H.eq(p.ui:IsVisible(), false, "#163: in combat it stays hidden")
    WoW.inCombat = false
    WoW.dispatch("PLAYER_REGEN_ENABLED")
    WoW.flushTimers(1)
    H.eq(p.ui:IsVisible(), true, "#163: and reopens after the fight")
    H.eq(#WoW.combatWrites, 0, "#163: no secure write in combat")
    Close(false)

    p, shadow = Hidden()
    p.ui:Close(true)
    Close(true)
    Cast(shadow.snglID, "Sten Thornbeard")
    WoW.flushTimers(1)
    H.eq(p.ui:IsVisible(), false, "#163: a window the player closed stays closed")
    Close(false)
end

do -- priestly #180: somebody else gives the buff just before a pull. The reads close before the
   -- rebuild that the aura's own event asked for.
    local p = Hidden()
    H.eq(p.ui:IsVisible(), false, "#163: hidden before the buff")
    WoW.SetAura("party1", "Shadow Protection", 600, 600)
    WoW.dispatch("UNIT_AURA", "party1", { updatedAuraInstanceIDs = { 7 } })
    Close(true)
    WoW.flushTimers(1)
    H.eq(p.ui:IsVisible(), true, "#163: gained just before the reads closed: the window opens")
    H.eq(ShadowRow(p), true, "#163: with its row")
    -- Once it has run out it isn't remembered as there: the row stays, as for any buff seen.
    WoW.flushTimers(700)
    p.ui:Update()
    H.eq(ShadowRow(p), true, "#163: run out, still unreadable: the row stays, to buff again")
    Close(false)
    WoW.ClearAuras("party1")
    p.ui:Update()
    H.eq(p.ui:IsVisible(), false, "#163: readable and gone: the window closes")
end

do -- Magely #126: gained in a fight, on a window with no row, and the reads stay closed after it.
    local p = Hidden()
    local updates, real = 0, p.ui.Update
    Close(true)
    WoW.inCombat = true
    WoW.SetAura("party1", "Shadow Protection", 600, 600)
    WoW.dispatch("UNIT_AURA", "party1", { updatedAuraInstanceIDs = { 8 } })
    WoW.inCombat = false
    WoW.dispatch("PLAYER_REGEN_ENABLED")
    WoW.flushTimers(1)
    H.eq(p.ui:IsVisible(), false, "#163: nothing readable after the fight: still hidden")
    p.ui.Update = function(...) updates = updates + 1; return real(...) end
    WoW.dispatch("UNIT_AURA", "player", { updatedAuraInstanceIDs = { 9 } })
    WoW.flushTimers(1)
    H.eq(updates, 0, "#163: no rebuild while the reads are closed")
    Close(false)
    WoW.dispatch("UNIT_AURA", "player", { updatedAuraInstanceIDs = { 10 } })
    WoW.flushTimers(1)
    H.eq(p.ui:IsVisible(), true, "#163: the reads open: another member's event brings it back")

    -- With no event between the fight's end and the reads opening: the rebuild at its end marks it.
    WoW.ClearAuras("party1")
    p = Hidden()
    Close(true)
    WoW.inCombat = true
    WoW.SetAura("party1", "Shadow Protection", 600, 600)
    WoW.dispatch("UNIT_AURA", "party1", { updatedAuraInstanceIDs = { 14 } })
    WoW.inCombat = false
    WoW.dispatch("PLAYER_REGEN_ENABLED")
    WoW.flushTimers(1)
    Close(false)
    WoW.dispatch("UNIT_AURA", "player", { updatedAuraInstanceIDs = { 15 } })
    WoW.flushTimers(1)
    H.eq(p.ui:IsVisible(), true, "#163: the rebuild after the fight is enough to bring it back")

    -- The same out of combat, where nothing latches and no rebuild is waiting (Codex on #168).
    WoW.ClearAuras("party1")
    p = Hidden()
    Close(true)
    WoW.SetAura("party1", "Shadow Protection", 600, 600)
    WoW.dispatch("UNIT_AURA", "party1", { updatedAuraInstanceIDs = { 11 } })
    WoW.flushTimers(1)
    H.eq(p.ui:IsVisible(), false, "#163: gained out of combat, unreadable: still hidden")
    Close(false)
    WoW.dispatch("UNIT_AURA", "player", { updatedAuraInstanceIDs = { 12 } })
    WoW.flushTimers(1)
    H.eq(p.ui:IsVisible(), true, "#163: and another member's event brings it back once they open")

    -- And when nobody gained it: one rebuild, then none, whichever way it was marked.
    WoW.ClearAuras("party1")
    p = Hidden()
    Close(true)
    p.visibility:ContentChanged()
    WoW.flushTimers(1)
    WoW.dispatch("UNIT_AURA", "party1", { updatedAuraInstanceIDs = { 13 } })
    Close(false)
    updates, real = 0, p.ui.Update
    p.ui.Update = function(...) updates = updates + 1; return real(...) end
    for i = 1, 5 do
        WoW.dispatch("UNIT_AURA", "player", { updatedAuraInstanceIDs = { 20 + i } })
        WoW.flushTimers(1)
    end
    H.eq(updates, 1, "#163: nobody has it: one rebuild settles it")
    H.eq(p.ui:IsVisible(), false, "#163: and the window stays hidden")
end

do -- Magely #126: a buff turned off and on again while the reads are closed.
    local m = H.load("MAGE")
    WoW.SetUnit("party1", { name = "Sten Thornbeard", guid = "P1", class = "WARRIOR" })
    WoW.groupMembers = 2
    WoW.dispatch("GROUP_ROSTER_UPDATE")
    m.SetConfig("dampenMode", "always")
    WoW.flushTimers(1)
    local function amplify()
        for _, r in ipairs(m.ui.rows) do if r._active and r._def.id == "amplify" then return true end end
        return false
    end
    H.eq(amplify(), false, "#163: nobody has Amplify Magic: no row")
    m.SetConfig("trackAmplify", false)
    WoW.flushTimers(1)
    Close(true)
    m.SetConfig("trackAmplify", true)
    WoW.flushTimers(1)
    H.eq(amplify(), true, "#163: turned back on with nothing readable: no old answer")
    Close(false)
end

do -- Codex on #165: Detect, Always, Detect in combat, through the settings.
    local p = Party()
    H.eq(ShadowRow(p), false, "#163: nobody has it: no row")
    Close(true)
    WoW.inCombat = true
    p.SetConfig("shadowMode", "always")
    p.SetConfig("shadowMode", "detect")
    WoW.inCombat = false
    WoW.dispatch("PLAYER_REGEN_ENABLED")
    WoW.flushTimers(1)
    H.eq(ShadowRow(p), true, "#163: the mode changed and back: the old answer is gone")
    Close(false)
end

do -- Somebody has it: shown through the pull.
    local p = Party(function() WoW.SetAura("party1", "Shadow Protection", 600, 600) end)
    H.eq(ShadowRow(p), true, "#163: a member has Shadow Protection: a row")
    Close(true)
    p.ui:Update()
    H.eq(ShadowRow(p), true, "#163: the reads close: the row stays")
    Close(false)
    WoW.ClearAuras("party1")
    p.ui:Update()
    H.eq(ShadowRow(p), false, "#163: readable again and gone: no row")
end

do -- Nothing readable yet (a /reload in the fight): shown, as before.
    Close(true)
    local p = Party(function() Close(true) end)
    H.eq(ShadowRow(p), true, "#163: never read: a row")
    Close(false)
end

do -- A hidden window: refused reads rebuild nothing.
    local m, c = HiddenMage("detect")
    Close(true)
    for i = 1, 5 do
        WoW.dispatch("UNIT_AURA", "player", { updatedAuraInstanceIDs = { i } })
        WoW.flushTimers()
    end
    H.eq(c.updates, 0, "#163: refused reads don't rebuild a hidden window")
    H.eq(m.ui:IsVisible(), false, "#163: and it stays hidden")
    Close(false)
end

H.done("detect visibility")

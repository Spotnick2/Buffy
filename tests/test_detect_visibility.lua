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

H.done("detect visibility")

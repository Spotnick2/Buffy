-- Buffs the client hides while clicks still work (Lower Blackrock Spire after Mor Grayhoof:
-- LibGroupBuffs #155): after a cast from the member list, the row's clicks go on to the members
-- Buffy never read, not back to the one just buffed (LibGroupBuffs #163, fixed in r52). Through
-- Buffy's own events and rows, for each class.
local H = dofile("tests/harness.lua")

local NAMES = { player = "Karuzo Elegia", party1 = "Sten Thornbeard", party2 = "Mirel Dawnsong" }

for class, id in pairs({ PRIEST = "fort", MAGE = "intellect", DRUID = "mark" }) do
    for first, want in pairs({
        player = "party1 party2 player party1",
        party1 = "player party2 party1 player",
        party2 = "player party1 party2 player",
    }) do
        local B = H.load(class)
        WoW.now = 1000
        -- Hidden before anyone was read, out of combat.
        WoW.secret, WoW.auraReadsThrow = true, true
        WoW.SetUnit("player", { name = NAMES.player, guid = "P0", class = class })
        WoW.SetUnit("party1", { name = NAMES.party1, guid = "P1", class = "WARRIOR" })
        WoW.SetUnit("party2", { name = NAMES.party2, guid = "P2", class = "WARLOCK" })
        WoW.groupMembers = 3
        B.engine.cache, B.engine.castSeen = {}, nil
        WoW.dispatch("GROUP_ROSTER_UPDATE")
        WoW.flushTimers()
        SlashCmdList.BUFFY("show")

        local def
        for _, d in ipairs(B.class.defs) do if d.id == id then def = d end end
        local casts = 0
        local function cast(unit)
            casts = casts + 1
            WoW.dispatch("UNIT_SPELLCAST_SENT", "player", NAMES[unit], "Cast-" .. casts, def.snglID)
            WoW.dispatch("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-" .. casts, def.snglID)
            WoW.now = WoW.now + 2
            B.ui:Update()
        end
        local function row()
            for _, r in ipairs(B.ui.rows) do
                if r._active and r:GetAttribute("spell1") == def.sngl then return r end
            end
        end

        local label = class .. ", first cast on " .. first
        cast(first)
        H.check(row() ~= nil, label .. ": the row casts the single buff")
        local got = {}
        for i = 1, 4 do
            got[i] = row() and row():GetAttribute("unit1") or "no row"
            if NAMES[got[i]] then cast(got[i]) end
        end
        H.eq(table.concat(got, " "), want, label .. ": the row's next clicks")
        WoW.secret, WoW.auraReadsThrow = false, false
    end
end

H.done("hidden_buffs")

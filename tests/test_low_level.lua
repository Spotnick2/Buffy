-- The rank levels each recipe hands LibGroupBuffs (LibGroupBuffs #169), and, on a library
-- that reads them (r54), a low-level member getting the highest rank that lands on them.
local H = dofile("tests/harness.lua")

local WANT = {   -- { ranks of the single form, ranks of the group form }
    PRIEST = { fort = { 6, 2 }, spirit = { 4, 1 }, shadow = { 3, 1 } },
    MAGE = { intellect = { 5, 1 }, amplify = { 4 }, dampen = { 5 } },
    DRUID = { mark = { 7, 2 }, thorns = { 6 } },
}
local reads
for class, buffs in pairs(WANT) do
    local B = H.load(class)
    reads = type(B.engine.SpellOn) == "function"
    local seen = 0
    for _, def in ipairs(B.class.defs) do
        local want = buffs[def.id]
        H.check(want ~= nil, class .. ": " .. def.id .. " has its ranks listed here")
        seen = seen + 1
        for i, form in ipairs({ { "snglRanks", def.snglID }, { "grpRanks", def.grpID } }) do
            local list, name = def[form[1]], class .. " " .. def.id .. " " .. form[1]
            H.eq(list and #list, want[i], name .. ": how many")
            if list then
                H.eq(list[1][1], form[2], name .. ": starts at the definition's own spell")
                for n = 2, #list do
                    H.check(list[n][2] > list[n - 1][2], name .. ": rank " .. n .. "'s level rises")
                end
                H.check(list[#list][2] <= 60, name .. ": the last one can be learned")
            end
        end
    end
    local count = 0
    for _ in pairs(buffs) do count = count + 1 end
    H.eq(seen, count, class .. ": every buff checked")
end

-- The owner's case: a mage of 60 with every rank, and a level 21 hunter in the party.
H.check(reads, "the library reads the rank levels (r54; Buffy pins r55)")
if reads then
    local B = H.load("MAGE")
    local def = B.class.defs[1]
    for i, r in ipairs(def.snglRanks) do WoW.Know(r[1], def.sngl, "Rank " .. i) end
    WoW.SetUnit("player", { name = "Karuzo Elegia", guid = "P0", class = "MAGE", level = 60 })
    WoW.SetUnit("party1", { name = "Sten Thornbeard", guid = "P1", class = "HUNTER", level = 21 })
    WoW.groupMembers = 2
    WoW.SetAura("player", def.sngl, 3600, 3000, def.snglID)
    WoW.dispatch("SPELLS_CHANGED")
    WoW.dispatch("GROUP_ROSTER_UPDATE")
    WoW.flushTimers()
    SlashCmdList.BUFFY("show")
    WoW.flushTimers()
    local function row()
        for _, r in ipairs(B.ui.rows) do if r._active and r._def == def then return r end end
    end
    H.eq(row():GetAttribute("unit2"), "party1", "right click: on the hunter")
    H.eq(row():GetAttribute("spell2"), 1461, "right click: Arcane Intellect rank 3")
    WoW.SetUnit("party1", { name = "Sten Thornbeard", guid = "P1", class = "HUNTER", level = 60 })
    B.ui:Update()
    H.eq(row():GetAttribute("spell2"), def.sngl, "at 60: the highest rank, by name")
else
    io.write("low level: this LibGroupBuffs is older than r54, so only the lists were checked\n")
end

H.done("low level")

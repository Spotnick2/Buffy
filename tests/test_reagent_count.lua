-- With none of a group buff's reagent left, the left click casts the single form (#18,
-- LibGroupBuffs r52 #159): the recipes' C.groupReagentCount, then Buffy's own rows and events.
local H = dofile("tests/harness.lua")

local function count(B, id)
    for _, d in ipairs(B.class.defs) do
        if d.id == id then return B.class.groupReagentCount(d) end
    end
end
local ECONOMY = { 1225503, 1262636, 1262638, 1262643, 1262647, 1262650, 1262654, 1262662 }

-- The recipes. Each case: class, the group spells known, the bags, what each def answers.
local function case(label, class, spells, bags, want)
    local B = H.load(class)
    for _, s in ipairs(spells) do WoW.Know(s[1], s[2], s[3]) end
    for item, n in pairs(bags) do WoW.itemCounts[item] = n end
    WoW.dispatch("SPELLS_CHANGED")
    for id, n in pairs(want) do
        local got = count(B, id)
        H.eq(tostring(got), tostring(n), label .. ": " .. id)
    end
end
local FORT, GIFT = "Prayer of Fortitude", "Gift of the Wild"
case("no Prayer known", "PRIEST", {}, {}, { fort = "nil", spirit = "nil", shadow = "nil" })
case("Fortitude 1: Holy", "PRIEST", { { 21562, FORT, "Rank 1" } }, { [17028] = 4, [17029] = 9 },
    { fort = 4, spirit = "nil", shadow = "nil" })
case("Fortitude 1, only Sacred in the bags", "PRIEST", { { 21562, FORT, "Rank 1" } }, { [17029] = 9 }, { fort = 0 })
case("Fortitude 2: Sacred", "PRIEST", { { 21562, FORT, "Rank 1" }, { 21564, FORT, "Rank 2" } },
    { [17028] = 4 }, { fort = 0 })
case("Fortitude with no rank text", "PRIEST", { { 21562, FORT, "" } }, {}, { fort = "nil" })
case("Fortitude with an unreadable rank", "PRIEST", { { 21562, FORT, "Rang I" } }, {}, { fort = "nil" })
case("Rank 1 beside an empty rank 2", "PRIEST", { { 21562, FORT, "Rank 1" }, { 21564, FORT, "" } }, {}, { fort = "nil" })
case("Spirit and Shadow: Sacred at any rank", "PRIEST",
    { { 27681, "Prayer of Spirit", "" }, { 27683, "Prayer of Shadow Protection", "Rang I" } },
    { [17028] = 4, [17029] = 2 }, { spirit = 2, shadow = 2 })
case("Gift 1: Berries", "DRUID", { { 21849, GIFT, "Rank 1" } }, { [17026] = 5 }, { mark = 0, thorns = "nil" })
case("Gift 2: Thornroot", "DRUID", { { 21849, GIFT, "Rank 1" }, { 21850, GIFT, "Rank 2" } }, { [17026] = 5 }, { mark = 5 })
case("Gift with no rank text", "DRUID", { { 21849, GIFT, "" } }, {}, { mark = "nil" })
case("Gift unlearned", "DRUID", {}, {}, { mark = "nil" })
case("Brilliance", "MAGE", { { 23028, "Arcane Brilliance", "Rank 1" } }, { [17020] = 3 },
    { intellect = 3, amplify = "nil", dampen = "nil" })
case("Brilliance, no powder", "MAGE", { { 23028, "Arcane Brilliance", "Rank 1" } }, {}, { intellect = 0 })
for class, s in pairs({ PRIEST = { 21562, FORT, "fort" }, DRUID = { 21849, GIFT, "mark" },
    MAGE = { 23028, "Arcane Brilliance", "intellect" } }) do
    for _, id in ipairs(ECONOMY) do
        case("Reagent Economy " .. id, class, { { s[1], s[2], "Rank 1" }, { id, "Reagent Economy" } }, {}, { [s[3]] = "nil" })
    end
end

-- The rows: spent, bought again, in combat, with the window closed, and with the footer hidden.
for class, s in pairs({ PRIEST = { 21562, FORT, 17028 }, DRUID = { 21849, GIFT, 17021 },
    MAGE = { 23028, "Arcane Brilliance", 17020 } }) do
    for _, footer in ipairs({ true, false }) do
        local B = H.load(class)
        local label = class .. (footer and "" or ", footer hidden") .. ": "
        B.SetConfig("showReagents", footer)
        WoW.Know(s[1], s[2], "Rank 1")
        WoW.itemCounts[s[3]] = 1
        WoW.SetUnit("player", { name = "Karuzo Elegia", guid = "P0", class = class })
        WoW.SetUnit("party1", { name = "Sten Thornbeard", guid = "P1", class = "WARRIOR" })
        WoW.groupMembers = 2
        WoW.dispatch("SPELLS_CHANGED")
        WoW.dispatch("GROUP_ROSTER_UPDATE")
        WoW.flushTimers()
        SlashCmdList.BUFFY("show")
        local def = B.class.defs[1]
        local function left()
            for _, r in ipairs(B.ui.rows) do
                if r._active and r._def == def then return r:GetAttribute("spell1") end
            end
        end
        local function bags(n)
            WoW.itemCounts[s[3]] = n
            WoW.dispatch("BAG_UPDATE", 0)
        end
        H.eq(left(), def.grp, label .. "one left: the group buff")
        -- No timer is flushed: a pull right after the last one must inherit the single.
        bags(0)
        H.eq(left(), def.sngl, label .. "none left: the single buff, in the same event")
        bags(5)
        H.eq(left(), def.grp, label .. "bought again: the group buff")
        WoW.inCombat = true
        bags(0)
        H.eq(left(), def.grp, label .. "spent in combat: the button keeps its spell")
        WoW.inCombat = false
        WoW.dispatch("PLAYER_REGEN_ENABLED")
        WoW.flushTimers()
        H.eq(left(), def.sngl, label .. "after the fight: the single buff")
        -- A pull inside the 0.2 s before the library's rebuild after a fight: no timer is
        -- flushed, and the second fight must inherit the right spell (found on priestly #179).
        WoW.inCombat = true
        bags(5)
        WoW.inCombat = false
        WoW.dispatch("PLAYER_REGEN_ENABLED")
        WoW.inCombat = true
        H.eq(left(), def.grp, label .. "looted in a fight, then pulled again at once: the group buff")
        bags(0)
        WoW.inCombat = false
        WoW.dispatch("PLAYER_REGEN_ENABLED")
        WoW.inCombat = true
        H.eq(left(), def.sngl, label .. "spent in a fight, then pulled again at once: the single buff")
        WoW.inCombat = false
        WoW.dispatch("PLAYER_REGEN_ENABLED")
        WoW.flushTimers()
        SlashCmdList.BUFFY("hide")
        bags(5)
        SlashCmdList.BUFFY("show")
        H.eq(left(), def.grp, label .. "bought while closed, then opened: the group buff")
        -- Skip on, nobody needing it: nothing to cast with the reagent, the single without.
        B.SetConfig("buffDuration", true)
        WoW.SetAura("player", def.grp, def.duration, def.duration)
        WoW.SetAura("party1", def.grp, def.duration, def.duration)
        local function click()
            for _, r in ipairs(B.ui.rows) do
                if r._active and r._def == def then
                    r:GetScript("PreClick")(r, "LeftButton")
                    return r:GetAttribute("spell1")
                end
            end
        end
        H.eq(click(), nil, label .. "Skip, nobody needs it: nothing to cast")
        bags(0)
        H.eq(click(), def.sngl, label .. "Skip, nobody needs it, none left: the single buff, as the page says")
        bags(5)
        B.SetConfig("groupMode", "never")
        WoW.flushTimers()
        H.eq(left(), def.sngl, label .. "single buffs only still wins")
    end
end

-- The library asks for the count several times a rebuild, and finding a rank walks the whole
-- spellbook: only C.refresh does (Wildly #116).
for class, s in pairs({ PRIEST = { 21562, FORT, 17028 }, DRUID = { 21849, GIFT, 17021 },
    MAGE = { 23028, "Arcane Brilliance", 17020 } }) do
    local B = H.load(class)
    WoW.Know(s[1], s[2], "Rank 1")
    WoW.itemCounts[s[3]] = 2
    WoW.dispatch("SPELLS_CHANGED")
    local ranks, knows = 0, 0
    local rank, know = B.API.GetSpellRank, B.API.KnowsSpell
    B.API.GetSpellRank = function(...) ranks = ranks + 1; return rank(...) end
    B.API.KnowsSpell = function(...) knows = knows + 1; return know(...) end
    for _ = 1, 5 do for _, d in ipairs(B.class.defs) do B.class.groupReagentCount(d) end end
    H.eq(ranks .. "," .. knows, "0,0", class .. ": counting reads no spell")
    B.class.refresh()
    H.eq(ranks, class == "MAGE" and 0 or 1, class .. ": a refresh finds the rank once")
    -- The window itself, footer shown (the default): its reagents are listed at each rebuild.
    WoW.SetUnit("player", { name = "Karuzo Elegia", guid = "P0", class = class })
    WoW.SetUnit("party1", { name = "Sten Thornbeard", guid = "P1", class = "WARRIOR" })
    WoW.groupMembers = 2
    WoW.dispatch("GROUP_ROSTER_UPDATE")
    WoW.flushTimers()
    SlashCmdList.BUFFY("show")
    local listed, footer = 0, B.class.footerItems
    B.class.footerItems = function()
        local items = footer()
        listed = listed + 1
        H.eq(items[1] and items[1].itemID, s[3], class .. ": the footer lists the group reagent")
        return items
    end
    ranks = 0
    for _ = 1, 5 do B.ui:Update() end
    H.check(listed >= 5, class .. ": each rebuild lists the footer")
    H.eq(ranks, 0, class .. ": a window rebuild finds no rank")
    B.class.footerItems = footer
    B.API.GetSpellRank, B.API.KnowsSpell = rank, know
end

H.done("reagent_count")

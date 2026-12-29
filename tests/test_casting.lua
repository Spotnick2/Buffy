-- The Casting & Reagents page (#116 step 3, D5/D8): the left click's group-buff rule as radio
-- cards, the example clicks, and vendor restocking. Every change shows at once, before any page
-- switch or manual relayout (Codex F2 on step 3), and nothing on the page reads the group,
-- casts or buys.
local H = dofile("tests/harness.lua")

local SPELLS = {
    PRIEST = { { 1243, "Power Word: Fortitude" }, { 21562, "Prayer of Fortitude" } },
    MAGE = { { 1459, "Arcane Intellect" }, { 23028, "Arcane Brilliance" } },
    DRUID = { { 1126, "Mark of the Wild" }, { 21849, "Gift of the Wild" } },
}
local REAGENT = { PRIEST = "candle", MAGE = "Arcane Powder", DRUID = "Wild Berries" }

local function learn(class, groupRank)
    local s = SPELLS[class]
    WoW.Know(s[1][1], s[1][2], "Rank 1")
    if groupRank ~= false then WoW.Know(s[2][1], s[2][2], groupRank or "Rank 1") end
    WoW.dispatch("SPELLS_CHANGED")
end

local function text(page) return page.exampleText:GetText() or "" end
local function has(page, s) return text(page):find(s, 1, true) ~= nil end
local function shown(ctl) return ctl:GetParent():IsShown() end

for _, class in ipairs({ "PRIEST", "MAGE", "DRUID" }) do
    local B = H.load(class)
    learn(class)
    H.openSettings("Casting")
    local O = B.Options
    local page, c = O.pages.Casting, O.controls
    local single, group = SPELLS[class][1][2], SPELLS[class][2][2]
    local r = REAGENT[class]
    H.check(page:IsVisible() and page.built, class .. ": the Casting page shows")
    H.eq(page.header.title:GetText(), "Buffy \226\128\147 Casting & Reagents", class .. ": its title")

    -- The radio cards: in order, exactly one chosen, the saved one (fresh install: always).
    local radios = page.modes.buttons
    H.eq(#radios, 3, class .. ": three cards")
    H.eq(radios[1].label .. "|" .. radios[2].label .. "|" .. radios[3].label,
        "Prefer the group buff|Group buff at a set minimum|Single buffs only", class .. ": in D5's order")
    local function chosen()
        local out = {}
        for _, rb in ipairs(radios) do if rb:GetChecked() then out[#out + 1] = rb.value end end
        return table.concat(out, ",")
    end
    H.eq(chosen(), "always", class .. ": a fresh install prefers the group buff")
    H.eq(c.groupMode, page.modes, class .. ": the cards are the groupMode control")
    H.check(radios[1].desc:GetText():find("Uses one " .. r .. " per cast", 1, true) ~= nil,
        class .. ": the first card names the reagent (" .. tostring(radios[1].desc:GetText()) .. ")")
    H.check(radios[3].desc:GetText():find("Spends no " .. r, 1, true) ~= nil, class .. ": so does the last")
    H.eq(shown(c.groupMinCount), false, class .. ": no member count unless at a minimum")
    H.eq(shown(c.buffDuration), true, class .. ": Skip shows")
    H.eq(c.buffDuration.label, "Skip unnecessary group recasts", class .. ": Skip's new name")
    -- Skip only governs a click that already chose the group form: below a minimum the single
    -- comes first (LibGroupBuffs r47 LeftForm; Codex on #125).
    c.buffDuration:GetScript("OnEnter")(c.buffDuration)
    local tip = table.concat(GameTooltip._lines or {}, "\n")
    H.check(tip:find("This setting covers only the row's own left click", 1, true) ~= nil,
        class .. ": Skip's tooltip says a member's click isn't covered (r48 PopLeftSpell)")
    H.check(tip:find("always casts", 1, true) == nil, class .. ": and promises no cast (Codex on #133)")
    H.check(tip:find("spends a reagent when that cast is the group buff", 1, true) ~= nil,
        class .. ": and says a member's click can still spend a reagent")
    H.check(tip:find("Below the minimum the click casts a single buff whatever this says", 1, true) ~= nil,
        class .. ": Skip's tooltip says the minimum comes first")
    c.buffDuration:GetScript("OnLeave")(c.buffDuration)
    H.check(has(page, "In a group \226\128\147 " .. group .. ", 1 " .. r), class .. ": always: " .. text(page))
    H.check(has(page, "No " .. r .. " in your bags \226\128\147 " .. single), class .. ": always: out of the reagent")
    H.check(not has(page, "nothing to cast"), class .. ": Skip off: no 'nothing to cast'")
    H.check(has(page, "Right-click: always a single buff."), class .. ": the right-click line")
    H.eq(page.exampleHead.name:GetText(), group .. " / " .. single, class .. ": the example's buff")
    H.check(page.exampleHead.icon._texture ~= nil, class .. ": with its icon")
    H.check(page.exampleHead.assume:GetText():find("Out of combat", 1, true) ~= nil, class .. ": and its assumptions")

    -- Skip on: the example says so at once.
    c.buffDuration:SetChecked(true); c.buffDuration:GetScript("OnClick")(c.buffDuration)
    H.eq(B.Get("buffDuration"), true, class .. ": Skip written")
    H.check(has(page, "When nobody needs it \226\128\147 nothing to cast"), class .. ": Skip on shows at once")
    H.check(has(page, single .. ", even when nobody needs it"), class .. ": Skip on: but not without the reagent")

    -- The minimum's tooltip says who counts: members in reach of the single buff, since a group
    -- spell reads no range on Forever (LibGroupBuffs r48, #138; Wildly's wording, PR #96).
    radios[2]:GetScript("OnEnter")(radios[2])
    local minTip = table.concat(GameTooltip._lines or {}, "\n")
    H.check(minTip:find("within range of the single buff (30 yards)", 1, true) ~= nil,
        class .. ": the minimum's tooltip names the single buff's range")
    H.check(minTip:find("range of the group spell", 1, true) == nil, class .. ": not the group spell's")
    radios[2]:GetScript("OnLeave")(radios[2])
    -- At a minimum: the count shows at once, and the examples follow it.
    radios[2]:GetScript("OnClick")(radios[2])
    H.eq(B.Get("groupMode"), "min", class .. ": min written")
    H.eq(chosen(), "min", class .. ": only min chosen")
    H.eq(shown(c.groupMinCount), true, class .. ": the member count shows at once")
    H.check(has(page, "2 need it \226\128\147 " .. single .. ", no " .. r), class .. ": 3: " .. text(page))
    H.check(has(page, "No " .. r .. " in your bags \226\128\147 " .. single), class .. ": 3: out of the reagent")
    H.check(has(page, "3 or more need it \226\128\147 " .. group .. ", 1 " .. r), class .. ": 3: the group line")
    H.slide(c.groupMinCount, 1)
    H.eq(B.Get("groupMinCount"), 1, class .. ": 1 written")
    H.check(has(page, "Nobody needs it \226\128\147 " .. single) and has(page, "1 or more need it \226\128\147 " .. group),
        class .. ": 1: " .. text(page))
    H.slide(c.groupMinCount, 40)
    H.check(has(page, "39 need it") and has(page, "40 or more need it"), class .. ": 40: " .. text(page))
    H.check(not has(page, "41"), class .. ": no party past 40")
    H.slide(c.groupMinCount, 3)
    -- Clicking the chosen card keeps it chosen.
    radios[2]:SetChecked(false); radios[2]:GetScript("OnClick")(radios[2])
    H.eq(chosen(), "min", class .. ": clicking the chosen card keeps it")

    -- Single buffs only: no Skip, no count, the single example; the count is kept.
    radios[3]:GetScript("OnClick")(radios[3])
    H.eq(B.Get("groupMode"), "never", class .. ": never written")
    H.eq(shown(c.buffDuration), false, class .. ": Skip hidden for single buffs only")
    H.eq(shown(c.groupMinCount), false, class .. ": the count hidden")
    H.eq(B.Get("groupMinCount"), 3, class .. ": and kept")
    H.check(has(page, "Always \226\128\147 " .. single .. ", no " .. r), class .. ": never: " .. text(page))
    H.check(not has(page, "in your bags"), class .. ": never: no reagent line")
    H.check(page.combatNote:GetText():find("after the fight", 1, true) ~= nil and page.combatNote:IsShown(),
        class .. ": the combat note stays with Skip hidden")

    -- A change from elsewhere shows on the next visit.
    H.openSettings("Window")
    B.SetConfig("groupMode", "always")
    H.openSettings("Casting")
    H.eq(chosen(), "always", class .. ": an outside change is shown on return")

    -- Vendor restocking: the class's items, the target only while on, kept when off.
    local restock = B.class.restock
    local on, target = c[restock.enabledKey], c[restock.targetKey]
    H.eq(B.Get(restock.enabledKey), false, class .. ": restock off on a fresh install")
    H.eq(B.Get(restock.targetKey), 80, class .. ": target 80")
    H.eq(shown(target), false, class .. ": no target while off")
    for _, n in pairs(restock.names) do
        H.check(page.restockItem.text:GetText():find(n, 1, true) ~= nil, class .. ": names " .. n)
    end
    on:SetChecked(true); on:GetScript("OnClick")(on)
    H.eq(shown(target), true, class .. ": the target shows at once")
    H.eq(H.steps(target), 199, class .. ": by one from 1 to 200")
    H.slide(target, 1); H.eq(B.Get(restock.targetKey), 1, class .. ": target 1")
    H.slide(target, 200); H.eq(B.Get(restock.targetKey), 200, class .. ": target 200")
    H.slide(target, 120)
    on:SetChecked(false); on:GetScript("OnClick")(on)
    H.eq(shown(target), false, class .. ": hidden again when off")
    H.openSettings("Window")
    H.openSettings("Casting")
    on:SetChecked(true); on:GetScript("OnClick")(on)
    H.eq(B.Get(restock.targetKey), 120, class .. ": the target kept through off and a page switch")
    H.near(target.Slider:GetValue(), 120, class .. ": and shown")
    on:SetChecked(false); on:GetScript("OnClick")(on)
    H.eq(#WoW.purchases, 0, class .. ": nothing bought from the page")

    -- Showing it again builds nothing new.
    H.openSettings("Window")
    local made, create = 0, CreateFrame
    CreateFrame = function(...) made = made + 1; return create(...) end
    H.openSettings("Casting")
    CreateFrame = create
    H.eq(made, 0, class .. ": a second visit creates no frame")

    -- The width: two columns from 520 of content (a 572 canvas), stacked below.
    page:SetWidth(572); page.Relayout()
    H.eq(page.stacked, false, class .. ": 520 of content: two columns")
    page:SetWidth(571); page.Relayout()
    H.eq(page.stacked, true, class .. ": 519: stacked")
    H.check(select(5, page.columns.right.frame:GetPoint(1)) < 0, class .. ": the examples under the cards")
    H.check(-select(5, page.columns.bottom.frame:GetPoint(1))
        >= page.columns.left.frame:GetHeight() + page.columns.right.frame:GetHeight(),
        class .. ": restocking under both")
    page:SetWidth(nil); page.Relayout()
    H.closeSettings()
end

-- The group spell not learned: the example says the left click casts the single.
do
    local B = H.load("MAGE")
    learn("MAGE", false)
    H.openSettings("Casting")
    local page = B.Options.pages.Casting
    H.check(has(page, "Arcane Brilliance isn't learned yet: a left click casts Arcane Intellect."),
        "group not learned: " .. text(page))
    H.check(not has(page, "1 Arcane Powder"), "and shows no group cast")
    H.closeSettings()
end

-- A learned group spell with nothing to restock (Intellect off): the wording still comes from
-- the recipe, never from what restock would buy (D5's F6).
do
    local B = H.load("MAGE")
    learn("MAGE")
    B.SetConfig("trackIntellect", false)
    H.eq(#B.class.restock.items(), 0, "Intellect off: nothing to restock")
    H.openSettings("Casting")
    local page = B.Options.pages.Casting
    H.check(has(page, "Arcane Brilliance, 1 Arcane Powder"), "still the Powder: " .. text(page))
    H.closeSettings()
end

-- The Priest's candle note; the Druid's reagent by the Gift's rank, read at each visit.
do
    local B = H.load("PRIEST")
    learn("PRIEST")
    H.openSettings("Casting")
    local page = B.Options.pages.Casting
    H.check(page.reagentNote:IsShown() and page.reagentNote:GetText():find("Holy or Sacred", 1, true) ~= nil,
        "Priest: the candle note")
    H.closeSettings()
    B = H.load("DRUID")
    learn("DRUID", "Rank 2")
    H.openSettings("Casting")
    page = B.Options.pages.Casting
    H.check(has(page, "1 Wild Thornroot"), "Druid rank 2: Thornroot: " .. text(page))
    H.eq(page.reagentNote:IsShown(), false, "Druid: no note")
    H.closeSettings()
    -- Learning rank 2 between two visits: the next visit reads the rank again.
    B = H.load("DRUID")
    learn("DRUID", "Rank 1")
    H.openSettings("Casting")
    page = B.Options.pages.Casting
    H.check(has(page, "1 Wild Berries"), "Druid rank 1: Berries")
    H.closeSettings()
    WoW.Know(21849, "Gift of the Wild", "Rank 2")
    WoW.dispatch("SPELLS_CHANGED")
    H.openSettings("Casting")
    H.check(has(page, "1 Wild Thornroot"), "rank 2 learned since: the next visit says Thornroot: " .. text(page))
    H.closeSettings()
    B = H.load("DRUID")
    learn("DRUID", "Unknown rank")
    H.openSettings("Casting")
    page = B.Options.pages.Casting
    H.check(has(page, "Gift of the Wild's reagent"), "Druid, rank unreadable: said generically: " .. text(page))
    H.closeSettings()
end

-- Building, refreshing and laying out the page reads no unit but the player's class, and no aura
-- (Codex F4: the engine's and the library's aura paths, not just Unit*). A real setting change
-- may refresh the live window; that isn't the page's read, so no write happens in here.
do
    local B = H.load("PRIEST")
    learn("PRIEST")
    local seen, restore = {}, {}
    local function spy(t, name, label)
        local fn = t[name]
        if type(fn) ~= "function" then return end
        restore[#restore + 1] = function() t[name] = fn end
        t[name] = function(...) seen[#seen + 1] = label .. name; return fn(...) end
    end
    for name, fn in pairs(_G) do
        if type(name) == "string" and name:match("^Unit") and type(fn) == "function" then
            restore[#restore + 1] = function() _G[name] = fn end
            _G[name] = function(unit, ...)
                if not (name == "UnitClass" and unit == "player") then seen[#seen + 1] = name .. "(" .. tostring(unit) .. ")" end
                return fn(unit, ...)
            end
        end
    end
    for _, name in ipairs({ "ReadAura", "Roster", "Groups", "Scan", "Refresh" }) do spy(B.engine, name, "engine:") end
    for _, name in ipairs({ "ReadBuff", "ScanAuras", "UnitAura", "GetAuraDataByIndex" }) do spy(B.API, name, "API.") end
    H.openSettings("Casting")
    local page = B.Options.pages.Casting
    page.Relayout()
    page:Refresh()
    for _, undo in ipairs(restore) do undo() end
    H.eq(table.concat(seen, ", "), "", "the Casting page reads no unit and no aura")
    H.check(page.built, "built")
    H.closeSettings()
end

-- A group buff learned without its single: LibGroupBuffs r48's LeftForm swaps in the single only
-- when it's learned (def.hasSingle), so the row's click casts the group buff, for a reagent,
-- whatever the choice. The page and the help say so (Codex on priestly #165).
do
    local B = H.load("PRIEST")
    WoW.knownSpells[1243] = nil -- the harness learns every single buff
    WoW.Know(21562, "Prayer of Fortitude", "Rank 1")
    WoW.dispatch("SPELLS_CHANGED")
    H.openSettings("Casting")
    local page = B.Options.pages.Casting
    local radios = page.modes.buttons
    -- r48's ClickSpells gives both buttons the group spell, solo too (the Magely session on #140).
    H.eq(page.groupOnlyNote:IsShown(), true, "group only: the note shows while preferring the group buff too")
    H.check(page.groupOnlyNote:GetText():find("the right click and solo included", 1, true) ~= nil,
        "group only: the note covers the right click and solo")
    H.check(has(page, "In a group \226\128\147 Prayer of Fortitude, 1 candle"), "group only, always: " .. text(page))
    H.check(has(page, "Right-click and solo: Prayer of Fortitude too, 1 candle"), "group only: the right click: " .. text(page))
    H.check(not has(page, "Right-click: always a single buff."), "group only: no single-buff right click")
    radios[3]:GetScript("OnClick")(radios[3])
    H.check(has(page, "Power Word: Fortitude isn't learned: in a group, a left click that casts uses Prayer of Fortitude, 1 candle, whatever the choice."),
        "group only, never: the example says the group buff is cast: " .. text(page))
    H.check(not has(page, "Always \226\128\147"), "group only, never: no single-buff promise")
    H.eq(page.groupOnlyNote:IsShown(), true, "group only, never: the note shows")
    H.check(page.groupOnlyNote:GetText():find("a click that casts uses Prayer of Fortitude", 1, true) ~= nil,
        "group only: the note names the buff: " .. tostring(page.groupOnlyNote:GetText()))
    local skip = B.Options.controls.buffDuration
    H.eq(skip:GetParent():IsShown(), true, "group only, never: Skip stays, it still governs the row's left click")
    skip:GetScript("OnEnter")(skip)
    H.check(table.concat(GameTooltip._lines or {}, "\n"):find("cast as the group buff, solo too", 1, true) ~= nil,
        "group only: Skip's tooltip says so")
    skip:GetScript("OnLeave")(skip)
    radios[2]:GetScript("OnClick")(radios[2])
    H.check(has(page, "isn't learned: in a group"), "group only, min: the same example")
    H.eq(page.groupOnlyNote:IsShown(), true, "group only, min: the note shows")
    -- The cards themselves name the exception (Codex P3 on #140).
    for i = 2, 3 do
        H.check(radios[i].desc:GetText():find("Not for Prayer of Fortitude: its single isn't learned.", 1, true) ~= nil,
            radios[i].label .. ": its card names the exception: " .. tostring(radios[i].desc:GetText()))
    end
    for i = 2, 3 do
        radios[i]:GetScript("OnEnter")(radios[i])
        H.check(table.concat(GameTooltip._lines or {}, "\n"):find("This needs the single buff learned", 1, true) ~= nil,
            radios[i].label .. ": its tooltip says it needs the single buff")
        radios[i]:GetScript("OnLeave")(radios[i])
    end
    -- Learning the single removes the note and brings the ordinary examples back.
    WoW.Know(1243, "Power Word: Fortitude", "Rank 1")
    WoW.dispatch("SPELLS_CHANGED")
    H.openSettings("Window")
    H.openSettings("Casting")
    H.eq(page.groupOnlyNote:IsShown(), false, "single learned: no note")
    H.eq(radios[3].desc:GetText(), "Spends no candle.", "single learned: the card has no exception")
    radios[3]:GetScript("OnClick")(radios[3])
    H.eq(B.Options.controls.buffDuration:GetParent():IsShown(), false, "single learned, never: Skip hidden again")
    H.check(has(page, "Right-click: always a single buff."), "single learned: the right click is the single again")
    radios[2]:GetScript("OnClick")(radios[2])
    H.check(has(page, "2 need it \226\128\147 Power Word: Fortitude, no candle"), "single learned, min: " .. text(page))
    -- /buffy help says it too.
    WoW.messages = {}
    SlashCmdList.BUFFY("help")
    local said = table.concat(WoW.messages, "\n")
    H.check(said:find("A group buff whose single you haven't learned is cast as the group buff whenever a click casts it, solo too", 1, true) ~= nil,
        "/buffy help says a group buff without its single is cast as the group buff")
end

H.done("casting")

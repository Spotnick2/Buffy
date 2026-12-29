local H = dofile("tests/harness.lua")
for _, class in ipairs({ "PRIEST", "DRUID", "MAGE", "WARRIOR" }) do
    local B = H.load(class)
    H.eq(B.classToken, class, "detected class")
    if class == "WARRIOR" then
        H.eq(B.engine, nil, "unsupported: no engine")
        H.eq(B.ui, nil, "unsupported: no window")
        for _, e in ipairs({ "UNIT_AURA", "BAG_UPDATE", "MERCHANT_SHOW", "SPELLS_CHANGED", "GROUP_ROSTER_UPDATE" }) do
            H.check(not B.events:IsEventRegistered(e), "unsupported: no " .. e .. " after login")
        end
        SlashCmdList.BUFFY("show")
    else
        H.check(B.engine ~= nil and B.ui ~= nil and B.visibility ~= nil, "one active host")
        H.check(B.events:IsEventRegistered("UNIT_AURA") and B.events:IsEventRegistered("MERCHANT_SHOW"),
            "a supported class keeps its events")
        H.eq(B.engine.defs, B.classes[class].defs, "only selected definitions")
        local profiles = 0
        for _ in pairs(BuffyAccountDB.classes) do profiles = profiles + 1 end
        H.eq(profiles, 1, "only active class profile created")
        B.SetConfig("showSolo", true)
        WoW.flushTimers()
        H.check(B.ui:IsVisible(), "solo toggle opens")
        H.eq(B.ui:MainFrame():GetScale(), 1, "scale default")
        H.eq(B.Get("growDirection"), "down", "window grows down by default")
        H.eq(B.ui:MainFrame():GetPoint(), "TOPLEFT", "default growth fixes the header")
        B.SetConfig("growDirection", "up")
        WoW.flushTimers()
        H.eq(B.ui:MainFrame():GetPoint(), "BOTTOMLEFT", "upward growth fixes the footer")
        B.SetConfig("growDirection", "down")
        WoW.flushTimers()
        SlashCmdList.BUFFY("hide")
        H.eq(B.WindowState("visible"), false, "manual hide remembered")
        SlashCmdList.BUFFY("show")
        H.eq(B.WindowState("visible"), true, "show preference")
        H.check(B.ui:IsVisible(), "show command")
        local def = B.class.defs[1]
        local left, right = B.engine:ClickSpells(def)
        H.eq(left, def.sngl, "single fallback")
        H.eq(right, def.sngl, "right single")
        WoW.Know(def.grpID, def.grp, "Rank 1")
        WoW.dispatch("SPELLS_CHANGED")
        left, right = B.engine:ClickSpells(def)
        H.eq(left, def.grp, "group when learned")
        H.eq(right, def.sngl, "right remains single")
        H.check(#B.class.footerItems() > 0, "group reagent")
        H.eq(B.Get("showReagents"), true, "reagent footer visible by default")
        H.check(#B.ui.host.footerItems() > 0, "footer supplies reagents")
        B.ui:Update()
        local withFooter = B.ui:MainFrame():GetHeight()
        H.check(B.ui:MainFrame().ftrLine:IsShown(), "reagent divider visible")
        B.SetConfig("showReagents", false)
        WoW.flushTimers()
        H.eq(#B.ui.host.footerItems(), 0, "footer suppressed")
        H.eq(#B.ui.host.previewFooterItems(), 0, "preview footer suppressed")
        H.check(not B.ui:MainFrame().ftrLine:IsShown(), "hidden footer removes divider")
        H.check(B.ui:MainFrame():GetHeight() < withFooter, "hidden footer frees height")
        B.SetConfig("showReagents", true)
        WoW.flushTimers()
        H.check(#B.ui.host.footerItems() > 0, "footer restored")
        H.openSettings("Buffs")
        H.check(B.optionsPanel.built, "options build")
        H.openSettings("Casting")
        H.openSettings("Window")
        H.check(B.optionsPanel.controls.frameScale ~= nil, "scale on every class")
        H.check(B.optionsPanel.controls.showReagents ~= nil, "footer control on every class")
        H.check(B.optionsPanel.controls[B.class.restock.enabledKey] ~= nil, "restock control on every class")
        H.check(B.optionsPanel.controls[B.class.restock.targetKey] ~= nil, "restock target on every class")
        -- PallyPower's "Buff Duration" (LibGroupBuffs r44, #123): off by default, passed to the
        -- window, and a change refreshes the aim wired for combat.
        H.eq(B.Get("buffDuration"), false, "Buff Duration off by default")
        H.check(B.optionsPanel.controls.buffDuration ~= nil, "Buff Duration control on every class")
        H.eq(B.ui.host.buffDuration(), false, "the window reads Buff Duration off")
        H.eq(B.ui:RespectsDuration(), false, "the library casts at will")
        local refreshes, schedule = 0, B.ui.ScheduleRefresh
        B.ui.ScheduleRefresh = function(self, ...) refreshes = refreshes + 1; return schedule(self, ...) end
        B.SetConfig("buffDuration", true)
        H.check(refreshes > 0, "turning Buff Duration on refreshes the wired aim")
        H.eq(B.ui:RespectsDuration(), true, "the library respects durations")
        refreshes = 0
        B.SetConfig("buffDuration", false)
        H.check(refreshes > 0, "turning it off refreshes too")
        -- When a group buff's reagent may be spent (LibGroupBuffs r45, #126).
        H.eq(B.Get("groupMode"), "always", "group buffs whenever by default")
        H.eq(B.Get("groupMinCount"), 3, "three members by default")
        H.check(B.optionsPanel.controls.groupMinCount ~= nil, "member count control on every class")
        H.eq(B.ui.host.groupMin(), nil, "default: no gate (r44)")
        refreshes = 0
        B.SetConfig("groupMode", "never")
        H.check(refreshes > 0, "changing the group mode refreshes the wired aim")
        H.eq(B.ui.host.groupMin(), 0, "never: 0")
        B.SetConfig("groupMode", "min")
        H.eq(B.ui.host.groupMin(), 3, "min: the member count")
        refreshes = 0
        B.SetConfig("groupMinCount", 5)
        H.check(refreshes > 0, "changing the member count refreshes the wired aim")
        H.eq(B.ui.host.groupMin(), 5, "min: the new count")
        H.eq(B.ui:GroupMin(), 5, "the library reads the count")
        B.SetConfig("groupMode", "always")
        B.SetConfig("groupMinCount", 3)
        B.ui.ScheduleRefresh = nil
        WoW.flushTimers()
        -- Only Prayer of Shadow Protection outlasts its single (20 min to 10, measured at 71346).
        for _, d in ipairs(B.class.defs) do
            H.eq(B.engine:GroupOutlasts(d), class == "PRIEST" and d.id == "shadow",
                class .. " " .. d.id .. ": group form outlasts the single")
        end
        WoW.messages = {}
        SlashCmdList.BUFFY("help")
        local help = table.concat(WoW.messages, " | ")
        H.check(help:find("? beside the class icon: spell range unknown", 1, true) ~= nil, "help names the range ?")
        H.check(help:find("? instead of a timer: buff state unreadable", 1, true) ~= nil, "help names the aura ?")
        -- r51 (LibGroupBuffs #155): after your own cast, a grey estimate instead of r47's ?.
        H.check(help:find("Grey timer: estimated from your own cast", 1, true) ~= nil, "help names the grey estimate")
        H.check(help:find("cast on since", 1, true) == nil, "help no longer says r47's ? after your own cast")
        H.check(help:find("could not be read", 1, true) == nil, "no unresolved count on a healthy client")
        H.check(help:find("unknown origin", 1, true) == nil, "no unknown-origin count on a healthy client")
        -- A bare "|" starts an escape in the client's chat (|h a hyperlink, |c a colour), so
        -- every | printed must be part of |cAARRGGBB, |r or a doubled || (#49).
        SlashCmdList.BUFFY("test 9")                -- the usage line for a bad argument
        for _, line in ipairs(WoW.messages) do
            local bare = line:gsub("||", ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
            H.check(not bare:find("|", 1, true), "no bare | in a printed line: " .. line)
        end
        local first = B.class.defs[1]
        local single, group = first.snglFrom, first.grpFrom
        first.snglFrom, first.grpFrom = "fallback", "unknown"
        WoW.messages = {}
        SlashCmdList.BUFFY("help")
        help = table.concat(WoW.messages, " | ")
        H.check(help:find("1 name(s) could not be read from the client", 1, true) ~= nil, "unresolved names are counted")
        H.check(help:find("1 name(s) of unknown origin", 1, true) ~= nil, "unknown-origin names are counted apart")
        first.snglFrom, first.grpFrom = single, group
        SlashCmdList.BUFFY("pos")
        WoW.inCombat = true
        B.SetConfig("showReagents", false)
        SlashCmdList.BUFFY("hide")
        H.check(B.ui:MainFrame():IsShown(), "combat hide deferred")
        B.SetConfig("frameScale", 1.5)
        H.eq(B.ui:MainFrame():GetScale(), 1, "combat scale deferred")
        WoW.inCombat = false
        WoW.dispatch("PLAYER_REGEN_ENABLED")
        H.eq(B.ui:IsVisible(), false, "closed after combat")
        SlashCmdList.BUFFY("show")
        H.eq(B.ui:MainFrame():GetScale(), 1.5, "scale applied after combat")
        H.check(not B.ui:MainFrame().ftrLine:IsShown(), "combat footer change settles afterward")
        H.eq(#WoW.combatWrites, 0, "no secure writes in combat")
    end
end

-- An error while registering the settings page doesn't stop the login: it reaches the error
-- handler, and the window is still built (Codex on priestly #168).
do
    local B = H.load("PRIEST", nil, function()
        Buffy.RegisterOptions = function() error("options boom", 0) end
    end)
    H.eq(#WoW.errors, 1, "the settings error reached the error handler")
    H.eq(WoW.errors[1], "options boom", "and it is that error")
    H.check(B.ui ~= nil and B.ui:MainFrame() ~= nil, "the window is built after it")
    B.SetConfig("showSolo", true)
    WoW.flushTimers()
    H.check(B.ui:IsVisible(), "and the window works")
end
H.done("host")

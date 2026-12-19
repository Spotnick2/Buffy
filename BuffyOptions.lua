-- The settings (#116): Buffy's pages in Esc > Options > AddOns. This file is Buffy's adapter
-- for the shared settings layer (Family/Settings.lua, Family/ClassSheet.lua,
-- Family/InstancePicker.lua; docs/FAMILY.md): the host they read and write through, the
-- overview page, the class sheet with Buffy's own rows under it, the registration and the way
-- in (B.OpenConfig). BuffyOptionsSheets.lua builds Buffy's own pages: Casting & Reagents, Window.
--
-- The pages: "Buffy" (the overview, its own canvas), "<Class> buffs" (the sheet for the class
-- this character plays: only that one can be built, since it reads the character's spells),
-- "Casting & Reagents" and "Window".
--
-- Values are only read from B.Get and written through B.SetConfig / B.SetInstance, whose
-- onChanged reaches B.OnConfigChanged (combat deferral, preview, refresh). The pages never cast,
-- never buy and hold no secure frame.
local _, ns = ...
local B = Buffy
if not B.API then return end
local F = ns.family

-- Settings shared by characters of this class; window position and visibility are each
-- character's own (BuffyConfig.lua). The Window page's own wording, kept (Codex F4).
local SCOPE = "Settings shared by characters of this class."

-- What the shared settings code reads and writes through. Every key Buffy saves is seeded by
-- B.InitConfig, so a stored key is one with a value (false included); a key Buffy doesn't save
-- reads nil (Codex F3: never a truth test, never the defaults table alone).
local host = {
    Get = function(key) return B.Get(key) end,
    SetConfig = function(key, value) B.SetConfig(key, value) end,
    SetInstance = function(id, key, on) B.SetInstance(id, key, on) end,
    Stores = function(key) return B.Get(key) ~= nil end,
    API = B.API,
    title = "Buffy",
    scope = SCOPE,
    icon = "Interface\\AddOns\\Buffy\\Media\\Logo",
}

local O = F.Settings(host)
B.Options = O
B.optionsHost = host
O.categories = {} -- the Settings categories by page key ("Buffy" is the parent)

------------------------------------------------------------
-- The overview ("Buffy")
------------------------------------------------------------
-- Information, and the test window. Account-wide settings come here when there are any.
local function ClassName() return UnitClass("player") or B.classToken or "" end

function O.BuildOverviewPage()
    return O.NewPage("Buffy", function(page, content)
        local col = O.Column(content)
        col.frame:SetPoint("TOPLEFT", content, "TOPLEFT", 0, 0)
        local list = {}

        O.Section(col, "Where settings are saved")
        local scope = O.Group(col)
        page.scopeText = O.Desc(scope, function()
            local name = ClassName()
            return "Your " .. name .. " settings (the buffs, casting and reagents, the window's look) are "
                .. "shared by every " .. name .. " on this account. The window's position, and whether "
                .. "it is shown, are this character's own."
        end, { font = "GameFontHighlight", separator = false })
        page.lookText = O.Desc(scope, function()
            if B.FollowingSuite and B.FollowingSuite() then
                return "Look: following Glass UI. Its theme sets the window's colours and opacity."
            end
            return "Look: Buffy's own colours, set on the Window page."
        end, { font = "GameFontHighlight" })

        -- The test window: Buffy's test mode, as /buffy test 5 / 8 / off. It stays until it's
        -- ended (Codex F7), so ending it sits beside the buttons. Out of combat only, as the
        -- command is: the buttons follow combat while the page is open. Since LibGroupBuffs r46
        -- (#131) a preview shows above the Settings panel, so it opens in view (Codex P2 on #118
        -- had them removed while it opened behind it).
        O.Section(col, "Test window")
        local test = O.Group(col)
        O.Desc(test, "Shows the window with sample groups, to see its look and size. No spell is cast. "
            .. "It stays until you end it here or with /buffy test off.", { separator = false })
        page.testButtons = {}
        for _, spec in ipairs({ { "5", "Show 5 groups" }, { "8", "Show 8 groups" }, { "off", "End test window" } }) do
            local b = O.Button(test, spec[2], function()
                if spec[1] == "off" then
                    if B.EndPreview then B.EndPreview() end
                elseif B.StartPreview then
                    B.StartPreview(tonumber(spec[1]))
                end
                if page.UpdateTest then page.UpdateTest() end
            end, { separator = false, groupGap = 2 })
            b.mode = spec[1]
            page.testButtons[#page.testButtons + 1] = b
        end
        function page.UpdateTest()
            local combat = InCombatLockdown()
            for _, b in ipairs(page.testButtons) do
                if b.mode == "off" then
                    b:SetEnabled(B.previewActive == true)
                else
                    b:SetEnabled(not combat)
                end
            end
        end
        -- A preview started or ended anywhere else (/buffy test, an end deferred to combat's end)
        -- reaches the buttons too (Codex P2 on #120); a hidden page refreshes when it shows.
        B.OnPreviewChanged = function() if page:IsVisible() then page.UpdateTest() end end
        local events = CreateFrame("Frame", nil, page)
        B.RegisterEvents(events, "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED")
        events:SetScript("OnEvent", function() if page:IsVisible() then page.UpdateTest() end end)
        page.testEvents = events

        O.Section(col, "Commands and clicks")
        local help = O.Group(col)
        for _, line in ipairs({
            "/buffy: show or hide the window. /buffy config: these settings. /buffy reset: put the "
                .. "window back in the middle. /buffy help: everything else.",
            "Left click a row: the group buff when you know it, otherwise the single one, as set on the "
                .. "Casting & Reagents page. Right click: the single buff. Hover: the group's members.",
            "Timers: green over half left, yellow from 10% to half, red under 10%.",
        }) do
            O.Desc(help, line, { font = "GameFontHighlight" })
        end

        page.Refresh = function()
            O.RefreshControls(list)
            page.UpdateTest()
        end
        return function(width) return col:Layout(width) end
    end, { title = "Buffy", sub = SCOPE .. " Window position and visibility are per character." })
end

------------------------------------------------------------
-- The class sheet ("<Class> buffs")
------------------------------------------------------------
function O.BuildBuffsPage()
    local name = ClassName() .. " buffs"
    return O.NewPage("Buffs", function(page, content)
        local C = B.class
        local picker
        if type(C.instances) == "table" and #C.instances > 0 and F.InstancePicker then
            picker = F.InstancePicker(O, host, C, page)
        end
        page.picker = picker
        local build = F.ClassSheet(O, host, C, { picker = picker })
        return build(page, content)
    end, { title = "Buffy \226\128\147 " .. name, sub = SCOPE, noClass = true, displayName = name })
end

------------------------------------------------------------
-- Registration and the way in
------------------------------------------------------------
function B.RegisterOptions()
    if O.registered then return end
    O.registered = true
    -- The shared settings files Buffy uses, each named when it's missing (as BuffyFamily.lua
    -- names a missing recipe).
    for _, need in ipairs({ { F.Settings, "Family/Settings.lua" }, { F.ClassSheet, "Family/ClassSheet.lua" },
        { F.InstancePicker, "Family/InstancePicker.lua" } }) do
        if type(need[1]) ~= "function" then
            error("Buffy: " .. need[2] .. " didn't load (a Family/ file is missing or from another revision)")
        end
    end
    local overview = O.BuildOverviewPage()
    local buffs = O.BuildBuffsPage()
    local casting = O.BuildCastingPage()
    local window = O.BuildWindowPage()
    B.optionsPanel = buffs
    if not (Settings and Settings.RegisterCanvasLayoutCategory) then return end
    -- Each page its own canvas: clicking "Buffy" shows the overview, with no redirect
    -- (Settings.OpenToCategory reopens the panel and wipes its pending changes; Codex F1 on #116).
    local parent = Settings.RegisterCanvasLayoutCategory(overview, "Buffy")
    Settings.RegisterAddOnCategory(parent)
    O.categories.Buffy = parent
    -- The main page, then its sub-pages: the order GlassChat and Gnomesweeper measured. The
    -- class sheet is shown as "<Class> buffs" and kept here as "Buffs" (Codex on the revision).
    if Settings.RegisterCanvasLayoutSubcategory then
        O.categories.Buffs = Settings.RegisterCanvasLayoutSubcategory(parent, buffs, ClassName() .. " buffs")
        O.categories.Casting = Settings.RegisterCanvasLayoutSubcategory(parent, casting, "Casting & Reagents")
        O.categories.Window = Settings.RegisterCanvasLayoutSubcategory(parent, window, "Window")
    end
end

-- /buffy config, and GlassUI's Settings button for Buffy, which it calls from inside Settings
-- (GlassUI/Options.lua:188-191). With Settings open, select the class sheet in place
-- (SettingsPanel:SelectCategory, Blizzard_SettingsPanel.lua:841, the path its own search uses):
-- OpenToCategory would reopen the panel and drop a pending change such as a graphics setting
-- waiting for Apply (Codex F1 on #116). With it closed there's nothing pending to lose.
function B.OpenConfig()
    local target = O.categories.Buffs or O.categories.Buffy
    local panel = rawget(_G, "SettingsPanel")
    if target and panel and panel:IsShown() and type(panel.SelectCategory) == "function" then
        panel:SelectCategory(target)
    elseif target and Settings and Settings.OpenToCategory then
        Settings.OpenToCategory(target:GetID())
    else
        B.Say("Options are in Game Menu > Options > AddOns > Buffy.")
    end
end

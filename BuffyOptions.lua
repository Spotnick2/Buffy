-- The settings (#116): Buffy's pages in Esc > Options > AddOns. This file is Buffy's adapter
-- for the shared settings layer (Family/Settings.lua, Family/ClassSheet.lua,
-- Family/InstancePicker.lua; docs/FAMILY.md): the host they read and write through, the
-- overview page, the class sheet with Buffy's own rows under it, the registration and the way
-- in (B.OpenConfig). BuffyOptionsSheets.lua builds the Window page and those Buffy-only rows.
--
-- The pages: "Buffy" (the overview, its own canvas), "<Class> buffs" (the sheet for the class
-- this character plays: only that one can be built, since it reads the character's spells),
-- and "Window".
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

        -- The test window is the command's alone for now: LibGroupBuffs draws its window LOW on
        -- every rebuild and Options is HIGH, so a button here would open it behind this panel
        -- (Codex P2 on #118). Buttons come back when the library can show a preview above it.
        O.Section(col, "Test window")
        local test = O.Group(col)
        O.Desc(test, "/buffy test 5 or /buffy test 8 shows the window with sample groups, to see its "
            .. "look and size; no spell is cast. Close Options first: the window shows under it. "
            .. "/buffy test off ends it. The Window page has a picture of it, for 5 or 8 groups.",
            { separator = false })

        O.Section(col, "Commands and clicks")
        local help = O.Group(col)
        for _, line in ipairs({
            "/buffy: show or hide the window. /buffy config: these settings. /buffy reset: put the "
                .. "window back in the middle. /buffy help: everything else.",
            "Left click a row: the group buff when you know it, otherwise the single one. Right click: "
                .. "the single buff. Hover: the group's members.",
            "Timers: green over half left, yellow from 10% to half, red under 10%.",
        }) do
            O.Desc(help, line, { font = "GameFontHighlight" })
        end

        page.Refresh = function()
            O.RefreshControls(list)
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
        local build = F.ClassSheet(O, host, C, {
            picker = picker,
            -- Buffy's casting and restock rows, until step 3 moves them to their own page (Codex F5).
            extra = O.MoreSettings,
        })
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

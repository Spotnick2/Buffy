-- One host for all supported classes. Secure state and window policy belong to LibGroupBuffs.
local B = Buffy
if not B.API then return end
local API, GB = B.API, B.GB
local initialized, loggedIn, warnedNames, warnedRank, auraVisibilityPending
-- One record per item bought and not yet settled: { before = count, requested = n }.
-- It also keeps the same item from being bought twice before the first arrives (#130).
local pendingRestock = {}
-- Several calls arrive within about 2 s (41 in three calls, run #895); a record that isn't
-- complete by then reports what did arrive.
local RESTOCK_TIMEOUT = 10
local ReportRestock, SettleRestock

function B.Say(text)
    if DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage("|cff99ddff[Buffy]|r " .. text) end
end

local function WarnSpells()
    if not loggedIn then return end
    local report = B.engine:SpellReport()
    for _, entry in ipairs(report) do
        for _, form in ipairs(entry.forms) do
            if not warnedNames and form.from == "fallback" and B.IsBuffEnabled(entry.id) then
                warnedNames = true
                B.Say("Some spell names could not be resolved; /buffy help shows the names being matched.")
            end
        end
    end
    if report.ranks and not warnedRank then
        warnedRank = true
        B.Say("A spell rank could not be read; its reagent count may be hidden. /buffy help has details.")
    end
end

local function RefreshSpells()
    B.engine:RefreshSpells()
    B.class.refresh()
    WarnSpells()
end

function B.OnConfigChanged(key)
    B.ForgetDetected(key)
    if not B.ui or not loggedIn then return end
    if key == "learnedDurations" or key == "pos" or key == "visible" then return end
    if B.previewActive then
        if key == "showSolo" then
            B.previewSoloToggles = B.previewSoloToggles or {}
            B.previewSoloToggles[#B.previewSoloToggles + 1] = B.Get("showSolo") == true
        end
        if InCombatLockdown() then B.previewRefreshPending = true else B.ui:Update() end
        return
    end
    if key == "frameAlpha" or key == "frameScale" then B.ui:ApplyAppearance()
    elseif key == "showSolo" then B.visibility:SoloToggled(B.Get("showSolo"))
    -- Read at every pick; the aim wired for combat needs a refresh.
    elseif key == "buffDuration" or key == "groupMode" or key == "groupMinCount" then B.ui:ScheduleRefresh()
    else
        WarnSpells()
        B.visibility:ContentChanged()
    end
end

local function Initialize()
    if initialized then return end
    initialized = true
    local _, token = UnitClass("player")
    B.classToken, B.class = token, B.classes[token]
    if not B.class then return end
    B.InitConfig()
    B.StartAppearance()
    B.engine = GB.Engine({
        defs = B.class.defs, bucketSize = 8,
        showSolo = function() return B.Get("showSolo") == true end,
        trackPets = function() return B.Get("trackPets") ~= false end,
        isBuffEnabled = B.IsBuffEnabled, isVisible = B.IsVisible,
        membersFor = B.class.membersFor,
        learnDuration = B.LearnDuration, learnedDuration = B.LearnedDuration,
    })
    B.ui = GB.UI({
        engine = B.engine, title = "|cff99ddffBuffy|r", version = API.AddonVersion("Buffy"),
        minimizable = true, appearance = B.Appearance, unknownClassIcon = B.class.icon,
        footerItems = function()
            return B.Get("showReagents") ~= false and B.class.footerItems() or {}
        end, glass = B.Material(),
        previewFooterItems = function()
            return B.Get("showReagents") ~= false and B.class.previewFooterItems() or {}
        end,
        bodyStyle = B.FollowingSuite() and B.BodyStyle or nil,
        alpha = function() return B.Get("frameAlpha") end,
        scale = function() return B.Get("frameScale") end,
        locked = function() return B.Get("lockFrame") == true end,
        popoverSide = function() return B.Get("popoverSide") end,
        growDirection = function() return B.Get("growDirection") end,
        showClickHints = function() return B.Get("showClickHints") ~= false end,
        -- PallyPower's "Buff Duration" (LibGroupBuffs r44, #123): off, a group
        -- row's left click casts at will; on, only when somebody needs it.
        buffDuration = function() return B.Get("buffDuration") == true end,
        -- When the left click may use a group buff's reagent (LibGroupBuffs r45,
        -- #126): nil = whenever it would (r44), 0 = never, N = only when at least
        -- N members need it; below that it casts the single form.
        groupMin = function()
            local mode = B.Get("groupMode")
            if mode == "never" then return 0 end
            if mode == "min" then return B.Get("groupMinCount") end
            return nil
        end,
        -- With none of the reagent left, that click casts the single form (LibGroupBuffs
        -- r52, #18). The library reads it on RefreshFooter, called from BAG_UPDATE below.
        groupReagentCount = B.class.groupReagentCount,
        getPos = function() return B.WindowState("pos") end,
        setPos = function(pos) B.SetWindowState("pos", pos) end,
        setVisible = function(v) B.SetWindowState("visible", v) end,
        onCloseDeferred = function(_, manual)
            B.Say(manual and "The window closes when combat ends."
                or "Nothing to show here now: the window closes when combat ends.")
        end,
        onMinimizeDeferred = function(_, minimized)
            B.Say("The window " .. (minimized and "minimizes" or "restores") .. " when combat ends.")
        end,
    })
    -- Refusal memory (LibGroupBuffs r39, #97). When the client refuses a buff
    -- cast out of combat with "A more powerful spell is already active" (a
    -- world buff, Camp Benefits), whether from the window, an action bar or a
    -- macro, the row's click-time target skips that member
    -- for a while. The library learns it from these events, so each one goes to
    -- it whole, from a frame of its own: the main handler below passes on only
    -- two arguments and drops events in test mode. A world buff can't simply be
    -- listed as covering Fortitude: a high enough rank of Fortitude beats it, so
    -- only the client's refusal says.
    if B.ui.RefusalEvents then
        local refusals = CreateFrame("Frame")
        B.RegisterEvents(refusals, unpack(B.ui:RefusalEvents()))
        refusals:SetScript("OnEvent", function(_, event, ...)
            B.ui:RefusalEvent(event, ...)
            -- The library refreshes a visible window; a hidden one may have a row to show
            -- now (#163). In test mode the exit rebuilds the real window anyway.
            if event == "UNIT_SPELLCAST_SUCCEEDED" and loggedIn and not B.previewActive then
                local unit, _, spellID = ...
                local action = B.CastAction(unit, spellID, B.ui:IsVisible(), InCombatLockdown())
                if action == "latch" then auraVisibilityPending = true
                elseif action == "reopen" then B.visibility:ContentChanged() end
            end
        end)
    end
    B.visibility = GB.Visibility({
        ui = B.ui, isMyClass = function() return loggedIn == true end,
        showSolo = function() return B.Get("showSolo") == true end,
        getPreference = function() return B.WindowState("visible") end,
        setPreference = function(v) B.SetWindowState("visible", v) end,
    })
end

-- Whoever shows the preview's state (the overview's End test window button) hears every real
-- start and end, from a button, /buffy test, another command or an end deferred to combat's end
-- (Codex P2 on #120).
local function PreviewChanged()
    if B.OnPreviewChanged then B.OnPreviewChanged() end
end

-- `command` is the slash command that ends the test, nil for test off and the overview's
-- button. In combat it waits with the exit, or a window the player asked to hide would come
-- back after the fight (#154). PLAYER_REGEN_ENABLED runs the waiting commands, after the
-- library's own combat cleanup: a drag released in the fight is finished there and saves
-- its position, which a waiting reset must come after (Codex P2 on #155).
local function EndPreview(command)
    if not B.previewActive then return end
    if InCombatLockdown() then
        B.previewExitPending = true
        if command then
            B.previewCommands = B.previewCommands or {}
            B.previewCommands[#B.previewCommands + 1] = command
        end
        B.Say("Test mode ends when combat ends."
            .. (command and " /buffy" .. (command ~= "" and " " .. command or "") .. " runs then." or ""))
        return
    end
    B.previewExitPending = nil
    B.previewRefreshPending = nil
    B.previewActive = nil
    B.ui:SetPreview(nil)
    B.ui:Close()
    if B.class.forgetRoster then B.class.forgetRoster() end
    B.engine:PruneCache()
    -- Refusals keep being learned in test mode (their frame isn't gated), but
    -- the aura updates that would clear them were dropped above, so a member
    -- whose blocking buff ended meanwhile would still be skipped (#97).
    if B.engine.ClearRefusals then B.engine:ClearRefusals() end
    RefreshSpells()
    for _, enabled in ipairs(B.previewSoloToggles or {}) do B.visibility:SoloToggled(enabled) end
    B.previewSoloToggles = nil
    if B.previewJoinedPending then B.visibility:GroupJoined() end
    B.previewJoinedPending = nil
    B.visibility:RosterChanged()
    -- At once, not on ContentChanged's timer: the command that ended the test may toggle the
    -- real window, and would find it closed (#154).
    if B.visibility:WantsOpen() then B.ui:Update() end
    PreviewChanged()
end

local function StartPreview(groups)
    if InCombatLockdown() then B.Say("Test mode can only start outside combat."); return end
    B.previewActive = true
    B.ui:SetPreview(groups)
    B.ui:Update()
    B.Say("Test mode: " .. groups .. " groups. Use /buffy test off to return to live data.")
    PreviewChanged()
end
-- The settings overview's test window buttons use these, as /buffy test does. Since
-- LibGroupBuffs r46 (#131) a preview shows above the Settings panel, so they open it in view.
B.StartPreview, B.EndPreview = StartPreview, EndPreview

-- A vendor visit (#130). Buffy gathers the facts through LibGroupBuffs r49 (gold, unknown when
-- secret; the bag room in parts, the empty slots shared by every item; the vendor's per-purchase
-- limit), Family/'s F.PlanRestock decides what to buy, and Buffy makes the calls, keeps one
-- pending record per item and says what arrived.
function B.RestockReagents()
    local restock = B.class and B.class.restock
    if not restock or B.Get(restock.enabledKey) ~= true then return end
    local wanted = {}
    for _, itemID in ipairs(restock.items()) do wanted[itemID] = true end
    local offers = {}
    for index = 1, API.MerchantItemCount() do
        local itemID, info = API.MerchantItem(index)
        if itemID and wanted[itemID] and not pendingRestock[itemID] then
            local partial, empty, stackSize = API.BagRoom(itemID)
            offers[#offers + 1] = { index = index, itemID = itemID, info = info,
                count = API.CountItem(itemID), partial = partial, empty = empty, stackSize = stackSize,
                maxPerCall = API.MerchantItemMaxStack(index) }
        end
    end
    if #offers == 0 then return end
    local plan = B.PlanRestock({ target = B.Get(restock.targetKey) or 80, money = API.Money(), offers = offers })
    for _, item in ipairs(plan) do
        local itemID, before, bought = item.itemID, API.CountItem(item.itemID), 0
        -- A call that raises a Lua error ends this item's purchase. A refusal the client
        -- reports afterwards (a UI error such as "Internal Bag Error", run #892) doesn't stop
        -- the later calls: the record then settles on what arrives (Codex P3 on #137).
        for _, n in ipairs(item.calls) do
            if not API.BuyMerchantItem(item.index, n) then break end
            bought = bought + n
        end
        if bought > 0 then
            local record = { before = before, requested = bought }
            pendingRestock[itemID] = record
            -- This purchase's own timeout: a timer whose record was settled
            -- or replaced by a newer purchase does nothing (#130).
            C_Timer.After(RESTOCK_TIMEOUT, function()
                if pendingRestock[itemID] == record then SettleRestock(itemID, record, true) end
            end)
        end
    end
end

-- A record settles once everything requested has arrived, or at its timeout with
-- whatever did arrive. Until then a bag update (any bag, any reason) leaves it be.
-- The report says what the bags gained since the purchase, not what Buffy bought: the
-- client doesn't say which purchase an item came from, so 40 of Buffy's 60 plus 20 bought
-- by hand would otherwise read as "Bought 60" (Codex on Magely #114, the family's wording).
SettleRestock = function(itemID, record, timedOut)
    local gained = API.CountItem(itemID) - record.before
    if gained < record.requested and not timedOut then return end
    pendingRestock[itemID] = nil
    if gained > 0 then
        B.Say("Restock: " .. gained .. " more " .. (B.class.restock.names[itemID] or "reagents") .. " in your bags.")
    end
end

ReportRestock = function()
    for itemID, record in pairs(pendingRestock) do SettleRestock(itemID, record, false) end
end

local events = CreateFrame("Frame", "BuffyEvents")
B.events = events
B.RegisterEvents(events, "ADDON_LOADED", "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA",
    "READY_CHECK", "UNIT_AURA", "UNIT_PET", "RAID_ROSTER_UPDATE", "GROUP_ROSTER_UPDATE", "GROUP_JOINED",
    "PLAYER_TALENT_UPDATE", "ACTIVE_TALENT_GROUP_CHANGED", "PLAYER_REGEN_ENABLED", "BAG_UPDATE",
    "SPELLS_CHANGED", "PLAYER_ROLES_ASSIGNED", "ROLE_CHANGED_INFORM", "MERCHANT_SHOW", "BAG_UPDATE_DELAYED")
events:SetScript("OnEvent", function(_, event, arg1, arg2)
    if event == "ADDON_LOADED" then
        if arg1 == "Buffy" then Initialize() end
        return
    end
    if event == "PLAYER_LOGIN" then
        Initialize()
        -- A class Buffy has no recipe for gets no window and no settings, and from here on
        -- no event either: auras, casts, bags and vendors aren't called for nothing
        -- (Codex on priestly #168, the family's class gate).
        if not B.class then events:UnregisterAllEvents(); return end
        loggedIn = true
        -- The settings page is not the window: an error in it goes to the error handler,
        -- and the login goes on to build the window (Codex on priestly #168).
        xpcall(B.RegisterOptions, geterrorhandler())
        if B.class.forgetRoster then B.class.forgetRoster() end
        RefreshSpells()
        B.ui:Init()
        B.visibility:Login()
        B.Say("Loaded. /buffy toggles the window; /buffy config opens settings.")
        return
    end
    if not loggedIn then return end
    if event == "MERCHANT_SHOW" then B.RestockReagents(); return end
    if event == "BAG_UPDATE_DELAYED" then ReportRestock(); return end
    if B.previewActive and event ~= "PLAYER_REGEN_ENABLED" then
        if event == "GROUP_JOINED" then B.previewJoinedPending = true end
        if event == "PLAYER_ENTERING_WORLD" then B.EnteringWorld(arg1, arg2) end
        return
    end
    local ui, vis, engine = B.ui, B.visibility, B.engine
    if event == "PLAYER_ENTERING_WORLD" then
        B.EnteringWorld(arg1, arg2)
        vis:ContentChanged()
    elseif event == "ZONE_CHANGED_NEW_AREA" then vis:ContentChanged()
    elseif event == "READY_CHECK" then vis:ReadyCheck()
    elseif event == "UNIT_AURA" then
        -- The engine's check first, whatever the window does: it also clears
        -- remembered cast refusals. Family/ decides the rest (#128).
        if engine:AuraEventIsRelevant(arg1, arg2) then
            local action = B.AuraAction(arg1, ui:IsVisible(), InCombatLockdown())
            if action == "refresh" then ui:ScheduleRefresh()
            elseif action == "latch" then auraVisibilityPending = true
            elseif action == "reopen" then vis:ContentChanged() end
        end
    elseif event == "UNIT_PET" then
        -- A pet that left drops its cache and any refusal the library holds for
        -- it (r39, #97), so one back within 30 s starts clean.
        engine:PruneCache()
        ui:ScheduleRefresh()
    elseif event == "GROUP_JOINED" then
        if B.class.forgetRoster then B.class.forgetRoster() end
        vis:GroupJoined()
    elseif event == "RAID_ROSTER_UPDATE" or event == "GROUP_ROSTER_UPDATE" then
        if B.class.forgetRoster then B.class.forgetRoster() end
        engine:PruneCache()
        vis:RosterChanged()
    elseif event == "PLAYER_ROLES_ASSIGNED" or event == "ROLE_CHANGED_INFORM" then
        if B.class.forgetRoster then B.class.forgetRoster(); vis:ContentChanged() end
    elseif event == "SPELLS_CHANGED" or event == "PLAYER_TALENT_UPDATE" or event == "ACTIVE_TALENT_GROUP_CHANGED" then
        RefreshSpells()
        ui:ApplyAppearance()
        if ui:IsVisible() and InCombatLockdown() then ui:RefreshFooter() else vis:ContentChanged() end
    elseif event == "PLAYER_REGEN_ENABLED" then
        local waiting = B.previewCommands
        B.previewCommands = nil
        if B.previewExitPending then EndPreview() end
        ui:OnCombatEnd()
        -- Its rebuild comes 0.2 s later. A reagent spent or looted in the fight rewires the
        -- clicks now, so a pull before then keeps the right spell (found on priestly #179).
        if ui:IsVisible() then ui:RefreshFooter() end
        for _, command in ipairs(waiting or {}) do SlashCmdList.BUFFY(command) end
        if B.previewActive and B.previewRefreshPending then
            B.previewRefreshPending = nil
            ui:Update()
        end
        if auraVisibilityPending then
            auraVisibilityPending = nil
            vis:ContentChanged()
        end
    elseif event == "BAG_UPDATE" and ui:IsVisible() then ui:RefreshFooter() end
end)

SLASH_BUFFY1 = "/buffy"
SlashCmdList.BUFFY = function(message)
    if not B.class then B.Say("Buffy manages Priest, Druid, and Mage buffs; this class is not supported."); return end
    if not loggedIn then B.Say("Buffy is waiting for login to finish."); return end
    local cmd = strtrim(message or ""):lower()
    local ui = B.ui
    if cmd == "test" or cmd:find("^test%s") then
        local arg = cmd:match("^test%s*(%S*)")
        if arg == "off" or (arg == "" and B.previewActive) then EndPreview()
        elseif arg == "" or arg == "5" or arg == "8" then StartPreview(tonumber(arg) or 5)
        else B.Say("Use /buffy test [5||8||off].") end
        return
    end
    -- Any other command ends the test first. In combat the test can't end: a command about the
    -- real window waits with it, and says so (#154); the others act at once, as they do
    -- without a test, and leave it up.
    if B.previewActive then
        local window = cmd == "" or cmd == "toggle" or cmd == "show" or cmd == "hide"
            or cmd == "close" or cmd == "reset"
        if window or not InCombatLockdown() then
            EndPreview(cmd)
            if B.previewActive then return end
        end
    end
    if cmd == "config" or cmd == "options" or cmd == "settings" then B.OpenConfig()
    elseif cmd == "hide" or cmd == "close" then ui:Close(true)
    elseif cmd == "show" then B.SetWindowState("visible", true); ui:Update()
    elseif cmd == "reset" then
        B.Say(ui:ResetPosition() and "Window position reset." or "Position reset; the window moves when combat ends.")
        if B.Get("lockFrame") then B.Say("The window is locked. Unlock it in /buffy config to move it.") end
    elseif cmd == "pos" then
        local pos = B.WindowState("pos")
        B.Say(pos and string.format("Saved position: %s/%s %s, %s", tostring(pos.point), tostring(pos.relPoint),
            tostring(pos.x), tostring(pos.y)) or "No saved position.")
        B.Say("Last restore: " .. tostring(ui:RestoreInfo().log) .. "; locked: " .. tostring(B.Get("lockFrame")))
    elseif cmd == "help" then
        B.Say("/buffy [toggle||show||hide||config||reset||pos||test||help]")
        B.Say("Left-click: group buff when learned and your casting settings allow it, otherwise single. Right-click: single buff. A group buff whose single you haven't learned is cast as the group buff whenever a click casts it, solo too. Hover: member list.")
        B.Say("Timer: green >50%, yellow 10-50%, red <10%.")
        B.Say("? beside the class icon: spell range unknown. ? instead of a timer: buff state unreadable, with nothing to count from. Grey timer: estimated from your own cast while buffs can't be read; a dispel can end it sooner.")
        local lib, minor = LibStub("LibGroupBuffs-1.0", true)
        local report = B.engine:SpellReport()
        B.Say("Locale " .. tostring(report.locale) .. ", build " .. tostring(API.ClientBuild())
            .. ", Buffy " .. tostring(API.AddonVersion("Buffy")) .. ", library r" .. tostring(minor)
            .. (lib.ready ~= minor and " (incomplete)" or ""))
        for _, entry in ipairs(report) do
            for _, form in ipairs(entry.forms) do
                B.Say(entry.id .. " " .. form.role .. ": " .. tostring(form.name) .. " (" .. tostring(form.from)
                    .. (form.known and ", learned)" or ", not learned)"))
            end
        end
        for _, rank in ipairs(report.ranks or {}) do
            B.Say("Unreadable rank: " .. tostring(rank.name) .. " / " .. tostring(rank.subtext))
        end
        -- Counted, as Priestly, Wildly and Magely do, so a fallback name is
        -- said in one line rather than left to be spotted in the list (r34
        -- counts names built by an older library copy apart).
        if (report.unresolved or 0) > 0 then
            B.Say(report.unresolved .. " name(s) could not be read from the client (fallback). Buffs Buffy "
                .. "cannot name are read as missing on everyone. Please report this with the lines above.")
        end
        if (report.unknown or 0) > 0 then
            B.Say(report.unknown .. " name(s) of unknown origin (built by an older copy of the library, "
                .. "so English or this client's).")
        end
    elseif cmd == "" or cmd == "toggle" then
        if ui:IsVisible() then ui:Close(true) else B.SetWindowState("visible", true); ui:Update() end
    else B.Say("Unknown command. Use /buffy help.") end
end

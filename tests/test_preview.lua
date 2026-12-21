local H = dofile("tests/harness.lua")
for _, class in ipairs({ "PRIEST", "DRUID", "MAGE" }) do
    local B = H.load(class)
    if class == "MAGE" then SlashCmdList.BUFFY("hide") end
    local oldPreference = B.WindowState("visible")
    SlashCmdList.BUFFY("test 5")
    H.check(B.previewActive and B.ui:IsPreview(), class .. " enters test mode")
    H.eq(#B.ui.rows, B.ui:Capacity() * #B.class.defs, class .. " row pool remains class-specific")
    H.eq(B.WindowState("visible"), oldPreference, class .. " preview does not change saved visibility")
    H.eq(B.WindowState("pos"), nil, class .. " preview does not save position")
    local shown = 0
    for _, row in ipairs(B.ui.rows) do
        if row._active then shown = shown + 1 end
        H.eq(row:GetAttribute("type1"), nil, class .. " preview cannot cast")
    end
    H.eq(shown, 5 * #B.class.defs, class .. " five groups show every buff")
    H.check(#B.ui.footerItems > 0, class .. " preview includes a reagent footer")
    SlashCmdList.BUFFY("test 8")
    shown = 0
    for _, row in ipairs(B.ui.rows) do if row._active then shown = shown + 1 end end
    H.eq(shown, 8 * #B.class.defs, class .. " eight groups shown")
    WoW.inCombat = true
    SlashCmdList.BUFFY("test off")
    H.check(B.previewExitPending and B.ui:IsPreview(), class .. " exit deferred in combat")
    WoW.inCombat = false
    WoW.dispatch("PLAYER_REGEN_ENABLED")
    WoW.flushTimers()
    H.check(not B.previewActive and not B.ui:IsPreview(), class .. " exits after combat")
    H.eq(B.WindowState("visible"), oldPreference, class .. " preference survives preview")
    if class == "MAGE" then H.check(not B.ui:IsVisible(), "preview restores a hidden window") end
    H.eq(#WoW.combatWrites, 0, class .. " preview causes no protected combat writes")
end

local B = H.load("PRIEST")
SlashCmdList.BUFFY("hide")
H.eq(B.WindowState("visible"), false, "manual hide before preview")
SlashCmdList.BUFFY("test 5")
WoW.groupMembers = 2
WoW.SetUnit("party1", { name = "New Group Member", class = "MAGE" })
WoW.dispatch("GROUP_JOINED")
WoW.dispatch("GROUP_ROSTER_UPDATE")
SlashCmdList.BUFFY("test off")
WoW.flushTimers()
H.eq(B.WindowState("visible"), true, "joining during preview restores group visibility")
H.check(B.ui:IsVisible(), "live group opens after preview")
H.check(not B.ui:IsPreview(), "group join clears synthetic roster")

B = H.load("DRUID")
SlashCmdList.BUFFY("hide")
SlashCmdList.BUFFY("test 5")
B.SetConfig("showSolo", true)
SlashCmdList.BUFFY("test off")
WoW.flushTimers()
H.eq(B.WindowState("visible"), true, "solo toggle during preview updates preference")
H.check(B.ui:IsVisible(), "enabling solo during preview opens live window")
SlashCmdList.BUFFY("test 5")
B.SetConfig("showSolo", false)
SlashCmdList.BUFFY("test off")
WoW.flushTimers()
H.check(not B.ui:IsVisible(), "disabling solo during preview closes live window")

B = H.load("MAGE")
SlashCmdList.BUFFY("hide")
SlashCmdList.BUFFY("test 5")
SlashCmdList.BUFFY("test off")
WoW.flushTimers()
H.eq(B.WindowState("visible"), false, "preview without a join preserves manual hide")
H.check(not B.ui:IsVisible(), "manual hide remains effective after preview")

B = H.load("MAGE")
WoW.groupMembers = 2
WoW.SetUnit("party1", { name = "Existing Member", class = "PRIEST" })
B.visibility:RosterChanged()
WoW.flushTimers()
SlashCmdList.BUFFY("hide")
SlashCmdList.BUFFY("test 5")
WoW.dispatch("GROUP_ROSTER_UPDATE")
SlashCmdList.BUFFY("test off")
WoW.flushTimers()
H.eq(B.WindowState("visible"), false, "group roster churn preserves manual hide")
H.check(not B.ui:IsVisible(), "manual hide stays closed without a new join")

-- #154: a command that ends a test acts on the real window as it is without the test.
local function saidSince(mark)
    local lines = {}
    for i = mark + 1, #WoW.messages do lines[#lines + 1] = tostring(WoW.messages[i]) end
    return table.concat(lines, "\n")
end

-- A bare /buffy typed in a test toggles the real window: EndPreview rebuilds it at once,
-- not on a timer, so the toggle sees it open.
B = H.load("PRIEST")
WoW.groupMembers = 2
WoW.SetUnit("party1", { name = "Member", class = "MAGE" })
B.visibility:RosterChanged()
WoW.flushTimers()
H.check(B.ui:IsVisible(), "#154: the live window is open in a group")
SlashCmdList.BUFFY("test 5")
SlashCmdList.BUFFY("")
WoW.flushTimers()
H.check(not B.ui:IsPreview(), "#154: a bare /buffy ends the test")
H.check(not B.ui:IsVisible(), "#154: and closes a window that was open")
H.eq(B.WindowState("visible"), false, "#154: for good, like any toggle")
SlashCmdList.BUFFY("test 5")
SlashCmdList.BUFFY("")
WoW.flushTimers()
H.check(not B.ui:IsPreview() and B.ui:IsVisible(), "#154: and opens one that was closed")

-- In combat, the commands wait with the exit and run after the fight, in order.
local function afterFight(commands, setup)
    B = H.load("PRIEST")
    WoW.groupMembers = 2
    WoW.SetUnit("party1", { name = "Member", class = "MAGE" })
    B.visibility:RosterChanged()
    WoW.flushTimers()
    if setup then setup(); WoW.flushTimers() end
    SlashCmdList.BUFFY("test 5")
    WoW.inCombat = true
    local mark = #WoW.messages
    for _, cmd in ipairs(commands) do SlashCmdList.BUFFY(cmd) end
    local reply = saidSince(mark)
    local label = "#154 [" .. table.concat(commands, ", ") .. "]"
    H.check(B.ui:IsPreview(), label .. ": the test stays up in the fight")
    WoW.inCombat = false
    mark = #WoW.messages
    WoW.dispatch("PLAYER_REGEN_ENABLED")
    WoW.flushTimers()
    H.check(not B.previewActive and not B.ui:IsPreview(), label .. ": and ends with it")
    H.eq(#WoW.combatWrites, 0, label .. ": no protected write in combat")
    return B.ui:IsVisible(), reply, saidSince(mark)
end
local function hideFirst() SlashCmdList.BUFFY("hide") end
local open, reply, after = afterFight({ "test off" })
H.eq(open, true, "#154: test off in combat: the live window is back after the fight")
H.eq(reply:find("runs then", 1, true), nil, "#154: and nothing else is announced: " .. reply)
H.eq((afterFight({ "test off" }, hideFirst)), false, "#154: or stays closed, if it was")
open, reply = afterFight({ "hide" })
H.eq(open, false, "#154: hide in combat: closed after the fight")
H.eq(B.WindowState("visible"), false, "#154: and stays so")
H.check(reply:find("/buffy hide runs then", 1, true) ~= nil, "#154: as it said: " .. reply)
H.eq((afterFight({ "hide", "test off" })), false, "#154: test off after it changes nothing to that")
H.eq((afterFight({ "show" }, hideFirst)), true, "#154: show in combat opens a closed window after it")
open, reply = afterFight({ "" })
H.eq(open, false, "#154: the bare command in combat closes an open window after it")
H.check(reply:find("/buffy runs then", 1, true) ~= nil, "#154: and names it: " .. reply)
H.eq((afterFight({ "" }, hideFirst)), true, "#154: and opens a closed one")
open, reply, after = afterFight({ "reset" }, function() B.SetWindowState("pos", { point = "TOPLEFT", relPoint = "TOPLEFT", x = 300, y = -200 }) end)
H.check(after:find("Window position reset.", 1, true) ~= nil, "#154: reset in combat runs after it: " .. after)
H.eq(B.WindowState("pos"), nil, "#154: and forgets the saved position")
open, reply, after = afterFight({ "reset", "hide" })
H.check(not open and after:find("Window position reset.", 1, true) ~= nil, "#154: two commands both run, in order")

-- A drag released in the fight is finished by the library when it ends, and saves a position:
-- a waiting reset runs after that, so it is the reset that holds (Codex P2 on #155).
open, reply, after = afterFight({ "reset" }, function() B.SetConfig("lockFrame", false) end)
H.eq(B.WindowState("pos"), nil, "#154: reset with no drag leaves no saved position")
B = H.load("PRIEST")
B.SetConfig("lockFrame", false)
WoW.groupMembers = 2
WoW.SetUnit("party1", { name = "Member", class = "MAGE" })
B.visibility:RosterChanged()
WoW.flushTimers()
SlashCmdList.BUFFY("test 5")
WoW.inCombat = true
B.ui:DragStop()
SlashCmdList.BUFFY("reset")
WoW.inCombat = false
WoW.dispatch("PLAYER_REGEN_ENABLED")
WoW.flushTimers()
H.check(not B.ui:IsPreview(), "#154: a drag released in the fight: the test ends")
H.eq(B.WindowState("pos"), nil, "#154: and the waiting reset comes after the drag's save")

-- The other commands aren't about the real window: in combat they act at once, as without a
-- test, and leave it up; nothing of theirs is left for after the fight (code review on #155).
B = H.load("PRIEST")
SlashCmdList.BUFFY("test 5")
WoW.inCombat = true
local opened = 0
local openConfig = B.OpenConfig
B.OpenConfig = function() opened = opened + 1 end
local mark = #WoW.messages
SlashCmdList.BUFFY("help")
SlashCmdList.BUFFY("config")
local now = saidSince(mark)
H.check(now:find("/buffy [toggle", 1, true) ~= nil, "#154: help in combat during a test prints at once")
H.eq(now:find("runs then", 1, true), nil, "#154: and waits for nothing: " .. now)
H.eq(opened, 1, "#154: config opens the settings at once")
H.check(B.previewActive and not B.previewExitPending, "#154: and the test stays up, its end not asked")
WoW.inCombat = false
mark = #WoW.messages
WoW.dispatch("PLAYER_REGEN_ENABLED")
WoW.flushTimers()
H.eq(saidSince(mark):find("/buffy [toggle", 1, true), nil, "#154: help is not printed again after the fight")
H.eq(opened, 1, "#154: nor the settings opened again")
H.check(B.previewActive and B.ui:IsPreview(), "#154: the test goes on after the fight")
B.OpenConfig = openConfig

H.done("preview")

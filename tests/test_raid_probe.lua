-- BuffyRaidProbe, the passive raid-night recorder. ForeverProbe is private and local only:
-- CI sets FOREVERPROBE_OPTIONAL=1 and this file skips there.
local H = dofile("tests/harness.lua")
local root = (os.getenv("FOREVERPROBE") or "../ForeverProbe"):gsub("\\", "/"):gsub("/$", "")
local toc = io.open(root .. "/ForeverProbe.toc", "rb")
if not toc then
    if os.getenv("FOREVERPROBE_OPTIONAL") == "1" then
        io.write("SKIPPED: ForeverProbe isn't here (private, local only)\n")
        os.exit(0)
    end
    error("ForeverProbe checkout not found at " .. root, 0)
end
local hostFiles = {}
for line in toc:read("*a"):gmatch("[^\r\n]+") do
    if line:match("%.lua$") and not line:match("^#") then hostFiles[#hostFiles + 1] = root .. "/" .. line end
end
toc:close()

local B = H.load("PRIEST")
WoW.allowGlobal("ForeverProbe", "ForeverProbeDB", "BuffyRaidProbeDB", "SLASH_FOREVERPROBE1", "SLASH_FOREVERPROBE2",
    "date", "C_AddOnProfiler", "C_AddOns", "UnitIsVisible")
UnitIsVisible = function(unit) return UnitExists(unit) end   -- in the 71542 dump; the stub lacks it
WoW.allowMethod("RegisterUnitEvent")
date = rawget(_G, "date") or os.date
for _, file in ipairs(hostFiles) do assert(loadfile(file))("ForeverProbe", {}) end
WoW.dispatch("ADDON_LOADED", "ForeverProbe")
local ns = {}
assert(loadfile("Tools/BuffyRaidProbe/BuffyRaidProbe.lua"))("BuffyRaidProbe", ns)
WoW.dispatch("ADDON_LOADED", "BuffyRaidProbe")
local T, DB = ns._test, BuffyRaidProbeDB
H.check(type(DB) == "table" and type(DB.samples) == "table", "saved table adopted")

T.sample("solo")
H.eq(#DB.samples, 0, "nothing recorded alone")

-- A group. Everything Buffy and the library remember must be the same after a sample.
local fort = B.class.defs[1]
WoW.Know(fort.grpID, fort.grp, "Rank 1")
WoW.itemCounts[17028] = 5
WoW.SetUnit("player", { name = "Karuzo Elegia", guid = "P0", class = "PRIEST" })
WoW.SetUnit("party1", { name = "Sten Thornbeard", guid = "P1", class = "WARRIOR" })
WoW.groupMembers = 2
WoW.dispatch("SPELLS_CHANGED")
WoW.dispatch("GROUP_ROSTER_UPDATE")
WoW.flushTimers()
SlashCmdList.BUFFY("show")
WoW.SetAura("party1", fort.grp, 3600, 3000, fort.grpID)

local function dump(t, seen)
    if type(t) ~= "table" then return tostring(t) end
    seen = seen or {}
    if seen[t] then return "<seen>" end
    seen[t] = true
    local out = {}
    for k, v in pairs(t) do out[#out + 1] = tostring(k) .. "=" .. dump(v, seen) end
    table.sort(out)
    return "{" .. table.concat(out, ",") .. "}"
end
local now = GetTime()
B.engine.castSeen = { P1 = { [fort.id] = { stamp = now - 600, dur = 3600, spell = fort.grp } } }
local function state() return dump(B.engine.cache) .. dump(B.engine.castSeen) .. dump(BuffyDB) .. dump(BuffyAccountDB) end
local before, messages = state(), #WoW.messages
T.sample("test")
local line = DB.samples[#DB.samples]
H.check(line ~= nil, "a group is sampled")
H.eq(state(), before, "a sample changes nothing Buffy or the library remembers")
H.eq(#WoW.messages, messages, "and says nothing in chat")
H.check(line:find("n 2 off 0", 1, true) and line:find("read 2 blocked 0", 1, true), "both members read: " .. line)
H.check(line:find("fort has 1 none 1", 1, true), "Fortitude on one of them")
H.check(line:find("GREY ok 1 gone 0", 1, true), "the estimate (3000 s left) agrees with the aura")
H.check(not line:find("Karuzo", 1, true) and not line:find("Sten", 1, true) and not line:find("P1", 1, true),
    "no name or GUID is saved")

-- An estimate that is wrong, then one with no aura.
B.engine.castSeen = { P1 = { [fort.id] = { stamp = now, dur = 3600, spell = fort.grp } } }
T.sample("test")
H.check(DB.samples[#DB.samples]:find("off Prayer of Fortitude:-600s", 1, true), "a wrong estimate gives its difference")
B.engine.castSeen = { P0 = { [fort.id] = { stamp = now, dur = 3600, spell = fort.grp } } }
T.sample("test")
H.check(DB.samples[#DB.samples]:find("gone 1", 1, true), "an estimate with no aura is counted")
B.engine.castSeen = nil

-- Auras closed: nothing is claimed, and the "?" is not called stuck.
local scan = B.API.ScanAuras
B.API.ScanAuras = function() return { blocked = true, sawAny = false, found = {} } end
local q = B.ui.rows[1].missAll
local text, shown = q.GetText, q.IsShown
q.GetText, q.IsShown = function() return "?" end, function() return true end
T.sample("test")
line = DB.samples[#DB.samples]
H.check(line:find("read 0 blocked 2", 1, true) and not line:find("STUCK", 1, true), "blocked reads explain a ?")
B.API.ScanAuras = scan
T.sample("test")
H.check(DB.samples[#DB.samples]:find("STUCK?", 1, true), "a ? with every aura readable is flagged")
q.GetText, q.IsShown = text, shown

-- A group cast: the bags before and after.
WoW.fire("UNIT_SPELLCAST_SENT", "player", "Sten Thornbeard", "Cast-1", fort.grpID)
WoW.itemCounts[17028] = 4
WoW.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-1", fort.grpID)
WoW.flushTimers(2)
local cast = DB.casts[#DB.casts] or ""
H.check(cast:find("fort group (21562) combat false | bags 17028x5 -> 17028x4 | perk none", 1, true), "the cast: " .. cast)
H.check(not cast:find("Sten", 1, true), "without its target")
H.eq(DB.castIDs["plain out of combat"], 1, "its spell id counted as plain")
WoW.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-2", 999999)
H.eq(DB.castIDs["plain out of combat"], 2, "another spell is only counted")

T.noteAuras("party1")
H.eq(DB.auras[fort.grpID] and DB.auras[fort.grpID].dur, 3600, "a buff seen, with its duration")

-- The profiler, for each family addon loaded.
Enum = Enum or {}
Enum.AddOnProfilerMetric = { PeakTime = 4, SessionAverageTime = 0 }
C_AddOnProfiler = { IsEnabled = function() return true end,
    GetAddOnMetric = function(name, m) return name == "Buffy" and m + 0.5 or 0 end }
C_AddOns = { IsAddOnLoaded = function(name) return name == "Buffy" end }
T.cost("test")
H.check((DB.cost[1] or ""):find("Buffy: PeakTime 4.5, SessionAverageTime 0.5", 1, true), "Buffy's cost: " .. tostring(DB.cost[1]))
H.eq(#DB.cost, 1, "only the addons loaded")

-- Slow frames: what came just before, and nothing for a quick one.
local ms = 2
Enum.AddOnProfilerMetric.LastTime = 3
C_AddOnProfiler.GetAddOnMetric = function(name, m) return name == "Buffy" and m == 3 and ms or 0 end
T.onFrame(nil, 0.016); T.onFrame(nil, 0.016)
DB.slow, DB.slowBy = {}, {}
WoW.fire("UNIT_AURA", "party1", {})
WoW.fire("UNIT_AURA", "party1", {})
T.onFrame(nil, 0.016)
H.eq(#DB.slow, 0, "a quick frame isn't recorded")
ms = 12.5
T.onFrame(nil, 0.04)
local slow = DB.slow[1] or ""
H.check(slow:find("12.5 ms frame 40 ms | out n 2", 1, true), "a slow frame: " .. slow)
H.check(slow:find("now UNIT_AURAx2", 1, true), "with the events of the frame before")
T.onFrame(nil, 0.016)
H.check((DB.slow[2] or ""):find("recent UNIT_AURA-0.", 1, true), "then as recent: " .. tostring(DB.slow[2]))
ms = 6
T.sample("test")
T.onFrame(nil, 0.016)
H.eq(#DB.slow, 2, "5 to 10 ms is only counted")
H.eq(DB.slowBy["out 5-10 PROBE"], 1, "and the recorder's own sample is named")
H.check(not table.concat(DB.slow):find("P1", 1, true), "no GUID in it")
ms = 0
local drivers, handler = {}, nil
WoW.allowGlobal("RegisterStateDriver")
RegisterStateDriver = function(frame, state, values) handler = frame; drivers[state] = values end
WoW.inCombat = true
WoW.fire("PLAYER_LOGIN")
H.check(handler == nil, "no driver is registered in combat")
WoW.inCombat = false
WoW.fire("PLAYER_LOGIN")
H.eq(drivers.raid40, "[@raid40,noexists] none; [@raid40,dead] dead; alive", "a driver for each raid member")
H.check(drivers.party4 ~= nil and handler:GetAttribute("_onstate-party4") ~= nil, "and each party member")
H.check(loadstring("local self, stateid, newstate = ... " .. handler:GetAttribute("_onstate-raid1")), "the snippet compiles")
handler:OnLife("party1", "alive", false, false)
H.eq(#DB.life, 0, "a first answer isn't a revival")
handler:OnLife("party1", "dead", true, false)
handler:SetAttribute("revived", "party1")
handler:OnLife("party1", "alive", false, false)
H.eq(#DB.life, 2, "a death and a revival")
H.check(DB.life[1]:find("alive -> dead | script dead true ghost false | plain alive", 1, true), "with both answers: " .. DB.life[1])
H.check(DB.life[2]:find("revived attribute this one", 1, true), "and the attribute the script set")
H.check(not table.concat(DB.life):find("party1", 1, true), "no unit is saved")
handler:SetAttribute("state-party1", "alive")
T.compareLife()
H.eq(DB.lifeAgree["out driver alive plain alive"], 1, "the driver and the plain API agree")
H.check(table.concat(DB.log, "\n"):find("LibGroupBuffs r%d+"), "the library's revision is logged")

-- The events, a fight from start to end.
local n = #DB.samples
WoW.inCombat = true
WoW.fire("PLAYER_REGEN_DISABLED")
WoW.inCombat = false
WoW.fire("ENCOUNTER_START", 663, "Lucifron", 9, 40)
WoW.fire("PLAYER_REGEN_ENABLED")
WoW.flushTimers(11)
WoW.fire("ENCOUNTER_END", 663, "Lucifron", 9, 40, 1)
H.check(#DB.samples >= n + 4, "start, two after the fight and the boss's end: " .. (#DB.samples - n))
H.check(DB.samples[#DB.samples]:find("/boss663", 1, true), "the boss by its id")
H.check(next(DB.reopen) ~= nil, "how soon the auras opened")
H.eq(#WoW.errors, 0, "no error handled")
H.done("raid_probe")

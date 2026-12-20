-- BuffyProbe, the ForeverProbe module behind the in-game pin check (#35).
-- ForeverProbe is private and local only: CI sets FOREVERPROBE_OPTIONAL=1 and
-- this file skips there (ForeverProbe docs/GUIDE.md, section 8).
local H = dofile("tests/harness.lua")

local root = (os.getenv("FOREVERPROBE") or "../ForeverProbe"):gsub("\\", "/"):gsub("/$", "")
local toc = io.open(root .. "/ForeverProbe.toc", "rb")
if not toc then
    if os.getenv("FOREVERPROBE_OPTIONAL") == "1" then
        io.write("SKIPPED: ForeverProbe isn't here (private, local only); the probe tests run locally\n")
        os.exit(0)
    end
    error("ForeverProbe checkout not found at " .. root .. ": clone it there or set FOREVERPROBE", 0)
end
local hostFiles = {}
for line in toc:read("*a"):gmatch("[^\r\n]+") do
    if line:match("%.lua$") and not line:match("^#") then hostFiles[#hostFiles + 1] = root .. "/" .. line end
end
toc:close()

-- Buffy logs in first; the host and the probe load after, as LibGroupBuffs'
-- probe test does, so the host's console (built at PLAYER_LOGIN) stays out of
-- the strict stub.
local ns = {}
H.load("PRIEST")
WoW.allowGlobal("ForeverProbe", "ForeverProbeDB", "BuffyProbeDB", "SLASH_FOREVERPROBE1", "SLASH_FOREVERPROBE2")
WoW.allowMethod("RegisterUnitEvent")   -- SimpleFrameAPI in forever-api-1.60.1.70959.md
for _, file in ipairs(hostFiles) do assert(loadfile(file))("ForeverProbe", {}) end
WoW.dispatch("ADDON_LOADED", "ForeverProbe")
assert(loadfile("Tools/BuffyProbe/BuffyProbe.lua"))("BuffyProbe", ns)
WoW.dispatch("ADDON_LOADED", "BuffyProbe")
local T = ns._test
H.check(T ~= nil, "the probe exposes its test seam")
H.check(type(BuffyProbeDB) == "table" and type(BuffyProbeDB.log) == "table", "saved table adopted at ADDON_LOADED")

-- The versions: the library copies the harness loaded. Every probe line goes
-- to the console and the saved log, none to chat. (/fp bf state would open the
-- console, whose widgets the shared stub doesn't model, so the functions behind
-- the commands are called directly.)
local before = #WoW.messages
local s = T.state()
local _, gbMinor = LibStub("LibGroupBuffs-1.0")
local _, glassMinor = LibStub("LibGlass-1.0")
H.eq(s.gb, gbMinor, "LibGroupBuffs minor read through LibStub")
H.eq(s.glass, glassMinor, "LibGlass minor read through LibStub")
H.eq(s.class, "PRIEST", "class token")
H.eq(T.stateOK(s), gbMinor >= 34 and glassMinor >= 13, "the pin check follows the loaded minors")

-- The spell report: every priest name resolved from the client in the harness.
local r = T.spells()
H.check(r ~= nil and r.buffs > 0 and r.forms >= r.buffs, "spell report counted")
H.eq(r and r.class, "PRIEST", "report class")
H.eq((T.spellsOK(r)), true, "no fallback or unknown names")
H.eq((T.spellsOK(nil)), false, "no report is a FAIL")
H.eq((T.spellsOK({ unresolved = 1, unknown = 0, class = "PRIEST" })), false, "a fallback name is a FAIL")
H.eq((T.spellsOK({ unresolved = 0, unknown = 2, class = "PRIEST" })), false, "an unknown name is a FAIL")

H.eq(#WoW.messages, before, "probe lines stay out of chat")
local logged = table.concat(BuffyProbeDB.log, "\n")
H.check(logged:find("LibGroupBuffs minor", 1, true) ~= nil, "state is in the saved log")
H.check(logged:find("spells PRIEST", 1, true) ~= nil, "the report is in the saved log")

-- /fp bf auras: one line of client state, then a line per member and buff, the engine's
-- answer beside the raw reads; nothing to chat, no error with the reads plain or blocked.
WoW.SetUnit("party1", { name = "Party Tank", class = "WARRIOR", role = "TANK" })
WoW.groupMembers = 2
-- Read-only (Codex P3 on #118): a remembered "missing" stays as it was even though party1
-- now visibly has the buff, and no duration is learned from the read.
local shadowDef
for _, d in ipairs(Buffy.engine.defs) do if d.id == "shadow" then shadowDef = d end end
WoW.SetAura("party1", shadowDef.grp, 1200, 1100, shadowDef.grpID)
local key = Buffy.API.UnitKey("party1")
Buffy.engine.cache[key] = { shadow = { missing = true, stamp = GetTime() - 90 } }
local learned = 0
local realLearn = Buffy.engine.learnDuration
Buffy.engine.learnDuration = function() learned = learned + 1 end
local okA, errA = pcall(T.auras)
Buffy.engine.learnDuration = realLearn
H.eq(Buffy.engine.cache[key].shadow.missing, true, "the sample leaves the remembered record alone")
H.eq(learned, 0, "and learns no duration")
H.check(okA, "the aura sample runs: " .. tostring(errA))
local alog = table.concat(BuffyProbeDB.log, "\n")
H.check(alog:find("AURAS combat=", 1, true) ~= nil, "the state line is logged")
H.check(alog:find("party1 \"Party\" shadow: walk", 1, true) ~= nil, "a line per member and buff")
H.check(alog:find("cached ", 1, true) ~= nil and alog:find("lib.ReadBuff", 1, true) ~= nil
    and alog:find("range(grp)", 1, true) ~= nil, "the cached record beside the raw reads")
H.check(alog:find("party1 \"Party\" shadow: walk 1 auras, Prayer of Shadow Protection", 1, true) ~= nil,
    "the raw walk sees the buff")
H.check(alog:find("lib.ReadBuff \"HAS\"", 1, true) ~= nil and alog:find("cached missing (90s old)", 1, true) ~= nil,
    "beside the remembered missing, with its age")
H.eq(#WoW.messages, before, "the sample stays out of chat")
WoW.groupMembers = nil

-- The procedure is registered under the module.
H.check(ForeverProbe.procedures["BuffyProbe/pin"] ~= nil, "the pin procedure is defined")

-- The player's casts: counted, named through Buffy's adapter (the global
-- GetSpellInfo is gone on Forever), and another unit's cast ignored (Codex, #45).
-- The probe registers with RegisterUnitEvent("...", "player"), which the kit
-- models: WoW.fire delivers a unit event only to a frame registered for that
-- unit, as the client does. (The shared stub's WoW.dispatch reads plain
-- RegisterEvent registrations only.)
local spellID = Buffy.class.defs[1].snglID
local logBefore = #BuffyProbeDB.log
WoW.fire("UNIT_SPELLCAST_SUCCEEDED", "party1", "Cast-1", spellID)
H.eq((T.casts()), 0, "another unit's cast is not counted")
WoW.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-2", spellID)
local n, last = T.casts()
H.eq(n, 1, "the player's cast is counted")
H.eq(last and last.id, spellID, "cast spell id")
H.eq(last and last.name, Buffy.API.SpellName(spellID), "cast named through Buffy.API.SpellName")
H.check(last and last.name ~= nil, "the cast has a name")
local newLines = table.concat(BuffyProbeDB.log, "\n", logBefore + 1)
H.check(not newLines:find("MISSING", 1, true), "no MISSING diagnostic on a cast")

-- Through the procedure: a /buffy command that throws fails its step. The run
-- errors, the step stays for Retry, and it neither completes nor passes its
-- check (Codex, #45). The panel isn't built here: the shared stub doesn't model
-- its widgets, so Show and Refresh are no-ops for this test.
local FP = ForeverProbe
FP.Steps.Show, FP.Steps.Refresh = function() end, function() end
local handled = {}
WoW.allowGlobal("geterrorhandler")         -- a client global the shared stub leaves out
local realHandler = rawget(_G, "geterrorhandler")
geterrorhandler = function() return function(e) handled[#handled + 1] = e end end
H.check(T.Probe:StartSteps("pin"), "the procedure starts")
local rec = ForeverProbeDB.steps.records["BuffyProbe/pin"]
FP.Steps.Next()                                  -- 1: the setup step; 2 runs on arrival
H.eq(rec.results[2] and rec.results[2].check, gbMinor >= 34 and glassMinor >= 13 and "PASS" or "FAIL",
    "step 2's check follows the loaded minors")
H.eq(rec.at, 3, "on /buffy help (no Lua-error question: Bugsy is read instead)")
local realSlash = SlashCmdList.BUFFY
SlashCmdList.BUFFY = function() error("boom from /buffy", 0) end
FP.Steps.Run()
local r3 = rec.results[3] or {}
H.eq(rec.at, 3, "a throwing command keeps the step")
H.eq(r3.errors, 1, "the error is counted on the step")
H.check(r3.status == nil and r3.check == nil, "the step neither completed nor ran its check")
H.check(tostring(r3.lastError):find("boom from /buffy", 1, true) ~= nil, "the command's error is recorded")
H.eq(#handled, 1, "the error reached the error handler")
H.check(table.concat(BuffyProbeDB.log, "\n"):find("/buffy help: ERROR", 1, true) ~= nil, "the failure is logged")
SlashCmdList.BUFFY = nil                         -- a missing handler fails the same way
FP.Steps.Run()
H.eq(rec.at, 3, "a missing command keeps the step")
H.eq((rec.results[3] or {}).errors, 2, "and counts as an error")
SlashCmdList.BUFFY = realSlash
FP.Steps.Stop("test over")
rawset(_G, "geterrorhandler", realHandler)

-- #52, the cooldown pane's measurements.
H.check(ForeverProbe.procedures["BuffyProbe/cd"] ~= nil, "the cd procedure is defined")

-- The traits walk, over a fake tree: Power Infusion by Classic's id, a secret rank and a secret
-- spell (counted, never compared), and an untaken node.
local entries = { [21] = 210, [31] = 310, [51] = 510 }
local defs = { [210] = 10060, [310] = WoW.Secret("spell"), [510] = 1399999 }
local nodes = { [1] = 0, [2] = 1, [3] = 2, [4] = WoW.Secret("rank"), [5] = 1 }
local entryOf = { [2] = 21, [3] = 31, [5] = 51 }
rawset(_G, "C_Traits", {
    GetConfigInfo = function(id) return { name = "Priest", type = 4, treeIDs = { 7 } } end,
    GetTreeNodes = function(tree) return tree == 7 and { 1, 2, 3, 4 } or { 5 } end,
    GetNodeInfo = function(_, n) return { activeRank = nodes[n], activeEntry = { entryID = entryOf[n] } } end,
    GetEntryInfo = function(_, e) return { definitionID = entries[e] } end,
    GetDefinitionInfo = function(d) return { spellID = defs[d] } end,
})
local tr = T.walkTraits(5, "test")
H.eq(tr.nodes, 4, "every node of the tree walked")
H.eq(tr.ranked, 2, "two nodes with a plain rank")
H.eq(tr.secrets, 2, "a secret rank and a secret spell counted")
H.eq(#tr.spells, 1, "one plain spell read")
H.eq(tr.pi, 1, "Power Infusion found by Classic's id")
-- Forever re-ids spells: a taken spell named Power Infusion counts whatever its id.
WoW.DefineSpell(1399999, "Power Infusion")
tr = T.walkTraits(5, "test", { 8 })
H.eq(tr.pi, 1, "Power Infusion found by its name")
H.eq(tr.piID, 1399999, "and its client id kept")

-- The inspect reply must be the requested player's (Codex, #53): no target fails the step's
-- run, another player's INSPECT_READY is ignored, and the matching one is read on arrival.
WoW.units.target = nil
H.check(not pcall(T.requestInspect), "no target: the Inspect run fails, so the step stays")
WoW.SetUnit("target", { name = "Inspected Priest", guid = "Player-1-0000AAAA", class = "PRIEST" })
H.check(pcall(T.requestInspect), "a target: the request is made")
local want, got = T.inspectState()
H.eq(want, "Player-1-0000AAAA", "the request keeps the target's GUID")
WoW.fire("INSPECT_READY", "Player-1-0000BBBB")
want, got = T.inspectState()
H.eq(got, nil, "another player's reply is ignored")
WoW.fire("INSPECT_READY", "Player-1-0000AAAA")
want, got = T.inspectState()
H.check(got ~= nil and got.label == "inspect" and got.nodes == 4, "the requested player's tree is read on its reply")
WoW.fire("INSPECT_READY", "Player-1-0000AAAA")
H.eq((select(2, T.inspectState())), got, "a later reply doesn't replace the first read")
rawset(_G, "C_Traits", nil)

-- Our own cast with a secret spell id: recorded as secret, never named or compared.
local before2 = select(1, T.casts())
WoW.fire("UNIT_SPELLCAST_SUCCEEDED", "player", WoW.Secret("guid"), WoW.Secret("id"))
local n2, sc = T.casts()
H.eq(n2, before2 + 1, "the secret cast is counted")
H.check(sc.secretID == true and sc.secretGUID == true, "its spell id and cast guid read as secret")
H.check(sc.id == nil and sc.name == nil, "a secret id is neither kept nor named")
-- A plain cast in combat completes the in-combat wait.
WoW.inCombat = true
H.check(not T.castSince(true), "the first poll arms the wait")   -- as the step's first poll does
WoW.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-3", spellID)
local okWait, waitID = T.castSince(true)
H.check(okWait and waitID == spellID, "a plain in-combat cast completes the combat wait")

-- LibGroupBuffs #130: each SENT waits by its plain castGUID until its SUCCEEDED takes it, and names
-- its target. Only the player's SENT counts; a secret is kept as secret and never compared.
H.check(ForeverProbe.procedures["BuffyProbe/landed"] ~= nil, "the landed procedure is defined")
WoW.fire("UNIT_SPELLCAST_SENT", "party1", "Party Priest", "Cast-X", spellID)
H.eq(T.sent(), nil, "another unit's SENT is ignored")
local logAt = #BuffyProbeDB.log
WoW.fire("UNIT_SPELLCAST_SENT", "player", "Party Tank", "Cast-4", spellID)
WoW.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-4", spellID)
local _, pc = T.casts()
H.check(pc.paired == true and pc.target == "Party Tank" and pc.secretTarget == false,
    "a SENT with the same castGUID pairs with the cast and names its target")
H.check((T.evidenceOK(pc, true)), "plain id, castGUID and target in combat: the evidence check passes")
H.check(not T.evidenceOK(pc, false), "the same cast doesn't pass an out-of-combat check")
H.check(not T.evidenceOK(nil, true), "no cast fails the evidence check")
local castLog = table.concat(BuffyProbeDB.log, "\n", logAt + 1)
H.check(castLog:find("sent: target \"Party Tank\", castGUID plain", 1, true) ~= nil, "the SENT is logged")
H.check(castLog:find("SENT paired, target \"Party Tank\"", 1, true) ~= nil, "the pairing is logged with the cast")
-- Two SENTs before their SUCCEEDEDs (Codex P3 on #119): each cast takes its own.
WoW.fire("UNIT_SPELLCAST_SENT", "player", "Party Tank", "Cast-A", spellID)
WoW.fire("UNIT_SPELLCAST_SENT", "player", "Party Healer", "Cast-B", spellID)
WoW.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-A", spellID)
_, pc = T.casts()
H.check(pc.paired == true and pc.target == "Party Tank", "a second SENT doesn't hide the first")
WoW.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-B", spellID)
_, pc = T.casts()
H.check(pc.paired == true and pc.target == "Party Healer", "and the second pairs with its own cast")
WoW.fire("UNIT_SPELLCAST_SENT", "player", WoW.Secret("name"), "Cast-5", spellID)
WoW.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-5", spellID)
_, pc = T.casts()
H.check(pc.paired == true and pc.secretTarget == true and pc.target == nil, "a secret target is kept as secret")
H.check(not T.evidenceOK(pc, true), "a secret target fails the evidence check")
WoW.fire("UNIT_SPELLCAST_SENT", "player", "Party Tank", WoW.Secret("guid"), spellID)
WoW.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-6", spellID)
_, pc = T.casts()
H.eq(pc.paired, nil, "a secret SENT castGUID leaves the cast unpaired")
H.check(not T.evidenceOK(pc, true), "an unpaired cast fails the evidence check")
WoW.fire("UNIT_SPELLCAST_SENT", "player", "Party Tank", "Cast-7", spellID)
WoW.fire("UNIT_SPELLCAST_SUCCEEDED", "player", WoW.Secret("guid"), spellID)
_, pc = T.casts()
H.eq(pc.paired, nil, "a secret SUCCEEDED castGUID is never compared")
WoW.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-8", spellID)
_, pc = T.casts()
H.eq(pc.paired, false, "only other casts' SENTs wait: not paired")
H.check(not T.evidenceOK(pc, true), "another cast's SENT fails the evidence check")
-- SENTs whose cast never succeeds are bounded: with Cast-7 and nine more waiting, the two
-- oldest are dropped.
for i = 1, 9 do WoW.fire("UNIT_SPELLCAST_SENT", "player", "Target " .. i, "Stale-" .. i, spellID) end
WoW.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Stale-1", spellID)
_, pc = T.casts()
H.eq(pc.paired, false, "the oldest waiting SENT is dropped")
WoW.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Stale-9", spellID)
_, pc = T.casts()
H.check(pc.paired == true and pc.target == "Target 9", "the newest still pairs")

-- The trial (Codex P2 on #119, twice): a group buff the player can cast from Buffy now, its group
-- form learned and its row shown in the live window. Prayer of Shadow Protection when it is.
local landedSteps = ForeverProbe.procedures["BuffyProbe/landed"].steps
local ui = Buffy.ui
local ownVisible, ownPreview = rawget(ui, "IsVisible"), rawget(ui, "IsPreview")
local savedRows = {}
for i, row in ipairs(ui.rows) do savedRows[i] = { row._active, row._def }; row._active = false end
local fortDef = Buffy.class.defs[1]
local hadFort, hadShadow = fortDef.hasGroup, shadowDef.hasGroup
fortDef.hasGroup, shadowDef.hasGroup = true, false
rawset(ui, "IsVisible", function() return true end)
H.check(not T.chooseTrial(), "no row shown: no trial yet")
ui.rows[1]._active, ui.rows[1]._def = true, fortDef
ui.rows[2]._active, ui.rows[2]._def = true, shadowDef
local okC, nameC = T.chooseTrial()
H.check(okC and nameC == fortDef.grp, "an unlearned Prayer of Shadow Protection isn't the trial: the first learned row is")
shadowDef.hasGroup = true
okC, nameC = T.chooseTrial()
H.check(okC and nameC == shadowDef.grp, "Prayer of Shadow Protection when it's learned and its row is shown")
ui.rows[2]._active = false
H.eq(select(2, T.chooseTrial()), fortDef.grp, "its row hidden by its mode: not the trial")
rawset(ui, "IsPreview", function() return true end)
H.check(not T.chooseTrial(), "a preview's rows don't count")
rawset(ui, "IsPreview", ownPreview)
rawset(ui, "IsVisible", function() return false end)
H.check(not T.chooseTrial(), "a hidden window gives no trial")
rawset(ui, "IsVisible", function() return true end)
ui.rows[2]._active = true
H.eq(select(2, T.chooseTrial()), shadowDef.grp, "the trial for the rest: Prayer of Shadow Protection")
rawset(ui, "IsVisible", ownVisible)
for i, s in ipairs(savedRows) do ui.rows[i]._active, ui.rows[i]._def = s[1], s[2] end
fortDef.hasGroup, shadowDef.hasGroup = hadFort, hadShadow

-- Each watch keeps the first cast that fits it, so another spell can't complete the step or
-- replace its result.
local function castAs(id, guid, target)
    WoW.fire("UNIT_SPELLCAST_SENT", "player", target or "Party Tank", guid, id)
    WoW.fire("UNIT_SPELLCAST_SUCCEEDED", "player", guid, id)
end
WoW.inCombat = false
T.armWatch("control", false, false)
H.check(not T.watchWait("control"), "no cast yet: the control waits")
castAs(shadowDef.grpID, "Ctl-1")
H.check(not T.watchWait("control"), "the trial buff doesn't count as the control")
castAs(spellID, "Ctl-2")
H.check((T.watchWait("control")), "another spell out of combat fills the control")
H.check((T.watchOK("control")), "its plain readings pass out of combat")
WoW.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Ctl-3", spellID)        -- unpaired: would fail
H.check((T.watchOK("control")), "a later cast doesn't replace the kept one")
WoW.inCombat = true
T.armWatch("trial", true, true)
castAs(spellID, "Tr-1")
H.check(not T.watchWait("trial"), "another spell in combat doesn't fill the trial")
castAs(shadowDef.grpID, "Tr-2")
local okT, nameT, howT = T.watchWait("trial")
H.check(okT and nameT == "\"" .. shadowDef.grp .. "\"" and howT == "identified by name",
    "the trial buff in combat fills the trial, identified by name")
H.check((T.watchOK("trial")), "its plain readings pass in combat")
castAs(spellID, "Tr-3")
H.check((T.watchOK("trial")), "a later spell doesn't replace the trial cast")
T.armWatch("trial", true, true)
WoW.fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Tr-4", WoW.Secret("id"))
local okU, _, howU = T.watchWait("trial")
H.check(okU and howU == "unidentified: spell id secret", "a secret spell id fills the trial as unidentified")
H.check(not T.watchOK("trial"), "and fails the evidence check")
-- The confirmation (Codex P3 on #119) is asked only about an unidentified cast.
local confirm = landedSteps[11]
H.check(confirm.ask and (confirm.when()), "an unidentified trial cast asks for confirmation")
T.armWatch("trial", true, true)
castAs(shadowDef.grpID, "Tr-5")
H.check(not confirm.when(), "a cast identified by name isn't asked about")

-- The baseline before the pull: a party member reads without the trial buff, and the engine
-- remembers them missing it. party1 still has the aura from the sample test above.
WoW.groupMembers = 2
WoW.inCombat = false
H.check(not T.trialMissing(), "party1 has the buff: no baseline")
WoW.ClearAuras("party1")
Buffy.engine.cache[key] = { shadow = { exp = GetTime() + 600, dur = 1200, spell = shadowDef.grp, stamp = GetTime() } }
H.check(not T.trialMissing(), "the engine remembers a HAS: no baseline")
Buffy.engine.cache[key] = { shadow = { missing = true, stamp = GetTime() } }
WoW.inCombat = true
H.check(not T.trialMissing(), "in combat: no baseline, even when one would hold")
WoW.inCombat = false
local okB, nB, unitsB = T.trialMissing()
H.check(okB and nB == 1 and unitsB == "party1", "a live NONE remembered as missing is the baseline")

-- The procedure's in-combat sample is the read-only aura sample, taken in combat.
local landed = ForeverProbe.procedures["BuffyProbe/landed"].steps
WoW.inCombat = true
logAt = #BuffyProbeDB.log
H.eq(landed[10].run(), true, "the in-combat sample step runs in combat")
WoW.groupMembers = nil
H.check(table.concat(BuffyProbeDB.log, "\n", logAt + 1):find("AURAS combat=true", 1, true) ~= nil,
    "the sample is logged in combat")
WoW.inCombat = false

-- #116's procedure, and its check of which page /buffy config lands on. The harness's panel has
-- no GetCurrentCategory (SettingsPanelMixin, Blizzard_SettingsPanel.lua:971): given one here.
H.check(ForeverProbe.procedures["BuffyProbe/settings"] ~= nil, "the settings procedure is defined")
H.check(ForeverProbe.procedures["BuffyProbe/look"] ~= nil, "the look procedure is defined")
H.check(ForeverProbe.procedures["BuffyProbe/buffs"] ~= nil, "the step 2 procedure is defined")
-- #121: the game's Escape after Buffy's settings. No step of either procedure asks for a bare
-- Escape to close the picker alone: that was the registration that tainted the game's Escape.
local escapeSteps = ForeverProbe.procedures["BuffyProbe/escape"]
H.check(escapeSteps ~= nil, "the Escape procedure is defined")
for _, name in ipairs({ "buffs", "escape" }) do
    local proc = ForeverProbe.procedures["BuffyProbe/" .. name] or {}
    for i, st in ipairs(proc.steps or proc) do
        local t = type(st) == "table" and type(st.text) == "string" and st.text or ""
        H.check(not t:find("then press Escape. Does only the list close", 1, true),
            name .. " step " .. i .. ": no bare Escape closing the picker alone")
    end
end
H.eq((T.settingsPage()), nil, "Options closed: no page")
rawset(SettingsPanel, "GetCurrentCategory", function() return WoW.settings.current end)
SlashCmdList.BUFFY("config")
H.eq((T.settingsPage()), "Buffs", "/buffy config lands on Buffs")
H.openSettings("Window")
H.eq((T.settingsPage()), "Window", "the Window page is read as Window")
H.closeSettings()

-- #121, rev 2 (Codex on #122): the combat steps complete only once the probe has seen the list
-- open and close in combat, the search box's step with Options still open; the cleanup undoes
-- the one tick and never stages the recommendation over the tester's choices.
do
    local watch = T.watchPickerInCombat
    H.eq((watch("t1")), false, "before the page is built: not yet")
    H.openSettings("Buffs")
    local picker = T.buffsPicker()
    H.check(picker ~= nil, "the probe finds the class page's picker")
    local shadow
    for _, d in ipairs(Buffy.class.defs) do if d.id == "shadow" then shadow = d end end
    local ok, why = watch("t1")
    H.eq(ok, false, "out of combat: not yet"); H.eq(why, "not in combat", "says why")
    WoW.combat = true
    ok, why = watch("t1")
    H.eq(ok, false, "in combat, the list never opened"); H.eq(why, "open Edit instances", "asks for it")
    picker.Open(shadow)
    ok, why = watch("t1")
    H.eq(ok, false, "the list open: not yet"); H.eq(why, "list open", "says so")
    picker.Close()
    H.eq((watch("t1")), true, "opened and closed in combat: done")
    -- The search step: closing Options with the list doesn't count.
    picker.Open(shadow)
    H.eq((watch("t2", true)), false, "search step, list open")
    H.closeSettings()
    ok, why = watch("t2", true)
    H.eq(ok, false, "Options closed with the list: not the search box's Escape")
    H.check(why:find("Options closed", 1, true) ~= nil, "says so")
    H.openSettings("Buffs")
    H.eq((watch("t2", true)), false, "reopened: it starts over")
    picker.Open(shadow)
    watch("t2", true)
    picker.search:GetScript("OnEscapePressed")(picker.search)
    H.eq((watch("t2", true)), true, "the search box's Escape with Options open: done")
    -- Combat ending in between starts over.
    picker.Open(shadow)
    watch("t3")
    WoW.combat = false
    watch("t3")
    WoW.combat = true
    picker.Close()
    H.eq((watch("t3")), false, "opened before combat ended: not counted")
    WoW.combat = false
    H.closeSettings()
    local proc = ForeverProbe.procedures["BuffyProbe/escape"] or {}
    local waits = 0
    for _, st in ipairs(proc.steps or proc) do
        local t = type(st) == "table" and type(st.text) == "string" and st.text or ""
        H.check(not t:find("Use recommended", 1, true), "no escape step stages the recommendation")
        if t:find("Edit instances", 1, true) and type(st.wait) == "function" then waits = waits + 1 end
    end
    H.eq(waits, 2, "two picker steps the probe watches in combat")
    -- A yes/no step ends on its question: an instruction after it left the owner nothing to
    -- answer (escape rev 2, step 9, run #850).
    for _, name in ipairs({ "escape", "casting" }) do
        local p = ForeverProbe.procedures["BuffyProbe/" .. name] or {}
        for i, st in ipairs(p.steps or p) do
            if type(st) == "table" and st.ask and type(st.text) == "string" then
                H.check(st.text:match("%?%s*$") ~= nil, name .. " step " .. i .. " ends on its question")
            end
        end
    end
end

-- #116 step 3: the casting procedure, the other procedures without "More settings", and the
-- restore watcher (Codex F5 on step 3: the tester's settings, auto-buy above all, put back).
do
    H.check(ForeverProbe.procedures["BuffyProbe/casting"] ~= nil, "the casting procedure is defined")
    for _, name in ipairs({ "settings", "look", "buffs", "casting" }) do
        local proc = ForeverProbe.procedures["BuffyProbe/" .. name] or {}
        for i, st in ipairs(proc.steps or proc) do
            local t = type(st) == "table" and type(st.text) == "string" and st.text or ""
            H.check(not t:find("More settings", 1, true), name .. " step " .. i .. ": no More settings")
            H.check(not t:find("Buffy > Buffs", 1, true), name .. " step " .. i .. ": no Buffy > Buffs")
        end
    end
    -- The watcher only reads B.Get: a stand-in, so no write reaches the window here.
    local B = Buffy
    local get, set, values = B.Get, B.SetConfig, {}
    local enabledKey = B.class.restock.enabledKey
    for _, key in ipairs({ "groupMode", "groupMinCount", "buffDuration", enabledKey, B.class.restock.targetKey }) do
        values[key] = get(key)
    end
    B.Get = function(key) return values[key] end
    B.SetConfig = function(key, value) values[key] = value end
    BuffyProbeDB = BuffyProbeDB or {}
    BuffyProbeDB.castingStart = nil
    local ok, detail = T.castingRestored()
    H.eq(ok, false, "nothing noted: the restore step never passes (Codex on #125)")
    H.check(detail:find("FAIL", 1, true) ~= nil, "and says it records a FAIL")
    H.eq((T.noteCastingStart()), true, "the start is noted")
    H.eq(type(BuffyProbeDB.castingStart), "table", "in the saved variables, so a /reload keeps it")
    H.eq((T.castingRestored()), true, "unchanged: restored")
    B.SetConfig("groupMode", "never")
    B.SetConfig(enabledKey, true)
    ok, detail = T.castingRestored()
    H.eq(ok, false, "changed: not yet")
    H.check(detail:find("groupMode is never, was always", 1, true) ~= nil, "names the mode: " .. detail)
    H.check(detail:find(B.class.restock.enabledKey .. " is true, was false", 1, true) ~= nil, "and the buy box")
    B.SetConfig("groupMode", "always")
    H.eq((T.castingRestored()), false, "the buy box still on: not yet")
    -- A /reload mid-procedure: the module's locals are new, the saved start isn't.
    local saved = BuffyProbeDB.castingStart
    H.eq((T.castingRestored()), false, "after a reload, still not back")
    B.SetConfig(enabledKey, false)
    H.eq((T.castingRestored()), true, "all back")
    H.eq(BuffyProbeDB.castingStart, saved, "the start is the one noted")
    local proc = ForeverProbe.procedures["BuffyProbe/casting"]
    local last
    for _, st in ipairs(proc.steps or proc) do
        if type(st) == "table" and st.wait == T.castingRestored then last = st end
    end
    H.check(last ~= nil and last.check == T.castingRestored, "the restore step's Done is checked too")
    B.Get, B.SetConfig = get, set
end

-- #130 step 2: the restock procedure, walked through ForeverProbe's steps driver as the owner
-- would (Codex P2 on #136: the last step's saved result must be PASS). Buffy's restock
-- settings are stand-ins, so no write reaches the window.
do
    local B = Buffy
    local r = B.class.restock
    local get, set, values = B.Get, B.SetConfig, {}
    values[r.enabledKey], values[r.targetKey] = true, 80
    B.Get = function(key) if values[key] ~= nil then return values[key] end return get(key) end
    B.SetConfig = function(key, value) values[key] = value end
    WoW.allowGlobal("GetMerchantItemMaxStack")
    GetMerchantItemMaxStack = function() return 20 end
    WoW.groupMembers = 0                   -- solo (an earlier block leaves it nil)
    WoW.Know(21562, "Prayer of Fortitude", "Rank 1")
    WoW.Know(21564, "Prayer of Fortitude", "Rank 2")
    WoW.dispatch("SPELLS_CHANGED")
    H.eq(r.items()[1], 17029, "restock: rank 2 wants Sacred Candles")
    BuffyProbeDB.restockStart, BuffyProbeDB.restockTrials, BuffyProbeDB.restockFacts = nil, nil, nil
    local candles = { itemID = 17029, price = 100, numAvailable = -1, stackCount = 1, isPurchasable = true }
    WoW.merchantItems = { { itemID = 17056, price = 10, numAvailable = -1, stackCount = 1, isPurchasable = true }, candles }
    WoW.money, WoW.purchases, WoW.itemCounts[17029], WoW.bagFree[0] = 100000, {}, 10, 16

    -- A failed read leaves no facts from an earlier run (Codex P2 on #136).
    BuffyProbeDB.restockFacts = { index = 2, itemID = 17029, name = "Sacred Candles", maxStack = 20, pack = 1 }
    local ok, detail = T.readVendor()
    H.eq(ok, false, "restock: no reading before the vendor opens")
    H.check(tostring(detail):find("isn't open", 1, true) ~= nil, "restock: and says so")
    H.eq(BuffyProbeDB.restockFacts, nil, "restock: the earlier run's facts are cleared")

    local Driver = dofile(root .. "/testing/StepsDriver.lua")
    -- ForeverProbe's steps driver needs the console's widgets, which this file's stub (the
    -- library's) doesn't model. So each step is run as the host runs it: `when` as it's
    -- reached, `run`, then `check` as it completes (ForeverProbe docs/GUIDE.md, the step table).
    local proc = ForeverProbe.procedures["BuffyProbe/restock"]
    local steps = proc.steps or proc
    local results = {}
    local function byButton(label)
        for i, st in ipairs(steps) do if st.button == label then return i, st end end
        error("no step with the button " .. label)
    end
    local function complete(i, st, ...)
        local res = { result = { ... } }
        if st.check then
            local okC, detailC = st.check()
            res.check, res.checkDetail = okC and "PASS" or "FAIL", detailC
        end
        results[i] = res
        return res
    end
    local function press(label)
        local i, st = byButton(label)
        return complete(i, st, st.run())
    end
    local function waitStep(after)              -- the wait right after step `after`
        local i, st = after + 1, steps[after + 1]
        if st.when then
            local go, why = st.when()
            if not go then results[i] = { status = "skipped", detail = why }; return results[i] end
        end
        for _ = 1, st.timeout or 30 do
            local okW, detailW = st.wait()
            if okW then local r0 = complete(i, st, okW, detailW); r0.status = "done"; return r0 end
            WoW.advance(1)
        end
        results[i] = { status = "timeout" }
        return results[i]
    end
    local i1, r1 = byButton("Turn restocking off")
    press("Turn restocking off")
    H.eq(results[i1].check, "PASS", "restock: off, checked")
    H.eq(values[r.enabledKey], false, "restock: off for the probe's purchases")
    H.eq(BuffyProbeDB.restockStart.enabled, true, "restock: the start noted")
    WoW.dispatch("MERCHANT_SHOW")
    H.eq(#WoW.purchases, 0, "restock: Buffy buys nothing with restocking off")
    local readStep = steps[i1 + 2]
    -- rev 5 counts the bags itself (Codex P2 on #141). The stub reports bagFree[0] free slots
    -- whatever bag 0 holds, so a stale bagFree disagrees with the probe's scan, and that fails
    -- the reading: r49's empty slots aren't what the bags show.
    local held = 0
    for _ in pairs(WoW.itemCounts) do held = held + 1 end
    for _ in ipairs(WoW.bags[0] or {}) do held = held + 1 end
    WoW.bagFree[0] = 16 - held + 1
    local bad = { readStep.check() }
    H.eq(bad[1], false, "restock: r49's empty slots differ from the bags: the reading fails")
    local badText = {}
    for _, v in ipairs(bad) do badText[#badText + 1] = tostring(v) end
    H.check(table.concat(badText, " / "):find("DIFFERS from the client", 1, true) ~= nil,
        "restock: and says so: " .. table.concat(badText, " / "))
    WoW.bagFree[0] = 16 - held
    complete(i1 + 2, readStep, readStep.run())
    H.eq(results[i1 + 2].check, "PASS", "restock: the vendor read: " .. tostring(results[i1 + 2].checkDetail))
    local f = BuffyProbeDB.restockFacts
    H.check(type(f) == "table" and f.index == 2 and f.maxStack == 20 and f.count == 10,
        "restock: the vendor's reagent read at its index, the maximum and the count")
    -- r49's merchant facts beside the client's (LibGroupBuffs #144's first in-game check).
    H.eq(f.r49, true, "restock: r49's BagRoom, MerchantItemMaxStack and Money agree with the client")
    H.eq(f.handPartial .. "+" .. f.handEmpty, f.partial .. "+" .. f.empty, "restock: the probe's own count is r49's")
    local said = {}
    for _, v in ipairs({ readStep.check() }) do said[#said + 1] = tostring(v) end
    H.check(table.concat(said, " / "):find("agrees with the client", 1, true) ~= nil,
        "restock: and the reading says so: " .. table.concat(said, " / "))

    -- rev 2's direct purchase, out of the steps since run #895 measured it: several calls in one
    -- go, the room, money and stock checked on the total; a stale index buys nothing.
    WoW.merchantItems[2] = { itemID = 17056, price = 10, numAvailable = -1, stackCount = 1, isPurchasable = true }
    local okB, detailB = T.buyTrial("several", function(x) return { x.maxStack, x.maxStack, x.pack } end)()
    H.eq(okB, false, "restock: another item at the index, nothing bought")
    H.check(tostring(detailB):find("isn't Sacred Candles", 1, true) ~= nil, "restock: and says so: " .. tostring(detailB))
    WoW.merchantItems[2] = candles
    WoW.bagFree[0] = 1
    okB, detailB = T.buyTrial("several", function(x) return { x.maxStack, x.maxStack, x.pack } end)()
    H.check(not okB and tostring(detailB):find("bag room 30 for 41", 1, true) ~= nil, "restock: room checked on the total: " .. tostring(detailB))
    WoW.bagFree[0] = 16
    local _, _, sent = T.buyTrial("several", function(x) return { x.maxStack, x.maxStack, x.pack } end)()
    H.eq(sent, "20 + 20 + 1 = 41", "restock: three calls")
    WoW.itemCounts[17029] = 51
    H.eq((T.trialWait()), false, "restock: all in, settling a second for late events")
    WoW.advance(1.5)
    H.eq((T.trialWait()), true, "restock: settled")
    H.check(BuffyProbeDB.restockTrials[1]:find("asked 41, gained 41", 1, true) ~= nil, "restock: " .. BuffyProbeDB.restockTrials[1])
    WoW.purchases = {}

    -- rev 3: Buffy's own restock, armed with the vendor open (Codex P2 on #136), then closed and
    -- opened again: with #137 it buys in calls of at most the vendor's maximum.
    local iArm = byButton("Set the target")
    WoW.dispatch("MERCHANT_CLOSED")
    local res = press("Set the target")
    H.eq(res.check, "FAIL", "restock: not armed with the vendor closed")
    H.check(tostring(res.result[2]):find("open the vendor first", 1, true) ~= nil, "restock: and says so")
    H.eq(values[r.enabledKey], false, "restock: nothing changed")
    WoW.dispatch("MERCHANT_SHOW")
    res = press("Set the target")
    H.eq(res.check, "PASS", "restock: armed with the vendor open")
    H.eq(values[r.targetKey], 51 + 41, "restock: target = count + twice the maximum + a pack")
    H.eq(values[r.enabledKey], true, "restock: on")
    H.eq(#WoW.purchases, 0, "restock: arming buys nothing")
    WoW.dispatch("MERCHANT_CLOSED")
    WoW.dispatch("MERCHANT_SHOW")
    local q = {}
    for _, p in ipairs(WoW.purchases) do q[#q + 1] = p.quantity end
    H.eq(table.concat(q, ","), "20,20,1", "restock: Buffy buys 41 in calls of at most 20 (#137)")
    WoW.itemCounts[17029] = 92
    WoW.money = WoW.money - 41 * 100   -- the stub takes no gold: the vendor's 100 a candle
    WoW.dispatch("BAG_UPDATE_DELAYED")
    WoW.flushTimers()
    local resB = waitStep(iArm + 2)
    H.eq(resB.check, "PASS", "restock: the split checked: " .. tostring(resB.checkDetail))
    H.check(tostring(resB.checkDetail):find("Buffy asked 41 in 3 calls, the largest 20; 41 arrived", 1, true) ~= nil,
        "restock: the detail: " .. tostring(resB.checkDetail))
    H.check(tostring(resB.checkDetail):find("spent 4100 copper, listed 4100", 1, true) ~= nil,
        "restock: the gold in the detail: " .. tostring(resB.checkDetail))
    H.check(tostring(BuffyProbeDB.restockSaid):find("Restock: 41 more Sacred Candles in your bags.", 1, true) ~= nil,
        "restock: Buffy's message: " .. tostring(BuffyProbeDB.restockSaid))
    -- A second trial on the same vendor: arming clears the first's result, so Done on its
    -- unsettled wait fails, even though the first passed (Codex P2 on #138).
    WoW.dispatch("MERCHANT_SHOW")
    H.eq((T.armBuffyRestock()), true, "restock: a second trial armed")
    H.eq(BuffyProbeDB.restockBuffy, nil, "restock: the first trial's result is cleared")
    local okDone, detailDone = steps[iArm + 3].check()
    H.eq(okDone, false, "restock: Done before Buffy bought anything doesn't pass: " .. tostring(detailDone))
    WoW.dispatch("MERCHANT_CLOSED")
    -- A call over the maximum fails the check.
    BuffyProbeDB.restockBuffy = { asked = 41, largest = 41, calls = 1, gained = 0, spent = 0 }
    H.eq((T.buffySplitOK()), false, "restock: one call of 41 fails the check")
    BuffyProbeDB.restockBuffy = { asked = 41, largest = 20, calls = 3, gained = 41, spent = 4100 }
    H.eq((T.buffySplitOK()), true, "restock: the split, all arrived, the listed price spent")
    -- Items that arrived some other way (bought by hand at another price, a trade) don't pass:
    -- the gold must be the listed price of what Buffy asked (Codex on Magely #114).
    BuffyProbeDB.restockBuffy = { asked = 41, largest = 20, calls = 3, gained = 41, spent = 2000 }
    H.eq((T.buffySplitOK()), false, "restock: less gold than the listed price fails the check")
    BuffyProbeDB.restockBuffy = { asked = 41, largest = 20, calls = 3, gained = 41 }
    H.eq((T.buffySplitOK()), false, "restock: gold not read fails the check")
    BuffyProbeDB.restockBuffy = { asked = 41, largest = 20, calls = 3, gained = 41, spent = 4100 }

    -- The last step: run, then the host's check, which must PASS (Codex P2 on #136).
    local iBack = byButton("Put them back")
    H.eq(iBack, #steps, "restock: putting back is the last step")
    press("Put them back")
    H.eq(results[iBack].check, "PASS", "restock: the last step's check is PASS: " .. tostring(results[iBack].checkDetail))
    H.eq(values[r.enabledKey], true, "restock: the box as at the start")
    H.eq(values[r.targetKey], 80, "restock: the target as at the start")
    H.eq(BuffyProbeDB.restockStart, nil, "restock: the start cleared after the check")

    -- Every yes/no step ends on its question.
    for i, st in ipairs(steps) do
        if type(st) == "table" and st.ask then
            H.check(st.text:match("%?%s*$") ~= nil, "restock step " .. i .. " ends on its question")
        end
    end
    WoW.dispatch("MERCHANT_CLOSED")
    B.Get, B.SetConfig = get, set
end

H.done("probe")

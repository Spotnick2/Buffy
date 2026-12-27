-- Family/: the shared recipes (docs/FAMILY.md, #85/#86). Two hosts calling one
-- factory must share no recipe state: LibGroupBuffs' engine writes into the
-- definitions it is given, and a standalone loaded beside Buffy calls its own
-- copy. These checks call Buffy's own factory twice more, with hosts of their own.
local H = dofile("tests/harness.lua")
local B = H.load("DRUID")
local F = H.ns.family

H.eq(F and F.API, 1, "Family/ API 1 in Buffy's private table")
H.check(type(F.recipes.DRUID) == "function", "Druid recipe registered as a factory")
H.eq(rawget(_G, "family"), nil, "Family/ sets no global")
H.check(B.classes.DRUID == B.class, "Buffy's Druid class is built from the recipe")

local function Host(settings)
    return {
        Get = function(key) return settings[key] end,
        IsBuffEnabled = function(id) return id ~= "mark" or settings.trackMark ~= false end,
        API = B.API,
    }
end
local settingsA = { thornsMode = "everyone", trackPets = true }
local settingsB = { thornsMode = "self", trackPets = true }
local A = F.recipes.DRUID(Host(settingsA))
local Bx = F.recipes.DRUID(Host(settingsB))

-- Fresh tables on every call.
H.check(A ~= Bx and A.defs ~= Bx.defs and A.defaults ~= Bx.defaults, "each call builds its own class table")
for i = 1, #A.defs do
    H.check(A.defs[i] ~= Bx.defs[i], "def " .. i .. " is not shared")
    H.check(A.defs[i] ~= B.class.defs[i], "def " .. i .. " is not Buffy's")
end
H.check(A.restock ~= Bx.restock and A.thornsModes ~= Bx.thornsModes and A.normalize ~= nil,
    "nested tables are per call")

-- What the engine wrote into Buffy's definitions at login stays Buffy's.
H.check(B.class.defs[1].names ~= nil, "Buffy's engine refreshed its own definitions")
H.eq(A.defs[1].names, nil, "a fresh call sees none of that refresh")
A.defs[1].grp, A.defs[1].hasGroup = "Changed", true
H.eq(Bx.defs[1].grp, "Gift of the Wild", "writing into one call's definitions leaves another's")
H.eq(Bx.defs[1].hasGroup, nil, "nor its hasGroup")

-- Each call reads its own host.
local members = { { unit = "player", class = "DRUID" }, { unit = "party1", class = "WARRIOR" } }
WoW.SetUnit("party1", { class = "WARRIOR", role = "TANK" })
WoW.groupMembers = 2
H.eq(#A.membersFor(A.defs[2], members), 2, "host A: everyone")
H.eq(#Bx.membersFor(Bx.defs[2], members), 1, "host B: self")

-- The tank cache is per call: one forgetting it doesn't refresh the other.
settingsA.thornsMode, settingsB.thornsMode = "default", "default"
H.eq(A.effectiveMode(), "tanks", "A caches the tank")
H.eq(Bx.effectiveMode(), "tanks", "B caches the tank")
WoW.units.party1.role = "NONE"
A.forgetRoster()
H.eq(A.effectiveMode(), "self", "A relearns after forgetting")
H.eq(Bx.effectiveMode(), "tanks", "B keeps its own cache")

-- The Thorns rules that moved out of BuffyConfig.lua.
H.eq(A.normalize.thornsMode("bogus"), "default", "invalid Thorns mode normalizes to default")
H.eq(A.normalize.thornsMode(nil), "default", "missing Thorns mode normalizes to default")
for _, mode in ipairs(A.thornsModes) do
    H.eq(A.normalize.thornsMode(mode), mode, "valid Thorns mode kept: " .. mode)
end
settingsA.thornsMode = "disabled"
H.eq(A.buffEnabled("thorns"), false, "Thorns off when disabled")
settingsA.thornsMode = "bogus"
H.eq(A.buffEnabled("thorns"), true, "Thorns on for an invalid mode (read as default)")
H.eq(A.effectiveMode(), "self", "an invalid mode reads as default when targeting")
H.eq(A.buffEnabled("mark"), nil, "Mark is left to enabledKeys")

-- #101: a partial install whose Family/Family.lua didn't load. Each recipe file
-- runs alone from the TOC; it must register nothing and raise no error, so the
-- host's own check reports the missing recipe.
for _, file in ipairs({ "Family/Druid.lua", "Family/Mage.lua", "Family/Priest.lua" }) do
    local chunk = assert(loadfile(file))
    for _, case in ipairs({ { "no ns.family", {} }, { "no recipes table", { family = { API = 1 } } } }) do
        local alone = case[2]
        local ok, err = pcall(chunk, "Buffy", alone)
        H.check(ok, file .. " alone (" .. case[1] .. "): no error" .. (ok and "" or (": " .. tostring(err))))
        H.check(alone.family == nil or alone.family.recipes == nil,
            file .. " alone (" .. case[1] .. "): registers nothing")
    end
end

-- #87: the instance registry. Alone without Family.lua it registers nothing;
-- a class without it builds an empty list and raises nothing; and the host
-- names the missing file instead of leaving both lists silently empty.
do
    local alone = {}
    local ok, err = pcall(assert(loadfile("Family/Instances.lua")), "Buffy", alone)
    H.check(ok, "Family/Instances.lua alone: no error" .. (ok and "" or (": " .. tostring(err))))
    H.eq(alone.family, nil, "Family/Instances.lua alone: registers nothing")
    H.check(type(F.instances) == "table" and #F.instances == 31, "Buffy's registry holds 31 instances")
    for _, entry in ipairs(F.instances) do
        H.check(type(entry.key) == "string" and type(entry.mapID) == "number"
            and (entry.category == "Raids" or entry.category == "Dungeons"), "registry entry " .. tostring(entry.key))
    end
    for _, case in ipairs({ { "Family/Mage.lua", "MAGE" }, { "Family/Priest.lua", "PRIEST" } }) do
        local fixture = { family = { API = 1, recipes = {} } }
        local ok2, err2 = pcall(assert(loadfile(case[1])), "Buffy", fixture)
        H.check(ok2, case[1] .. " without the registry: no error" .. (ok2 and "" or (": " .. tostring(err2))))
        local made = fixture.family.recipes[case[2]]({ Get = function() end,
            IsBuffEnabled = function() return true end, API = B.API })
        H.eq(#made.instances, 0, case[1] .. " without the registry: no instances")
    end
    local host = assert(loadfile("BuffyFamily.lua"))
    local ok3, err3 = pcall(host, "Buffy", { family = { API = 1, recipes = {} } })
    H.check(not ok3 and tostring(err3):find("Family/Instances.lua", 1, true) ~= nil,
        "the host names a missing Family/Instances.lua: " .. tostring(err3))
    -- What Buffy's host needs from Family/, each named when it's missing (Codex on
    -- the Mage plan): an older Family.lua at API 1 lacks the rules, and a missing
    -- class file would otherwise read as "class not supported".
    local savedClasses = {}
    for k, v in pairs(B.classes) do savedClasses[k] = v end
    local function Full()
        local stub = function() return {} end
        return { API = 1, instances = {}, recipes = { DRUID = stub, MAGE = stub, PRIEST = stub },
            ShowRule = function() return function() return true end end, AuraMayReopen = function() return false end,
            AuraAction = function() return nil end, CastAction = function() return nil end, PlanRestock = function() return {} end,
            ReagentFree = function() return false end }
    end
    local ok4, err4 = pcall(host, "Buffy", { family = Full() })
    H.check(ok4, "the host accepts a complete Family/: " .. tostring(err4))
    for _, case in ipairs({
        { "Family/Druid.lua", function(f) f.recipes.DRUID = nil end },
        { "Family/Mage.lua", function(f) f.recipes.MAGE = nil end },
        { "Family/Priest.lua", function(f) f.recipes.PRIEST = nil end },
        { "visibility rule", function(f) f.ShowRule = nil end },
        { "reopen gate", function(f) f.AuraMayReopen = nil end },
        { "aura routing", function(f) f.AuraAction = nil end },
        { "cast routing", function(f) f.CastAction = nil end },
        { "restock planner", function(f) f.PlanRestock = nil end },
        { "reagent rule", function(f) f.ReagentFree = nil end },
    }) do
        local f = Full(); case[2](f)
        local ok5, err5 = pcall(host, "Buffy", { family = f })
        H.check(not ok5 and tostring(err5):find(case[1], 1, true) ~= nil,
            "the host names a missing " .. case[1] .. ": " .. tostring(err5))
    end
    for k in pairs(B.classes) do B.classes[k] = savedClasses[k] end
end

-- The Mage recipe (Magely #92, part 1): Buffy's class table is built from it,
-- and two hosts calling it share nothing.
do
    local M = H.load("MAGE")
    local MF = H.ns.family
    H.check(type(MF.recipes.MAGE) == "function", "Mage recipe registered as a factory")
    H.check(M.classes.MAGE == M.class, "Buffy's Mage class is built from the recipe")
    local function MageHost(settings, title)
        return { Get = function(key) return settings[key] end, title = title,
            IsBuffEnabled = function(id) return settings["track" .. id:sub(1, 1):upper() .. id:sub(2)] ~= false end,
            API = M.API }
    end
    local sA, sB = { trackIntellect = true }, { trackIntellect = false }
    local MA = MF.recipes.MAGE(MageHost(sA, "Magely"))
    local MB = MF.recipes.MAGE(MageHost(sB))
    H.check(MA ~= MB and MA.defs ~= MB.defs and MA.defaults ~= MB.defaults and MA.instances ~= MB.instances,
        "each Mage call builds its own class table")
    for i = 1, #MA.defs do
        H.check(MA.defs[i] ~= MB.defs[i] and MA.defs[i] ~= M.class.defs[i], "Mage def " .. i .. " is not shared")
    end
    H.check(MA.instances[1] ~= MB.instances[1] and MA.instances[1] ~= M.class.instances[1],
        "Mage instance rows are per call")
    H.eq(#MA.instances, 31, "every registry instance has a Mage row")
    H.check(M.class.defs[2].names ~= nil, "Buffy's engine refreshed its own Mage definitions")
    H.eq(MA.defs[2].names, nil, "a fresh Mage call sees none of that refresh")
    MA.defs[1].hasGroup = true
    H.eq(MB.defs[1].hasGroup, nil, "writing into one Mage call's definitions leaves another's")
    -- Each call reads its own host.
    MA.defs[1].grp, MB.defs[1].grp = "Arcane Brilliance", "Arcane Brilliance"
    H.eq(#MA.restock.items(), 1, "host A: Intellect tracked, Brilliance known: powder")
    H.eq(#MB.restock.items(), 0, "host B: Intellect untracked: no powder")
    -- The title's product name is the host's; the spec colours it.
    MA.refresh(); MB.refresh()
    H.check(tostring(MA.appearance().title):find("Magely|r", 1, true) ~= nil, "title from host.title")
    H.eq(MB.appearance().title, nil, "no host.title: no title in the look")
    H.check(tostring(M.class.appearance().title):find("Buffy|r", 1, true) ~= nil, "Buffy's title stays Buffy")
end

-- F.ShowRule and F.AuraMayReopen (Family/Family.lua) with a host of their own:
-- no Buffy settings, engine or chat behind them.
do
    local M = H.load("MAGE")
    local MF = H.ns.family
    local settings = { amplifyMode = "always", dampenMode = "detect", trackAmplify = true, trackDampen = true,
        amplifyInstances = { ["The Deadmines"] = true }, dampenInstances = {} }
    local auras, said, open = {}, {}, true
    local host = {
        Get = function(key) return settings[key] end,
        IsBuffEnabled = function(id) return settings["track" .. id:sub(1, 1):upper() .. id:sub(2)] ~= false end,
        API = M.API, ReadAura = function(unit) return auras[unit] or "MISSING" end,
        WantsOpen = function() return open end,
        UnknownInstance = function(name, mapID) said[#said + 1] = name .. "/" .. tostring(mapID) end,
    }
    local C = MF.recipes.MAGE(host)
    local amp, damp = C.defs[2], C.defs[3]
    amp.names, damp.names, amp.hasSingle, damp.hasSingle = { "Amplify Magic" }, { "Dampen Magic" }, true, true
    local rule = MF.ShowRule(host, C)
    local groups, ord = { [1] = { { unit = "player" }, { unit = "party1" } } }, { 1 }
    H.eq(rule(C.defs[1], groups, ord), true, "rule: a buff without a mode shows")
    H.eq(rule(amp, groups, ord), true, "rule: always")
    H.eq(rule(damp, groups, ord), false, "rule: detect, nobody has it")
    auras.party1 = "HAS"
    H.eq(rule(damp, groups, ord), true, "rule: detect, a member has it")
    -- A refused read says nothing new (#163): the last readable answer stands.
    auras.party1 = "BLOCKED"
    H.eq(rule(damp, groups, ord), true, "rule: detect, refused after it was seen: still shown")
    auras.party1 = nil
    H.eq(rule(damp, groups, ord), false, "rule: detect, readable again, nobody has it")
    auras.party1 = "BLOCKED"
    H.eq(rule(damp, groups, ord), false, "rule: detect, refused after nobody had it: still hidden")
    auras.player = "BLOCKED"
    H.eq(rule(damp, groups, ord), false, "rule: detect, everybody refused: still hidden")
    H.eq(MF.ShowRule(host, C)(damp, groups, ord), true, "rule: a second host's rule, never read: shown, and the first one's answer isn't its own")
    H.eq(MF.AuraMayReopen(host, C, "player"), false, "gate: a refused read reopens nothing")
    auras.player = "HAS"
    H.eq(rule(damp, groups, ord), true, "rule: detect, somebody readable has it, another refused")
    auras.player = nil
    H.eq(rule(damp, groups, ord), true, "rule: detect, that answer stands while one is refused")
    auras.player = "BLOCKED"
    H.eq(rule(damp, groups, ord), true, "rule: detect, everybody refused after it was seen: still shown")
    -- The answer is each buff's own.
    settings.amplifyMode = "detect"
    H.eq(rule(amp, groups, ord), true, "rule: another buff never read: shown")
    settings.amplifyMode = "always"
    -- Another mode in between drops it.
    auras.player, auras.party1 = nil, nil
    H.eq(rule(damp, groups, ord), false, "rule: nobody has it")
    settings.dampenMode = "always"
    H.eq(rule(damp, groups, ord), true, "rule: switched to always")
    settings.dampenMode = "detect"
    auras.player, auras.party1 = "BLOCKED", "BLOCKED"
    H.eq(rule(damp, groups, ord), true, "rule: back in detect mode, refused: no answer kept")
    -- A different group: the old answer was about other people.
    do
        local realGUID, guids = UnitGUID, { player = "me", party1 = "ann", party2 = "bob" }
        UnitGUID = function(unit) return guids[unit] end
        auras.player, auras.party1 = nil, nil
        H.eq(rule(damp, groups, ord), false, "group: nobody has it")
        auras.player, auras.party1, auras.party2 = "BLOCKED", "BLOCKED", "BLOCKED"
        local three = { [1] = { { unit = "player" }, { unit = "party1" }, { unit = "party2" } } }
        H.eq(rule(damp, three, ord), false, "group: somebody joined, refused: still hidden")
        H.eq(rule(damp, { [1] = { { unit = "player" } } }, ord), false, "group: alone, refused: still hidden")
        guids.party1 = nil
        H.eq(rule(damp, groups, ord), false, "group: no readable GUID says nothing: still hidden")
        guids.party1 = "cat"
        H.eq(rule(damp, groups, ord), true, "group: nobody left of the old one, refused: no answer")
        guids.party1 = "ann"
        H.eq(rule(damp, groups, ord), true, "group: the dropped answer doesn't come back")
        UnitGUID, auras.party2 = realGUID, nil
    end
    -- The player's own cast while the reads are closed counts, until its estimate ends.
    auras.player, auras.party1 = nil, nil
    H.eq(rule(damp, groups, ord), false, "own cast: nobody has it")
    auras.player, auras.party1 = "BLOCKED", "BLOCKED"
    local castOn, castLeft, refreshes, reads = nil, 600, 0, 0
    -- The engine's BuffRem (rem, dur, state, spell, basis) over the same auras.
    host.BuffRem = function(unit, def)
        reads = reads + 1
        if auras[unit] == "HAS" then return 300, 600, "HAS", nil, "live" end
        if auras[unit] ~= "BLOCKED" then return 0, 0, "MISSING", nil, "live" end
        if castOn == unit and def == damp then return castLeft, 600, "UNKNOWN", nil, "cast" end
        if unit == "party9" then return 300, 600, "HAS", nil, "remembered" end
        return 0, 0, "MISSING", nil, "remembered"
    end
    host.ScheduleRefresh = function() refreshes = refreshes + 1 end
    H.eq(rule(damp, groups, ord), false, "own cast: none yet")
    castOn = "party1"
    H.eq(rule(damp, groups, ord), true, "own cast: shown")
    H.eq(MF.AuraMayReopen(host, C, "party1"), true, "gate: the player's own cast reopens")
    H.eq(MF.AuraMayReopen(host, C, "player"), false, "gate: not for another member")
    castOn = nil
    H.eq(rule(damp, groups, ord), false, "own cast: over, the answer from before it stands")
    H.check(reads > 0, "own cast: read through the engine's BuffRem")
    auras.party9 = "BLOCKED"
    do  -- A buff the engine remembers was read after the last "no" (priestly #180).
        local fresh = MF.ShowRule(host, C)
        local with9 = { [1] = { { unit = "player" }, { unit = "party9" } } }
        auras.player, auras.party9 = nil, nil
        H.eq(fresh(damp, with9, ord), false, "remembered: nobody has it")
        auras.player, auras.party9 = "BLOCKED", "BLOCKED"
        H.eq(fresh(damp, with9, ord), true, "remembered: gained since, the reads closed: shown")
        H.eq(fresh(damp, groups, ord), true, "remembered: and that is the new last answer")
        H.eq(MF.AuraMayReopen(host, C, "party9"), true, "remembered: the gate agrees with the rule")
        auras.player, auras.party9 = "BLOCKED", nil
    end
    auras.player, castOn = nil, "party1"
    H.eq(rule(damp, groups, ord), true, "own cast: shown with everybody else readable and without it")
    auras.player, castOn = "BLOCKED", nil
    -- When the estimate that alone shows the row ends, the rule asks for a rebuild once.
    WoW.timers = {}
    settings.dampenMode = "always"; rule(damp, groups, ord); settings.dampenMode = "detect"
    auras.player, auras.party1 = nil, nil
    rule(damp, groups, ord)
    auras.player, auras.party1, castOn = "BLOCKED", "BLOCKED", "party1"
    refreshes = 0
    rule(damp, groups, ord); rule(damp, groups, ord)
    H.eq(#WoW.timers, 1, "estimate: one timer")
    WoW.flushTimers(599)
    H.eq(refreshes, 0, "estimate: nothing before it ends")
    WoW.flushTimers(2)
    H.eq(refreshes, 1, "estimate: one refresh when it ends, however many rebuilds asked")
    -- A renewed cast gets its own timer from that rebuild.
    rule(damp, groups, ord)
    WoW.flushTimers(601)
    H.eq(refreshes, 2, "estimate: a longer cast is asked about again")
    rule(damp, groups, ord)
    settings.dampenMode = "always"; rule(damp, groups, ord); settings.dampenMode = "detect"
    WoW.flushTimers(601)
    H.eq(refreshes, 2, "estimate: another mode since, no refresh")
    auras.player, auras.party1 = "HAS", "BLOCKED"
    rule(damp, groups, ord)
    WoW.flushTimers(601)
    H.eq(refreshes, 2, "estimate: a readable buff shows the row, nothing to ask")
    -- A readable buff behind a member with an estimate is still the last answer.
    auras.player, auras.party1 = nil, nil
    H.eq(rule(damp, groups, ord), false, "behind an estimate: nobody has it")
    auras.player, auras.party1, castOn = "BLOCKED", "HAS", "player"
    H.eq(rule(damp, groups, ord), true, "behind an estimate: a later member has it")
    auras.party1, castOn = "BLOCKED", nil
    H.eq(rule(damp, groups, ord), true, "behind an estimate: that answer stands when it ends")
    -- forget(key): a mode switched away and back with no rebuild in between.
    do
        local fresh, forget = MF.ShowRule(host, C)
        auras.player, auras.party1 = nil, nil
        H.eq(fresh(damp, groups, ord), false, "forget: nobody has it")
        auras.player, auras.party1 = "BLOCKED", "BLOCKED"
        forget("amplifyMode"); forget("trackAmplify"); forget("frameScale"); forget(nil)
        H.eq(fresh(damp, groups, ord), false, "forget: another setting keeps the answer")
        forget("dampenMode")
        H.eq(fresh(damp, groups, ord), true, "forget: its own mode drops it")
        auras.player, auras.party1 = nil, nil
        fresh(damp, groups, ord)
        auras.player, auras.party1 = "BLOCKED", "BLOCKED"
        forget("trackDampen")
        H.eq(fresh(damp, groups, ord), true, "forget: so does turning it off or on")
    end
    -- F.CastAction: the player's own cast on a hidden window.
    do
        local realName = host.API
        host.API = { SpellName = function(id) return ({ [1] = "Dampen Magic", [2] = "Amplify Magic", [3] = "Fireball" })[id] end }
        damp.sngl, amp.sngl = "Dampen Magic", "Amplify Magic"
        local function act(unit, id, visible, inCombat) return MF.CastAction(host, C, unit, id, visible, inCombat) end
        H.eq(act("player", 1, false, false), "reopen", "cast: a detect-mode buff reopens")
        H.eq(act("player", 1, false, true), "latch", "cast: in combat it waits")
        H.eq(act("player", 1, true, false), nil, "cast: a visible window is the library's")
        H.eq(act("party1", 1, false, false), nil, "cast: another player's says nothing")
        H.eq(act("player", 2, false, false), nil, "cast: a buff not in detect mode")
        H.eq(act("player", 3, false, false), nil, "cast: another spell")
        H.eq(act("player", 9, false, false), nil, "cast: a spell the client doesn't name")
        settings.trackDampen = false
        H.eq(act("player", 1, false, false), nil, "cast: a buff turned off")
        settings.trackDampen, damp.hasSingle = true, nil
        H.eq(act("player", 1, false, false), nil, "cast: a buff not learned")
        damp.hasSingle, open = true, false
        H.eq(act("player", 1, false, false), nil, "cast: a closed window stays closed")
        open = true
        damp.grp = "Fireball"
        H.eq(act("player", 3, false, false), "reopen", "cast: the group form too")
        damp.grp = nil
        host.API.SpellName = function() error("secret") end
        H.eq(act("player", 1, false, false), nil, "cast: a payload that throws says nothing")
        host.API = realName
    end
    host.BuffRem, host.ScheduleRefresh, castOn = nil, nil, nil
    auras.player, auras.party1 = nil, "HAS"
    local names = damp.names; damp.names = nil
    H.eq(rule(damp, groups, ord), false, "rule: detect before the names are resolved")
    damp.names = names
    auras.party1 = nil
    -- An invalid mode reads as the class default (detect), in both entry points (Codex F1).
    settings.dampenMode = "bogus"
    H.eq(MF.Mode(host, C, damp), "detect", "an invalid mode reads as the default")
    H.eq(rule(damp, groups, ord), false, "rule: invalid mode, nobody has it")
    auras.player = "HAS"
    H.eq(rule(damp, groups, ord), true, "rule: invalid mode, detected")
    H.eq(MF.AuraMayReopen(host, C, "player"), true, "gate: invalid mode reads as detect too")
    auras.player = nil
    -- Instance mode, by map ID whatever the client calls it.
    settings.amplifyMode = "instance"
    WoW.instanceName, WoW.instanceType, WoW.instanceMapID = "Las Minas de la Muerte", "party", 36
    H.eq(rule(amp, groups, ord), true, "rule: instance by map ID")
    WoW.instanceMapID = 34
    H.eq(rule(amp, groups, ord), false, "rule: another instance, not ticked")
    WoW.instanceName, WoW.instanceMapID = "The Deadmines", 99999
    H.eq(rule(amp, groups, ord), false, "rule: a known name with an unknown ID is no match")
    H.eq(said[1], "The Deadmines/99999", "rule: the unknown instance goes to host.UnknownInstance")
    H.eq(rule(amp, groups, ord), false, "rule: still no match")
    H.eq(#said, 1, "rule: reported once per name")
    local other = MF.ShowRule(host, C)
    other(amp, groups, ord)
    H.eq(#said, 2, "a second rule keeps its own report set")
    -- Name only for an entry with no ID.
    local saved = C.instances[1].mapID
    C.instances[1].mapID = nil
    WoW.instanceName, WoW.instanceMapID = C.instances[1].key, 0
    settings.amplifyInstances[C.instances[1].key] = true
    H.eq(rule(amp, groups, ord), true, "rule: name match for an entry without an ID")
    C.instances[1].mapID = saved
    H.eq(rule(amp, groups, ord), false, "rule: no name match once the entry has an ID")
    WoW.instanceName, WoW.instanceType, WoW.instanceMapID = "Elwynn Forest", "none", 0
    H.eq(rule(amp, groups, ord), false, "rule: outdoors")
    settings.amplifyInstances = nil
    WoW.instanceName, WoW.instanceType, WoW.instanceMapID = "Deadmines", "party", 36
    H.eq(rule(amp, groups, ord), false, "rule: no saved choices yet")
    WoW.instanceName, WoW.instanceType, WoW.instanceMapID = "Elwynn Forest", "none", 0
    -- The reopen gate, condition by condition.
    settings.dampenMode = "detect"
    auras.player = "HAS"
    H.eq(MF.AuraMayReopen(host, C, "player"), true, "gate: learned, detect, enabled, on the unit")
    H.eq(MF.AuraMayReopen(host, C, "party1"), false, "gate: not on the unit whose aura changed")
    open = false
    H.eq(MF.AuraMayReopen(host, C, "player"), false, "gate: the window doesn't want to open")
    open = true
    settings.trackDampen = false
    H.eq(MF.AuraMayReopen(host, C, "player"), false, "gate: Dampen turned off")
    settings.trackDampen = true
    damp.hasSingle = nil
    H.eq(MF.AuraMayReopen(host, C, "player"), false, "gate: Dampen not learned")
    damp.hasSingle = true
    settings.dampenMode = "always"
    H.eq(MF.AuraMayReopen(host, C, "player"), false, "gate: not in detect mode")

    -- F.AuraAction (#128): what a relevant aura change means for the window.
    local A = MF.AuraAction
    settings.amplifyMode, settings.dampenMode = "always", "detect"
    settings.trackAmplify, settings.trackDampen = true, true
    auras.player = "HAS"
    H.eq(A(host, C, "player", true, false), "refresh", "action: shown, out of combat")
    H.eq(A(host, C, "player", true, true), "refresh", "action: shown, in combat")
    H.eq(A(host, C, "player", false, false), "reopen", "action: hidden, a detect-mode buff on the unit")
    H.eq(A(host, C, "party1", false, false), nil, "action: hidden, not on the unit")
    -- In combat: the latch reads no aura (combat secrecy, FOREVER-PROBE section 9).
    local realRead = host.ReadAura
    local reads = 0
    host.ReadAura = function() reads = reads + 1; error("an aura read in combat") end
    H.eq(A(host, C, "player", false, true), "latch", "action: hidden in combat, Dampen in detect mode")
    H.eq(reads, 0, "action: the latch reads no aura")
    host.ReadAura = realRead
    open = false
    H.eq(A(host, C, "player", false, true), nil, "action: no latch when the window doesn't want to open")
    H.eq(A(host, C, "player", false, false), nil, "action: no reopen when the window doesn't want to open")
    open = true
    -- The latch counts only a learned, enabled buff in detect mode (Priestly's rule, stricter).
    settings.dampenMode = "always"
    H.eq(A(host, C, "player", false, true), nil, "action: no latch with nothing in detect mode")
    settings.dampenMode = "detect"; settings.trackDampen = false
    H.eq(A(host, C, "player", false, true), nil, "action: no latch for a disabled detect-mode buff")
    settings.trackDampen = true; damp.hasSingle = nil
    H.eq(A(host, C, "player", false, true), nil, "action: no latch for an unlearned detect-mode buff")
    damp.hasGroup = true
    H.eq(A(host, C, "player", false, true), "latch", "action: the group form alone counts as learned")
    damp.hasGroup = nil; damp.hasSingle = true
    -- One buff meets every condition (Codex F1 on #128): Amplify in detect mode
    -- but absent, Dampen present but disabled, is no reopen.
    settings.amplifyMode, settings.trackDampen = "detect", false
    auras.player = nil
    host.ReadAura = function(unit, names)
        return names[1] == "Dampen Magic" and "HAS" or "MISSING"
    end
    H.eq(A(host, C, "player", false, false), nil, "action: an absent detect buff and a disabled present one")
    H.eq(MF.AuraMayReopen(host, C, "player"), false, "gate: the same, through F.AuraMayReopen")
    settings.trackDampen = true
    H.eq(A(host, C, "player", false, false), "reopen", "action: the second detect buff present reopens")
    host.ReadAura = realRead
    settings.amplifyMode = "always"

    -- A recipe without reopenForAura (Druid): neither the window's wish nor an aura
    -- is asked, so a host without WantsOpen or ReadAura is fine.
    local druidHost = { Get = function(key) return settings[key] end, API = M.API,
        IsBuffEnabled = function() return true end }
    local D = MF.recipes.DRUID(druidHost)
    H.eq(D.reopenForAura, nil, "Druid has nothing to reopen for")
    H.eq(A(druidHost, D, "player", true, false), "refresh", "Druid: shown, out of combat")
    H.eq(A(druidHost, D, "player", true, true), "refresh", "Druid: shown, in combat")
    local okD, actD = pcall(A, druidHost, D, "player", false, false)
    H.check(okD and actD == nil, "Druid: hidden, nothing to do: " .. tostring(actD))
    okD, actD = pcall(A, druidHost, D, "player", false, true)
    H.check(okD and actD == nil, "Druid: hidden in combat, no latch: " .. tostring(actD))
    H.eq(MF.AuraMayReopen(druidHost, D, "player"), false, "Druid: the gate says no without asking")
    H.eq(rawget(_G, "family"), nil, "the rules set no global")
end

-- The Priest recipe (priestly #151, part 1): Buffy's class table is built from it,
-- two hosts calling it share nothing, and each reads its own host and API.
do
    local P = H.load("PRIEST")
    local PF = H.ns.family
    H.check(type(PF.recipes.PRIEST) == "function", "Priest recipe registered as a factory")
    H.check(P.classes.PRIEST == P.class, "Buffy's Priest class is built from the recipe")
    local function PriestHost(settings, known, rank)
        local api = { asked = {} }
        api.KnowsSpell = function(id) return known[id] == true end
        api.ItemIcon = function() return "icon" end
        api.GetSpellRank = function(name) api.asked[#api.asked + 1] = name; return rank end
        return { Get = function(key) return settings[key] end, API = api,
            IsBuffEnabled = function(id) return settings["track" .. id:sub(1, 1):upper() .. id:sub(2)] ~= false end }
    end
    local hA = PriestHost({ trackFort = true }, {}, 1)
    local hB = PriestHost({ trackFort = false }, {}, 1)
    local PA, PB = PF.recipes.PRIEST(hA), PF.recipes.PRIEST(hB)
    H.check(PA ~= PB and PA.defs ~= PB.defs and PA.defaults ~= PB.defaults and PA.instances ~= PB.instances,
        "each Priest call builds its own class table")
    for i = 1, #PA.defs do
        H.check(PA.defs[i] ~= PB.defs[i] and PA.defs[i] ~= P.class.defs[i], "Priest def " .. i .. " is not shared")
    end
    H.check(PA.instances[1] ~= PB.instances[1] and PA.instances[1] ~= P.class.instances[1],
        "Priest instance rows are per call")
    H.eq(#PA.instances, 31, "every registry instance has a Priest row")
    H.eq(PA.defs[3].grpDuration, 1200, "Prayer of Shadow Protection outlasts its single")
    H.eq(PA.bgKeys.shadow, "shadowInBG", "Shadow Protection's battleground key")
    H.check(P.class.defs[1].names ~= nil, "Buffy's engine refreshed its own Priest definitions")
    H.eq(PA.defs[1].names, nil, "a fresh Priest call sees none of that refresh")
    -- Each call reads its own host: Fortitude rank 1 burns a Holy Candle when tracked.
    PA.refresh()
    PB.refresh()
    H.eq(PA.candleItems()[1], 17028, "host A: Fortitude tracked, rank 1: Holy Candle")
    H.eq(#PB.candleItems(), 0, "host B: Fortitude untracked: no candle")
    H.eq(#hA.API.asked, 1, "listing the candles reads no rank: only refresh does (Buffy #160)")
    -- The rank read (Codex F1): C.refresh asks the library even with Fortitude
    -- untracked, by the definition's current name, through the API at call time.
    local before = #hB.API.asked
    PB.refresh()
    H.eq(#hB.API.asked, before + 1, "refresh reads the rank with Fortitude untracked")
    H.eq(hB.API.asked[#hB.API.asked], "Prayer of Fortitude", "refresh reads it by the definition's name")
    PB.defs[1].grp = "Gebet der Seelenstaerke"
    PB.refresh()
    H.eq(hB.API.asked[#hB.API.asked], "Gebet der Seelenstaerke", "refresh follows a renamed definition")
    local late = {}
    hB.API.GetSpellRank = function(name) late[#late + 1] = name; return 2 end
    PB.refresh()
    H.eq(late[1], "Gebet der Seelenstaerke", "refresh looks the API function up at call time")
    H.eq(#hA.API.asked, 1, "host A's API saw only host A's reads")
end

-- The battleground setting (C.bgKeys) in F.ShowRule: the Priest's shadowInBG,
-- read through the host. A host that doesn't store it gets nil: no override.
do
    local P = H.load("PRIEST")
    local PF = H.ns.family
    local settings = { shadowMode = "detect", shadowInstances = {} }
    local host = { Get = function(key) return settings[key] end, IsBuffEnabled = function() return true end,
        API = P.API, ReadAura = function() return "MISSING" end, WantsOpen = function() return true end }
    local C = PF.recipes.PRIEST(host)
    local shadow = C.defs[3]
    shadow.names = { "Shadow Protection" }
    local rule = PF.ShowRule(host, C)
    local groups, ord = { [1] = { { unit = "player" } } }, { 1 }
    WoW.instanceName, WoW.instanceType, WoW.instanceMapID = "Warsong Gulch", "pvp", 489
    for _, mode in ipairs({ "detect", "instance", "bogus" }) do
        settings.shadowMode = mode
        settings.shadowInBG = true
        H.eq(rule(shadow, groups, ord), true, "battleground, setting on, " .. mode .. ": shown")
        settings.shadowInBG = false
        H.eq(rule(shadow, groups, ord), false, "battleground, setting off, " .. mode .. ": the mode decides")
        settings.shadowInBG = nil
        H.eq(rule(shadow, groups, ord), false, "battleground, setting not stored, " .. mode .. ": the mode decides")
    end
    settings.shadowInBG = "yes"
    H.eq(rule(shadow, groups, ord), false, "only a true setting overrides")
    settings.shadowInBG, settings.shadowMode = true, "detect"
    WoW.instanceType = "arena"
    H.eq(rule(shadow, groups, ord), false, "an arena isn't a battleground: the mode decides")
    WoW.instanceName, WoW.instanceType, WoW.instanceMapID = "Elwynn Forest", "none", 0
    H.eq(rule(shadow, groups, ord), false, "outdoors: the mode decides")
    settings.shadowMode = "always"
    H.eq(rule(shadow, groups, ord), true, "always still shows outdoors")
    H.eq(rule(C.defs[1], groups, ord), true, "a buff without a mode still shows")
    -- A class without bgKeys is unchanged, whatever its host answers.
    local M = H.load("MAGE")
    local MF = H.ns.family
    local mhost = { Get = function(key) if key == "dampenMode" then return "detect" end return true end,
        IsBuffEnabled = function() return true end, API = M.API, ReadAura = function() return "MISSING" end,
        WantsOpen = function() return true end }
    local MC = MF.recipes.MAGE(mhost)
    MC.defs[3].names = { "Dampen Magic" }
    WoW.instanceName, WoW.instanceType, WoW.instanceMapID = "Warsong Gulch", "pvp", 489
    H.eq(MF.ShowRule(mhost, MC)(MC.defs[3], groups, ord), false, "the Mage has no battleground setting")
    WoW.instanceName, WoW.instanceType, WoW.instanceMapID = "Elwynn Forest", "none", 0
end

-- C.groupReagent (#116 step 3): what a group cast spends, for a host's settings. Read through
-- each call's own host: the Druid's by the Gift's rank, at call time.
do
    local B = H.load("DRUID")
    local F = H.ns.family
    local function api(rank)
        return { KnowsSpell = function() return true end, ItemIcon = function(id) return "icon:" .. tostring(id) end,
            GetSpellRank = function() return rank end, SpellIcon = function() return "spell" end }
    end
    local function host(a) return { Get = function() end, IsBuffEnabled = function() return true end, API = a } end
    local a1, a2 = api(1), api(2)
    local D1, D2 = F.recipes.DRUID(host(a1)), F.recipes.DRUID(host(a2))
    D1.defs[1].hasGroup, D2.defs[1].hasGroup = true, true
    H.eq(D1.groupReagent().name, "Wild Berries", "Druid rank 1: Wild Berries")
    H.eq(D1.groupReagent().icon, "icon:17021", "with its icon")
    H.eq(D2.groupReagent().name, "Wild Thornroot", "another host's rank 2: Wild Thornroot")
    a1.GetSpellRank = function() return nil end
    H.eq(D1.groupReagent().name, "Gift of the Wild's reagent", "rank unreadable: said generically")
    H.eq(D1.groupReagent().icon, "icon:nil", "with the API's icon for no item")
    D2.defs[1].hasGroup = false
    H.eq(D2.groupReagent().name, "Gift of the Wild's reagent", "Gift unlearned: said generically")
    local M = F.recipes.MAGE(host(api(1)))
    H.eq(M.groupReagent().name, "Arcane Powder", "Mage: Arcane Powder")
    H.eq(M.groupReagent().icon, "icon:17020", "with its icon")
    local P = F.recipes.PRIEST(host(api(1)))
    local pr = P.groupReagent()
    H.eq(pr.name, "candle", "Priest: a candle, said generically")
    H.eq(pr.icon, "icon:17029", "with the Sacred Candle's icon")
    H.check(pr.note and pr.note:find("Holy or Sacred", 1, true) ~= nil, "and its note")
end

-- F.PlanRestock (#130): what a vendor visit buys, from the facts a host gathers. Pure.
do
    local Plan = F.PlanRestock
    local function info(price, pack, stock)
        return { price = price, stackCount = pack or 1, numAvailable = stock or -1, isPurchasable = true }
    end
    local function offer(t)
        local o = { index = t.index or 1, itemID = t.itemID or 17029, info = t.info or info(810),
            count = t.count or 0, partial = t.partial or 0, empty = t.empty == nil and 10 or t.empty,
            stackSize = t.stackSize or 20, maxPerCall = t.maxPerCall }
        if t.partial == false then o.partial = nil end
        if t.empty == false then o.empty = nil end
        return o
    end
    local function calls(p) return p and table.concat(p.calls, ",") or "none" end
    local function visit(offers, money, target)
        return { target = target or 80, money = money == nil and 10 ^ 7 or money, offers = offers }
    end

    -- The shortfall, in calls of at most the vendor's limit (runs #892, #895).
    local p = Plan(visit({ offer({ count = 39, maxPerCall = 20 }) }))
    H.eq(#p, 1, "plan: one item")
    H.eq(p[1].quantity, 41, "plan: the shortfall")
    H.eq(calls(p[1]), "20,20,1", "plan: calls of at most the limit")
    H.eq(p[1].index .. ":" .. p[1].itemID, "1:17029", "plan: the vendor's index and the item")
    -- No limit from the vendor: the stack size.
    H.eq(calls(Plan(visit({ offer({ count = 39, stackSize = 20 }) }))[1]), "20,20,1", "plan: no limit, the stack size")
    -- Packs: the quantity and each call in whole packs; a limit under one pack buys nothing.
    p = Plan(visit({ offer({ count = 33, info = info(500, 5), maxPerCall = 18 }) }))
    H.eq(calls(p[1]), "15,15,15", "plan: packs of 5 under a limit of 18")
    H.eq(#Plan(visit({ offer({ count = 0, info = info(500, 5), maxPerCall = 4 }) })), 0, "plan: a limit under one pack")
    -- Unknown gold (a secret, LibGroupBuffs r49 API.Money) buys nothing; so does unknown room.
    H.eq(#Plan(visit({ offer({}) }, false)), 0, "plan: gold of the wrong type buys nothing")
    H.eq(#Plan({ target = 80, offers = { offer({}) } }), 0, "plan: unknown gold buys nothing")
    H.eq(#Plan(visit({ offer({ partial = false }) })), 0, "plan: unknown bag room buys nothing")
    H.eq(#Plan(nil), 0, "plan: no visit")
    -- Gold, stock and room limit it; already at target buys nothing.
    H.eq(Plan(visit({ offer({}) }, 810 * 7))[1].quantity, 7, "plan: limited by gold")
    H.eq(Plan(visit({ offer({ info = info(810, 1, 12) }) }))[1].quantity, 12, "plan: limited by stock")
    H.eq(#Plan(visit({ offer({ info = info(810, 5, 3) }) })), 0, "plan: stock under one pack")
    H.eq(Plan(visit({ offer({ empty = 1, partial = 7 }) }))[1].quantity, 27, "plan: room is the partial stacks and the empty slots")
    H.eq(#Plan(visit({ offer({ count = 80 }) })), 0, "plan: at target")
    H.eq(#Plan(visit({ offer({ info = { price = 810, stackCount = 1, numAvailable = -1, isPurchasable = true, hasExtendedCost = true } }) })),
        0, "plan: an extended cost is skipped")
    H.eq(#Plan(visit({ offer({ info = { price = 810, stackCount = 1, numAvailable = -1 } }) })), 0, "plan: not purchasable")

    -- Two items share the empty slots and the gold (Codex on #130): one empty slot holds one
    -- item's stack, not both.
    p = Plan(visit({ offer({ index = 1, itemID = 17028, empty = 1 }), offer({ index = 2, itemID = 17029, empty = 1 }) }))
    H.eq(#p, 1, "plan: one empty slot, one item: " .. #p)
    H.eq(p[1].itemID .. ":" .. p[1].quantity, "17028:20", "plan: the first in vendor order fills it")
    p = Plan(visit({ offer({ index = 1, itemID = 17028, empty = 1, partial = 5 }),
        offer({ index = 2, itemID = 17029, empty = 1, partial = 3 }) }))
    H.eq(p[1].quantity .. "," .. p[2].quantity, "25,3", "plan: the second still gets its own partial stack")
    p = Plan(visit({ offer({ index = 1, itemID = 17028 }), offer({ index = 2, itemID = 17029 }) }, 810 * 50))
    H.eq(p[1].quantity .. "," .. (p[2] and p[2].quantity or 0), "50,0", "plan: the gold is spent once")
    -- The same item twice at one vendor: planned once.
    p = Plan(visit({ offer({ index = 1 }), offer({ index = 3 }) }))
    H.eq(#p .. ":" .. p[1].index, "1:1", "plan: an item planned once, at its first index")
end

H.done("family")

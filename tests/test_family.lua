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
for _, file in ipairs({ "Family/Druid.lua" }) do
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
    for _, case in ipairs({ { "Classes/Priest.lua", "PRIEST" }, { "Classes/Mage.lua", "MAGE" } }) do
        local saved = B.classes[case[2]]
        local ok2, err2 = pcall(assert(loadfile(case[1])), "Buffy", { family = { API = 1, recipes = {} } })
        H.check(ok2, case[1] .. " without the registry: no error" .. (ok2 and "" or (": " .. tostring(err2))))
        H.eq(B.classes[case[2]] and #B.classes[case[2]].instances, 0, case[1] .. " without the registry: no instances")
        B.classes[case[2]] = saved
    end
    local host = assert(loadfile("BuffyFamily.lua"))
    local ok3, err3 = pcall(host, "Buffy", { family = { API = 1, recipes = {} } })
    H.check(not ok3 and tostring(err3):find("Family/Instances.lua", 1, true) ~= nil,
        "the host names a missing Family/Instances.lua: " .. tostring(err3))
    local ok4 = pcall(host, "Buffy", { family = { API = 1, recipes = {}, instances = {} } })
    H.check(ok4, "the host accepts a registry")
end

H.done("family")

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

H.done("family")

-- ============================================================================
-- BuffyFamily.lua  -  Buffy's host for the shared class recipes (docs/FAMILY.md).
--
-- Family/ files register factories in Buffy's private table; this builds
-- Buffy's host and calls each one, so B.classes holds the same class tables
-- the rest of Buffy has always read. All three classes are recipes now (#86,
-- Magely #92, priestly #151).
-- ============================================================================

local _, ns = ...
local B = Buffy
if not B.API then return end

local FAMILY_API = 1
local F = ns.family
if not F or F.API ~= FAMILY_API then
    error("Buffy: Family/ API " .. tostring(F and F.API) .. ", expected " .. FAMILY_API
        .. " (a Family/ file is missing or from another revision)")
end
-- The instance registry the Priest and Mage lists are built from (#87). Without
-- it they are silently empty, so a partial install says so here.
if type(F.instances) ~= "table" then
    error("Buffy: Family/Instances.lua didn't load (a Family/ file is missing or from another revision)")
end
-- What Buffy uses from Family/, each named when it's missing. They're added
-- without raising F.API, so an older Family/Family.lua at API 1 lacks the rules,
-- and a missing class file would otherwise surface as "class not supported".
for _, need in ipairs({
    { F.recipes.DRUID, "Family/Druid.lua" }, { F.recipes.MAGE, "Family/Mage.lua" },
    { F.recipes.PRIEST, "Family/Priest.lua" },
    { F.ShowRule, "Family/Family.lua's visibility rule" }, { F.AuraMayReopen, "Family/Family.lua's reopen gate" },
    { F.AuraAction, "Family/Family.lua's aura routing" },
    { F.CastAction, "Family/Family.lua's cast routing" },
    { F.PlanRestock, "Family/Family.lua's restock planner" },
    { F.ReagentFree, "Family/Family.lua's reagent rule" },
}) do
    if type(need[1]) ~= "function" then
        error("Buffy: " .. need[2] .. " didn't load (a Family/ file is missing or from another revision)")
    end
end

-- Late-bound: BuffyConfig.lua, which defines Get and IsBuffEnabled, loads after
-- this file, and the engine and visibility controller exist only after login.
local host = {
    Get = function(key) return B.Get(key) end,
    IsBuffEnabled = function(id) return B.IsBuffEnabled(id) end,
    API = B.API,
    title = "Buffy",
    ReadAura = function(unit, names) return B.engine:ReadAura(unit, names) end,
    WantsOpen = function() return B.visibility:WantsOpen() end,
    -- What detect mode reads, and when a cast's estimate ends (#163).
    BuffRem = function(unit, def) return B.engine:BuffRem(unit, def) end,
    ScheduleRefresh = function() B.ui:ScheduleRefresh() end,
    UnknownInstance = function(name, mapID)
        B.Say("Unrecognized instance: " .. tostring(name) .. " (" .. tostring(mapID)
            .. "). Please report it for the instance buff list.")
    end,
}

for token, factory in pairs(F.recipes) do
    B.classes[token] = factory(host)
end

-- The shared visibility rule for the class Buffy runs as, built once for it so
-- each unknown instance is reported once a session across all its rows.
local rule, forget, ruleFor
function B.FamilyVisible(def, groups, ord)
    if ruleFor ~= B.class then
        rule, forget = F.ShowRule(host, B.class)
        ruleFor = B.class
    end
    return rule(def, groups, ord)
end

-- A setting changed: a buff whose mode it is drops what detect mode last saw (#163).
function B.ForgetDetected(key)
    if forget then forget(key) end
end

-- The hidden-window reopen gate (#96) for the class Buffy runs as.
function B.AuraMayReopen(unit) return F.AuraMayReopen(host, B.class, unit) end

-- What a relevant aura change means for the window (#128), for Buffy's class.
function B.AuraAction(unit, visible, inCombat)
    return F.AuraAction(host, B.class, unit, visible, inCombat)
end

-- What a spell that succeeded means for a hidden window (#163), for Buffy's class.
function B.CastAction(unit, spellID, visible, inCombat)
    return F.CastAction(host, B.class, unit, spellID, visible, inCombat)
end

-- What a vendor visit buys (#130): Family/'s pure planner, over the facts Buffy gathers.
B.PlanRestock = F.PlanRestock

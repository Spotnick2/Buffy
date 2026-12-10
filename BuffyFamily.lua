-- ============================================================================
-- BuffyFamily.lua  -  Buffy's host for the shared class recipes (docs/FAMILY.md).
--
-- Family/ files register factories in Buffy's private table; this builds
-- Buffy's host and calls each one, so B.classes holds the same class tables
-- the rest of Buffy has always read. Classes/ still holds the classes whose
-- recipes have not moved to Family/ yet (#86, then #92/#151's milestones).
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

-- Late-bound: BuffyConfig.lua, which defines Get and IsBuffEnabled, loads after this file.
local host = {
    Get = function(key) return B.Get(key) end,
    IsBuffEnabled = function(id) return B.IsBuffEnabled(id) end,
    API = B.API,
}

for token, factory in pairs(F.recipes) do
    B.classes[token] = factory(host)
end

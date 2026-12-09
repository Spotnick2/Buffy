-- ============================================================================
-- Family/Family.lua  -  the shared class source's entry point (docs/FAMILY.md, #85).
--
-- Everything under Family/ is authored in Buffy and copied unchanged into
-- Priestly, Magely and Wildly, which pin the Buffy commit they copied. So a
-- Family/ file:
--   * never reads or writes a global, and never a saved variable;
--   * registers only in the private table the client hands every file of one
--     addon (the 2nd vararg), so Buffy's copy and a standalone's copy never meet;
--   * exposes factories: each call builds fresh definitions and state for the
--     host that calls it.
--
-- A host (Buffy, or a standalone's adapter) checks F.API before using any
-- recipe. It changes only when the recipe interface breaks.
-- ============================================================================

local _, ns = ...
local F = ns.family or {}
ns.family = F

F.API = 1
F.recipes = F.recipes or {}

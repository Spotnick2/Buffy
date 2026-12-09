-- The assertions are WowTestKit's (check / eq / done, globals the kit defines),
-- at the commit and build tests/kit.pin names. The kit is loaded here, so a
-- test that never loads the addon (test_manifest) has them too; LibGroupBuffs'
-- shared stub loads it again on every H.load, which the kit takes as
-- Kit.freshClient(): a fresh mock client, the pass/fail counts kept.
-- H.check / H.eq / H.done keep their names, so no test changes. The kit's
-- print goes to WoW.chat, not the terminal: done() writes the result line.
dofile("tests/kit.lua")
local H = {}
local library = os.getenv("LIBGROUPBUFFS") or "../LibGroupBuffs"
local glass = os.getenv("LIBGLASS") or "../LibGlass"
local function read(path)
    local f = assert(io.open(path, "rb"), path)
    local s = f:read("*a"):gsub("\r\n", "\n"); f:close(); return s
end
H.read = read
function H.check(ok, msg) check(ok, msg or "assertion") end
function H.eq(a, b, msg) eq(a, b, msg or "values") end
function H.near(a, b, msg) H.check(type(a) == "number" and math.abs(a-b)<0.0001, msg) end
-- The client passes every file of one addon the same two values: its folder name
-- and one private table, a different one per addon (embedded libraries included).
-- Family/ files rely on that table (docs/FAMILY.md), so a load gets one `ns`.
local function xml(root, path, ns)
    local dir = path:match("^(.*/)") or ""
    local s = read(root .. "/" .. path):gsub("<!%-%-.-%-%->", "")
    for tag, file in s:gmatch('<(%a+)%s+file="([^"]+)"') do
        local p = dir .. file:gsub("\\", "/")
        if tag == "Include" then xml(root, p, ns)
        elseif tag == "Script" then assert(loadfile(root .. "/" .. p))("Buffy", ns) end
    end
end
function H.load(class, suite, beforeLogin)
    dofile(library .. "/tests/wow_stubs.lua")
    WoW.allowGlobal("Buffy", "BuffyDB", "BuffyAccountDB", "SLASH_BUFFY1", "GlassUI")
    -- Confirmed in Forever 1.60.1.70532's method dump; the shared stub covers the window only.
    WoW.allowMethod("SetNormalTexture", "SetPushedTexture", "SetHighlightTexture", "SetCheckedTexture", "EnableKeyboard")
    WoW.SetPlayerDefaults({ class = class or "PRIEST", name = "Buffy Test", level = 60 })
    WoW.reset()
    Buffy, LibStub, BuffyDB, BuffyAccountDB = nil, nil, nil, nil
    GlassUI = suite and { Suite = suite } or nil
    local ns = {}
    H.ns = ns
    xml(glass, "LibGlass-1.0.xml", ns)
    xml(library, "LibGroupBuffs-1.0.xml", ns)
    for line in read("Buffy.toc"):gmatch("[^\n]+") do
        if line:match("^[^#].*%.lua$") then assert(loadfile(line))("Buffy", ns) end
    end
    if beforeLogin then beforeLogin() end
    WoW.dispatch("ADDON_LOADED", "Buffy")
    if Buffy.class then
        for _, d in ipairs(Buffy.class.defs) do
            WoW.Know(d.snglID, d.sngl)
            if d.grpID then WoW.DefineSpell(d.grpID, d.grp) end
        end
    end
    WoW.dispatch("PLAYER_LOGIN")
    WoW.flushTimers()
    return Buffy
end
-- "<name>: N passed, M failed", after the kit's own two checks (no stray "|"
-- in any printed line, no blocked operation on a secret swallowed by a pcall).
-- Exits with the result.
function H.done(name) done(name) end
return H

local H = dofile("tests/harness.lua")
-- What every addon TOC must get right (WowTestKit): the interface, the packager's version
-- token, each listed .lua file exists, nothing listed twice. The two library XML lines aren't
-- .lua; their files are checked by tests/libfiles.lua and the packaging checks below.
Kit.checkToc("Buffy.toc", { interface = 16001 })
local toc = H.read("Buffy.toc")
H.check(toc:find("## Interface: 16001", 1, true), "Forever interface")
H.check(toc:find("## X-Curse-Project-ID: 1760483", 1, true), "CurseForge identity")
H.check(toc:find("## X-Wago-ID: QNl4o8Ne", 1, true), "Wago identity")
H.check(toc:find("## SavedVariables: BuffyAccountDB", 1, true), "account store")
H.check(toc:find("## SavedVariablesPerCharacter: BuffyDB", 1, true), "character store")
H.check(toc:find("## OptionalDeps: GlassUI", 1, true), "suite load order")
local glassAt = toc:find("Libs\\LibGlass-1.0", 1, true)
local groupAt = toc:find("Libs\\LibGroupBuffs-1.0", 1, true)
H.check(glassAt and groupAt and glassAt < groupAt, "glass loaded before group library")
local P = dofile("tests/pkgmeta.lua")
local external = assert(P.externals())
H.eq(external["Libs/LibGlass-1.0"].ref, "r13", "glass immutable release pin")
local pin = external["Libs/LibGroupBuffs-1.0"]
H.eq(pin.kind, "tag", "library pinned to a release tag")
H.eq(pin.ref, "r50", "library pinned to tested source (r50 = 0a06291, a preview never moves the live window)")
-- The floor is the pin: restock calls r49's API.BagRoom and API.MerchantItemMaxStack, which an
-- older active copy lacks (Codex P2 on #141).
local floor = tonumber(H.read("BuffyCompat.lua"):match("local NEEDS_MINOR = (%d+)"))
H.eq(floor, tonumber(pin.ref:match("^r(%d+)$")), "the library floor (NEEDS_MINOR) is the pinned tag's minor")
local logo = assert(io.open("Media/Logo.tga", "rb"))
local header = logo:read(18); logo:close()
H.eq(header:byte(3), 2, "uncompressed TGA")
H.eq(header:byte(13) + header:byte(14)*256, 256, "power-of-two width")
H.eq(header:byte(15) + header:byte(16)*256, 256, "power-of-two height")
H.eq(header:byte(17), 32, "32-bit texture")
local pkg = H.read(".pkgmeta")
for _, path in ipairs({ "tests", "Tools", "docs", "Media/Logo.png", "Libs/LibGroupBuffs-1.0/Tools",
    "Libs/LibGroupBuffs-1.0/docs" }) do
    H.check(pkg:find("  - " .. path .. "\n", 1, true), "package excludes " .. path)
end
for line in toc:gmatch("[^\n]+") do
    if line:match("^[^#].*%.lua$") then
        local source = H.read(line)
        H.check(not source:find("@project-version@", 1, true), "no substituted version comparison in " .. line)
        H.check(not source:find("SLASH_PRIESTLY",1,true) and not source:find("SLASH_WILDLY",1,true)
            and not source:find("SLASH_MAGELY",1,true), "no original slash registration in " .. line)
        -- Events go through B.RegisterEvents so the failure reporter is never left out.
        if line ~= "BuffyCompat.lua" then
            H.check(not source:find(":Register%a*Event") and not source:find("GB%.RegisterEvents"),
                "events registered through B.RegisterEvents in " .. line)
        end
    end
end
H.check(H.read("Buffy.lua"):find("B.RegisterEvents(", 1, true), "Buffy.lua registers its events")
H.done("manifest")

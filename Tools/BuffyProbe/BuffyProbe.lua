-- BuffyProbe: the in-game check of a library pin, as a ForeverProbe module.
--
--   /fp bf state          versions: client, Buffy, the running LibGroupBuffs and LibGlass copies
--   /fp bf auras          one sample of why a buff reads MISS: secrecy, restrictions, raw reads, the engine
--   /fp bf spells         Buffy's spell report: every buff name, where it came from, the counts
--   /fp steps bf pin      the guided check of a library pin (Buffy #35: LibGroupBuffs r34)
--   /fp bf talents        your talents through the traits system (#52)
--   /fp steps bf cd       what a cooldown pane can read (#52): our own instant casts' spell id in
--                         and out of combat, and the traits tree, ours and an inspected player's
--   /fp steps bf settings the settings pages, step 1 (#116): navigation keeps a pending Options
--                         change, /buffy config lands on Buffs in place, the Window page's controls
--   /fp steps bf look     the Window page's polished look (#117): panels, the picture, the lock
--   /fp steps bf buffs    the settings pages, step 2 (#116): the overview and its test window
--                         buttons, the class sheet, the instance picker (Save, Escape in and out of combat)
--   /fp steps bf escape   the game's Escape after Buffy's settings (#121): a cast and a target
--                         still cancel after both ways out of Options, the picker's own Escape
--   /fp steps bf casting  the settings pages, step 3 (#116): Casting & Reagents, its choices,
--                         examples and restocking; the settings put back as they were
--   /fp steps bf restock  vendor purchases (#130). rev 4: Buffy's own restock over the vendor's
--                         limit on r49 and F.PlanRestock, with r49's merchant facts beside the
--                         client's; restocking and target put back
--
-- Read-only towards Buffy, apart from the /buffy commands a step runs on the owner's click
-- (help, show, test 5|8|off): the same commands the owner would type. The one exception is
-- the restock procedure: it turns Buffy's restocking off and sets its target for the test,
-- noting the start in BuffyProbeDB, and puts both back at its last step.

local ADDON, NS = ...
local MAX_LOG = 3000

-- What this deploy is meant to run. A newer copy loaded by another addon wins through
-- LibStub, so the checks are "at least".
local EXPECT = { gb = 34, glass = 13 }
local HOSTS = { "Priestly", "Wildly", "Magely" }

local Probe = ForeverProbe:Module("BuffyProbe", { api = 1, cmd = "bf" })
local function say(msg) Probe:Say(msg) end
local show = Probe.Show

local function buffy() return rawget(_G, "Buffy") end

local function lib(major)
    local LS = rawget(_G, "LibStub")
    if type(LS) ~= "table" then return nil end
    return LS(major, true)
end

local function addonInfo(name)
    local C = rawget(_G, "C_AddOns")
    if type(C) ~= "table" then return nil end
    local okL, loaded = Probe:Try(name .. " loaded", C.IsAddOnLoaded, name)
    local okV, version = Probe:Try(name .. " version", C.GetAddOnMetadata, name, "Version")
    return okL and loaded or false, okV and version or nil
end

-- ─── measurements ───────────────────────────────────────────────────────────

local function state()
    local version, build = GetBuildInfo()
    local B = buffy()
    local gb, gbMinor = lib("LibGroupBuffs-1.0")
    local _, glassMinor = lib("LibGlass-1.0")
    local _, buffyVersion = addonInfo("Buffy")
    local out = {
        build = build, buffy = buffyVersion, class = B and B.classToken,
        gb = gbMinor, gbReady = gb and gb.ready, glass = glassMinor,
    }
    say("client " .. show(version, true) .. "." .. show(build, true) .. ", Buffy " .. show(buffyVersion)
        .. ", class " .. show(out.class))
    say("LibGroupBuffs minor " .. show(gbMinor) .. " (ready " .. show(out.gbReady) .. "), LibGlass minor "
        .. show(glassMinor) .. "; expected at least r" .. EXPECT.gb .. " and r" .. EXPECT.glass)
    for _, name in ipairs(HOSTS) do
        local loaded, v = addonInfo(name)
        out[name] = loaded and (v or "loaded") or false
        say(name .. ": " .. (loaded and ("loaded, " .. show(v)) or "not loaded"))
    end
    return out
end

local function stateOK(s)
    s = s or state()
    local ok = type(s.gb) == "number" and s.gb >= EXPECT.gb and s.gbReady == s.gb
        and type(s.glass) == "number" and s.glass >= EXPECT.glass
    return ok, "LibGroupBuffs " .. show(s.gb) .. " ready " .. show(s.gbReady) .. ", LibGlass " .. show(s.glass)
end

local function spells()
    local B = buffy()
    if not (B and B.engine) then say("spells: Buffy has no engine (unsupported class, or not logged in)"); return nil end
    local ok, report = Probe:Try("SpellReport", B.engine.SpellReport, B.engine)
    if not ok or type(report) ~= "table" then return nil end
    local forms, learned = 0, 0
    for _, entry in ipairs(report) do
        for _, form in ipairs(entry.forms or {}) do
            forms = forms + 1
            if form.known then learned = learned + 1 end
            if form.from == "fallback" or form.from == "unknown" then
                say("  " .. show(entry.id, true) .. " " .. show(form.role, true) .. ": " .. show(form.name)
                    .. " from " .. show(form.from))
            end
        end
    end
    local r = {
        class = B.classToken, locale = report.locale, buffs = #report, forms = forms, learned = learned,
        unresolved = report.unresolved or 0, unknown = report.unknown or 0, ranks = #(report.ranks or {}),
    }
    say("spells " .. show(r.class, true) .. " (" .. show(r.locale, true) .. "): " .. r.buffs .. " buffs, "
        .. r.forms .. " names, " .. r.learned .. " learned; unresolved " .. r.unresolved .. ", unknown "
        .. r.unknown .. ", unreadable ranks " .. r.ranks)
    return r
end

local function spellsOK(r)
    if not r then return false, "no report" end
    return r.unresolved == 0 and r.unknown == 0,
        "unresolved " .. r.unresolved .. ", unknown " .. r.unknown .. ", class " .. show(r.class, true)
end

-- A /buffy command, as typed. Returns the window's state after it. A command
-- that throws (or is missing) throws here too, after the state is logged, so the
-- step's run fails: ForeverProbe records the error, keeps the step for Retry and
-- hands the error to the error handler (BugSack). A caught error must never let
-- the step complete and its check pass (Codex, #45).
local function buffyCmd(arg)
    local slash = rawget(_G, "SlashCmdList") and SlashCmdList.BUFFY
    local ok, err
    if type(slash) ~= "function" then
        ok, err = false, "SlashCmdList.BUFFY is missing (Buffy not loaded?)"
    else
        ok, err = pcall(slash, arg)
    end
    local B = buffy()
    local visible = B and B.ui and B.ui:IsVisible()
    local grow = B and B.Get and B.Get("growDirection")
    say("/buffy " .. arg .. ": " .. (ok and "ran" or ("ERROR " .. show(err, true))) .. "; visible "
        .. show(visible) .. ", preview " .. show(B and B.previewActive) .. ", growth " .. show(grow))
    if not ok then error(err, 0) end
    return ok, visible, B and B.previewActive or false, grow
end

-- The player's successful casts, counted (spell ids only). UNIT_SPELLCAST_SENT comes before
-- each one and names its target (LibGroupBuffs #130): kept by its castGUID, so a SUCCEEDED
-- with the same plain castGUID can say whose cast it was.
local casts, lastCast, armedAt, lastSent = 0, nil, nil, nil
local castWatch = CreateFrame("Frame")
-- RegisterUnitEvent returns registered:bool (70959 dump); anything but true falls
-- back to the plain event, filtered on the unit below.
for _, event in ipairs({ "UNIT_SPELLCAST_SUCCEEDED", "UNIT_SPELLCAST_SENT" }) do
    local okUnit, registered = Probe:Try(event .. " (player)", castWatch.RegisterUnitEvent, castWatch,
        event, "player")
    if not (okUnit and registered == true) then
        Probe:RegisterEvents(castWatch, { event })
    end
end
local function combatState()
    local f = rawget(_G, "InCombatLockdown")
    return type(f) == "function" and f() or false
end

-- issecretvalue, read through rawget: false when the client (or a stub) lacks it.
local function isSecret(v)
    local f = rawget(_G, "issecretvalue")
    return type(f) == "function" and f(v) and true or false
end

-- UNIT_SPELLCAST_SENT(unit, target, castGUID, spellID). A secret is kept as "secret", never
-- truth-tested: `not secret and v or nil` reads v only when it is plain. Each SENT with a plain
-- castGUID waits in `pendingSent` until its SUCCEEDED takes it (Codex P3 on #119: a second SENT
-- must not hide the first). A failed or interrupted cast never takes its entry, so the set keeps
-- the newest PENDING_MAX.
local PENDING_MAX = 8
local pendingSent, pendingOrder = {}, {}
local function onSent(target, castGUID, spellID)
    local secretTarget, secretGUID, secretID = isSecret(target), isSecret(castGUID), isSecret(spellID)
    local combat = combatState()
    lastSent = { guid = not secretGUID and castGUID or nil, target = not secretTarget and target or nil,
                 secretTarget = secretTarget, secretGUID = secretGUID, secretID = secretID, combat = combat }
    if not secretGUID and castGUID ~= nil then
        if pendingSent[castGUID] == nil then
            pendingOrder[#pendingOrder + 1] = castGUID
            if #pendingOrder > PENDING_MAX then pendingSent[table.remove(pendingOrder, 1)] = nil end
        end
        pendingSent[castGUID] = lastSent
    end
    say("sent: target " .. (secretTarget and "<secret>" or show(target)) .. ", castGUID "
        .. (secretGUID and "<secret>" or "plain") .. ", spellID " .. (secretID and "<secret>" or show(spellID))
        .. ", combat " .. show(combat))
end

-- LibGroupBuffs #130's trial: the one group buff the `landed` procedure tests, chosen before
-- any cast (Codex P2 on #119). A watch, armed by a step, keeps the FIRST cast after Arm that
-- fits it, so a later cast can't replace the result before the step's next poll:
--   trial = true   a cast of the trial buff, by its plain name (either form);
--   trial = false  a cast of anything else (the out-of-combat control).
-- A cast whose spell id is secret can't be told apart: it fills the watch as unidentified,
-- and the procedure asks the owner whether it was the trial buff.
local trial
local watches = {}

local function isTrial(name)
    return trial ~= nil and name ~= nil and (name == trial.grp or name == trial.sngl)
end

local function noteCast(c)
    for _, w in pairs(watches) do
        if not w.got and c.combat == w.combat then
            if c.secretID then
                w.got, w.unidentified = c, true
            elseif isTrial(c.name) == w.trial then
                w.got = c
            end
        end
    end
end

castWatch:SetScript("OnEvent", function(_, event, unit, a2, a3, a4)
    if unit ~= "player" then return end
    if event == "UNIT_SPELLCAST_SENT" then return onSent(a2, a3, a4) end
    local castGUID, spellID = a2, a3
    casts = casts + 1
    -- #52: whether our own cast's spell id stays readable, in and out of combat. A secret is
    -- never compared or named: SpellName is asked only for a plain id.
    local secretID, secretGUID, combat = isSecret(spellID), isSecret(castGUID), combatState()
    -- LibGroupBuffs #130: its SENT, found by a plain castGUID and taken. nil when the castGUID
    -- is secret or no SENT is waiting; false when the waiting ones are other casts'.
    local paired, sent
    if not secretGUID and castGUID ~= nil then
        sent = pendingSent[castGUID]
        if sent then
            paired, pendingSent[castGUID] = true, nil
            for i, g in ipairs(pendingOrder) do
                if g == castGUID then table.remove(pendingOrder, i); break end
            end
        elseif next(pendingSent) ~= nil then
            paired = false
        end
    end
    local name
    if not secretID then
        -- The global GetSpellInfo is gone on Forever; Buffy's adapter (LibGroupBuffs'
        -- API.SpellName) reads C_Spell (Codex, #45).
        local B = buffy()
        local spellName = B and B.API and B.API.SpellName
        local ok, n = Probe:Try("SpellName", spellName, spellID)
        name = ok and n or nil
    end
    lastCast = { id = not secretID and spellID or nil, name = name, secretID = secretID,
                 secretGUID = secretGUID, combat = combat, n = casts, paired = paired,
                 target = sent and sent.target or nil, secretTarget = sent and sent.secretTarget or false }
    local pairing = paired == nil and "unpaired"
        or not paired and "another cast"
        or ("paired, target " .. (sent.secretTarget and "<secret>" or show(sent.target)))
    say("cast #" .. casts .. ": spellID " .. (secretID and "<secret>" or show(spellID)) .. " ("
        .. show(name) .. "), castGUID " .. (secretGUID and "<secret>" or "plain") .. ", combat " .. show(combat)
        .. ", SENT " .. pairing)
    noteCast(lastCast)
end)

-- LibGroupBuffs #130: can our own cast be read as evidence it landed, and on whom? It passes
-- when the spell id, the castGUID and the SENT target are all plain and the SENT pairs with it.
local function evidenceOK(c, wantCombat)
    if not c then return false, "no cast" end
    local ok = c.combat == wantCombat and not c.secretID and not c.secretGUID and c.paired == true
        and not c.secretTarget
    return ok, show(c.name) .. ": spellID " .. (c.secretID and "secret" or "plain") .. ", castGUID "
        .. (c.secretGUID and "secret" or "plain") .. ", SENT "
        .. (c.paired == true and ("paired, target " .. (c.secretTarget and "secret" or "plain"))
            or c.paired == false and "another cast" or "unpaired")
        .. ", combat " .. show(c.combat)
end

local function armWatch(phase, combat, wantTrial)
    watches[phase] = { combat = combat, trial = wantTrial }
    return casts
end

-- A watch's wait: done once it holds a cast. Its detail names the cast, or says it couldn't.
local function watchWait(phase)
    local w = watches[phase]
    if not w then return false, "press Arm first" end
    if not w.got then
        return false, w.trial and ("no " .. show(trial and trial.grp) .. " cast yet") or "no other spell cast yet"
    end
    return true, show(w.got.name), w.unidentified and "unidentified: spell id secret" or "identified by name"
end

local function watchOK(phase)
    local w = watches[phase]
    return evidenceOK(w and w.got, w and w.combat)
end

-- A cast after the step's Arm (or after the step was first polled), optionally in combat.
local function castSince(wantCombat)
    if not armedAt then armedAt = casts end
    if casts > armedAt and lastCast and (wantCombat == nil or lastCast.combat == wantCombat) then
        return true, lastCast.id, lastCast.name, lastCast.secretID, lastCast.combat
    end
    return false, wantCombat and "no cast in combat yet" or "no cast yet"
end

-- ─── #52: the traits tree (who took Power Infusion) ─────────────────────────

-- Classic's ids. Forever re-ids some spells (Mark of the Wild was cast as 1328375 on 70959),
-- so a taken spell also counts as Power Infusion by its name, and the ids the client gives for
-- both names are logged.
local POWER_INFUSION, INNERVATE = 10060, 29166
local PI_NAME = "Power Infusion"

local function spellName(id)
    local B = buffy()
    local f = B and B.API and B.API.SpellName
    local ok, n = Probe:Try("SpellName", f, id)
    return ok and n or nil
end

-- t[k] for a plain table t, else nil. The value may be secret: it is returned as is and never
-- truth-tested here. A truth test (`x and t.k or nil`) on a secret throws on the client, and Lua
-- 5.1 test doubles can't show it (porting guide), so every caller asks isSecret first (Codex, #53).
local function field(t, k)
    if type(t) ~= "table" or isSecret(t) then return nil end
    return t[k]
end

-- The id the client gives for a spell name (C_Spell.GetSpellInfo takes a name too).
local function idForName(name)
    local S = rawget(_G, "C_Spell")
    local ok, info = Probe:Try("C_Spell.GetSpellInfo " .. name, S and S.GetSpellInfo, name)
    if not ok then return nil end
    local id = field(info, "spellID")
    if isSecret(id) then return nil end
    return id
end

-- Walks a talent config's trees: every node, the ones with a rank, and the spell behind each
-- taken entry. Read-only. configID is ours (C_ClassTalents.GetActiveConfigID) or the inspect
-- config. treeIDs default to the config's own (C_Traits.GetConfigInfo); a secret anywhere is
-- counted, never compared.
local lastTraits
local function walkTraits(configID, label, treeIDs)
    local T = rawget(_G, "C_Traits")
    local r = { label = label, config = configID, nodes = 0, ranked = 0, spells = {}, secrets = 0, pi = nil }
    if type(T) ~= "table" then say(label .. ": C_Traits is missing"); lastTraits = r; return r end
    if not treeIDs then
        local ok, info = Probe:Try(label .. " GetConfigInfo", T.GetConfigInfo, configID)
        if ok then
            treeIDs = field(info, "treeIDs")
            if isSecret(treeIDs) then r.secrets = r.secrets + 1; treeIDs = nil end
            local trees = type(treeIDs) == "table" and #treeIDs or nil
            say(label .. ": config " .. show(configID) .. " " .. show(field(info, "name")) .. ", type "
                .. show(field(info, "type")) .. ", trees " .. show(trees))
        end
    end
    if type(treeIDs) ~= "table" or #treeIDs == 0 then
        say(label .. ": no tree for config " .. show(configID)); lastTraits = r; return r
    end
    for _, treeID in ipairs(treeIDs) do
        local okN, nodeIDs = Probe:Try(label .. " GetTreeNodes", T.GetTreeNodes, treeID)
        if not okN or type(nodeIDs) ~= "table" or isSecret(nodeIDs) then nodeIDs = {} end
        for _, nodeID in ipairs(nodeIDs) do
            r.nodes = r.nodes + 1
            local ok, node = Probe:Try(label .. " GetNodeInfo", T.GetNodeInfo, configID, nodeID)
            local rank
            if ok then rank = field(node, "activeRank") end
            if isSecret(rank) then r.secrets = r.secrets + 1
            elseif type(rank) == "number" and rank > 0 then
                r.ranked = r.ranked + 1
                local entryID = field(field(node, "activeEntry"), "entryID")
                local defID, spellID
                if isSecret(entryID) then r.secrets = r.secrets + 1
                else
                    local okE, entry = Probe:Try(label .. " GetEntryInfo", T.GetEntryInfo, configID, entryID)
                    if okE then defID = field(entry, "definitionID") end
                    if isSecret(defID) then r.secrets = r.secrets + 1; defID = nil end
                end
                if defID ~= nil then
                    local okD, def = Probe:Try(label .. " GetDefinitionInfo", T.GetDefinitionInfo, defID)
                    if okD then spellID = field(def, "spellID") end
                end
                if isSecret(spellID) then r.secrets = r.secrets + 1
                elseif type(spellID) == "number" then
                    local name = spellName(spellID)
                    r.spells[#r.spells + 1] = spellID .. "@" .. rank .. (name and ("=" .. name) or "")
                    if spellID == POWER_INFUSION or name == PI_NAME then r.pi = rank; r.piID = spellID end
                end
            end
        end
    end
    say(label .. ": " .. r.nodes .. " nodes, " .. r.ranked .. " with a rank, " .. #r.spells
        .. " spells read, " .. r.secrets .. " secret; Power Infusion " .. (r.pi and ("rank " .. r.pi) or "not taken"))
    if #r.spells > 0 then say(label .. " spells (id@rank=name): " .. table.concat(r.spells, ", ")) end
    lastTraits = r
    return r
end

local function ownTraits()
    local C = rawget(_G, "C_ClassTalents")
    local ok, configID = Probe:Try("GetActiveConfigID", C and C.GetActiveConfigID)
    local known = rawget(_G, "IsPlayerSpell")
    local _, pi = Probe:Try("IsPlayerSpell PI", known, POWER_INFUSION)
    local _, inn = Probe:Try("IsPlayerSpell Innervate", known, INNERVATE)
    local piID, innID = idForName(PI_NAME), idForName("Innervate")
    say("own: Power Infusion known " .. show(pi) .. " (client id by name " .. show(piID) .. "), Innervate known "
        .. show(inn) .. " (client id by name " .. show(innID) .. ")")
    if not ok or isSecret(configID) or configID == nil then say("own: no active config (or a secret one)"); return nil end
    local r = walkTraits(configID, "own")
    r.knowsPI, r.knowsInnervate = pi, inn
    return r
end

-- The inspected player's tree, after INSPECT_READY. The inspect config is
-- Constants.TraitConsts.INSPECT_TRAIT_CONFIG_ID on Retail (-1); the dump doesn't list it.
local function inspectConfigID()
    local C = rawget(_G, "Constants")
    local id = type(C) == "table" and type(C.TraitConsts) == "table" and C.TraitConsts.INSPECT_TRAIT_CONFIG_ID
    return id or -1, id and "Constants" or "assumed -1"
end

-- The inspect request and its reply (Codex, #53). INSPECT_READY carries the inspected GUID, and
-- any addon's NotifyInspect fires it, so only the reply for the GUID we asked about counts. Its
-- tree is read in the event handler itself, before a later inspect can replace the client's
-- cached one. The GUID is another player's: it's kept for the match, logged only as a shape.
local inspectWant, inspectGot

local function inspectTraits(guid)
    local id, source = inspectConfigID()
    say("inspect: config " .. show(id) .. " (" .. source .. ")")
    -- The specialization is asked of "target" only while the target is still that player.
    local okG, targetGUID = Probe:Try("UnitGUID target", rawget(_G, "UnitGUID"), "target")
    if okG and not isSecret(targetGUID) and targetGUID == guid then
        local _, specID = Probe:Try("GetInspectSpecialization", rawget(_G, "GetInspectSpecialization"), "target")
        say("inspect: GetInspectSpecialization(target) " .. show(specID))
    else
        say("inspect: the target changed since the request; specialization not asked")
    end
    return walkTraits(id, "inspect")
end

local inspectWatch = CreateFrame("Frame")
Probe:RegisterEvents(inspectWatch, { "INSPECT_READY" })
inspectWatch:SetScript("OnEvent", function(_, _, guid)
    if not inspectWant or inspectGot then return end
    if isSecret(guid) or guid ~= inspectWant then
        say("inspect: a reply for another player (" .. Probe.Shape(guid) .. "), ignored")
        return
    end
    inspectGot = inspectTraits(guid)
end)

-- The Inspect button: the target's GUID is the request. No target (or a secret GUID) fails the
-- step, which stays for Retry or Skip.
local function requestInspect()
    local ok, guid = Probe:Try("UnitGUID target", rawget(_G, "UnitGUID"), "target")
    if not ok or isSecret(guid) or guid == nil then error("no target to inspect (or its GUID is secret)", 0) end
    inspectWant, inspectGot = guid, nil
    say("inspect: requested for the target (" .. Probe.Shape(guid) .. ")")
    local okN = Probe:Try("NotifyInspect", rawget(_G, "NotifyInspect"), "target")
    return okN
end

-- ─── commands ───────────────────────────────────────────────────────────────

Probe:Command("state", function() stateOK(state()) end, "client, Buffy and the running library copies")
Probe:Command("spells", function() spells() end, "Buffy's spell report and its counts")
Probe:Command("talents", function() ownTraits() end, "your talents through the traits system (#52)")
Probe:Command("clear", function() Probe:ClearLog(); say("log cleared") end, "empty the saved log")

-- ─── auras: why a buff the player can see reads MISS (2026-12-14, BRS screenshot) ───
-- One sample, every party member: the client's secrecy and restriction states, then for each
-- Buffy buff the raw reads (index walk, by name, range by the group spell) beside the engine's
-- own answer and where it came from (live / remembered / expired). Every touch of client data
-- is inside a pcall, and a secret is reported as such, never compared.
local function plain(ok, v)
    if not ok then return "THREW" end
    if isSecret(v) then return "<secret>" end
    return show(v)
end

local function walkFor(unit, names)
    local C = rawget(_G, "C_UnitAuras")
    local get = C and (C.GetAuraDataByIndex or C.GetBuffDataByIndex)
    if not get then return "no index API" end
    local ok, res = pcall(function()
        local n, hit = 0, nil
        for i = 1, 40 do
            local a = get(unit, i, "HELPFUL")
            if not a then break end
            n = n + 1
            for _, nm in ipairs(names) do
                if nm and a.name == nm then hit = nm .. " " .. math.floor((a.expirationTime or 0) - GetTime()) .. "s" end
            end
        end
        return n .. " auras" .. (hit and (", " .. hit) or ", none of ours")
    end)
    return ok and res or "THREW"
end

-- The engine's cache record for a unit and buff, read without touching it: "none", "missing",
-- or the time left on the remembered aura, with its spell and the record's age.
local function cachedFor(B, unit, id)
    local okK, key = pcall(B.API.UnitKey, unit)
    if not okK or key == nil or isSecret(key) then return "no key" end
    local rec = B.engine.cache and B.engine.cache[key] and B.engine.cache[key][id]
    if not rec then return "none" end
    local age = rec.stamp and (math.floor(GetTime() - rec.stamp) .. "s old") or "age ?"
    if rec.missing then return "missing (" .. age .. ")" end
    local left = (rec.exp or 0) == 0 and "permanent" or (math.floor(rec.exp - GetTime()) .. "s left")
    return show(rec.spell) .. " " .. left .. " (" .. age .. ")"
end

local function auraSample()
    local B = buffy()
    if not (B and B.engine and B.class) then say("auras: no Buffy engine"); return end
    local Cs, Cr = rawget(_G, "C_Secrets"), rawget(_G, "C_RestrictedActions")
    local parts = { "combat=" .. show(combatState()) }
    if Cs then
        parts[#parts + 1] = "aurasSecret=" .. plain(pcall(Cs.ShouldAurasBeSecret))
        parts[#parts + 1] = "restrictions=" .. plain(pcall(Cs.HasSecretRestrictions))
    end
    local E = rawget(_G, "Enum")
    if Cr and E and type(E.AddOnRestrictionType) == "table" then
        for name, value in pairs(E.AddOnRestrictionType) do
            local ok, active = pcall(Cr.IsAddOnRestrictionActive, value)
            if not ok or active ~= false then parts[#parts + 1] = name .. "=" .. plain(ok, active) end
        end
    end
    local okI, iname, itype, _, _, _, _, _, instID = pcall(GetInstanceInfo)
    parts[#parts + 1] = "instance=" .. (okI and (show(iname) .. "/" .. show(itype) .. "/" .. show(instID)) or "THREW")
    say("AURAS " .. table.concat(parts, " "))
    local units = { "player" }
    for i = 1, math.min(GetNumGroupMembers() - 1, 4) do units[#units + 1] = "party" .. i end
    for _, unit in ipairs(units) do
        local okN, uname = pcall(UnitName, unit)
        for _, def in ipairs(B.engine.defs or {}) do
            local names = def.names or { def.sngl, def.grp }
            local C = rawget(_G, "C_UnitAuras")
            local byName = "-"
            if C and C.GetAuraDataBySpellName and def.grp then
                local ok, a = pcall(C.GetAuraDataBySpellName, unit, def.grp, "HELPFUL")
                byName = not ok and "THREW" or isSecret(a) and "<secret>" or (a and "found" or "nil")
            end
            local range = def.grp and plain(pcall(C_Spell.IsSpellInRange, def.grp, unit)) or "-"
            -- Read-only (Codex P3 on #118): the engine's remembered record as it stands, and the
            -- library's raw read (API.ReadBuff, no pass: no cache write, no duration learned).
            -- Never BuffRem, which would overwrite the record under investigation.
            local okR, rst, rrem = pcall(B.API.ReadBuff, unit, names)
            local read = okR and (show(rst) .. (rst == "HAS" and (" " .. math.floor(rrem or 0) .. "s") or "")) or "THREW"
            say("  " .. unit .. " " .. plain(okN, uname) .. " " .. def.id .. ": walk " .. walkFor(unit, names)
                .. "; byName(grp) " .. byName .. "; range(grp) " .. range .. "; lib.ReadBuff " .. read
                .. "; cached " .. cachedFor(B, unit, def.id)
                .. "; names " .. show(names[1]) .. " | " .. show(names[2]))
        end
    end
end
Probe:Command("auras", auraSample, "why a buff reads MISS: secrecy, restrictions, raw reads and the engine's answer, per member")

-- ─── the procedure ──────────────────────────────────────────────────────────

Probe:Steps("pin", {
    rev = 3,                                   -- 2: a failing /buffy command fails its step; 3: no Lua-error ask
    title = "Buffy on its library pin (#35)",
    { text = "Out of combat, on a Priest, Druid or Mage. Type /console scriptErrors 1 once, then press Next." },
    { text = "Reading the versions: client, Buffy, and the LibGroupBuffs and LibGlass copies running.",
      auto = true,
      run = function()
          local s = state()
          if type(BuffyProbeDB) == "table" then BuffyProbeDB.firstClass = s.class end
          return s.build, s.buffy, s.class, s.gb, s.glass
      end,
      check = function() return stateOK() end },
    -- No "any Lua error?" question: the session reads Bugsy's SavedVariables (!Bugsy.lua) after
    -- the run, which is what Bugsy is for (rev 3; rev 1 asked, and its "No" was ambiguous).
    { text = "Run /buffy help. It prints in chat and ends with the spell list.", button = "Run /buffy help",
      screenshot = "buffy help",
      run = function() local ok = buffyCmd("help"); local r = spells(); return ok, r and r.unresolved, r and r.unknown end,
      check = function()
          local ok, detail = spellsOK(spells())
          return ok, detail
      end },
    { text = "Open the window.", button = "Open", run = function() return buffyCmd("show") end },
    { text = "Drag the window somewhere else, minimize it, then restore it. All normal?", ask = true,
      screenshot = "window moved and restored" },
    { text = "Show the 5-member preview.", button = "/buffy test 5", screenshot = "preview 5",
      run = function() return buffyCmd("test 5") end,
      check = function() local B = buffy(); return B and B.previewActive == true, "preview " .. show(B and B.previewActive) end },
    { text = "Show the 8-member preview.", button = "/buffy test 8", screenshot = "preview 8",
      run = function() return buffyCmd("test 8") end },
    { text = "Rows, icons and timers look as before?", ask = true },
    -- The shot is taken as the step completes, so the flipped layout must still be up then (rev 1
    -- asked to switch back in the same step, and its shot showed the original growth).
    { text = "In /buffy config, switch Window growth to the other direction and close the config. "
          .. "Do the rows grow the other way? (Leave it flipped for the screenshot.)", ask = true,
      screenshot = "growth flipped" },
    { text = "Switch Window growth back in /buffy config, then press Next." },
    { text = "End the preview.", button = "/buffy test off",
      run = function() return buffyCmd("test off") end,
      check = function() local B = buffy(); return B and not B.previewActive, "preview " .. show(B and B.previewActive) end },
    { text = "Get ready to cast: someone in your group (or you alone) should be missing one of your buffs. "
          .. "Press Arm, then click that buff's button in Buffy's window.", button = "Arm",
      run = function() armedAt = casts; return casts end },
    { text = "Click a buff button in Buffy's window now.", timeout = 180,
      wait = function()
          if not armedAt then armedAt = casts end
          if casts > armedAt then return true, lastCast and lastCast.id, lastCast and lastCast.name end
          return false, "no cast yet"
      end },
    { text = "Did it land on the member you clicked (or on you, if it was yours)?", ask = true },
    { text = "Hover a buff row so its tooltip shows, and type /fp shot tooltip without moving the mouse. "
          .. "Tooltip and timer colours right (green over 50%, yellow 10-50%, red under 10%)?", ask = true },
    { text = "With the window open, enter combat (a training dummy or a mob).", timeout = 600,
      wait = function() if combatState() then return true end; return false, "not in combat yet" end },
    { text = "In combat: try close and minimize. Do they behave as before (no blocked-action error)?",
      ask = true },
    { text = "Leave combat.", timeout = 600,
      wait = function() if not combatState() then return true end; return false, "still in combat" end },
    { text = "Out of combat, the window settled (no stuck rows, no error)?", ask = true,
      screenshot = "after combat" },
    { text = "Optional, skip if you can't today: in a battleground, are the ? marks like on r33?",
      ask = true, screenshot = "battleground" },
    { text = "Open a vendor (a reagent vendor if you have one).", event = "MERCHANT_SHOW" },
    { text = "Restock and the reagent footer behave as in beta1?", ask = true, screenshot = "vendor" },
    { text = "Log out, then log in on another supported class (Druid or Mage if you were a Priest). "
          .. "The procedure comes back after the login. Then press Next." },
    { text = "Reading the spell report on this class.", auto = true,
      run = function()
          local r = spells()
          local s = state()
          return s.class, r and r.unresolved, r and r.unknown
      end,
      check = function()
          local r = spells()
          local first = type(BuffyProbeDB) == "table" and BuffyProbeDB.firstClass
          local ok, detail = spellsOK(r)
          return ok and r.class ~= first, detail .. ", first class " .. show(first, true)
      end },
    { text = "Type /reload (or press Reload now) to save the results.", reload = true },
})

-- ─── #52: what a cooldown pane can read ────────────────────────────────────
-- Addon messages in combat and in instances are not asked: delivery in combat was measured on
-- 70790 (porting guide, PARTY/RAID), and the owner reports addon messaging working in instances
-- since 2026-11-04.

Probe:Steps("cd", {
    rev = 2,                                   -- 2: the inspect reply must be the requested player's
    title = "Cooldown pane: own casts and talents (#52)",
    { text = "Out of combat, ideally on a Priest with Power Infusion or a Druid of 40+. Reading your "
          .. "talents through the traits system.", auto = true,
      run = function()
          local r = ownTraits()
          return r and r.nodes, r and r.ranked, r and #r.spells, r and r.pi
      end,
      check = function()
          local r = lastTraits
          return r ~= nil and r.nodes > 0, "nodes " .. show(r and r.nodes) .. ", ranked " .. show(r and r.ranked)
      end },
    { text = "Press Arm, then cast an instant spell out of combat (a buff is fine).", button = "Arm",
      run = function() armedAt = casts; return casts end },
    { text = "Cast it now, out of combat.", timeout = 180, wait = function() return castSince(false) end,
      check = function()
          return lastCast ~= nil and not lastCast.secretID, "spellID " .. (lastCast and lastCast.secretID and "secret" or "plain")
      end },
    { text = "Enter combat (a training dummy or a mob).", timeout = 600,
      wait = function() if combatState() then return true end; return false, "not in combat yet" end },
    { text = "Press Arm, then cast an instant spell in combat: Power Infusion or Innervate if you have it, "
          .. "otherwise any instant (a buff on yourself is fine).", button = "Arm",
      run = function() armedAt = casts; return casts end },
    { text = "Cast it now, in combat.", timeout = 300, wait = function() return castSince(true) end,
      check = function()
          return lastCast ~= nil and lastCast.combat and not lastCast.secretID,
              "spellID " .. (lastCast and lastCast.secretID and "secret" or "plain") .. " in combat"
      end },
    { text = "Leave combat.", timeout = 600,
      wait = function() if not combatState() then return true end; return false, "still in combat" end },
    { text = "Optional, skip if no one is around: target another player within inspect range, ideally "
          .. "a Priest of 40+ or a Druid, then press Inspect.", button = "Inspect",
      run = requestInspect },
    { text = "Waiting for that player's inspect reply.", timeout = 30,
      wait = function()
          if inspectGot then
              return true, inspectGot.nodes, inspectGot.ranked, #inspectGot.spells, inspectGot.pi
          end
          return false, "no reply for the inspected player yet"
      end },
    { text = "Type /reload (or press Reload now) to save the results.", reload = true },
})

-- ─── LibGroupBuffs #130: our own cast as evidence it landed ─────────────────
-- In Blackrock Spire, Prayer of Shadow Protection cast through Buffy in combat stayed MISS on the
-- whole party, during the fight and after it. The library's fix would count our own successful
-- cast, if the cast events read plain in combat (only out-of-combat readings exist). Each cast
-- logs the SENT target and the SUCCEEDED spell id and castGUID, and the aura sample (`/fp bf
-- auras`) runs after the cast in combat and again after the fight.
--
-- The trial reproduces the report only from a remembered MISS (Codex P2 on #119): the control
-- cast out of combat is another spell, and before the pull a party member must read without the
-- trial buff, live, with the engine's record saying missing. A HAS remembered from an earlier
-- cast would make "no MISS" mean nothing.
local function inParty()
    local f = rawget(_G, "IsInGroup")
    if type(f) == "function" and f() then return true end
    return false, "not in a party yet"
end

-- The trial is a group buff the player can cast from Buffy right now (Codex P2 on #119): its
-- group form learned (the engine's hasGroup) and its row shown in the live window, not a
-- preview. A row hidden by its mode (Shadow Protection's Detect, with nobody buffed) never
-- fills the engine's cache, so the baseline would wait forever. Prayer of Shadow Protection
-- when its row is shown, else the first such row. A wait: it polls until one is shown, and
-- logs the choice only when it changes.
local function shownGroupBuffs(B)
    local shown, ui = {}, B and B.ui
    if not (ui and ui.rows) then return shown end
    if (ui.IsPreview and ui:IsPreview()) or not (ui.IsVisible and ui:IsVisible()) then return shown end
    for _, r in ipairs(ui.rows) do
        local d = r._active and r._def
        if d and d.grp and d.hasGroup == true and not shown[d.id] then
            shown[d.id] = d
            shown[#shown + 1] = d
        end
    end
    return shown
end

local function chooseTrial()
    local shown = shownGroupBuffs(buffy())
    local pick = shown.shadow or shown[1]
    local was = trial and trial.id
    trial = pick and { id = pick.id, grp = pick.grp, sngl = pick.sngl, names = pick.names or { pick.sngl, pick.grp } }
        or nil
    if (trial and trial.id) ~= was then
        say("landed: trial buff " .. (trial and (show(trial.grp) .. " / " .. show(trial.sngl) .. " (" .. trial.id .. ")")
            or "none: no learned group buff has a row in Buffy's window"))
    end
    if not trial then return false, "no learned group buff has a row in Buffy's window" end
    return true, trial.grp
end
-- The baseline before the pull: the party members who read without the trial buff, live, and
-- whom the engine remembers as missing it.
local baseline
local function trialMissing()
    local B = buffy()
    if not (B and B.engine and trial) then return false, "no trial buff chosen" end
    if combatState() then return false, "in combat: the baseline is read out of combat" end
    local missing = {}
    for i = 1, math.min((GetNumGroupMembers() or 0) - 1, 4) do
        local unit = "party" .. i
        local okR, st = pcall(B.API.ReadBuff, unit, trial.names)
        local okK, key = pcall(B.API.UnitKey, unit)
        local rec = okK and key ~= nil and not isSecret(key) and B.engine.cache and B.engine.cache[key]
            and B.engine.cache[key][trial.id]
        if okR and st == "NONE" and rec and rec.missing then missing[#missing + 1] = unit end
    end
    if #missing == 0 then
        return false, "nobody in the party reads without " .. show(trial.grp) .. " with Buffy remembering it"
    end
    baseline = missing
    return true, #missing, table.concat(missing, " ")
end

Probe:Steps("landed", {
    rev = 3,                                   -- 2: the trial buff chosen first, another spell as the
                                               -- control, a missing baseline before the pull (Codex on #119)
                                               -- 3: the trial is a learned group buff with a shown row; the
                                               -- confirmation only for an unidentified cast (Codex on #119)
    title = "Our own cast as evidence it landed (LibGroupBuffs #130)",
    { text = "Join a party (a dungeon is best), on a character with a group buff in Buffy's window: a "
          .. "Priest's Prayer of Shadow Protection reproduces the report.", timeout = 900,
      wait = inParty },
    { text = "Open Buffy's window. The trial buff is a group buff you know whose row the window shows: "
          .. "Prayer of Shadow Protection when its row is there, otherwise the first one. To reproduce the "
          .. "report, set Shadow Protection to show always (Buffy's buffs page) first: by default its row "
          .. "hides while nobody has it.", timeout = 900,
      wait = chooseTrial,
      check = function() return trial ~= nil, "trial " .. show(trial and trial.grp) end },
    { text = "The control, out of combat: press Arm, then cast any other instant spell on a party member "
          .. "(another buff is fine). NOT the trial buff.", button = "Arm",
      run = function() return armWatch("control", false, false) end },
    { text = "Cast it now, out of combat.", timeout = 300, wait = function() return watchWait("control") end,
      check = function() return watchOK("control") end },
    { text = "Out of combat, make sure at least one party member lacks the trial buff (let it run out, or "
          .. "ask them to right-click it off). Buffy's window must show them missing it.", timeout = 1800,
      wait = trialMissing },
    { text = "Reading every member's auras before the pull.", auto = true,
      run = function() auraSample(); return baseline and #baseline or 0 end },
    { text = "Find a fight with the party (any mob). The next step waits for combat.", timeout = 900,
      wait = function() if combatState() then return true end; return false, "not in combat yet" end },
    { text = "Press Arm, then cast the trial buff from Buffy's window, in combat. If only one member "
          .. "lacks it, Buffy may cast the single form: that counts.", button = "Arm",
      run = function() return armWatch("trial", true, true) end },
    { text = "Cast it now, in combat.", timeout = 300, wait = function() return watchWait("trial") end,
      check = function() return watchOK("trial") end },
    { text = "Still in combat: reading every member's auras.", auto = true,
      run = function() auraSample(); return combatState() end },
    { text = "The probe couldn't read that cast's spell id. Since you pressed Arm, was the trial buff the "
          .. "only spell you cast?", ask = true,
      when = function()
          local w = watches.trial
          return w ~= nil and w.unidentified == true, "the cast was identified by name"
      end },
    { text = "Does Buffy's window show the trial buff as missing on anyone you just buffed?", ask = true,
      screenshot = "in combat after the cast" },
    { text = "Finish the fight. The next step waits for combat to end.", timeout = 900,
      wait = function() if not combatState() then return true end; return false, "still in combat" end },
    { text = "Out of combat again: reading every member's auras.", auto = true,
      run = function() auraSample(); return combatState() end },
    { text = "Does Buffy's window still show the trial buff as missing on anyone who has it?", ask = true,
      screenshot = "after the fight" },
    { text = "Type /reload (or press Reload now) to save the results.", reload = true },
})
-- ─── #116: the settings pages, step 1 (navigation and the Window page) ─────
-- Which Settings page is shown, by Buffy's own category names (nil when it isn't Buffy's).
local function settingsPage()
    local panel = rawget(_G, "SettingsPanel")
    local B = buffy()
    if type(panel) ~= "table" or not panel:IsShown() then return nil, "Options closed" end
    if not (B and B.Options and type(panel.GetCurrentCategory) == "function") then return nil, "no Buffy.Options" end
    local ok, current = Probe:Try("current category", panel.GetCurrentCategory, panel)
    if not ok then return nil, "unreadable" end
    for name, cat in pairs(B.Options.categories) do
        if cat == current then return name, name end
    end
    return nil, "another page"
end

Probe:Steps("settings", {
    rev = 4,                                   -- 2: the UI scale is applied (it waits for Apply too)
                                               -- 3: Use UI Scale is noted and restored too (Codex on #117)
                                               -- 4: Buffy opens on the overview; Casting & Reagents (#116 step 3)
    title = "Buffy's settings pages, step 1 (#116)",
    { text = "Out of combat. Open Esc > Options > Graphics and change one setting that waits for Apply "
          .. "(any slider), without pressing Apply. Then press Next." },
    { text = "In the same window, open AddOns > Buffy. Does it show the overview (\"Where settings are "
          .. "saved\", \"Test window\"), not a blank page?", ask = true, screenshot = "buffy parent" },
    { text = "Click your class's buffs page, then Casting & Reagents, then Window, then Buffy again. Does "
          .. "each show its page, never a blank one?",
      ask = true, screenshot = "window page" },
    { text = "With Options still open, press Run: it runs /buffy config.", button = "Run /buffy config",
      run = function() local ok = buffyCmd("config"); return ok, (settingsPage()) end,
      check = function()
          local page, detail = settingsPage()
          return page == "Buffs", "page " .. show(detail, true)
      end },
    { text = "Back on Graphics: is your change still pending (the value changed, Apply still lit)?",
      ask = true, screenshot = "graphics still pending" },
    { text = "Optional, skip without Glass UI: open AddOns > Glass UI and click Buffy's Settings button. "
          .. "Buffy's Buffs page shows, and the graphics change is still pending?", ask = true,
      screenshot = "glass ui button" },
    { text = "Done with the pending change: set your graphics setting back (or press Close and discard "
          .. "it), and reopen Esc > Options. Then press Next." },
    { text = "Open Buffy > Window. Open the Member list dropdown, pick Left, then Automatic again. "
          .. "Same with Window growth. Do they open, show the choices and keep the pick?", ask = true },
    { text = "Click the Scale arrows: 5% a click? The Opacity arrows: 1% a click, and the picture's "
          .. "background follows? (Greyed instead if Buffy follows Glass UI.) Put them back after.",
      ask = true, screenshot = "sliders" },
    { text = "Click 8 groups under Window preview. Does the picture show 8 groups, in your window's "
          .. "colours, with the reagent footer?", ask = true, screenshot = "preview 8 groups" },
    { text = "Optional: in Graphics, turn on Use UI Scale if it's off, move UI Scale well up and press "
          .. "Apply (UI Scale waits for Apply, like any graphics setting). First note both: whether Use UI "
          .. "Scale is on, and the UI Scale value.",
      ask = true },
    { text = "Is the larger scale applied (the whole UI bigger)? Then open Buffy > Window: does the page "
          .. "fit (two columns, or the picture under the controls, nothing past the edges)?", ask = true,
      screenshot = "large ui scale" },
    { text = "If you changed the scale: set UI Scale back to its old value, turn Use UI Scale back off if it "
          .. "was off, and press Apply (skipped the scale change? nothing to undo). Then close Options and "
          .. "enter combat (a training dummy or a mob).", timeout = 600,
      wait = function() if combatState() then return true end; return false, "not in combat yet" end },
    { text = "In combat: open Esc > Options > AddOns > Buffy > Window. Does it open normally?", ask = true },
    { text = "Leave combat.", timeout = 600,
      wait = function() if not combatState() then return true end; return false, "still in combat" end },
    { text = "Type /reload (or press Reload now) to save the results.", reload = true },
})

-- The Window page's look after the polish (the mockups on #117): what only the eye can judge.
Probe:Steps("look", {
    rev = 3,                                   -- 3: the class's buffs page, not "Buffs" (#116 steps 2-3)
    title = "Buffy's Window page, the polished look (#117)",
    { text = "Out of combat. Open Esc > Options > AddOns > Buffy > Window. Is the page darker behind "
          .. "the text, with each section's rows in a bordered panel split by faint lines?", ask = true,
      screenshot = "window panels" },
    { text = "Is there no scroll bar on the right (the whole page fits)?", ask = true },
    { text = "The picture of the window: rounded rows with a shine like the real window's, boxed - and "
          .. "x buttons in its header, and in its footer the reagents your window counts, with the "
          .. "same counts as the window (or a sample if your window has no footer yet)?", ask = true,
      screenshot = "preview look" },
    { text = "Is the picture's frame a soft rounded rim like the real Buffy window's, not a bright "
          .. "square outline?", ask = true },
    { text = "Are \"5 groups\" and \"8 groups\" the same size as the labels on the left (Show while "
          .. "solo, Member list)?", ask = true },
    { text = "Following Glass UI only (else skip): does the Opacity row show a lock and \"Managed by "
          .. "Glass UI\", and its tooltip say how to set it here?", ask = true },
    { text = "Click 8 groups. Does the picture grow to 8 with no scroll bar while the whole page "
          .. "still fits (a bar only if something is cut off at the bottom)?", ask = true,
      screenshot = "preview 8 look" },
    { text = "Open your class's buffs page (\"Priest buffs\", ...), then Casting & Reagents. Are both "
          .. "readable, with a scroll bar only when the page is longer than the window?", ask = true },
    { text = "Type /reload (or press Reload now) to save the results.", reload = true },
})

-- ─── #116 step 2: the overview, the class sheet and the instance picker ────
-- The instance steps are for a Priest or a Mage; a Druid has no buff with instances and skips them.
Probe:Steps("buffs", {
    rev = 4,                                   -- 2: no test buttons; Save checked with a real change (Codex on #118)
                                               -- 3: the test buttons are back, above Options (LibGroupBuffs r46, #131)
                                               -- 4: Casting & Reagents in the navigation; no More settings (#116 step 3)
    title = "Buffy's settings pages, step 2 (#116)",
    { text = "Out of combat. Open Esc > Options > Graphics and change one setting that waits for Apply "
          .. "(any slider), without pressing Apply. Then press Next." },
    { text = "In the same window, open AddOns > Buffy. Does it show the overview (\"Where settings are "
          .. "saved\", \"Test window\", \"Commands and clicks\"), not a blank page?", ask = true,
      screenshot = "overview" },
    { text = "Under Test window, press Show 8 groups. Does Buffy's window show with 8 sample groups, "
          .. "on top of Options (not hidden behind it)?", ask = true, screenshot = "test window over Options" },
    { text = "Press End test window. Does the sample window go away (or back to your live window), and "
          .. "does the End test window button grey out?", ask = true },
    { text = "Under Buffy, is the next page named for your class (\"Priest buffs\", \"Mage buffs\", ...)? "
          .. "Click it, then Casting & Reagents, then Window, then Buffy again: does each show its own "
          .. "page, never a blank one?",
      ask = true },
    { text = "With Options still open, press Run: it runs /buffy config.", button = "Run /buffy config",
      run = function() local ok = buffyCmd("config"); return ok, (settingsPage()) end,
      check = function()
          local page, detail = settingsPage()
          return page == "Buffs", "page " .. show(detail, true)
      end },
    { text = "Back on Graphics: is your change still pending (the value changed, Apply still lit)?",
      ask = true },
    { text = "Done with the pending change: set your graphics setting back (or press Close and discard "
          .. "it), and reopen Esc > Options > AddOns > Buffy. Then press Next." },
    { text = "Open your class's buffs page. Tracked buffs with their icons and Track boxes, a panel for "
          .. "each buff that only matters sometimes (or Thorns' targets on a Druid), and the pets at the "
          .. "bottom, with no casting or restock rows (those are on Casting & Reagents): all there and readable?", ask = true, screenshot = "class sheet" },
    { text = "Priest or Mage (a Druid skips this): set a buff's \"Appears\" to \"In selected instances\". "
          .. "Do \"N raids and M dungeons selected\" and an \"Edit instances\" button appear? Click it: "
          .. "does a list open with the spell's name, a count, Raids and Dungeons side by side?",
      ask = true, screenshot = "instance picker" },
    { text = "In the list: type \"strat\" in the search box, then clear it; click Raids, Dungeons, "
          .. "Selected, All. Does the list follow each time? Hover an instance: a note about it?",
      ask = true },
    { text = "Tick or untick one instance, then click in the list's search box and press Escape. Does "
          .. "only the list close (Options stays open), with the raids and dungeons count unchanged?",
      ask = true },
    { text = "Note the raids and dungeons count under the buff. Edit instances again, tick or untick one "
          .. "instance, and press Save. Does the count under the buff change by one?", ask = true },
    { text = "Edit instances again: is your change still there (the instance ticked or unticked as you "
          .. "left it)? Then press \"Use recommended\" and Save. Does the count go back to the "
          .. "recommended choice?", ask = true, screenshot = "picker after save" },
    { text = "Close Options and enter combat (a training dummy or a mob).", timeout = 600,
      wait = function() if combatState() then return true end; return false, "not in combat yet" end },
    { text = "In combat: open Esc > Options > AddOns > Buffy. Does the overview open normally? Then "
          .. "(Priest or Mage) open your class's buffs page, Edit instances, and press its Cancel: does "
          .. "only the list close, with no error?", ask = true },
    { text = "Leave combat.", timeout = 600,
      wait = function() if not combatState() then return true end; return false, "still in combat" end },
    { text = "Type /reload (or press Reload now) to save the results.", reload = true },
})

-- ─── #116 step 3: the Casting & Reagents page ──────────────────────────────
-- The tester changes the casting settings on the page by hand; the probe only reads them. It
-- notes them at the start and the last step waits until they're all back (Codex F5 on step 3:
-- an auto-buy left on would spend money at the next vendor). The start is kept in BuffyProbeDB,
-- so a /reload mid-procedure (the procedure resumes) doesn't lose it (Codex on #125).
local CASTING_KEYS = { "groupMode", "groupMinCount", "buffDuration" }

local function castingKeys(B)
    local keys = { unpack(CASTING_KEYS) }
    local restock = B and B.class and B.class.restock
    if restock then keys[#keys + 1] = restock.enabledKey; keys[#keys + 1] = restock.targetKey end
    return keys
end

local function noteCastingStart()
    local B = buffy()
    if not (B and type(B.Get) == "function") then return false, "no Buffy" end
    if type(BuffyProbeDB) ~= "table" then return false, "no BuffyProbeDB" end
    local start = {}
    local out = {}
    for _, key in ipairs(castingKeys(B)) do
        start[key] = B.Get(key)
        out[#out + 1] = key .. "=" .. tostring(start[key])
    end
    BuffyProbeDB.castingStart = start
    return true, table.concat(out, " ")
end

-- What still differs from the start; true once nothing does. Without a noted start it never
-- passes: the step then ends as a FAIL (its timeout, or Done through its check).
local function castingRestored()
    local B = buffy()
    local castingStart = type(BuffyProbeDB) == "table" and BuffyProbeDB.castingStart
    if type(castingStart) ~= "table" then
        return false, "the start wasn't noted: put them back by hand; this step records a FAIL"
    end
    local differ = {}
    for _, key in ipairs(castingKeys(B)) do
        local now, was = B.Get(key), castingStart[key]
        if now ~= was then differ[#differ + 1] = key .. " is " .. tostring(now) .. ", was " .. tostring(was) end
    end
    if #differ == 0 then return true, "all back as at the start" end
    return false, table.concat(differ, "; ")
end

Probe:Steps("casting", {
    rev = 3,                                   -- 2: the start kept across /reload; Done checks it (Codex on #125)
                                               -- 3: each yes/no step ends on its question
    title = "Buffy's settings pages, step 3: Casting & Reagents (#116)",
    { text = "Out of combat, on a Priest, Mage or Druid. Open Esc > Options > AddOns > Buffy and click "
          .. "\"Casting & Reagents\". Is it listed between your class's buffs page and Window?",
      ask = true, check = noteCastingStart, screenshot = "casting page" },
    { text = "Left: \"Left-click in a group\", three choices with a line each naming your reagent (a "
          .. "candle, Arcane Powder or a Gift reagent), one chosen. Right: \"Example clicks\", your buff "
          .. "with its icon. Below both: \"Vendor restocking\". All there and readable, nothing cut off?",
      ask = true },
    { text = "Choose \"Group buff at a set minimum\". Does \"Members who must need it\" appear at once, and "
          .. "do the examples change to a single buff below the number and the group buff from it?",
      ask = true, screenshot = "minimum",
      check = function()
          local B = buffy()
          return B and B.Get("groupMode") == "min", "groupMode " .. tostring(B and B.Get("groupMode"))
      end },
    { text = "Move the member count to 1, then to 40 (its arrows, or drag). Do the examples follow each "
          .. "time (\"Nobody needs it\" at 1, \"40 or more need it\" at 40)?", ask = true },
    { text = "Hover \"Group buff at a set minimum\": does a tooltip say who counts as needing the buff?",
      ask = true },
    { text = "Choose \"Single buffs only\". Do the member count and \"Skip unnecessary group recasts\" go "
          .. "away, the examples say \"Always\" with your single buff, and the note about combat stay?",
      ask = true, screenshot = "single only" },
    { text = "Choose \"Prefer the group buff\" and tick \"Skip unnecessary group recasts\". Does \"When "
          .. "nobody needs it - nothing to cast\" appear in the examples? Hover Skip: does its tooltip "
          .. "explain it?", ask = true },
    { text = "Nothing is bought here: buying only happens when you open a vendor. Under Vendor "
          .. "restocking, tick the buy box. Does the target appear at once? Untick it: does it go away?",
      ask = true, screenshot = "restocking" },
    { text = "Optional, skip unless you're in a group with someone who can take your group buff, and you "
          .. "know the group spell: on this page choose \"Prefer the group buff\", close Options and "
          .. "enter combat.", timeout = 600,
      wait = function() if combatState() then return true end; return false, "not in combat yet" end },
    { text = "In combat: open the Casting & Reagents page and choose \"Single buffs only\". Does it take "
          .. "the choice with no error?", ask = true,
      check = function() return combatState(), combatState() and "in combat" or "not in combat" end },
    { text = "Leave combat.", timeout = 600,
      wait = function() if not combatState() then return true end; return false, "still in combat" end },
    { text = "After the fight: left-click your group buff's row on someone who needs it. Did it cast the "
          .. "single buff, with no reagent spent?", ask = true },
    { text = "Put every setting on this page back as it was at the start: the choice, the member count, "
          .. "Skip, the buy box and the target. This step goes on once they all match what the probe "
          .. "noted; until then it lists what still differs.", timeout = 600, wait = castingRestored,
      check = castingRestored },
    { text = "Type /reload (or press Reload now) to save the results.", reload = true },
})

-- ─── #121: the game's Escape after Buffy's settings ─────────────────────────
-- The picker no longer registers with the game menu's Escape: a registration tainted every
-- Escape after it (SpellStopCasting, SpellStopTargeting, ClearTarget forbidden). Checked on a
-- Priest or a Mage, the classes with an instance picker. Bugsy is read after the run: no
-- Buffy-named forbidden or blocked action is part of the pass.

-- The class buffs page's picker, once the page is built; nil before.
local function buffsPicker()
    local B = buffy()
    local page = B and B.Options and B.Options.pages and B.Options.pages.Buffs
    return page and page.picker
end

-- Watches the picker open and close while in combat (Codex P2 on #122): the step completes only
-- once it has seen both, so the in-combat answer can't rest on the page alone. `settingsOpen`
-- also asks Options to stay open (the search box's Escape closes the list alone).
local combatWatch = {}
local function watchPickerInCombat(phase, settingsOpen)
    local w = combatWatch[phase] or {}
    combatWatch[phase] = w
    if not combatState() then w.opened = nil; return false, "not in combat" end
    local picker = buffsPicker()
    if not (picker and picker.frame) then return false, "the buffs page isn't built yet" end
    if picker.frame:IsShown() then w.opened = true; return false, "list open" end
    if not w.opened then return false, "open Edit instances" end
    if settingsOpen then
        local panel = rawget(_G, "SettingsPanel")
        if not (type(panel) == "table" and panel:IsShown()) then
            w.opened = nil
            return false, "Options closed with the list: open it again and close only the list"
        end
    end
    return true, "opened and closed in combat"
end

Probe:Steps("escape", {
    rev = 3,                                   -- 2: undo only the trial's tick; the list kept for the
                                               -- combat phase, its actions seen in combat (Codex on #122)
                                               -- 3: the question apart from the undo; the setting to put
                                               -- back said plainly (the owner's run #850)
    title = "Escape after Buffy's settings (#121)",
    { text = "A Priest or a Mage, out of combat. This run starts from a fresh session: press Reload now.",
      reload = true },
    { text = "Open Esc > Options > AddOns > Buffy, then your class's buffs page (don't open Edit "
          .. "instances). Close Options with its Close button. Then press Next." },
    { text = "Start a spell with a cast time (a heal, Frostbolt, ...) and press Escape during the cast. "
          .. "Did the cast stop?", ask = true },
    { text = "Target someone (yourself is fine), close every window, then press Escape. Did your target "
          .. "clear?", ask = true },
    { text = "Open your class's buffs page again. Note how a buff's \"Appears\" was before you began "
          .. "testing (Shadow Protection's default is \"When detected on a group member\"), then set it to "
          .. "\"In selected instances\" and press Edit instances. Tick or untick one instance, click in "
          .. "the list's search box and press Escape. Did only the list close, with Options still "
          .. "open?", ask = true },
    { text = "Edit instances again: is your tick gone (the instance as it was before)? Tick or untick one "
          .. "instance again, click an empty spot of the list (not the search box), and press Escape. "
          .. "Did Options close (or ask about a pending change)?", ask = true },
    { text = "Reopen Options on your class's buffs page and Edit instances: is the instance as it was "
          .. "before (that tick discarded)? Now note one instance's name, tick or untick it, press "
          .. "Save, then close Options with its Close button. Then press Next." },
    { text = "Start a spell with a cast time and press Escape during the cast. Did the cast stop?",
      ask = true, screenshot = "after both exits" },
    { text = "Open your class's buffs page: does the buff show your saved change (the instance count "
          .. "moved by one)?", ask = true },
    { text = "Undo only that change: Edit instances, tick or untick the instance you noted back, and "
          .. "Save. Leave \"Appears\" on \"In selected instances\" for now. Close Options, then press "
          .. "Next." },
    { text = "Now a session where the page is first built in combat: press Reload now.", reload = true },
    { text = "Without opening Options, enter combat (a training dummy or a mob).", timeout = 600,
      wait = function() if combatState() then return true end; return false, "not in combat yet" end },
    { text = "In combat: open Esc > Options > AddOns > Buffy > your class's buffs page, press Edit "
          .. "instances on the buff you set, then press the list's Cancel. The step goes on once the "
          .. "list has opened and closed in combat.", timeout = 600,
      wait = function() return watchPickerInCombat("cancel") end },
    { text = "Still in combat: Edit instances again, click in the list's search box and press Escape. "
          .. "The step goes on once the list has closed with Options still open.", timeout = 600,
      wait = function() return watchPickerInCombat("search", true) end },
    { text = "Did the list open and close normally both times, with no error?", ask = true,
      check = function() return combatState(), combatState() and "in combat" or "out of combat" end },
    { text = "Still in combat: close Options, then start a cast and press Escape. Did the cast stop?",
      ask = true,
      check = function() return combatState(), combatState() and "in combat" or "out of combat" end },
    { text = "Leave combat.", timeout = 600,
      wait = function() if not combatState() then return true end; return false, "still in combat" end },
    { text = "Out of combat: set the buff's \"Appears\" back to how it was before you began testing, "
          .. "the setting you noted at the start (Shadow Protection's default is \"When detected on a "
          .. "group member\"), and close Options. Then press Next." },
    { text = "Type /reload (or press Reload now) to save the results.", reload = true },
})

-- ─── boot ───────────────────────────────────────────────────────────────────

-- ─── restock: what one BuyMerchantItem call does (#130 step 2) ──────────────────────────────
-- Buffy buys each reagent in one call, of up to its whole shortfall. Blizzard's MerchantFrame
-- caps a call at GetMerchantItemMaxStack (MerchantItemButton_BuyMultipleStacks, 71542). This
-- measures, on the class reagent Buffy would buy now: one pack, exactly the vendor's maximum,
-- one pack over it, then Buffy's own restock for a shortfall of more than the maximum. Each
-- purchase records what was asked, what arrived and when, the bag updates, any UI error and
-- the money spent. Buffy's restock is turned off for the probe's own purchases (it would buy
-- at the vendor's opening) and its setting and target are put back at the end.
-- Two reagents in one visit isn't measured: with its highest rank a class buys one reagent
-- (a Priest below rank 2 of Prayer of Fortitude with Shadow Protection's Prayer is the only
-- case, and the owner plays rank 2).
local SETTLE_AFTER, TRIAL_TIMEOUT = 1, 8
local merchantOpen = false
local rtrial                                     -- the purchase being watched
local saidByBuffy = {}
local sayHooked = false                          -- per load: a /reload builds a new Buffy.Say

local function restockOf(B) return B and B.class and B.class.restock end

local function plainNumber(v)
    if isSecret(v) or type(v) ~= "number" then return nil end
    return v
end

local function itemCount(itemID)
    local I = rawget(_G, "C_Item")
    local ok, n = Probe:Try("GetItemCount", I and I.GetItemCount, itemID)
    return ok and plainNumber(n) or nil
end

local function moneyNow()
    local ok, m = Probe:Try("GetMoney", rawget(_G, "GetMoney"))
    return ok and plainNumber(m) or nil
end

-- The bag room counted by the probe, not through the library, to check r49's API.BagRoom
-- (Codex P2 on #141): the empty ordinary slots by scanning for slots that hold nothing (r49
-- uses GetContainerNumFreeSlots), and the room in partial stacks as the stacks found times the
-- stack size, less GetItemCount (r49 sums each stack's own count). The same bags as r49: 0 to
-- NUM_BAG_SLOTS and the reagent bag; an empty slot counts only in an ordinary bag (family 0).
local function bagRoomByHand(itemID, stackSize)
    local C = rawget(_G, "C_Container")
    if not (C and type(stackSize) == "number") then return nil end
    local bags = {}
    for bag = 0, (rawget(_G, "NUM_BAG_SLOTS") or 4) do bags[#bags + 1] = bag end
    local E = rawget(_G, "Enum")
    local reagentBag = E and E.BagIndex and E.BagIndex.ReagentBag
    if reagentBag then bags[#bags + 1] = reagentBag end
    local empty, stacks = 0, 0
    for _, bag in ipairs(bags) do
        local okF, _, family = Probe:Try("GetContainerNumFreeSlots", C.GetContainerNumFreeSlots, bag)
        local ordinary = okF and (family == 0 or family == nil)
        local okS, slots = Probe:Try("GetContainerNumSlots", C.GetContainerNumSlots, bag)
        for slot = 1, (okS and plainNumber(slots) or 0) do
            local okI, entry = Probe:Try("GetContainerItemInfo", C.GetContainerItemInfo, bag, slot)
            if okI and entry == nil then
                if ordinary then empty = empty + 1 end
            elseif okI and type(entry) == "table" and entry.itemID == itemID then
                stacks = stacks + 1
            end
        end
    end
    local count = itemCount(itemID)
    if not count then return nil end
    return stacks * stackSize - count, empty
end

-- The probe changes Buffy's restock box and target; the start is noted once per run and kept
-- in the saved variables, so a /reload keeps it. A start left by a run that was stopped is
-- kept, not overwritten by the probe's own values (Codex on Magely's probe, Magely #109).
local function noteRestockStart()
    local B = buffy()
    local r = restockOf(B)
    if not r then return false, "this class has no restocking" end
    if type(BuffyProbeDB) ~= "table" then return false, "no BuffyProbeDB" end
    local start = BuffyProbeDB.restockStart
    if type(start) ~= "table" or start.class ~= B.classToken then
        start = { class = B.classToken, enabled = B.Get(r.enabledKey), target = B.Get(r.targetKey) }
        BuffyProbeDB.restockStart = start
    end
    return true, r.enabledKey .. "=" .. tostring(start.enabled) .. " " .. r.targetKey .. "=" .. tostring(start.target)
end

local function restockRestored()
    local B = buffy()
    local r = restockOf(B)
    local start = type(BuffyProbeDB) == "table" and BuffyProbeDB.restockStart
    if not r then return false, "no Buffy restock" end
    if type(start) ~= "table" then
        return false, "the start wasn't noted: put the restock box and target back by hand; this step records a FAIL"
    end
    local differ = {}
    if B.Get(r.enabledKey) ~= start.enabled then
        differ[#differ + 1] = r.enabledKey .. " is " .. tostring(B.Get(r.enabledKey)) .. ", was " .. tostring(start.enabled)
    end
    if B.Get(r.targetKey) ~= start.target then
        differ[#differ + 1] = r.targetKey .. " is " .. tostring(B.Get(r.targetKey)) .. ", was " .. tostring(start.target)
    end
    if #differ == 0 then return true, "restocking back as at the start" end
    return false, table.concat(differ, "; ")
end

local function putRestockBack()
    local B = buffy()
    local r = restockOf(B)
    local start = type(BuffyProbeDB) == "table" and BuffyProbeDB.restockStart
    if not (r and type(start) == "table") then return restockRestored() end
    B.SetConfig(r.enabledKey, start.enabled)
    B.SetConfig(r.targetKey, start.target)
    return restockRestored()
end

-- The last step's check: the start is cleared only once the host has checked against it
-- (Codex P2 on #136: clearing it in the run made every good restore a FAIL).
local function finishRestore()
    local ok, detail = restockRestored()
    if ok and type(BuffyProbeDB) == "table" then BuffyProbeDB.restockStart = nil end
    return ok, detail
end

local function restockOff()
    local ok, detail = noteRestockStart()
    if not ok then return false, detail end
    local B = buffy()
    B.SetConfig(restockOf(B).enabledKey, false)
    return true, detail
end

-- The reagent Buffy would buy now, on the open vendor, and what the client says about it.
local function readVendorFacts()
    local B = buffy()
    local r = restockOf(B)
    if not r then return false, "this class has no restocking" end
    local items = r.items()
    local itemID = items[1]
    if not itemID then return false, "no reagent wanted: is the group buff learned and tracked?" end
    if not merchantOpen then return false, "the vendor isn't open" end
    local okN, n = Probe:Try("GetMerchantNumItems", rawget(_G, "GetMerchantNumItems"))
    for index = 1, (okN and plainNumber(n) or 0) do
        local okI, id = Probe:Try("GetMerchantItemID", rawget(_G, "GetMerchantItemID"), index)
        if okI and id == itemID then
            local M, I = rawget(_G, "C_MerchantFrame"), rawget(_G, "C_Item")
            local _, info = Probe:Try("C_MerchantFrame.GetItemInfo", M and M.GetItemInfo, index)
            local _, maxStack = Probe:Try("GetMerchantItemMaxStack", rawget(_G, "GetMerchantItemMaxStack"), index)
            local _, stackSize = Probe:Try("GetItemMaxStackSizeByID", I and I.GetItemMaxStackSizeByID, itemID)
            local _, room = Probe:Try("ItemRoom", B.API and B.API.ItemRoom, itemID)
            -- LibGroupBuffs r49's merchant facts (#144), read beside the client's own: the
            -- library's first in-game check (rev 4).
            local api = B.API or {}
            local _, partial, empty, roomStack = Probe:Try("API.BagRoom", api.BagRoom, itemID)
            local _, apiMax = Probe:Try("API.MerchantItemMaxStack", api.MerchantItemMaxStack, index)
            local _, apiMoney = Probe:Try("API.Money", api.Money)
            local handPartial, handEmpty = bagRoomByHand(itemID, plainNumber(stackSize))
            info = type(info) == "table" and info or {}
            local f = {
                index = index, itemID = itemID, name = r.names[itemID] or tostring(itemID), reagents = #items,
                price = plainNumber(info.price), pack = plainNumber(info.stackCount) or 1,
                available = plainNumber(info.numAvailable), maxStack = plainNumber(maxStack),
                stackSize = plainNumber(stackSize), room = plainNumber(room),
                count = itemCount(itemID), money = moneyNow(), target = B.Get(r.targetKey),
                partial = plainNumber(partial), empty = plainNumber(empty), roomStack = plainNumber(roomStack),
                apiMax = plainNumber(apiMax), apiMoney = plainNumber(apiMoney),
                handPartial = handPartial, handEmpty = handEmpty,
            }
            -- r49 agrees with the client, each against a read that doesn't go through it (Codex P2
            -- on #141): its limit is GetMerchantItemMaxStack's, its stack size the item's, its
            -- parts the probe's own count of the bags, and its gold GetMoney's.
            f.r49 = f.maxStack ~= nil and f.apiMax == f.maxStack and f.stackSize ~= nil
                and f.roomStack == f.stackSize and f.handPartial ~= nil and f.partial == f.handPartial
                and f.handEmpty ~= nil and f.empty == f.handEmpty and f.money ~= nil and f.apiMoney == f.money
            BuffyProbeDB.restockFacts = f
            local each = f.price and f.price / f.pack
            local cost = each and f.maxStack and math.floor(each * (2 * f.maxStack + 2 * f.pack) + 0.5)
            -- A mismatch fails the reading (Codex P2 on #141): a wrong limit can still deliver.
            return f.maxStack ~= nil and f.price ~= nil and f.r49 == true,
                f.name, "index " .. index, "price " .. tostring(f.price) .. " per " .. f.pack,
                "vendor max " .. tostring(f.maxStack), "stacks to " .. tostring(f.stackSize),
                "in bags " .. tostring(f.count), "room " .. tostring(f.room),
                "stock " .. tostring(f.available), "the probe's buys cost about " .. tostring(cost) .. " copper",
                ("r49: BagRoom %s + %s empty x %s (counted: %s + %s empty), MerchantItemMaxStack %s, Money %s: %s"):format(
                    tostring(f.partial), tostring(f.empty), tostring(f.roomStack), tostring(f.handPartial),
                    tostring(f.handEmpty), tostring(f.apiMax), tostring(f.apiMoney),
                    f.r49 and "agrees with the client" or "DIFFERS from the client")
        end
    end
    return false, "this vendor doesn't sell " .. tostring(r.names[itemID] or itemID)
end

-- A failed read leaves no facts behind: a previous run's index must never be bought from
-- (Codex P2 on #136).
local function readVendor()
    local out = { readVendorFacts() }
    if not out[1] and type(BuffyProbeDB) == "table" then BuffyProbeDB.restockFacts = nil end
    return unpack(out, 1, table.maxn(out))
end

-- What stands in the way of buying n now: the item at the index, bag room, money, stock.
-- Any of them would make a short purchase say nothing about the vendor's limit (Codex P2 on #136).
local function buyBlockers(f, n)
    local why = {}
    local okI, id = Probe:Try("GetMerchantItemID", rawget(_G, "GetMerchantItemID"), f.index)
    if not okI or id ~= f.itemID then
        why[#why + 1] = "the vendor's item " .. f.index .. " isn't " .. f.name .. " now: go back to the reading"
        return why
    end
    local M, B = rawget(_G, "C_MerchantFrame"), buffy()
    local _, info = Probe:Try("C_MerchantFrame.GetItemInfo", M and M.GetItemInfo, f.index)
    info = type(info) == "table" and info or {}
    local price, pack, stock = plainNumber(info.price), plainNumber(info.stackCount) or 1, plainNumber(info.numAvailable)
    local _, room = Probe:Try("ItemRoom", B and B.API and B.API.ItemRoom, f.itemID)
    room = plainNumber(room)
    local money = moneyNow()
    local cost = price and math.ceil(price * n / pack)
    if not room or room < n then why[#why + 1] = "bag room " .. tostring(room) .. " for " .. n end
    if not (money and cost) or money < cost then
        why[#why + 1] = "money " .. tostring(money) .. " for a cost of " .. tostring(cost)
    end
    if not stock or (stock >= 0 and stock < n) then why[#why + 1] = "stock " .. tostring(stock) .. " for " .. n end
    return why, room, money, stock
end

local function trialSummary(t)
    return ("%s: asked %s, gained %s, spent %s, room %s, stock %s, all in at %s s, first bag update at %s s, "
        .. "%d bag updates, %d pushes, %d merchant updates, calls %s, errors: %s"):format(t.label, tostring(t.requested),
        tostring(t.gained), tostring(t.spent), tostring(t.room), tostring(t.stock), t.full and ("%.2f"):format(t.full) or "never",
        t.firstBag and ("%.2f"):format(t.firstBag) or "none", t.bagUpdates, t.pushes, t.merchantUpdates,
        t.calls, #t.errors > 0 and table.concat(t.errors, "; ") or "none")
end

local function newTrial(label, requested)
    local f = BuffyProbeDB.restockFacts
    return { label = label, requested = requested, itemID = f.itemID, before = itemCount(f.itemID),
             money0 = moneyNow(), bagUpdates = 0, pushes = 0, merchantUpdates = 0, errors = {}, calls = "" }
end

-- BuyMerchantItem calls, one after the other in the same frame: `quantity(facts)` is a number
-- of items, or a list of them (rev 2: several calls in one visit, as a fixed restock makes).
local function buyTrial(label, quantity)
    return function()
        local f = type(BuffyProbeDB) == "table" and BuffyProbeDB.restockFacts
        if type(f) ~= "table" then return false, "no vendor reading: go back to it" end
        if not merchantOpen then return false, "the vendor isn't open" end
        local q = quantity(f)
        local list = type(q) == "table" and q or { q }
        local n = 0
        for _, each in ipairs(list) do
            if type(each) ~= "number" or each < 1 then return false, "no quantity to buy" end
            n = n + each
        end
        if n < 1 then return false, "no quantity to buy" end
        local why, room, money, stock = buyBlockers(f, n)
        if #why > 0 then
            rtrial = nil
            return false, "not bought: " .. table.concat(why, "; ")
        end
        rtrial = newTrial(label, n)
        rtrial.room, rtrial.stock = room, stock
        rtrial.t0 = GetTime()
        local allOK, errs = true, {}
        for _, each in ipairs(list) do
            local ok, err = Probe:Try("BuyMerchantItem " .. each, rawget(_G, "BuyMerchantItem"), f.index, each)
            if not ok then allOK = false; errs[#errs + 1] = tostring(err) end
        end
        rtrial.callOK = allOK
        return allOK, label, table.concat(list, " + ") .. " = " .. n, #errs > 0 and table.concat(errs, "; ") or nil
    end
end

-- Settles when all of it has arrived (and a second more, for late events), or at the timeout.
local function trialWait()
    local t = rtrial
    if not t then return false, "no purchase is being watched (after a /reload?): go Back and buy again" end
    if not t.t0 then return false, "no purchase yet" end
    local c = itemCount(t.itemID)
    t.gained = c and t.before and (c - t.before)
    local elapsed = GetTime() - t.t0
    if t.gained and t.requested > 0 and t.gained >= t.requested and not t.full then t.full = elapsed end
    if (t.full and elapsed >= t.full + SETTLE_AFTER) or elapsed >= TRIAL_TIMEOUT then
        local m = moneyNow()
        t.spent = m and t.money0 and (t.money0 - m)
        BuffyProbeDB.restockTrials = BuffyProbeDB.restockTrials or {}
        local rec = trialSummary(t)
        table.insert(BuffyProbeDB.restockTrials, rec)
        rtrial = nil
        return true, rec
    end
    return false, ("%s of %s arrived after %.0f s"):format(tostring(t.gained), tostring(t.requested), elapsed)
end

-- Buffy's own restock: a target of the current count plus twice the vendor's maximum and a
-- pack (at most 200, the slider's top), the box on. Armed with the vendor open, so the item at
-- the index, room, money and stock are this vendor's (Codex P2 on #136: a closed vendor has no
-- listing); then the vendor is closed and opened again, and Buffy buys as it opens.
local function armBuffyRestock()
    local B = buffy()
    local r = restockOf(B)
    local f = type(BuffyProbeDB) == "table" and BuffyProbeDB.restockFacts
    if not (r and type(f) == "table" and f.maxStack) then return false, "no vendor reading" end
    if type(BuffyProbeDB.restockStart) ~= "table" then return false, "the start wasn't noted" end
    if not merchantOpen then return false, "open the vendor first: its listing is read while it's open" end
    local count = itemCount(f.itemID) or 0
    local target = math.min(200, count + 2 * f.maxStack + f.pack)
    if target - count <= f.maxStack then
        return false, "already " .. count .. ": a shortfall over the vendor's maximum doesn't fit under 200"
    end
    local why, room, _, stock = buyBlockers(f, target - count)
    if #why > 0 then return false, "not armed: " .. table.concat(why, "; ") end
    B.SetConfig(r.targetKey, target)
    B.SetConfig(r.enabledKey, true)
    rtrial = newTrial("Buffy's restock", 0)
    rtrial.buffy, rtrial.room, rtrial.stock = true, room, stock
    -- A new trial starts with no result: an earlier run's totals must never pass this one's
    -- check, Done on an unsettled wait included (Codex P2 on #138).
    BuffyProbeDB.restockBuffy, BuffyProbeDB.restockSaid = nil, nil
    saidByBuffy = {}
    if not sayHooked and type(B.Say) == "function" then
        sayHooked = true
        hooksecurefunc(B, "Say", function(msg)
            if rtrial and rtrial.buffy and type(msg) == "string" and not isSecret(msg) then
                saidByBuffy[#saidByBuffy + 1] = msg
            end
        end)
    end
    return true, "target " .. target, "in bags " .. count, "shortfall " .. (target - count),
        "vendor max " .. f.maxStack
end

local function buffyRestockWait()
    local t = rtrial
    if t and t.buffy and not t.t0 then return false, "Buffy hasn't bought anything yet" end
    local requested, largest, calls = t and t.requested, t and t.largest, t and t.nCalls
    local ok, detail = trialWait()
    if ok then
        local said = #saidByBuffy > 0 and table.concat(saidByBuffy, " / ") or "nothing"
        BuffyProbeDB.restockSaid = said
        BuffyProbeDB.restockBuffy = { asked = requested, largest = largest, calls = calls, gained = t.gained,
            spent = t.spent }
        return true, detail, "Buffy said: " .. said
    end
    return false, detail
end

local restockWatch = CreateFrame("Frame")
Probe:RegisterEvents(restockWatch, { "MERCHANT_SHOW", "MERCHANT_CLOSED", "MERCHANT_UPDATE",
    "BAG_UPDATE_DELAYED", "ITEM_PUSH", "UI_ERROR_MESSAGE" })
restockWatch:SetScript("OnEvent", function(_, event, a1, a2)
    if event == "MERCHANT_SHOW" then merchantOpen = true; return end
    if event == "MERCHANT_CLOSED" then merchantOpen = false; return end
    local t = rtrial
    if not (t and t.t0) then return end
    if event == "BAG_UPDATE_DELAYED" then
        t.bagUpdates = t.bagUpdates + 1
        t.firstBag = t.firstBag or (GetTime() - t.t0)
    elseif event == "ITEM_PUSH" then t.pushes = t.pushes + 1
    elseif event == "MERCHANT_UPDATE" then t.merchantUpdates = t.merchantUpdates + 1
    elseif event == "UI_ERROR_MESSAGE" then
        t.errors[#t.errors + 1] = (not isSecret(a2) and type(a2) == "string") and a2 or "(unreadable)"
    end
end)

-- Buffy's restock with the fix (#137): its calls asked for more than the vendor's maximum in
-- all (otherwise the trial didn't test the limit: its room and money clamps, Codex P2 on #136),
-- no single call was over the maximum, everything asked arrived, and the gold spent is the
-- listed price of what was asked: items gained some other way can't pass for the purchase
-- (rev 6, from Codex on Magely #114).
local function buffySplitOK()
    local r = type(BuffyProbeDB) == "table" and BuffyProbeDB.restockBuffy
    local f = type(BuffyProbeDB) == "table" and BuffyProbeDB.restockFacts
    local max = type(f) == "table" and f.maxStack
    local price = type(f) == "table" and type(f.price) == "number" and type(f.pack) == "number" and f.pack > 0
        and type(r) == "table" and type(r.asked) == "number" and math.floor(f.price * r.asked / f.pack + 0.5)
    local detail = ("Buffy asked %s in %s calls, the largest %s; %s arrived; the vendor's maximum is %s; "
        .. "spent %s copper, listed %s"):format(tostring(r and r.asked), tostring(r and r.calls),
        tostring(r and r.largest), tostring(r and r.gained), tostring(max), tostring(r and r.spent), tostring(price))
    if type(r) ~= "table" or type(max) ~= "number" or type(r.asked) ~= "number" then return false, detail end
    return r.asked > max and (r.largest or 0) <= max and r.gained == r.asked
        and type(r.spent) == "number" and r.spent == price, detail
end
local function watching(label)
    return function()
        if rtrial and (label == nil or rtrial.label == label) then return true end
        return false, "no purchase was made"
    end
end

-- Every BuyMerchantItem call while a purchase is watched: the probe's, and Buffy's own, whose
-- requests are what the restock trial adds up.
local buyHooked = false
local function hookBuys()
    if buyHooked or type(rawget(_G, "BuyMerchantItem")) ~= "function" then return end
    buyHooked = true
    hooksecurefunc("BuyMerchantItem", function(index, quantity)
        local t = rtrial
        if not t then return end
        local q = plainNumber(quantity) or 0
        t.calls = t.calls .. (t.calls == "" and "" or ", ") .. tostring(index) .. "x" .. tostring(quantity)
        if t.buffy then
            t.requested = t.requested + q
            t.nCalls = (t.nCalls or 0) + 1
            t.largest = math.max(t.largest or 0, q)
            t.t0 = t.t0 or GetTime()
        end
    end)
end
hookBuys()

-- rev 1 (run #892, ACCEPTANCE): one call of 1 or of the maximum (20) delivers in full; one
-- call over the maximum buys nothing ("Internal Bag Error"), Buffy's own restock of 41 too.
-- rev 2 (run #895): calls of 20, 20 and 1 in the same frame all deliver.
-- rev 3: Buffy's own restock with the fix (#137), which splits the shortfall into calls of at
-- most the maximum: armed with the vendor open (its listing is read then), closed, opened again.
-- rev 4 (#130 step 4, run #907): the same on LibGroupBuffs r49 and F.PlanRestock; the vendor's
-- reading also records r49's BagRoom, MerchantItemMaxStack and Money beside the client's own.
-- rev 5: r49's bag room checked against the probe's own count of the bags, and a mismatch fails
-- the reading (Codex P2 on #141).
-- rev 6: Buffy reports the bags' gain ("Restock: N more ... in your bags."), and the split's
-- check also needs the gold spent to equal the listed price (Codex on Magely #114).
Probe:Steps("restock", {
    rev = 6,
    title = "Restocking: Buffy's own restock over the vendor's limit (#130, #137)",
    { text = "Out of combat, on a Priest, Mage or Druid that knows its group buff, next to a vendor that "
          .. "sells its reagent. Don't open the vendor yet. Buffy will buy twice the vendor's full purchase "
          .. "plus one. Press the button to turn Buffy's restocking off while the probe sets up; it's put "
          .. "back at the end.", button = "Turn restocking off",
      run = restockOff,
      check = function()
          local B = buffy(); local r = restockOf(B)
          return r ~= nil and B.Get(r.enabledKey) == false, "restocking " .. tostring(r and B.Get(r.enabledKey))
      end },
    { text = "Open the vendor.", event = "MERCHANT_SHOW" },
    { text = "Reading the reagent on this vendor: its price, pack, the vendor's maximum per purchase, your "
          .. "count and bag room. Check the cost in the panel before going on.", auto = true,
      run = readVendor, check = readVendor },
    { text = "With the vendor open, set Buffy's target above your count by more than the vendor's maximum, "
          .. "and turn restocking on. Nothing is bought yet: Buffy buys when a vendor opens.",
      button = "Set the target", run = armBuffyRestock, check = watching("Buffy's restock") },
    { text = "Close the vendor.", event = "MERCHANT_CLOSED" },
    { text = "Open the vendor again. Buffy buys as you open it.", event = "MERCHANT_SHOW" },
    { text = "Waiting for Buffy's purchases to arrive.", timeout = 60, wait = buffyRestockWait,
      screenshot = "Buffy's restock", when = watching("Buffy's restock"), check = buffySplitOK },
    { text = "Did Buffy say \"Restock: ... more ... in your bags.\" in chat exactly once, and no error message appear?",
      ask = true },
    { text = "Put your restocking setting and target back as they were.", button = "Put them back",
      run = putRestockBack, check = finishRestore },
})

local boot = CreateFrame("Frame")
Probe:RegisterEvents(boot, { "ADDON_LOADED" })
boot:SetScript("OnEvent", function(_, _, name)
    if name ~= ADDON then return end
    Probe:Ready()
    if type(BuffyProbeDB) ~= "table" then BuffyProbeDB = {} end
    if type(BuffyProbeDB.log) ~= "table" then BuffyProbeDB.log = {} end
    Probe:UseLog(BuffyProbeDB.log, MAX_LOG)
    BuffyProbeDB.loads = (BuffyProbeDB.loads or 0) + 1
    say("loaded (" .. BuffyProbeDB.loads .. " loads). /fp bf for the commands; /fp steps bf pin")
end)

NS._test = { Probe = Probe, state = state, stateOK = stateOK, spells = spells, spellsOK = spellsOK, auras = auraSample,
             casts = function() return casts, lastCast end, walkTraits = walkTraits, ownTraits = ownTraits,
             castSince = castSince, evidenceOK = evidenceOK, sent = function() return lastSent end,
             chooseTrial = chooseTrial, trial = function() return trial end, armWatch = armWatch,
             watchWait = watchWait, watchOK = watchOK, trialMissing = trialMissing,
             requestInspect = requestInspect,
             inspectState = function() return inspectWant, inspectGot end, settingsPage = settingsPage,
             buffsPicker = buffsPicker, noteCastingStart = noteCastingStart,
             castingRestored = castingRestored, watchPickerInCombat = watchPickerInCombat,
             combatWatch = combatWatch, noteRestockStart = noteRestockStart,
             restockRestored = restockRestored, putRestockBack = putRestockBack, restockOff = restockOff,
             readVendor = readVendor, buyTrial = buyTrial, trialWait = trialWait,
             armBuffyRestock = armBuffyRestock, buffyRestockWait = buffyRestockWait,
             finishRestore = finishRestore, buffySplitOK = buffySplitOK }

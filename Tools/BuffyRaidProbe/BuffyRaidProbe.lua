-- BuffyRaidProbe: a passive recorder for a raid night, as a ForeverProbe module. It starts by
-- itself in a group and needs no click. /fp braid status says what it holds.
--
-- What it answers:
--   cost      Buffy's CPU time in a full raid, from the client's own addon profiler (#160)
--   reads     which members' buffs can be read, in and out of combat, and how soon after a fight
--   "?"       a row still on "?" while the auras read fine (LibGroupBuffs #163, #63)
--   grey time how far a cast's expected end was from the aura's own. It takes every cast, reads open
--             or not: a grey timer is tested only where a sample's est isn't 0 (LibGroupBuffs #155)
--   range     what IsSpellInRange answers for members too far to be visible (LibGroupBuffs #63, H2)
--   reagents  what each group cast spent, and the eight Reagent Economy spells (Buffy #18, priestly #5)
--   casts     whether our own buff casts' spell ids stay plain in combat (#52)
--   slow      each frame that took Buffy 10 ms or more, with the events just before it (night 1:
--             1,306 of them, cause unknown)
--   life      whether a protected script sees a member die and come back in combat, which a
--             right click aimed at the revived member needs (LibGroupBuffs #166, option C). By unit
--             token: a living player taking a dead one's slot would read the same
--   auras     the ids, durations and stacks of buffs seen out of combat (#93, LibGroupBuffs #102)
--
-- Read-only: it listens to events, reads, and writes only its own saved table. It never casts,
-- (the "life" part owns one hidden, protected frame: it has no button and can't be clicked), calls no function that writes Buffy's or the library's state (never BuffRem or GroupStat, which
-- write the engine's cache), hooks nothing and touches no frame of theirs. No player name or GUID
-- is saved: GUIDs only key a table in memory.

local ADDON, NS = ...
local MAX_LOG, MAX_SAMPLES, MAX_AURAS, MAX_CASTS = 500, 3000, 600, 600
local TICK = 30
local ECONOMY = { 1225503, 1262636, 1262638, 1262643, 1262647, 1262650, 1262654, 1262662 }
local FAMILY = { "Buffy", "Priestly", "Magely", "Wildly", ADDON }

local Probe = ForeverProbe:Module("BuffyRaidProbe", { api = 1, cmd = "braid" })
local function say(msg) Probe:Say(msg) end

local DB
local estimates = {}      -- [guid .. def id] = { exp, spell }: in memory only
local encounter, combatEnded, lastPerk
local ticks = 0

-- A secret value throws on a comparison or a truth test, so each value is asked first.
local function isSecret(v)
    local f = rawget(_G, "issecretvalue")
    return type(f) == "function" and f(v) and true or false
end
local function ask(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, v = pcall(fn, ...)
    if not ok then return "threw" end
    if isSecret(v) then return "secret" end
    return v
end
local function buffy()
    local B = rawget(_G, "Buffy")
    if type(B) == "table" and B.class and B.engine and B.engine.defs and B.API then return B end
end
local function inCombat() return ask(rawget(_G, "InCombatLockdown")) == true end
local function aurasSecret()
    local C = rawget(_G, "C_Secrets")
    return C and ask(C.ShouldAurasBeSecret)
end
local mark                 -- set below: names this probe's own work for the slow-frame lines
local function push(list, max, value)
    list[#list + 1] = value
    if #list > max then table.remove(list, 1); DB.dropped = (DB.dropped or 0) + 1 end
end
local function stamp() return date("%m-%d %H:%M:%S") end
local function where()
    local ok, _, kind, _, _, _, _, _, id = pcall(GetInstanceInfo)
    if not ok or isSecret(kind) or isSecret(id) then return "?" end
    return tostring(kind) .. "/" .. tostring(id) .. (encounter and ("/boss" .. encounter) or "")
end

local function units()
    local out = {}
    local n = GetNumGroupMembers() or 0
    if IsInRaid() then
        for i = 1, n do out[i] = "raid" .. i end
    else
        out[1] = "player"
        for i = 1, n - 1 do out[#out + 1] = "party" .. i end
    end
    return out
end

local function guidOf(unit)
    local ok, g = pcall(UnitGUID, unit)
    if ok and not isSecret(g) and type(g) == "string" then return g end
end

local function defNames(d) return d.names or { d.sngl, d.grp } end

-- ─── the grey timers ────────────────────────────────────────────────────────
-- What the library estimates now, copied from its castSeen records; compared with the aura as
-- soon as that member reads again.
local function noteEstimates(B)
    for guid, recs in pairs(B.engine.castSeen or {}) do
        for id, e in pairs(recs) do
            estimates[guid .. id] = { exp = e.stamp + e.dur, spell = e.spell }
        end
    end
end

-- An estimate against a live read: "ok" within 5 s, "gone" with no aura, else the difference.
local function settle(guid, id, hit, now, out)
    local e = guid and estimates[guid .. id]
    if not e then return end
    estimates[guid .. id] = nil
    if e.exp <= now then out.ended = (out.ended or 0) + 1; return end
    if not hit then out.gone = (out.gone or 0) + 1; return end
    if type(hit.exp) ~= "number" then return end
    local off = math.floor(hit.exp - e.exp + 0.5)
    if math.abs(off) <= 5 then out.ok = (out.ok or 0) + 1
    else out.off = (out.off or "") .. " " .. tostring(e.spell) .. ":" .. off .. "s" end
end

-- ─── one sample ─────────────────────────────────────────────────────────────

-- What Buffy's rows show, as text. The same FontStrings the player sees.
local function rowTexts(B)
    local ui = B.ui
    if not ui or ask(ui.IsVisible, ui) ~= true then return "closed", false end
    local out, question = {}, false
    for _, r in ipairs(ui.rows or {}) do
        if r._active and r._def then
            local t = {}
            for _, k in ipairs({ "timer", "missAll", "missCount" }) do
                local f = r[k]
                if f and ask(f.IsShown, f) == true then
                    local s = ask(f.GetText, f)
                    if s == "?" then question = true end
                    t[#t + 1] = tostring(s)
                end
            end
            out[#out + 1] = r._def.id .. tostring(r._gNum or "") .. "=" .. table.concat(t, "+")
        end
    end
    return table.concat(out, ","), question
end

local function sample(kind)
    local B = buffy()
    if not DB or not B or (GetNumGroupMembers() or 0) < 2 then return end
    mark("PROBE")   -- it calls Buffy's scan, which the profiler may bill to Buffy
    noteEstimates(B)
    local now, names, stats, settled = GetTime(), {}, {}, {}
    for _, d in ipairs(B.engine.defs) do
        stats[d.id] = { has = 0, none = 0, unknown = 0, est = 0, remembered = 0, range = {} }
        for _, n in pairs(defNames(d)) do names[#names + 1] = n end
    end
    local c = { n = 0, offline = 0, far = 0, dead = 0, read = 0, blocked = 0, empty = 0 }
    local secret = aurasSecret()
    for _, unit in ipairs(units()) do
        c.n = c.n + 1
        if ask(UnitIsConnected, unit) ~= true then c.offline = c.offline + 1
        else
            local visible = ask(UnitIsVisible, unit)
            if visible ~= true then c.far = c.far + 1 end
            if ask(UnitIsDeadOrGhost, unit) == true then c.dead = c.dead + 1 end
            local ok, scan = pcall(B.API.ScanAuras, unit, names)   -- reads only, writes no cache
            local state = "blocked"
            if ok and not scan.blocked then
                state = scan.sawAny and "read" or (secret == false and "read" or "empty")
            end
            c[state] = c[state] + 1
            local guid = guidOf(unit)
            for _, d in ipairs(B.engine.defs) do
                local s = stats[d.id]
                local hit
                if state == "read" then
                    for _, n in pairs(defNames(d)) do hit = hit or scan.found[n] end
                    if hit then s.has = s.has + 1 else s.none = s.none + 1 end
                    settle(guid, d.id, hit, now, settled)
                else
                    local cast = guid and B.engine.castSeen and B.engine.castSeen[guid]
                    local cache = guid and B.engine.cache and B.engine.cache[guid]
                    if cast and cast[d.id] then s.est = s.est + 1
                    elseif cache and cache[d.id] then s.remembered = s.remembered + 1
                    else s.unknown = s.unknown + 1 end
                end
                local spell = d.sngl or d.grp
                local r = tostring(ask(C_Spell and C_Spell.IsSpellInRange, spell, unit))
                local k = (visible == true and "near:" or "far:") .. r
                s.range[k] = (s.range[k] or 0) + 1
            end
        end
    end
    local rows, question = rowTexts(B)
    local parts = {}
    for _, d in ipairs(B.engine.defs) do
        local s, range = stats[d.id], {}
        for k, n in pairs(s.range) do range[#range + 1] = k .. "=" .. n end
        table.sort(range)
        parts[#parts + 1] = string.format("%s has %d none %d est %d kept %d ? %d (%s)", d.id, s.has, s.none, s.est,
            s.remembered, s.unknown, table.concat(range, " "))
    end
    local est = ""
    if next(settled) then
        est = string.format(" | GREY ok %d gone %d ended %d off%s", settled.ok or 0, settled.gone or 0,
            settled.ended or 0, settled.off or " none")
    end
    -- A "?" on a row with every connected member readable. One sample may only be the rebuild's
    -- short delay; several in a row are the bug.
    local stuck = question and c.blocked == 0 and c.empty == 0
    push(DB.samples, MAX_SAMPLES, string.format(
        "%s %s combat %s secret %s %s | n %d off %d far %d dead %d read %d blocked %d empty %d | %s | rows %s%s%s",
        stamp(), kind, tostring(inCombat()), tostring(secret), where(), c.n, c.offline, c.far, c.dead, c.read,
        c.blocked, c.empty, table.concat(parts, "; "), rows, est, stuck and " | STUCK?" or ""))
end

-- ─── cost ───────────────────────────────────────────────────────────────────

local function cost(kind)
    local P, E = rawget(_G, "C_AddOnProfiler"), rawget(_G, "Enum")
    local metrics = E and E.AddOnProfilerMetric
    if not DB or not P or type(metrics) ~= "table" then return end
    if ask(P.IsEnabled) ~= true then push(DB.cost, MAX_SAMPLES, stamp() .. " " .. kind .. " profiler off"); return end
    local keys = {}
    for k in pairs(metrics) do keys[#keys + 1] = k end
    table.sort(keys)
    for _, name in ipairs(FAMILY) do
        if ask(C_AddOns and C_AddOns.IsAddOnLoaded, name) == true then
            local out = {}
            for _, k in ipairs(keys) do
                local v = ask(P.GetAddOnMetric, name, metrics[k])
                if type(v) == "number" and v ~= 0 then out[#out + 1] = string.format("%s %.4g", k, v) end
            end
            push(DB.cost, MAX_SAMPLES, string.format("%s %s n %d %s %s: %s", stamp(), kind,
                GetNumGroupMembers() or 0, where(), name, table.concat(out, ", ")))
        end
    end
end

-- ─── the buffs seen ─────────────────────────────────────────────────────────

local function noteAuras(unit)
    local get = C_UnitAuras and C_UnitAuras.GetAuraDataByIndex
    if not get then return end
    for i = 1, 40 do
        local ok, more = pcall(function()
            local a = get(unit, i, "HELPFUL")
            if a == nil then return false end
            local id, name, dur, stacks = a.spellId, a.name, a.duration, a.applications
            if isSecret(id) or isSecret(name) or isSecret(dur) or isSecret(stacks) then return true end
            if id == nil then return true end
            local rec = DB.auras[id]
            if not rec then
                if (DB.nAuras or 0) >= MAX_AURAS then return true end
                DB.nAuras = (DB.nAuras or 0) + 1
                rec = { name = name, seen = 0, dur = 0, stacks = 0 }
                DB.auras[id] = rec
            end
            rec.seen = rec.seen + 1
            rec.dur = math.max(rec.dur, dur or 0)
            rec.stacks = math.max(rec.stacks, stacks or 0)
            return true
        end)
        if not ok or not more then return end
    end
end

-- ─── reagents and our own casts ─────────────────────────────────────────────

local function perk(B)
    local known = {}
    for _, id in ipairs(ECONOMY) do
        if ask(B.API.KnowsSpell, id) == true then known[#known + 1] = id end
    end
    return #known > 0 and table.concat(known, " ") or "none"
end
local function notePerk(kind)
    local B = buffy()
    if not DB or not B then return end
    local p = perk(B)
    if p ~= lastPerk then
        lastPerk = p
        push(DB.casts, MAX_CASTS, stamp() .. " " .. kind .. " " .. tostring(B.classToken) .. " Reagent Economy known: " .. p)
    end
end

-- The footer's items: what the class's group buffs spend, with their counts.
local function bags(B)
    local out = {}
    local ok, items = pcall(B.class.footerItems)
    for _, it in ipairs(ok and items or {}) do
        out[#out + 1] = it.itemID .. "x" .. tostring(ask(B.API.CountItem, it.itemID))
    end
    return table.concat(out, " ")
end

local function formOf(B, spellID)
    local name = ask(B.API.SpellName, spellID)
    if type(name) ~= "string" then return nil end
    for _, d in ipairs(B.engine.defs) do
        if name == d.grp then return d.id .. " group", name end
        if name == d.sngl then return d.id .. " single", name end
    end
end

local sentBags
local function onSent(spellID)
    local B = buffy()
    if B and not isSecret(spellID) and formOf(B, spellID) then sentBags = bags(B) end
end
local function onCast(spellID)
    local B = buffy()
    if not DB or not B then return end
    local combat = inCombat()
    local key = (isSecret(spellID) and "secret" or "plain") .. (combat and " in combat" or " out of combat")
    DB.castIDs[key] = (DB.castIDs[key] or 0) + 1
    if isSecret(spellID) then return end
    local form = formOf(B, spellID)
    if not form then return end
    local before = sentBags
    sentBags = nil
    -- After the library has credited the cast and the bags have changed.
    C_Timer.After(1.5, function()
        noteEstimates(B)
        push(DB.casts, MAX_CASTS, string.format("%s %s (%d) combat %s | bags %s -> %s | perk %s", stamp(), form, spellID,
            tostring(combat), tostring(before), bags(B), perk(B)))
    end)
end

-- ─── slow frames ────────────────────────────────────────────────────────────
-- Every frame asks the profiler one number: Buffy's time in the most recent tick. The events
-- are the ones Buffy listens to. Whether that tick is this frame or the one before isn't
-- measured, so both frames' events are given ("now"), then the others of the last 0.6 s
-- ("recent": the library's delayed rebuilds), with their age.

local SLOW, SLOWISH, RECENT = 10, 5, 0.6
local WATCHED = { "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "READY_CHECK", "UNIT_AURA", "UNIT_PET",
    "RAID_ROSTER_UPDATE", "GROUP_ROSTER_UPDATE", "GROUP_JOINED", "PLAYER_TALENT_UPDATE",
    "ACTIVE_TALENT_GROUP_CHANGED", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "BAG_UPDATE", "SPELLS_CHANGED",
    "PLAYER_ROLES_ASSIGNED", "ROLE_CHANGED_INFORM", "MERCHANT_SHOW", "BAG_UPDATE_DELAYED", "UNIT_CONNECTION",
    "CHAT_MSG_ADDON", "ADDON_RESTRICTION_STATE_CHANGED" }
local cur, prev, lastSeen = {}, {}, {}
local lastMem, prevDrop, lastSlow = 0, 0, nil

mark = function(event)
    cur[event] = (cur[event] or 0) + 1
    lastSeen[event] = GetTime()
end

local function slowFrame(ms, dt, drop)
    local now, near, names, recent = GetTime(), {}, {}, {}
    for e, t in pairs(lastSeen) do
        local n = (cur[e] or 0) + (prev[e] or 0)
        if n > 0 then near[#near + 1] = e .. "x" .. n; names[#names + 1] = e
        elseif now - t <= RECENT then recent[#recent + 1] = string.format("%s-%.2f", e, now - t) end
    end
    table.sort(near); table.sort(names); table.sort(recent)
    local combat = inCombat() and "combat" or "out"
    local key = combat .. " " .. (ms >= SLOW and "10+" or "5-10") .. " " .. table.concat(names, " ")
    DB.slowBy[key] = (DB.slowBy[key] or 0) + 1
    if ms < SLOW then return end
    local B = buffy()
    push(DB.slow, MAX_SAMPLES, string.format("%s t %.3f after %s | %.1f ms frame %.0f ms | %s n %d %s window %s | now %s | recent %s | freed %d KB",
        stamp(), now, lastSlow and string.format("%.2f", now - lastSlow) or "-", ms, dt * 1000, combat,
        GetNumGroupMembers() or 0, where(), tostring(B and B.ui and ask(B.ui.IsVisible, B.ui)),
        table.concat(near, " "), table.concat(recent, " "), drop))
    lastSlow = now
end

local function onFrame(_, dt)
    local P, E = rawget(_G, "C_AddOnProfiler"), rawget(_G, "Enum")
    local metric = E and E.AddOnProfilerMetric and E.AddOnProfilerMetric.LastTime
    -- Lua's garbage collector runs inside whichever addon allocates: a drop in memory marks it.
    local mem = collectgarbage("count")
    local drop = math.max(0, lastMem - mem)
    lastMem = mem
    if DB and P and metric and (GetNumGroupMembers() or 0) >= 2 then
        local ms = ask(P.GetAddOnMetric, "Buffy", metric)
        if type(ms) == "number" and ms >= SLOWISH then slowFrame(ms, dt or 0, math.max(drop, prevDrop)) end
    end
    prevDrop = drop
    cur, prev = prev, cur
    for e in pairs(cur) do cur[e] = nil end
end

local watcher = CreateFrame("Frame")
Probe:RegisterEvents(watcher, WATCHED)
watcher:SetScript("OnEvent", function(_, event) mark(event) end)
watcher:SetScript("OnUpdate", onFrame)

-- ─── deaths and revivals, seen by a protected script ─────────────────────────
-- One hidden handler with a state driver per raid and party unit. Its snippet asks UnitIsDead
-- and UnitIsGhost in the restricted environment and sets an attribute on its own frame, as a
-- right click aimed at the revived member would need. The insecure side writes down what the
-- snippet got, beside what the plain API says at the same moment.

local handler
local SNIPPET = [[
    local dead, ghost = UnitIsDead(stateid), UnitIsGhost(stateid)
    if newstate == "alive" and self:GetAttribute("was-" .. stateid) == "dead" then
        self:SetAttribute("revived", stateid)
    end
    self:SetAttribute("was-" .. stateid, newstate)
    self:CallMethod("OnLife", stateid, newstate, dead and true or false, ghost and true or false)
]]

local function plainLife(unit)
    if ask(UnitExists, unit) ~= true then return "none" end
    return ask(UnitIsDeadOrGhost, unit) == true and "dead" or "alive"
end
local was = {}
local function onLife(self, unit, state, dead, ghost)
    local before = was[unit]
    was[unit] = state
    -- The first answers and the roster's comings and goings aren't deaths.
    if not DB or not before or before == "none" or state == "none" then return end
    push(DB.life, MAX_CASTS, string.format("%s %s %s: %s -> %s | script dead %s ghost %s | plain %s feign %s | revived attribute %s",
        stamp(), inCombat() and "combat" or "out", where(), before, state, tostring(dead), tostring(ghost),
        plainLife(unit), tostring(ask(rawget(_G, "UnitIsFeignDeath"), unit)),
        self:GetAttribute("revived") == unit and "this one" or "not this one"))
end

local function lifeUnits()
    local out = {}
    for i = 1, 40 do out[i] = "raid" .. i end
    for i = 1, 4 do out[#out + 1] = "party" .. i end
    return out
end
local function setupLife()
    local register = rawget(_G, "RegisterStateDriver")
    if handler or inCombat() or type(register) ~= "function" then return end
    handler = CreateFrame("Frame", nil, nil, "SecureHandlerStateTemplate")
    handler:Hide()
    handler.OnLife = onLife
    for _, unit in ipairs(lifeUnits()) do
        handler:SetAttribute("_onstate-" .. unit, SNIPPET)
        register(handler, unit, "[@" .. unit .. ",noexists] none; [@" .. unit .. ",dead] dead; alive")
    end
    say("life: watching deaths through a state driver")
end

-- At each sample: do the drivers' states agree with the plain API, for everybody? A driver is
-- up to 0.2 s behind, so a rare difference is only that.
local function compareLife()
    if not handler then return end
    local prefix = inCombat() and "combat " or "out "
    for _, unit in ipairs(units()) do
        if unit ~= "player" then
            local key = prefix .. "driver " .. tostring(handler:GetAttribute("state-" .. unit)) .. " plain " .. plainLife(unit)
            DB.lifeAgree[key] = (DB.lifeAgree[key] or 0) + 1
        end
    end
end

-- ─── when ───────────────────────────────────────────────────────────────────

-- How long auras stay closed after a fight, in seconds, looked at every half second for 30.
local function watchReopen(mark, n)
    if combatEnded ~= mark or not DB then return end
    if inCombat() then return end
    if aurasSecret() == false or n >= 60 then
        local k = n >= 60 and "30 s or more" or string.format("%.1f s", n / 2)
        DB.reopen[k] = (DB.reopen[k] or 0) + 1
        return
    end
    C_Timer.After(0.5, function() watchReopen(mark, n + 1) end)
end

local function tick()
    C_Timer.After(TICK, tick)
    if not DB or (GetNumGroupMembers() or 0) < 2 then return end
    ticks = ticks + 1
    sample("tick")
    compareLife()
    if ticks % 4 == 0 then cost("tick") end
    if not inCombat() and aurasSecret() == false then
        local list = units()
        noteAuras("player")
        for i = 0, 4 do noteAuras(list[(ticks * 5 + i) % #list + 1]) end
    end
end

local frame = CreateFrame("Frame")
Probe:RegisterEvents(frame, { "ADDON_LOADED", "PLAYER_LOGIN", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED",
    "ENCOUNTER_START", "ENCOUNTER_END", "SPELLS_CHANGED" })
for _, event in ipairs({ "UNIT_SPELLCAST_SENT", "UNIT_SPELLCAST_SUCCEEDED" }) do
    Probe:Try(event, frame.RegisterUnitEvent, frame, event, "player")
end

local function status()
    if not DB then say("not ready"); return end
    say(#DB.samples .. " samples, " .. #DB.cost .. " cost lines, " .. #DB.casts .. " cast lines, " .. #DB.slow .. " slow frames, " .. #DB.life .. " deaths and revivals, "
        .. (DB.nAuras or 0) .. " buffs seen; " .. (DB.dropped or 0) .. " old lines dropped")
end
Probe:Command("status", status, "how much the recorder holds")

frame:SetScript("OnEvent", function(_, event, a1, a2, a3, a4, a5)
    if event == "ADDON_LOADED" then
        if a1 ~= ADDON then return end
        Probe:Ready()
        if type(BuffyRaidProbeDB) ~= "table" then BuffyRaidProbeDB = {} end
        DB = BuffyRaidProbeDB
        for _, k in ipairs({ "log", "samples", "cost", "casts", "auras", "castIDs", "reopen", "slow", "slowBy", "life", "lifeAgree" }) do
            if type(DB[k]) ~= "table" then DB[k] = {} end
        end
        Probe:UseLog(DB.log, MAX_LOG)
        return
    end
    if not DB then return end
    if event == "PLAYER_LOGIN" then
        local LS = rawget(_G, "LibStub")
        local minor
        if LS then minor = select(2, LS("LibGroupBuffs-1.0", true)) end
        local version, build = GetBuildInfo()
        say("recording: client " .. tostring(version) .. "." .. tostring(build) .. ", LibGroupBuffs r" .. tostring(minor)
            .. ", " .. stamp())
        C_Timer.After(5, function() notePerk("login") end)
        setupLife()
        C_Timer.After(TICK, tick)
    elseif event == "SPELLS_CHANGED" then
        if lastPerk then notePerk("spells changed") end
    elseif event == "PLAYER_REGEN_DISABLED" then
        combatEnded = nil
        sample("start")
    elseif event == "PLAYER_REGEN_ENABLED" then
        local mark = {}
        combatEnded = mark
        setupLife()   -- after a /reload in combat
        watchReopen(mark, 0)
        for _, s in ipairs({ 2, 10 }) do
            C_Timer.After(s, function() if combatEnded == mark then sample("end+" .. s) end end)
        end
    elseif event == "ENCOUNTER_START" then
        encounter = isSecret(a1) and "?" or tostring(a1)
    elseif event == "ENCOUNTER_END" then
        sample("boss end")
        cost("boss end")
        encounter = nil
    elseif event == "UNIT_SPELLCAST_SENT" then
        if a1 == "player" then onSent(a4) end
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        if a1 == "player" then onCast(a3) end
    end
end)

NS._test = { sample = sample, cost = cost, status = status, tick = tick, noteAuras = noteAuras, onFrame = onFrame, onLife = onLife, compareLife = compareLife }

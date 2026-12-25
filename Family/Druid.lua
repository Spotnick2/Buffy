-- ============================================================================
-- Family/Druid.lua  -  the Druid recipe (docs/FAMILY.md, #85/#86).
--
-- Authored in Buffy, copied unchanged into Wildly. A factory: every call
-- builds fresh definitions, defaults, caches and callbacks for the host that
-- calls it, because LibGroupBuffs' engine writes into the definitions it is
-- given (grp, hasGroup, names) when spells refresh.
--
-- The host passes:
--   host.Get(key)            a setting's current value
--   host.IsBuffEnabled(id)   whether a buff's row is turned on
--   host.API                 LibGroupBuffs' compat table (looked up at call time)
-- Saved data, its scope and every write stay the host's: this file only says
-- what a valid value is (C.normalize) and decides (C.buffEnabled).
-- ============================================================================

local _, ns = ...
local F = ns.family
-- A partial install without Family/Family.lua: register nothing, and let the
-- host report the missing recipe in its own words, without a Lua error here (#101).
if not F or type(F.recipes) ~= "table" then return end

local THORNS_MODES = { "default", "tanks", "self", "everyone", "disabled" }
local THORNS_VALID = {}
for _, mode in ipairs(THORNS_MODES) do THORNS_VALID[mode] = true end

-- An invalid Thorns mode means "default", at read time and when a host repairs
-- its saved value (Wildly falls back when reading, Buffy repairs at init).
local function NormalizeThorns(value)
    if THORNS_VALID[value] then return value end
    return "default"
end

F.recipes.DRUID = function(host)
    local API = host.API
    local C = {}
    local function KnowsSpell(...) return API.KnowsSpell(...) end
    local function ItemIcon(...) return API.ItemIcon(...) end
    -- snglRanks, grpRanks: each rank's { spell ID, level }, lowest first (SpellLevels, build
    -- 71619). LibGroupBuffs r54 casts the highest known rank that lands on a low-level member
    -- (LibGroupBuffs #169); an older one ignores them.
    local DEFS = {
        {
            id          = "mark",
            snglID      = 1126,
            grpID       = 21849,
            sngl        = "Mark of the Wild",
            grp         = "Gift of the Wild",
            fallbackIcon= "Interface\\Icons\\Spell_Nature_Regeneration",
            duration    = 1800,
            snglRanks   = { { 1126, 1 }, { 5232, 10 }, { 6756, 20 }, { 5234, 30 }, { 8907, 40 }, { 9884, 50 },
                { 9885, 60 } },
            grpRanks    = { { 21849, 50 }, { 21850, 60 } },
        },
        {
            id          = "thorns",
            snglID      = 467,
            sngl        = "Thorns",
            fallbackIcon= "Interface\\Icons\\Spell_Nature_Thorns",
            duration    = 600,
            snglRanks   = { { 467, 6 }, { 782, 14 }, { 1075, 24 }, { 8914, 34 }, { 9756, 44 }, { 9910, 54 } },
        },
    }
    local DEFAULTS = {
        trackMark       = true,
        thornsMode      = "default",  -- "default" | "tanks" | "self" | "everyone" | "disabled"
        showSolo        = false,
        trackPets       = true,
        frameAlpha      = 0.96,
        growDirection   = "down",
        popoverSide     = "auto",     -- "auto" | "left" | "right"
        lockFrame       = false,
        showClickHints  = true,
        showReagents    = true,
        autoBuyGift     = false,
        giftTarget      = 80,
    }
    DEFAULTS.frameScale = 1
    C.defs, C.defaults = DEFS, DEFAULTS
    local DRUID_ICON = "Interface\\Icons\\ClassIcon_Druid"
    local MARK = DEFS[1]
    local g_GiftRank, g_SpecIcon, g_CountedReagent
    local RefreshDerived
    local function IsPet(member)
        return type(member.class) == "string" and member.class:find("^PET") ~= nil
    end

    local g_Tanks

    local function ForgetTanks() g_Tanks = nil end

    local PARTY_UNITS = { "player", "party1", "party2", "party3", "party4" }

    local function Tanks()
        if g_Tanks then return g_Tanks end
        local tanks = {}
        if IsInRaid() then
            for i = 1, GetNumGroupMembers() do
                local unit = "raid" .. i
                if UnitGroupRolesAssigned(unit) == "TANK"
                    or select(10, GetRaidRosterInfo(i)) == "MAINTANK"
                then
                    tanks[unit] = true
                end
            end
        else
            for _, unit in ipairs(PARTY_UNITS) do
                if UnitExists(unit) and UnitGroupRolesAssigned(unit) == "TANK" then
                    tanks[unit] = true
                end
            end
        end
        g_Tanks = tanks
        return tanks
    end

    local function IsTank(unit) return Tanks()[unit] == true end

    local function EffectiveMode()
        local mode = NormalizeThorns(host.Get("thornsMode"))
        if mode ~= "default" then return mode end
        if GetNumGroupMembers() > 0 and next(Tanks()) ~= nil then return "tanks" end
        return "self"
    end

    local function ThornsMembers(members)
        local mode = EffectiveMode()
        local out = {}
        for _, m in ipairs(members) do
            -- Everyone includes tracked pets (Wildly #41): Forever lets Thorns
            -- land on them. Self and tanks stay players only.
            if mode == "everyone" and (not IsPet(m) or host.Get("trackPets") ~= false) then
                out[#out + 1] = m
            elseif not IsPet(m) then
                local include
                if mode == "self" then
                    include = UnitIsUnit(m.unit, "player")
                else -- "tanks"
                    include = IsTank(m.unit)
                end
                if include then out[#out + 1] = m end
            end
        end
        return out
    end

    -- Forever refuses stat buffs on hunter and warlock pets (forever-bugs #27,
    -- closed as intended), so Mark and Gift neither count nor target them.
    -- Other pet types keep their eligibility until it is measured (Wildly #47).
    local function MembersFor(def, members)
        if def.id == "thorns" then return ThornsMembers(members) end
        if def.id ~= "mark" then return members end
        local out = {}
        for _, m in ipairs(members) do
            if m.class ~= "PET_HUNTER" and m.class ~= "PET_WARLOCK" then
                out[#out + 1] = m
            end
        end
        return out
    end

    local SPEC_ICON_SPELLS = {
        { id = 24858, icon = "Interface\\Icons\\Spell_Nature_ForceOfNature" },  -- Moonkin Form
        { id = 18562, icon = "Interface\\Icons\\INV_Relics_IdolofRejuvenation" }, -- Swiftmend
        { id = 17007, icon = "Interface\\Icons\\Spell_Nature_UnyeildingStamina" }, -- Leader of the Pack
    }

    local function FindSpecIcon()
        for _, s in ipairs(SPEC_ICON_SPELLS) do
            if KnowsSpell(s.id) then return s.icon end
        end
        return DRUID_ICON
    end

    local function GetSpecIcon() return g_SpecIcon or DRUID_ICON end

    local APPEARANCE = {
        border     = { 1.00, 0.49, 0.04, 0.85 },
        header     = { 0.16, 0.08, 0.03, 0.98 },
        headerLine = { 1.00, 0.49, 0.04, 0.55 },
        footerLine = { 0.95, 0.47, 0.06, 0.40 },
        popBorder  = { 0.95, 0.47, 0.06, 1 },
        popDivider = { 0.95, 0.47, 0.06, 0.55 },
    }

    local function Appearance()
        local look = { icon = GetSpecIcon() }
        for k, v in pairs(APPEARANCE) do look[k] = v end
        return look
    end

    local GIFT_REAGENTS = {
        [1] = 17021,   -- Wild Berries
        [2] = 17026,   -- Wild Thornroot
    }

    -- The Gift's rank, and how it was known (LibGroupBuffs' API.GetSpellRank: "read",
    -- "unranked", "unreadable" or "absent"). The footer and the settings examples spend
    -- nothing and use it as it is.
    local function FindGiftRank()
        if not MARK.hasGroup then return 0, "absent" end
        return API.GetSpellRank(MARK.grp)
    end

    -- Gift of the Wild's rank IDs, lowest first (SpellName and Spell, build 71542). Each rank
    -- is its own spell, and a lower rank stays known after a higher one is learned (measured,
    -- PORTING-TBC-TO-FOREVER.md "Spell ranks").
    local GIFT_RANK_IDS = { 21849, 21850 }

    -- The rank a purchase or the reagent count may trust, or nil, from FindGiftRank's two
    -- answers: the spellbook's text read a rank ("read"), and
    -- the highest rank known by ID is that same rank. "unranked" answers 1 for a Gift with no
    -- rank text, and a "Rank 1" entry beside an empty one reads 1 too (r49 checks the number
    -- first): either could be a rank 2, and its reagent bought for rank 1 is gold spent on the
    -- wrong one (Codex P2s on Wildly #103 and Buffy #146).
    local function TrustedGiftRank(rank, how)
        if how ~= "read" then return nil end
        local byID = 0
        for r, id in ipairs(GIFT_RANK_IDS) do
            if KnowsSpell(id) then byID = r end
        end
        if rank ~= byID then return nil end
        return rank
    end

    local function GetGiftRank() return g_GiftRank or 0 end

    RefreshDerived = function()
        local rank, how = FindGiftRank()
        g_GiftRank = rank
        g_CountedReagent = not F.ReagentFree(host) and GIFT_REAGENTS[TrustedGiftRank(rank, how) or 0] or nil
        g_SpecIcon = FindSpecIcon()
    end

    local function FooterItems()
        local items = {}
        if not host.IsBuffEnabled("mark") then return items end
        local reagent = GIFT_REAGENTS[GetGiftRank()]
        if reagent then
            items[#items + 1] = {
                itemID = reagent, icon = ItemIcon(reagent), usedBy = MARK.grp,
                color = function(count)
                    if count >= 50 then return 0.20, 1.00, 0.20 end
                    if count >= 25 then return 1.00, 0.88, 0.10 end
                    return 1.00, 0.22, 0.10
                end,
            }
        end
        return items
    end

    C.membersFor, C.forgetRoster = MembersFor, ForgetTanks
    C.appearance, C.footerItems, C.refresh = Appearance, FooterItems, RefreshDerived
    C.restock = {
        enabledKey = "autoBuyGift", targetKey = "giftTarget",
        label = "Buy Gift of the Wild reagents at vendors", targetLabel = "Gift reagent target",
        items = function()
            if not host.IsBuffEnabled("mark") or not MARK.hasGroup then return {} end
            local itemID = GIFT_REAGENTS[TrustedGiftRank(FindGiftRank()) or 0]
            return itemID and { itemID } or {}
        end,
        names = { [17021] = "Wild Berries", [17026] = "Wild Thornroot" },
    }
    -- The reagent a group cast spends, for a host's settings (Buffy's Casting & Reagents
    -- examples): by the Gift's rank, read now, else said generically.
    C.groupReagent = function()
        local itemID = GIFT_REAGENTS[(FindGiftRank())]
        if itemID then return { name = C.restock.names[itemID], icon = ItemIcon(itemID) } end
        return { name = (MARK.grp or "Gift of the Wild") .. "'s reagent", icon = ItemIcon(nil) }
    end
    -- How many of the reagent the Gift spends are in the bags, for LibGroupBuffs'
    -- groupReagentCount (r52, Buffy #18): exactly 0 makes the left click cast the single.
    -- nil = unknown, or none is spent: no change. The library asks several times a rebuild, so
    -- which item is C.refresh's work: finding a rank walks the whole spellbook (Wildly #116).
    C.groupReagentCount = function(def)
        if def.id ~= "mark" or not def.hasGroup or not g_CountedReagent then return nil end
        return API.CountItem(g_CountedReagent)
    end
    C.previewFooterItems = function()
        return { { itemID = 17021, icon = ItemIcon(17021), usedBy = MARK.grp } }
    end
    C.icon = DRUID_ICON
    C.enabledKeys = { mark = "trackMark" }
    C.modeKeys = {}
    -- The buffs hunter and warlock pets never take (MembersFor), for the settings sheet.
    C.petFiltered = { mark = true }
    C.thornsModes = { unpack(THORNS_MODES) }
    C.effectiveMode, C.isTank = EffectiveMode, IsTank
    C.instances = {}
    -- What a valid saved value is, by key. The host decides when to write the
    -- repaired value back.
    C.normalize = { thornsMode = NormalizeThorns }
    -- A buff's enabled rule that isn't a plain on/off key: Thorns is on unless
    -- its mode is "disabled". nil means "not mine: use enabledKeys".
    C.buffEnabled = function(id)
        if id == "thorns" then return NormalizeThorns(host.Get("thornsMode")) ~= "disabled" end
    end
    return C
end

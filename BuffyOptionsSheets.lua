-- Buffy's own settings pages (#116): the Window page, with a picture of the window, and the
-- Casting & Reagents page. The class sheet and the widgets are Family/'s (BuffyOptions.lua).
local B = Buffy
if not B.API then return end
local O = B.Options

------------------------------------------------------------
-- The window's picture
------------------------------------------------------------
-- Not the library's window: ordinary textures and font strings drawn by Buffy, with no secure
-- frame, no engine and no unit read. Its colours are the window's resolved appearance
-- (B.ui:Appearance(): the library's defaults with Buffy's and GlassUI's on top, LibGroupBuffs
-- r45 :3135), its body the GlassUI body while following, as the library's TintPanel does
-- (r45 :4005), else the local opacity. Fixed sample counts and times; it never casts.
local W, HEADER, LABEL, ROW, FOOTER = 210, 30, 16, 26, 28
local SAMPLE = {
    { "low", 2, "58:47" }, { "miss", 5, "MISS" }, { "ok", 0, "56:10" }, { "low", 1, "25:13" },
    { "ok", 0, "49:52" }, { "ok", 0, "52:30" }, { "miss", 4, "MISS" }, { "low", 3, "8:05" },
}
local STATE = {
    ok   = { bar = { 0.10, 0.42, 0.12, 0.95 }, time = { 0.35, 1, 0.35 } },
    low  = { bar = { 0.52, 0.42, 0.08, 0.95 }, time = { 0.35, 1, 0.35 } },
    miss = { bar = { 0.62, 0.12, 0.12, 0.95 }, time = { 1, 0.75, 0.75 } },
}
local DEFAULT_TITLE = "|cff99ddffBuffy|r"   -- the window's own title when the look has none
-- The window's text: the client's Arial Narrow, as the library draws its rows (r45 :2832).
local FONT, ROW_FONT = "Fonts\\ARIALN.TTF", 13
-- The library's rounded bar art is drawn for an 8 px slice (BAR_SLICE, r45 :2850).
local SLICE = 8
local MAX_FOOTER = 3

local function Colour(t, c, alpha)
    t:SetColorTexture(c[1] or 0, c[2] or 0, c[3] or 0, alpha or c[4] or 1)
end

local function RowFont(fs)
    if fs.SetFont then fs:SetFont(FONT, ROW_FONT, "") end
    return fs
end

-- What the picture is painted with, every colour complete.
function O.PreviewLook()
    local look = B.ui and B.ui.Appearance and B.ui:Appearance() or {}
    local body = B.FollowingSuite() and B.BodyStyle()
    local bg = look.mainBg or { 0.04, 0.04, 0.10 }
    local alpha = B.Get("frameAlpha")
    if type(alpha) ~= "number" then alpha = 0.96 end
    return {
        title = look.title or (B.ui and B.ui.host and B.ui.host.title) or DEFAULT_TITLE,
        icon = look.icon or B.class.icon,
        body = body and type(body.tint) == "table" and { unpack(body.tint) } or { bg[1], bg[2], bg[3], alpha },
        border = look.border or { 0.40, 0.40, 0.65, 0.85 },
        header = look.header or { 0.07, 0.07, 0.18, 0.98 },
        headerLine = look.headerLine or { 0.40, 0.40, 0.65, 0.55 },
        footerLine = look.footerLine or { 0.40, 0.40, 0.65, 0.40 },
        groupText = look.groupText or { 0.52, 0.52, 0.70 },
    }
end

-- The rounded glass a row or a header button is drawn with, from the window's own material
-- (B.Material(), LibGlass): a sliced mask, a colour, the ADD gloss, the shade along the bottom and
-- the rounded edge, as the library builds a row's fill (r45 :3245-3290). Without a material
-- (it failed to build) a flat colour, as before. A header button is the edge alone: a sliced mask
-- on a box under about 22 px draws a fragment (the library's IconTile notes, r45 :2873), and the
-- window's own buttons have no fill (MakeCloseButton).
local function Glass(frame, height, withFill)
    local inst = B.Material and B.Material()
    local g = {}
    g.fill = frame:CreateTexture(nil, "BACKGROUND", nil, 1)
    g.fill:SetAllPoints(frame)
    if not withFill then g.fill:SetColorTexture(0, 0, 0, 0) end
    if not (inst and inst.Mask and inst.MEDIA) then return g end
    local st = inst.STYLE or {}
    if withFill then
        local mask = inst.Mask(frame, "bar_mask", SLICE)
        g.fill:AddMaskTexture(mask)
        g.gloss = frame:CreateTexture(nil, "BACKGROUND", nil, 2)
        g.gloss:SetAllPoints(frame)
        g.gloss:SetTexture(inst.MEDIA .. "gloss")
        g.gloss:SetBlendMode("ADD")
        g.gloss:SetAlpha(st.gloss or 0.45)
        g.gloss:AddMaskTexture(mask)
        g.inner = frame:CreateTexture(nil, "BACKGROUND", nil, 3)
        g.inner:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT")
        g.inner:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT")
        g.inner:SetHeight(math.max(3, math.floor(height * 0.45)))
        g.inner:SetColorTexture(1, 1, 1, 1)
        g.inner:SetGradient("VERTICAL", CreateColor(0, 0, 0, st.innerShadow or 0.35), CreateColor(0, 0, 0, 0))
        g.inner:AddMaskTexture(mask)
    end
    g.edge = frame:CreateTexture(nil, "BORDER")
    g.edge:SetAllPoints(frame)
    g.edge:SetTexture(inst.MEDIA .. "bar_edge")
    g.edge:SetTextureSliceMargins(SLICE, SLICE, SLICE, SLICE)
    local modes = Enum and Enum.UITextureSliceMode
    g.edge:SetTextureSliceMode((modes and modes.Stretched) or 0)
    g.glass = true
    return g
end

function O.Preview(parent)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(W, 100)
    local p = { frame = f, groups = 5, rows = {}, footer = {} }
    p.body = f:CreateTexture(nil, "BACKGROUND")
    p.body:SetAllPoints(f)
    p.edges = {}
    for _, side in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do
        local t = f:CreateTexture(nil, "BORDER")
        if side == "TOP" or side == "BOTTOM" then
            t:SetHeight(1); t:SetPoint(side .. "LEFT", f, side .. "LEFT"); t:SetPoint(side .. "RIGHT", f, side .. "RIGHT")
        else
            t:SetWidth(1); t:SetPoint("TOP" .. side, f, "TOP" .. side); t:SetPoint("BOTTOM" .. side, f, "BOTTOM" .. side)
        end
        p.edges[#p.edges + 1] = t
    end
    p.header = f:CreateTexture(nil, "ARTWORK")
    p.header:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -1)
    p.header:SetPoint("TOPRIGHT", f, "TOPRIGHT", -1, -1)
    p.header:SetHeight(HEADER)
    p.headerLine = f:CreateTexture(nil, "ARTWORK")
    p.headerLine:SetHeight(1)
    p.headerLine:SetPoint("TOPLEFT", p.header, "BOTTOMLEFT")
    p.headerLine:SetPoint("TOPRIGHT", p.header, "BOTTOMRIGHT")
    p.icon = f:CreateTexture(nil, "OVERLAY")
    p.icon:SetSize(20, 20)
    p.icon:SetPoint("LEFT", p.header, "LEFT", 6, 0)
    p.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    p.title:SetPoint("LEFT", p.icon, "RIGHT", 6, 0)
    -- The window's own frame: the library's Panel is LibGlass's large surface with its rim
    -- tinted the border colour (ApplyLook, r45 :4065), a soft rounded rim rather than a drawn
    -- line (the critique on #117). The body and header take its rounded mask; the flat edges
    -- stay only for a window without a material.
    local inst = B.Material and B.Material()
    if inst and inst.Apply and inst.MEDIA then
        local g = inst.Apply(f, "large")
        p.glass = g
        -- The body colour is p.body's, painted below; the surface's own tint would double it.
        if g.tint then g.tint:SetColorTexture(0, 0, 0, 0) end
        if g.mask then
            p.body:AddMaskTexture(g.mask)
            p.header:AddMaskTexture(g.mask)
        end
        for _, t in ipairs(p.edges) do t:Hide() end
    end
    -- The close and minimize buttons, boxed in the rows' rounded edge, as the window draws
    -- them (MakeCloseButton, r45 :3502); pictures only, they take no click.
    p.buttons = {}
    for i, glyph in ipairs({ "\195\151", "\226\128\147" }) do
        local b = CreateFrame("Frame", nil, f)
        b:SetSize(HEADER - 12, HEADER - 12)
        b:SetPoint("TOPRIGHT", f, "TOPRIGHT", -6 - (i - 1) * (HEADER - 9), -6)
        b.glass = Glass(b, HEADER - 12, false)
        b.label = RowFont(b:CreateFontString(nil, "OVERLAY", "GameFontHighlight"))
        b.label:SetPoint("CENTER", b, "CENTER", 0, 0)
        b.label:SetText(glyph)
        p.buttons[i] = b
    end
    local def = B.class.defs[1]
    local rowIcon = def and ((C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(def.snglID))
        or def.fallbackIcon) or B.class.icon
    for i = 1, #SAMPLE do
        local r = {}
        r.label = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        r.label:SetText("\226\128\148 Group " .. i .. " \226\128\148")
        r.box = CreateFrame("Frame", nil, f)
        r.box:SetHeight(ROW - 2)
        r.glass = Glass(r.box, ROW - 2, true)
        r.bar = r.glass.fill
        r.icon = r.box:CreateTexture(nil, "OVERLAY")
        r.icon:SetSize(ROW - 8, ROW - 8)
        r.icon:SetPoint("LEFT", r.box, "LEFT", 4, 0)
        r.icon:SetTexture(rowIcon)
        r.count = RowFont(r.box:CreateFontString(nil, "OVERLAY", "GameFontHighlight"))
        r.count:SetPoint("LEFT", r.icon, "RIGHT", 6, 0)
        r.time = RowFont(r.box:CreateFontString(nil, "OVERLAY", "GameFontHighlight"))
        r.time:SetPoint("RIGHT", r.box, "RIGHT", -7, 0)
        p.rows[i] = r
    end
    p.footerLine = f:CreateTexture(nil, "ARTWORK")
    p.footerLine:SetHeight(1)
    for i = 1, MAX_FOOTER do
        local icon = f:CreateTexture(nil, "OVERLAY")
        icon:SetSize(16, 16)
        local count = RowFont(f:CreateFontString(nil, "OVERLAY", "GameFontHighlight"))
        p.footer[i] = { icon = icon, count = count }
    end
    p.footerIcon, p.footerCount = p.footer[1].icon, p.footer[1].count

    -- The footer's reagents: the ones the window tracks for this character (its recipe's
    -- footerItems, so a Druid with Gift rank 2 counts Wild Thornroot), with what the bags hold
    -- (the library's CountItem). A character whose window has no footer yet (no group spell,
    -- the buff off) gets the class's sample reagents with a sample count, as a picture.
    local SAMPLE_COUNT = 40
    local function FooterItems()
        if B.Get("showReagents") == false then return {}, false end
        local live = B.class.footerItems and B.class.footerItems() or {}
        if #live > 0 then return live, true end
        return B.class.previewFooterItems and B.class.previewFooterItems() or {}, false
    end
    local function Count(item, live)
        local count = live and B.API and B.API.CountItem and item.itemID and B.API.CountItem(item.itemID)
        return type(count) == "number" and count or SAMPLE_COUNT
    end
    -- One slot's count, in the window's colour for it (green, yellow, red by how many are left).
    local function PaintCount(slot, item, live)
        local count = Count(item, live)
        slot.itemID = item.itemID
        slot.count:SetText(tostring(count))
        local r, g, b = 1, 1, 1
        if live and item.color then r, g, b = item.color(count) end
        slot.count:SetTextColor(r, g, b)
    end

    -- The counts follow the bags while the picture is on screen, as the window's footer does
    -- on BAG_UPDATE. A sample count has nothing to follow.
    function p.RefreshCounts()
        if not p.footerLive then return end
        for i, item in ipairs(p.footerItems or {}) do
            if p.footer[i] then PaintCount(p.footer[i], item, true) end
        end
    end
    B.RegisterEvents(f, "BAG_UPDATE")
    f:SetScript("OnEvent", function(self)
        if self:IsVisible() then p.RefreshCounts() end
    end)

    -- Paints and lays out the picture for the current settings and group count.
    function p.Paint()
        local look = O.PreviewLook()
        p.look = look
        Colour(p.body, look.body)
        for _, t in ipairs(p.edges) do Colour(t, look.border) end
        if p.glass and p.glass.rim then
            p.glass.rim:SetVertexColor(look.border[1], look.border[2], look.border[3])
        end
        Colour(p.header, look.header)
        Colour(p.headerLine, look.headerLine)
        p.icon:SetTexture(look.icon)
        p.title:SetText(look.title)
        for _, b in ipairs(p.buttons) do
            -- Without the material's edge, a flat box so the button still reads as one.
            if not b.glass.glass then b.glass.fill:SetColorTexture(1, 1, 1, 0.08) end
            b.label:SetTextColor(look.groupText[1], look.groupText[2], look.groupText[3])
        end
        local y = -(HEADER + 4)
        for i, r in ipairs(p.rows) do
            local shown = i <= p.groups
            r.label:SetShown(shown)
            r.box:SetShown(shown)
            if shown then
                local sample = SAMPLE[i]
                local state = STATE[sample[1]]
                r.label:ClearAllPoints()
                r.label:SetPoint("TOP", f, "TOP", 0, y)
                r.label:SetTextColor(look.groupText[1], look.groupText[2], look.groupText[3])
                y = y - LABEL
                r.box:ClearAllPoints()
                r.box:SetPoint("TOPLEFT", f, "TOPLEFT", 8, y)
                r.box:SetPoint("TOPRIGHT", f, "TOPRIGHT", -8, y)
                Colour(r.bar, state.bar)
                r.count:SetText(tostring(sample[2]))
                r.time:SetText(sample[3])
                r.time:SetTextColor(state.time[1], state.time[2], state.time[3])
                y = y - ROW
            end
        end
        local items, live = FooterItems()
        local n = math.min(#items, MAX_FOOTER)
        p.footerLive, p.footerItems = live, { unpack(items, 1, n) }
        p.footerLine:SetShown(n > 0)
        for i, slot in ipairs(p.footer) do
            slot.icon:SetShown(i <= n)
            slot.count:SetShown(i <= n)
        end
        if n > 0 then
            y = y - 4
            p.footerLine:ClearAllPoints()
            p.footerLine:SetPoint("TOPLEFT", f, "TOPLEFT", 1, y)
            p.footerLine:SetPoint("TOPRIGHT", f, "TOPRIGHT", -1, y)
            Colour(p.footerLine, look.footerLine)
            -- Spread across the width, each icon with its count, as the window's footer does.
            local cell = (W - 16) / n
            for i = 1, n do
                local slot, item = p.footer[i], items[i]
                slot.icon:SetTexture(item.icon)
                PaintCount(slot, item, live)
                slot.icon:ClearAllPoints()
                slot.icon:SetPoint("TOPLEFT", f, "TOPLEFT", 8 + (i - 1) * cell + cell / 2 - 20, y - 6)
                slot.count:ClearAllPoints()
                slot.count:SetPoint("LEFT", slot.icon, "RIGHT", 5, 0)
            end
            y = y - FOOTER
        end
        f:SetHeight(-y + 6)
        return -y + 6
    end
    return p
end

------------------------------------------------------------
-- The Window page
------------------------------------------------------------
local TWO_COLUMNS = 520   -- below this content width (a Settings canvas leaves ~590), the preview goes under

function O.BuildWindowPage()
    return O.NewPage("Window", function(page, content)
        local list, preview = {}, nil
        local function Repaint() page.Relayout() end   -- the picture is painted by the layout
        local left = O.Column(content)
        O.Section(left, "Visibility & controls")
        local visibility = O.Group(left)
        for _, c in ipairs({
            { "showSolo", "Show while solo", "Show the window when you aren't in a group." },
            { "lockFrame", "Lock window position", "Stop the window from being dragged." },
            { "showClickHints", "Show click hints", "Explain the clicks in the buff rows' tooltips." },
            { "showReagents", "Show reagent counts", "Show the reagents you carry at the foot of the window." },
        }) do
            list[#list + 1] = O.Check(visibility, c[1], c[2], { tooltip = c[3], onChange = Repaint })
        end
        O.Section(left, "Layout")
        local layoutBox = O.Group(left)
        list[#list + 1] = O.Dropdown(layoutBox, "popoverSide", "Member list", {
            { "auto", "Automatic" }, { "left", "Left" }, { "right", "Right" },
        }, { tooltip = "The side of the window a group's member list opens on. Automatic picks the side with room." })
        list[#list + 1] = O.Dropdown(layoutBox, "growDirection", "Window growth", {
            { "down", "Down" }, { "up", "Up" },
        }, { tooltip = "Down keeps the header in place as rows are added; Up keeps the footer in place." })
        local pct = function(v) return string.format("%d%%", math.floor(v * 100 + 0.5)) end
        list[#list + 1] = O.Slider(layoutBox, "frameScale", "Scale",
            { min = 0.5, max = 2.5, steps = 40, default = 1, format = pct })
        -- While following Glass UI, it sets the window's body: the Opacity row shows a lock
        -- instead of the slider. The slider stays built, greyed and writing nothing, and the
        -- saved opacity is kept for when following is off (it only changes at a /reload).
        local following = B.FollowingSuite()
        local opacity = O.Slider(layoutBox, "frameAlpha", "Opacity",
            { min = 0, max = 1, steps = 100, default = 0.96, format = pct, onChange = Repaint,
              shown = function() return not following end })
        list[#list + 1] = opacity
        if following then
            opacity.SetUsable(false)
            page.opacityLock = O.Locked(layoutBox, "Opacity", "Managed by Glass UI",
                -- "/reload" on a short line of its own: wrapped mid-sentence, the tooltip split it
                -- (run #748).
                "Glass UI sets the window's background. To set the opacity here, turn off following "
                .. "in Glass UI.\nThen type /reload.")
        end

        local right = O.Column(content)
        O.Section(right, "Window preview")
        local box = O.Group(right, { padY = 8 })
        local pick = CreateFrame("Frame", nil, box.frame)
        local radios = {}
        for i, n in ipairs({ 5, 8 }) do
            local rb = CreateFrame("CheckButton", nil, pick, "UIRadioButtonTemplate")
            rb:SetSize(20, 20)
            rb.text:SetText(n .. " groups")
            -- The settings labels' font, not the template's small one (the critique on #117).
            rb.text:SetFontObject("GameFontHighlight")
            rb.groups = n
            rb:SetScript("OnClick", function()
                preview.groups = n
                for _, other in ipairs(radios) do other:SetChecked(other.groups == n) end
                page.Relayout()
            end)
            O.Tooltip(rb, n .. " groups", "The picture with " .. n .. " groups. To see the window "
                .. "itself with sample groups: Show " .. n .. " groups on the Buffy page, or /buffy test " .. n .. ".")
            radios[i] = rb
        end
        radios[1]:SetChecked(true)
        page.groupRadios = radios
        -- A radio's label sits 5 to the right of its button (UIRadioButtonTemplate,
        -- CheckButtonTemplates.xml): the whole radio spans 25 plus its text. When the two don't
        -- fit side by side, the second goes under the first (Codex on #117).
        local function span(rb) return 25 + (rb.text:GetStringWidth() or 0) end
        box:Add(pick, function(w)
            local x2 = math.max(110, 4 + span(radios[1]) + 16)
            local oneLine = x2 + span(radios[2]) <= w
            radios[1]:ClearAllPoints()
            radios[1]:SetPoint("TOPLEFT", pick, "TOPLEFT", 4, -3)
            radios[2]:ClearAllPoints()
            radios[2]:SetPoint("TOPLEFT", pick, "TOPLEFT", oneLine and x2 or 4, oneLine and -3 or -27)
            local h = oneLine and 26 or 50
            pick:SetHeight(h)
            pick.stacked = not oneLine
            return h
        end, { separator = false, groupGap = 6 })
        local holder = CreateFrame("Frame", nil, box.frame)
        preview = O.Preview(holder)
        page.preview = preview
        box:Add(holder, function(w)
            local h = preview.Paint()
            local scale = math.min(1, w / W)
            preview.frame:SetScale(scale)
            preview.frame:ClearAllPoints()
            preview.frame:SetPoint("TOP", holder, "TOP", 0, 0)
            -- The holder needs a height: with one anchor and none, the client can't place it,
            -- and the picture anchored to it was never drawn (#117's in-game run; GlassHouse's
            -- preview holder sets one too).
            holder:SetHeight(math.max(1, h * scale))
            return h * scale
        end, { separator = false, groupGap = 8 })
        O.Desc(box, "Preview only. No spells are cast.",
            { font = "GameFontHighlightSmall", justify = "CENTER", separator = false })

        page.panels = { visibility = visibility, layout = layoutBox, preview = box }
        page.columns = { left = left, right = right }
        function page.Refresh() O.RefreshControls(list) end
        return function(width)
            if width >= TWO_COLUMNS then
                local lw = math.floor((width - 24) * 0.58)
                local hl = left:Layout(lw)
                local hr = right:Layout(width - 24 - lw)
                left.frame:ClearAllPoints()
                left.frame:SetPoint("TOPLEFT", content, "TOPLEFT", 0, 0)
                right.frame:ClearAllPoints()
                right.frame:SetPoint("TOPLEFT", content, "TOPLEFT", lw + 24, 0)
                return math.max(hl, hr)
            end
            local hl = left:Layout(width)
            local hr = right:Layout(width)
            left.frame:ClearAllPoints()
            left.frame:SetPoint("TOPLEFT", content, "TOPLEFT", 0, 0)
            right.frame:ClearAllPoints()
            right.frame:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -(hl + 16))
            return hl + 16 + hr
        end
    end, { sub = "Window position and visibility are per character." })
end

------------------------------------------------------------
-- The Casting & Reagents page (#116 step 3, D5)
------------------------------------------------------------
-- Buffy's own settings, not class data (Codex F5 on step 2), so the page is Buffy's and not
-- Family/'s: when a group buff row's left click spends a reagent (groupMode, groupMinCount,
-- buffDuration: the window's inputs, Buffy.lua), and the class's vendor restock. The class's
-- reagent wording comes from its recipe (C.groupReagent). The examples are text: they read no
-- roster and no aura, and the page casts nothing and buys nothing.
-- The single buff's range: on Forever a group spell reads no range to a unit, so LibGroupBuffs
-- r48 reads its reach from the single form (#138; Wildly's tooltip, PR #96).
-- The single buff replaces the group one only when it's learned: r48's LeftForm needs
-- def.hasSingle, and ClickSpells gives both buttons the group spell, solo too, when the single
-- isn't learned. So a click that casts such a buff casts the group buff, for a reagent, whatever
-- the choice (Codex on priestly #165; the Magely session on #140). "A click that casts": with
-- Skip on, the row's left click can still cast nothing (RaidPick, RowPreClick; Codex on #140).
local NEEDS_SINGLE = "This needs the single buff learned: for a buff whose single you haven't learned, "
    .. "a click that casts it casts the group buff, the right click and solo included, for a reagent, "
    .. "whatever this says."
local MIN_TIP = "Below this many, the left click casts the single buff instead, without a reagent. "
    .. "Only members within range of the single buff (30 yards) whose buffs can be read count: those missing the "
    .. "buff, those with under 10 minutes of it left (single or group), and, for Shadow Protection, "
    .. "those who only have the shorter single.\n" .. NEEDS_SINGLE
local NEVER_TIP = "The left click casts the single buff, without a reagent.\n" .. NEEDS_SINGLE
-- Skip governs only a click that has already chosen the group form: at a minimum, a click below it
-- casts the single buff first (LibGroupBuffs r47 LeftForm, before RaidPick; Codex on #125). And
-- only the row's click: a click on a member in the list goes through LeftForm alone, on that
-- member (r48 PopLeftSpell; the Magely session, and Codex on Wildly #96). Not "always casts": a
-- dead or offline member's button has no spell (SyncPopover; Codex on #133).
local SKIP_TIP = "For a buff row's left click that casts the group buff: with Prefer the group buff, or at or above "
    .. "the set minimum. Below the minimum the click casts a single buff whatever this says.\nOn: that "
    .. "click casts the group buff only when someone is missing it or has under 10 minutes of it left; "
    .. "otherwise there's nothing to cast. Shadow Protection's 20-minute Prayer is also offered when the "
    .. "group only has the 10-minute single.\nOff: it recasts the group buff whenever you click, for a "
    .. "reagent each time.\nThis setting covers only the row's own left click: a left click on a member "
    .. "in the row's list doesn't use it: it casts on that member when they can take the buff, and "
    .. "spends a reagent when that cast is the group buff.\nWith none of the reagent in your bags, the row's "
    .. "left click casts the single buff, even when nobody needs it.\nSolo, the left click casts the single buff either way, except "
    .. "Shadow Protection, whose Prayer it can still cast when the choice above allows it.\n"
    .. "A buff whose single you haven't learned is cast as the group buff, solo too, and this still "
    .. "governs its row's left click, whatever the choice above."
local COMBAT_NOTE = "In combat, a change here reaches the buttons after the fight: the game keeps the "
    .. "spell a button held when combat started."
local DASH = " \226\128\147 "

-- The class's learned group buffs whose single isn't learned (NEEDS_SINGLE).
local function GroupOnly()
    local names = {}
    for _, d in ipairs(B.class and B.class.defs or {}) do
        if d.hasGroup and not d.hasSingle and d.grp then names[#names + 1] = d.grp end
    end
    return names
end

-- The buff the examples use: the class's first with both a single and a group form
-- (Priest Fortitude, Mage Intellect, Druid Mark).
local function ExampleDef(C)
    for _, def in ipairs(C.defs or {}) do
        if def.snglID and def.grpID then return def end
    end
end

-- What a group cast spends, from the recipe; "reagent" for one without it.
local function Reagent(C)
    local r = type(C.groupReagent) == "function" and C.groupReagent() or nil
    if type(r) ~= "table" or type(r.name) ~= "string" then r = { name = "reagent" } end
    return r
end

-- The example lines for the saved choice. `def` may be nil (no buff with both forms).
function O.CastingExamples(def, reagent, mode, count, skip)
    local lines = {}
    if not def then
        lines[1] = "Right-click: always a single buff."
        return lines
    end
    local single, group, r = def.sngl, def.grp, reagent.name
    if not def.hasGroup then
        lines[#lines + 1] = group .. " isn't learned yet: a left click casts " .. single .. "."
    elseif not def.hasSingle and mode ~= "always" then
        lines[#lines + 1] = single .. " isn't learned: in a group, a left click that casts uses " .. group
            .. ", 1 " .. r .. ", whatever the choice."
    elseif mode == "never" then
        lines[#lines + 1] = "Always" .. DASH .. single .. ", no " .. r
    elseif mode == "min" then
        count = math.max(1, math.min(40, math.floor(tonumber(count) or 3)))
        if count == 1 then
            lines[#lines + 1] = "Nobody needs it" .. DASH .. single .. ", no " .. r
            lines[#lines + 1] = "1 or more need it" .. DASH .. group .. ", 1 " .. r
        else
            lines[#lines + 1] = (count - 1) .. " need it" .. DASH .. single .. ", no " .. r
            lines[#lines + 1] = count .. " or more need it" .. DASH .. group .. ", 1 " .. r
        end
    else
        lines[#lines + 1] = "In a group" .. DASH .. group .. ", 1 " .. r
        if skip then lines[#lines + 1] = "When nobody needs it" .. DASH .. "nothing to cast" end
    end
    if def.hasGroup and def.hasSingle and mode ~= "never" then
        lines[#lines + 1] = "No " .. r .. " in your bags" .. DASH .. single .. (skip and ", even when nobody needs it" or "")
    end
    if def.hasGroup and not def.hasSingle then
        lines[#lines + 1] = "Right-click and solo: " .. group .. " too, 1 " .. r
    else
        lines[#lines + 1] = "Right-click: always a single buff."
    end
    return lines
end

-- Radio cards for one saved choice: each a radio, its label and a line under it (D5). One
-- control in O.controls[key], with Refresh, as a dropdown would be. Clicking the chosen one
-- keeps it chosen.
local function RadioCards(group, key, cards, onChange)
    local ctl = { buttons = {} }
    function ctl.Refresh()
        local v = B.Get(key)
        for _, rb in ipairs(ctl.buttons) do rb:SetChecked(rb.value == v) end
    end
    for i, card in ipairs(cards) do
        local holder = CreateFrame("Frame", nil, group.frame)
        local rb = CreateFrame("CheckButton", nil, holder, "UIRadioButtonTemplate")
        rb:SetSize(20, 20)
        rb:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, -6)
        rb.text:SetText(card.label)
        rb.text:SetFontObject("GameFontHighlight")
        rb.value, rb.label = card.value, card.label
        rb:SetScript("OnClick", function()
            B.SetConfig(key, card.value)
            ctl.Refresh()
            if onChange then onChange() end
        end)
        if card.tooltip then O.Tooltip(rb, card.label, card.tooltip) end
        local desc = holder:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        desc:SetJustifyH("LEFT")
        desc:SetPoint("TOPLEFT", holder, "TOPLEFT", 25, -28)
        rb.desc = desc
        ctl.buttons[i] = rb
        group:Add(holder, function(w)
            desc:SetText(card.desc())
            local h = 28 + O.TextHeight(desc, w - 25) + 8
            holder:SetHeight(h)
            return h
        end)
        if card.after then card.after() end
    end
    O.controls[key] = ctl
    ctl.Refresh()
    return ctl
end

function O.BuildCastingPage()
    return O.NewPage("Casting", function(page, content)
        local C = B.class
        local list = {}
        local def = ExampleDef(C)
        page.reagent = Reagent(C)
        local function Relayout() page.Relayout() end
        local function R() return page.reagent.name end
        -- The cards' exception: learned group buffs without their single (Codex on #140).
        local function Except()
            local names = GroupOnly()
            if #names == 0 then return "" end
            return " Not for " .. table.concat(names, ", ") .. ": its single isn't learned."
        end
        local whole = function(v) return tostring(math.floor(v + 0.5)) end

        local left = O.Column(content)
        O.Section(left, "Left-click in a group")
        local modes = O.Group(left)
        page.modes = RadioCards(modes, "groupMode", {
            { value = "always", label = "Prefer the group buff",
              desc = function() return "Uses one " .. R() .. " per cast." end },
            { value = "min", label = "Group buff at a set minimum", tooltip = MIN_TIP,
              desc = function() return "Casts a single buff below this number." .. Except() end,
              after = function()
                  list[#list + 1] = O.Slider(modes, "groupMinCount", "Members who must need it",
                      { min = 1, max = 40, steps = 39, default = 3, format = whole, onChange = Relayout,
                        shown = function() return B.Get("groupMode") == "min" end })
              end },
            { value = "never", label = "Single buffs only", tooltip = NEVER_TIP,
              desc = function() return "Spends no " .. R() .. "." .. Except() end },
        }, Relayout)
        list[#list + 1] = page.modes
        list[#list + 1] = O.Check(modes, "buffDuration", "Skip unnecessary group recasts",
            { tooltip = SKIP_TIP, onChange = Relayout,
              -- Hidden for single buffs only, unless a buff has no single: its left click is
              -- still the group buff, and Skip governs it (the Magely session on #140).
              shown = function() return B.Get("groupMode") ~= "never" or #GroupOnly() > 0 end })
        page.combatNote = O.Desc(modes, COMBAT_NOTE)

        local right = O.Column(content)
        O.Section(right, "Example clicks")
        local examples = O.Group(right)
        local head = CreateFrame("Frame", nil, examples.frame)
        local icon = head:CreateTexture(nil, "ARTWORK")
        icon:SetSize(24, 24)
        icon:SetPoint("TOPLEFT", head, "TOPLEFT", 0, -6)
        local api = B.API
        if def then
            icon:SetTexture(api and api.SpellIcon and api.SpellIcon(def.grpID or def.grp, def.fallbackIcon)
                or def.fallbackIcon)
        end
        local name = head:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        name:SetJustifyH("LEFT")
        name:SetPoint("TOPLEFT", icon, "TOPRIGHT", 8, -1)
        name:SetPoint("RIGHT", head, "RIGHT", 0, 0)
        local assume = head:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        assume:SetJustifyH("LEFT")
        assume:SetPoint("TOPLEFT", name, "BOTTOMLEFT", 0, -2)
        assume:SetPoint("RIGHT", head, "RIGHT", 0, 0)
        assume:SetText("Out of combat, with members in range and able to take the buff.")
        page.exampleHead = { icon = icon, name = name, assume = assume }
        examples:Add(head, function(w)
            name:SetText(def and (def.grp .. " / " .. def.sngl) or "")
            local h = 6 + math.max(24, O.TextHeight(name, w - 32) + 2 + O.TextHeight(assume, w - 32)) + 6
            head:SetHeight(h)
            return h
        end)
        page.exampleText = O.Desc(examples, function()
            return table.concat(O.CastingExamples(def, page.reagent, B.Get("groupMode"),
                B.Get("groupMinCount"), B.Get("buffDuration") == true), "\n")
        end, { font = "GameFontHighlight" })
        -- Every learned group buff whose single isn't learned: a click on its row that casts uses
        -- the group buff (NEEDS_SINGLE), whatever the choice, so the note shows under any choice.
        page.groupOnlyNote = O.Desc(examples, function()
            local names = GroupOnly()
            if #names == 0 then return "" end
            return "Without its single buff learned, a click that casts uses " .. table.concat(names, ", ")
                .. ", the right click and solo included, whatever the choice: 1 " .. R() .. " each cast."
        end, { shown = function() return #GroupOnly() > 0 end })
        page.reagentNote = O.Desc(examples, function()
            return page.reagent.note and (page.reagent.name:gsub("^%l", string.upper) .. ": "
                .. page.reagent.note .. ".") or ""
        end, { shown = function() return page.reagent.note ~= nil end })

        -- Vendor restocking, under both columns: the class's own item, label and target.
        local bottom
        local restock = C.restock
        if restock then
            bottom = O.Column(content)
            O.Section(bottom, "Vendor restocking")
            local shop = O.Group(bottom)
            local item = CreateFrame("Frame", nil, shop.frame)
            local itemIcon = item:CreateTexture(nil, "ARTWORK")
            itemIcon:SetSize(24, 24)
            itemIcon:SetPoint("LEFT", item, "LEFT", 0, 0)
            local itemText = item:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            itemText:SetJustifyH("LEFT")
            itemText:SetPoint("LEFT", itemIcon, "RIGHT", 8, 0)
            itemText:SetPoint("RIGHT", item, "RIGHT", 0, 0)
            page.restockItem = { icon = itemIcon, text = itemText }
            local names = {}
            for _, n in pairs(restock.names or {}) do names[#names + 1] = n end
            table.sort(names)
            shop:Add(item, function(w)
                itemIcon:SetTexture(page.reagent.icon)
                itemText:SetText(table.concat(names, " and "))
                local h = math.max(30, O.TextHeight(itemText, w - 32) + 8)
                item:SetHeight(h)
                return h
            end)
            list[#list + 1] = O.Check(shop, restock.enabledKey, restock.label, { onChange = Relayout })
            list[#list + 1] = O.Slider(shop, restock.targetKey, restock.targetLabel,
                { min = 1, max = 200, steps = 199, default = 80, format = whole,
                  shown = function() return B.Get(restock.enabledKey) == true end })
        end

        page.columns = { left = left, right = right, bottom = bottom }
        page.panels = { modes = modes, examples = examples }
        function page.Refresh()
            page.reagent = Reagent(C)
            O.RefreshControls(list)
        end
        return function(width)
            local top
            left.frame:ClearAllPoints()
            right.frame:ClearAllPoints()
            left.frame:SetPoint("TOPLEFT", content, "TOPLEFT", 0, 0)
            if width >= TWO_COLUMNS then
                local lw = math.floor((width - 24) * 0.55)
                local hl, hr = left:Layout(lw), right:Layout(width - 24 - lw)
                right.frame:SetPoint("TOPLEFT", content, "TOPLEFT", lw + 24, 0)
                top, page.stacked = math.max(hl, hr), false
            else
                local hl = left:Layout(width)
                local hr = right:Layout(width)
                right.frame:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -(hl + 16))
                top, page.stacked = hl + 16 + hr, true
            end
            if not bottom then return top end
            local hb = bottom:Layout(width)
            bottom.frame:ClearAllPoints()
            bottom.frame:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -(top + 16))
            return top + 16 + hb
        end
    end, { title = "Buffy" .. DASH .. "Casting & Reagents" })
end

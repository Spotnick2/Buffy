-- The settings pages (#116). This step: the Window page, with a picture of the window, and the
-- Buffs page, which for now holds every control not moved yet under "More settings", built with
-- the earlier single page's builders so nothing is lost until the Buffs and Casting & Reagents
-- pages replace it.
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
                .. "itself with sample groups: /buffy test " .. n .. ".")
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
-- The Buffs page, for now: "More settings", the earlier page's builders
------------------------------------------------------------
-- Fixed-width and positioned top-down, as the single page was. They go when the Buffs and
-- Casting & Reagents pages land (#116).
local function MakeDesc(parent, y, text, indent)
    local fs = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    fs:SetPoint("TOPLEFT", parent, "TOPLEFT", indent or 0, y.v)
    fs:SetWidth(460)
    fs:SetJustifyH("LEFT")
    fs:SetText(text)
    local height = fs:GetStringHeight()
    y.v = y.v - math.max(28, type(height) == "number" and height or 28) - 6
    return fs
end
local function Check(parent, y, label, get, set)
    local cb = CreateFrame("CheckButton", nil, parent)
    cb:SetSize(24, 24)
    cb:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, y.v)
    cb:SetNormalTexture("Interface\\Buttons\\UI-CheckBox-Up")
    cb:SetPushedTexture("Interface\\Buttons\\UI-CheckBox-Down")
    cb:SetHighlightTexture("Interface\\Buttons\\UI-CheckBox-Highlight")
    cb:SetCheckedTexture("Interface\\Buttons\\UI-CheckBox-Check")
    local fs = cb:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    fs:SetPoint("LEFT", cb, "RIGHT", 4, 0)
    fs:SetText(label)
    cb:SetScript("OnClick", function(self) set(self:GetChecked() == true) end)
    cb:SetScript("OnShow", function(self) self:SetChecked(get()) end)
    cb:SetChecked(get())
    y.v = y.v - 28
    return cb
end
local function Choices(parent, y, label, key, choices)
    MakeDesc(parent, y, label)
    local controls = {}
    for _, choice in ipairs(choices) do
        local value = choice[1]
        local cb = Check(parent, y, choice[2], function() return B.Get(key) == value end, function()
            B.SetConfig(key, value)
            for k, control in pairs(controls) do control:SetChecked(k == value) end
        end)
        controls[value] = cb
    end
end
-- A number: the shared stepper slider, placed at y.
local function Number(parent, y, key, label, opt)
    local col = O.Column(parent)
    local s = O.Slider(col, key, label, opt)
    col.frame:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, y.v)
    col:Layout(460)
    y.v = y.v - 38
    return s
end

local function BuildMoreSettings(content)
    local controls, numbers = O.controls, {}
    local y = { v = -4 }
    local col = O.Column(content)
    O.Section(col, "More settings")
    col.frame:SetPoint("TOPLEFT", content, "TOPLEFT", 0, 0)
    col:Layout(480)
    y.v = y.v - 34
    MakeDesc(content, y, "These move to the Buffs and Casting & Reagents pages in the next steps of the "
        .. "settings redesign. The window's own settings are on the Window page.")
    controls.trackPets = Check(content, y, "Track eligible pets",
        function() return B.Get("trackPets") end, function(v) B.SetConfig("trackPets", v) end)
    controls.buffDuration = Check(content, y, "Buff Duration: group buffs only when needed",
        function() return B.Get("buffDuration") == true end, function(v) B.SetConfig("buffDuration", v) end)
    MakeDesc(content, y, "As in PallyPower. Off: a group buff row's left click always casts the group spell, unless the group buffs setting below says otherwise, so you can recast it at will, for a reagent each time. On: only when someone is missing the buff or its group form has under 10 minutes left. Solo, the left click casts the single spell either way, except Shadow Protection, whose 20-minute Prayer it can still cast for a candle when the group buffs setting allows it.")
    Choices(content, y, "Group buffs (they cost a reagent)", "groupMode", {
        { "always", "Whenever the left click would cast them" },
        { "never", "Never: single buffs only" },
        { "min", "Only when enough members need them" },
    })
    MakeDesc(content, y, "In combat, a change to this or to Buff Duration reaches the buttons only after the fight: the game keeps the spell a button held when combat started.")
    local whole = function(v) return tostring(math.floor(v + 0.5)) end
    numbers[#numbers + 1] = Number(content, y, "groupMinCount", "Members who must need it",
        { min = 1, max = 40, steps = 39, default = 3, format = whole })
    MakeDesc(content, y, "With \"Only when enough members need them\": below this many, the left click casts the single buff instead, without a reagent. Only members in range of the group spell whose buffs can be read count, when they are missing the buff, have under 10 minutes of it left (single or group), or, for Shadow Protection, only have the shorter single.")
    local restock = B.class.restock
    if restock then
        controls[restock.enabledKey] = Check(content, y, restock.label,
            function() return B.Get(restock.enabledKey) == true end,
            function(v) B.SetConfig(restock.enabledKey, v) end)
        numbers[#numbers + 1] = Number(content, y, restock.targetKey, restock.targetLabel,
            { min = 1, max = 200, steps = 199, default = 80, format = whole })
    end
    for _, def in ipairs(B.class.defs) do
        local key = B.class.enabledKeys[def.id]
        if key then
            controls[key] = Check(content, y, "Track " .. def.sngl,
                function() return B.Get(key) end, function(v) B.SetConfig(key, v) end)
        end
        local modeKey = B.class.modeKeys[def.id]
        if modeKey then
            Choices(content, y, def.sngl .. " appears", modeKey, {
                { "always", "Always" }, { "detect", "When detected on a group member" }, { "instance", "In selected instances" },
            })
            if B.classToken == "PRIEST" and def.id == "shadow" then
                controls.shadowInBG = Check(content, y, "Always show Shadow Protection in battlegrounds",
                    function() return B.Get("shadowInBG") == true end,
                    function(v) B.SetConfig("shadowInBG", v) end)
            end
        end
    end
    if B.class.thornsModes then
        Choices(content, y, "Thorns targets", "thornsMode", {
            { "default", "Automatic: tanks when assigned, otherwise yourself" },
            { "tanks", "Tanks only" }, { "self", "Yourself" },
            { "everyone", "Everyone (pets if Track eligible pets is on)" }, { "disabled", "Disabled" },
        })
    end
    for _, def in ipairs(B.class.defs) do
        if B.class.modeKeys[def.id] then
            local id = def.id
            MakeDesc(content, y, def.sngl .. " - selected instances")
            for _, entry in ipairs(B.class.instances) do
                -- The saved choice lives under entry.key; the label is display only (#87).
                local key, label = entry.key, entry.label or entry.key
                local cb = Check(content, y, label, function() return B.Get(id .. "Instances")[key] end,
                    function(v) B.SetInstance(id, key, v) end)
                cb.label = label
                controls[id .. "Instances/" .. key] = cb
                local tip = entry.tooltip
                if tip then
                    cb:SetScript("OnEnter", function(self)
                        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                        GameTooltip:SetText(label)
                        GameTooltip:AddLine(tip, 1, 1, 1, true)
                        GameTooltip:Show()
                    end)
                    cb:SetScript("OnLeave", function() GameTooltip:Hide() end)
                end
            end
        end
    end
    return -y.v + 20, numbers
end

function O.BuildBuffsPage()
    return O.NewPage("Buffs", function(page, content)
        local height, numbers = BuildMoreSettings(content)
        function page.Refresh() O.RefreshControls(numbers) end
        return function() return height end
    end)
end

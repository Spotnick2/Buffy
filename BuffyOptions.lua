-- The settings (#116): a "Buffy" category in Esc > Options > AddOns, with sub-pages, each a
-- canvas built on its first show (BuffyOptionsSheets.lua builds them). This file holds the
-- registration, the way in (B.OpenConfig) and the widgets the pages share.
--
-- Values are only read from B.Get and written through B.SetConfig / B.SetInstance, whose
-- onChanged reaches B.OnConfigChanged (combat deferral, preview, refresh). The pages never cast,
-- never buy and hold no secure frame.
local B = Buffy
if not B.API then return end
local O = {}
B.Options = O
O.controls = {}   -- every control by the saved key it shows ("<id>Instances/<key>" for an instance)
O.pages = {}      -- the canvases by page name
O.categories = {} -- the Settings categories by page name ("Buffy" is the parent)

local ACCENT = { 1, 0.82, 0 }   -- Blizzard's section gold (NORMAL_FONT_COLOR)

------------------------------------------------------------
-- A column: items stacked top-down, laid out again for a width
------------------------------------------------------------
-- Each item is { region, height = number or function(width), gap, indent, fill, shown }.
-- Layout(width) places the shown ones, hides the others, gives the filling ones the width and
-- returns the height used. Nothing is created there, so a page can lay out on every show.
local Column = {}
Column.__index = Column
function O.Column(parent)
    local frame = CreateFrame("Frame", nil, parent)
    frame:SetSize(1, 1)
    return setmetatable({ frame = frame, items = {} }, Column)
end
function Column:Add(region, height, opts)
    opts = opts or {}
    self.items[#self.items + 1] = { region = region, height = height, gap = opts.gap or 6,
        indent = opts.indent or 0, fill = opts.fill ~= false, shown = opts.shown }
    return region
end
function Column:Layout(width)
    local y = 0
    for _, item in ipairs(self.items) do
        local r = item.region
        if item.shown == nil or item.shown() then
            local w = width - item.indent
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", self.frame, "TOPLEFT", item.indent, -y)
            if item.fill then r:SetWidth(w) end
            r:Show()
            local h = item.height
            if type(h) == "function" then h = h(w) end
            y = y + (tonumber(h) or 0) + item.gap
        else
            r:Hide()
        end
    end
    self.frame:SetSize(width, math.max(1, y))
    return y
end

-- The height a font string needs at a width (the client measures; a stub may not).
local function TextHeight(fs, width, floor)
    fs:SetWidth(width)
    local h = fs:GetStringHeight()
    return math.max(floor or 12, type(h) == "number" and h or 0)
end
O.TextHeight = TextHeight

------------------------------------------------------------
-- Widgets
------------------------------------------------------------
-- A control's tooltip: its label, then the explanation, wrapped. Hooked, never set: a template's
-- own handlers stay (WowStyle1DropdownTemplate's OnEnter / OnLeave drive its arrow's hover
-- state through ButtonStateBehaviorMixin; Codex on #117).
local function Tooltip(owner, title, text)
    if not text then return end
    owner:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(title)
        GameTooltip:AddLine(text, 1, 1, 1, true)
        GameTooltip:Show()
    end)
    owner:HookScript("OnLeave", function() GameTooltip:Hide() end)
end
O.Tooltip = Tooltip

-- The page header: the logo, "Buffy - <page>", and what the settings are shared by.
function O.Header(parent, page)
    local logo = parent:CreateTexture(nil, "ARTWORK")
    logo:SetTexture("Interface\\AddOns\\Buffy\\Media\\Logo")
    logo:SetSize(44, 44)
    logo:SetPoint("TOPLEFT", parent, "TOPLEFT", 14, -10)
    local title = parent:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
    title:SetPoint("TOPLEFT", logo, "TOPRIGHT", 10, -2)
    title:SetText("Buffy \226\128\147 " .. page)
    local sub = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    sub:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -4)
    sub:SetPoint("RIGHT", parent, "RIGHT", -16, 0)
    sub:SetJustifyH("LEFT")
    -- The client's own class name, with no plural made up from it (Codex F10 on #116).
    local className = UnitClass("player") or B.classToken
    sub:SetText(className .. " \194\183 Settings shared by characters of this class. "
        .. "Window position and visibility are per character.")
    parent.header = { logo = logo, title = title, sub = sub }
end

-- A section heading with a rule to the column's right edge.
function O.Section(col, text)
    local holder = CreateFrame("Frame", nil, col.frame)
    holder:SetHeight(24)
    local fs = holder:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    fs:SetPoint("LEFT", holder, "LEFT", 0, 0)
    fs:SetText(text)
    local line = holder:CreateTexture(nil, "ARTWORK")
    line:SetColorTexture(ACCENT[1], ACCENT[2], ACCENT[3], 0.6)
    line:SetHeight(1)
    line:SetPoint("LEFT", fs, "RIGHT", 10, 0)
    line:SetPoint("RIGHT", holder, "RIGHT", 0, 0)
    holder.text = fs
    return col:Add(holder, 24, { gap = 8 })
end

-- Wrapped explanatory text.
function O.Desc(col, text, opts)
    opts = opts or {}
    local fs = col.frame:CreateFontString(nil, "OVERLAY", opts.font or "GameFontHighlightSmall")
    fs:SetJustifyH("LEFT")
    fs:SetText(text)
    return col:Add(fs, function(w) return TextHeight(fs, w) end,
        { gap = opts.gap or 8, indent = opts.indent, shown = opts.shown })
end

-- A checkbox bound to a saved key (or to get/set), with an optional tooltip.
function O.Check(col, key, label, opts)
    opts = opts or {}
    local get = opts.get or function() return B.Get(key) == true end
    local set = opts.set or function(v) B.SetConfig(key, v) end
    local holder = CreateFrame("Frame", nil, col.frame)
    holder:SetHeight(26)
    local cb = CreateFrame("CheckButton", nil, holder)
    cb:SetSize(24, 24)
    cb:SetPoint("LEFT", holder, "LEFT", 0, 0)
    cb:SetNormalTexture("Interface\\Buttons\\UI-CheckBox-Up")
    cb:SetPushedTexture("Interface\\Buttons\\UI-CheckBox-Down")
    cb:SetHighlightTexture("Interface\\Buttons\\UI-CheckBox-Highlight")
    cb:SetCheckedTexture("Interface\\Buttons\\UI-CheckBox-Check")
    local fs = holder:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    fs:SetPoint("LEFT", cb, "RIGHT", 4, 0)
    fs:SetPoint("RIGHT", holder, "RIGHT", 0, 0)
    fs:SetJustifyH("LEFT")
    fs:SetText(label)
    cb.label = label
    cb:SetScript("OnClick", function(self)
        set(self:GetChecked() == true)
        if opts.onChange then opts.onChange() end
    end)
    Tooltip(cb, label, opts.tooltip)
    function cb.Refresh() cb:SetChecked(get() and true or false) end
    cb.Refresh()
    if key then O.controls[key] = cb end
    col:Add(holder, 26, { gap = opts.gap or 2, indent = opts.indent, shown = opts.shown })
    return cb
end

-- A labelled control's row for a width: the label on the left and the control (and its value
-- text, `tail` wide with its gap) on the right when they fit, else the control under the label,
-- narrowed to the width (Codex on #117: at 200 wide the slider ran past the page). Returns the
-- row's height, which the row frame takes (a frame with no height can't be laid out).
local LABEL_ROOM = 110
local function Row(holder, label, control, value, w, width, tail)
    local fits = w >= LABEL_ROOM + width + tail
    local cw = fits and width or math.max(60, math.min(width, w - tail))
    control:SetWidth(cw)
    control:ClearAllPoints()
    if value then value:ClearAllPoints() end
    label:ClearAllPoints()
    local h
    if fits then
        label:SetPoint("LEFT", holder, "LEFT", 0, 0)
        if value then
            value:SetPoint("RIGHT", holder, "RIGHT", 0, 0)
            control:SetPoint("RIGHT", value, "LEFT", -6, 0)
        else
            control:SetPoint("RIGHT", holder, "RIGHT", 0, 0)
        end
        h = 32
    else
        label:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, -2)
        control:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, -20)
        if value then value:SetPoint("LEFT", control, "RIGHT", 6, 0) end
        h = 52
    end
    holder:SetHeight(h)
    holder.stacked = not fits
    return h
end
O.Row = Row

-- A labelled dropdown (Blizzard's WowStyle1DropdownTemplate) of { value, text } choices for a key.
-- A saved value that isn't a choice reads as the first, which InitConfig would have repaired to.
function O.Dropdown(col, key, label, choices, opts)
    opts = opts or {}
    local holder = CreateFrame("Frame", nil, col.frame)
    holder:SetHeight(32)
    local fs = holder:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    fs:SetPoint("LEFT", holder, "LEFT", 0, 0)
    fs:SetText(label)
    local dd = CreateFrame("DropdownButton", nil, holder, "WowStyle1DropdownTemplate")
    local width = opts.width or 160
    local function current()
        local v = B.Get(key)
        for _, c in ipairs(choices) do if c[1] == v then return v end end
        return choices[1][1]
    end
    dd:SetupMenu(function(_, root)
        for _, c in ipairs(choices) do
            root:CreateRadio(c[2], function() return current() == c[1] end, function()
                B.SetConfig(key, c[1])
                if opts.onChange then opts.onChange() end
            end)
        end
    end)
    Tooltip(dd, label, opts.tooltip)
    function dd.Refresh() dd:GenerateMenu() end
    dd.label = label
    O.controls[key] = dd
    col:Add(holder, function(w)
        return Row(holder, fs, dd, nil, w, width, 0)
    end, { gap = 4, shown = opts.shown })
    return dd
end

-- A labelled slider with steppers (Blizzard's MinimalSliderWithSteppersTemplate) for a number.
-- opt: min, max, steps (intervals: Init's fourth argument, MinimalSlider.lua:126), default,
-- format. A refresh sets the slider's value without writing it or rounding the saved one; only
-- the player's change writes, snapped to a step. SetUsable(false) greys it, steppers included,
-- and from then on a change writes nothing.
function O.Slider(col, key, label, opt)
    local holder = CreateFrame("Frame", nil, col.frame)
    holder:SetHeight(32)
    local fs = holder:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    fs:SetPoint("LEFT", holder, "LEFT", 0, 0)
    fs:SetText(label)
    local value = holder:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    value:SetPoint("RIGHT", holder, "RIGHT", 0, 0)
    value:SetWidth(46)
    value:SetJustifyH("RIGHT")
    local s = CreateFrame("Frame", nil, holder, "MinimalSliderWithSteppersTemplate")
    s:SetHeight(20)
    local width = opt.width or 150
    local function saved()
        local v = B.Get(key)
        return type(v) == "number" and v or opt.default
    end
    local snap = opt.steps / (opt.max - opt.min)
    local quiet, enabled = false, true
    s:Init(saved(), opt.min, opt.max, opt.steps)
    value:SetText(opt.format(saved()))
    s:RegisterCallback(MinimalSliderWithSteppersMixin.Event.OnValueChanged, function(_, v)
        if quiet or not enabled then return end
        v = math.floor(v * snap + 0.5) / snap
        B.SetConfig(key, v)
        value:SetText(opt.format(v))
        if opt.onChange then opt.onChange(v) end
    end, holder)
    function s.Refresh()
        quiet = true
        s:SetValue(saved())
        quiet = false
        value:SetText(opt.format(saved()))
    end
    function s.SetUsable(on)
        enabled = on and true or false
        s:SetEnabled(enabled)
        value:SetAlpha(enabled and 1 or 0.5)
    end
    s.label = label
    O.controls[key] = s
    col:Add(holder, function(w)
        return Row(holder, fs, s, value, w, width, 52)
    end, { gap = 4, shown = opt.shown })
    return s
end

------------------------------------------------------------
-- A page: a canvas with the header and a scrolling body
------------------------------------------------------------
-- build(page, content) runs once, on the first show, and returns layout(width) -> height.
-- Every show after it refreshes each control and lays out again; so does a resize.
-- Hidden at creation, or the first visit shows a blank page (PORTING-TBC-TO-FOREVER.md,
-- "An Options page with sub-pages", measured on 70205).
function O.NewPage(name, build)
    local page = CreateFrame("Frame", "BuffyOptions" .. name:gsub("%W", ""))
    page.name = name
    page.controls = O.controls
    page:Hide()
    local layout
    local function Relayout()
        -- A child's texture can resize the page while it's being built (SetNormalTexture fired
        -- OnSizeChanged mid-build in game, 71346): nothing to lay out until build returns.
        if not layout then return end
        local w = page:GetWidth()
        if type(w) ~= "number" or w < 100 then w = 640 end
        local inner = w - 16 - 36
        page.content:SetWidth(inner)
        page.content:SetHeight(math.max(1, layout(inner)) + 16)
    end
    page:SetScript("OnShow", function(self)
        if not self.built then
            self.built = true
            O.Header(self, name)
            local scroll = CreateFrame("ScrollFrame", nil, self, "UIPanelScrollFrameTemplate")
            scroll:SetPoint("TOPLEFT", self, "TOPLEFT", 16, -72)
            scroll:SetPoint("BOTTOMRIGHT", self, "BOTTOMRIGHT", -36, 12)
            local content = CreateFrame("Frame", nil, scroll)
            content:SetSize(1, 1)
            scroll:SetScrollChild(content)
            self.scroll, self.content = scroll, content
            layout = build(self, content)
        end
        if self.Refresh then self:Refresh() end
        Relayout()
        -- Again once the page is laid out: on its first show the canvas and the text don't have
        -- their sizes yet (GlassHouse's options page, #29).
        C_Timer.After(0, Relayout)
    end)
    page:SetScript("OnSizeChanged", function(self) if self.built then Relayout() end end)
    function page.Relayout() if page.built then Relayout() end end
    O.pages[name] = page
    return page
end

-- Every control a page made, refreshed from the saved values.
function O.RefreshControls(list)
    for _, c in ipairs(list) do if c.Refresh then c.Refresh() end end
end

------------------------------------------------------------
-- Registration and the way in
------------------------------------------------------------
function B.RegisterOptions()
    if O.registered then return end
    O.registered = true
    -- "Buffy" and its "Buffs" child show the same canvas: Blizzard detaches and hides the
    -- outgoing canvas before showing the next (ClearCurrentCategoryCanvas,
    -- Blizzard_SettingsPanel.lua:918), so the frame moves between them. Never a redirect:
    -- Settings.OpenToCategory reopens the panel and wipes its pending changes (Codex F1 on #116).
    local buffs = O.BuildBuffsPage()
    local window = O.BuildWindowPage()
    B.optionsPanel = buffs
    if not (Settings and Settings.RegisterCanvasLayoutCategory) then return end
    local parent = Settings.RegisterCanvasLayoutCategory(buffs, "Buffy")
    Settings.RegisterAddOnCategory(parent)
    O.categories.Buffy = parent
    -- The main page, then its sub-pages: the order GlassChat and Gnomesweeper measured.
    if Settings.RegisterCanvasLayoutSubcategory then
        O.categories.Buffs = Settings.RegisterCanvasLayoutSubcategory(parent, buffs, "Buffs")
        O.categories.Window = Settings.RegisterCanvasLayoutSubcategory(parent, window, "Window")
    end
end

-- /buffy config, and GlassUI's Settings button for Buffy, which it calls from inside Settings
-- (GlassUI/Options.lua:188-191). With Settings open, select the page in place
-- (SettingsPanel:SelectCategory, Blizzard_SettingsPanel.lua:841, the path its own search uses):
-- OpenToCategory would reopen the panel and drop a pending change such as a graphics setting
-- waiting for Apply (Codex F1 on #116). With it closed there's nothing pending to lose.
function B.OpenConfig()
    local target = O.categories.Buffs or O.categories.Buffy
    local panel = rawget(_G, "SettingsPanel")
    if target and panel and panel:IsShown() and type(panel.SelectCategory) == "function" then
        panel:SelectCategory(target)
    elseif target and Settings and Settings.OpenToCategory then
        Settings.OpenToCategory(target:GetID())
    else
        B.Say("Options are in Game Menu > Options > AddOns > Buffy.")
    end
end

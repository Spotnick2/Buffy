-- test_options.lua - the settings pages (#116): where they're registered, the way in, the
-- Window page and its picture of the window, and the Buffs page's controls not moved yet.
-- Pages are shown the way Settings shows them (H.openSettings: parented to the panel's canvas,
-- the previous one hidden), never by calling an OnShow.
local H = dofile("tests/harness.lua")

local function colourOK(c, n)
    if type(c) ~= "table" then return false end
    for i = 1, n or 4 do if type(c[i]) ~= "number" then return false end end
    return true
end
local function frames() return #WoW.frames end
local function protectedUnder(root)
    for _, w in ipairs(WoW.frames) do
        local p = w
        while p do
            if p == root then
                if w._protected then return true end
                break
            end
            p = p._parent
        end
    end
    return false
end

for _, class in ipairs({ "PRIEST", "DRUID", "MAGE" }) do
    local B = H.load(class)
    local O = B.Options
    local S = WoW.settings

    -- Registration: "Buffy" (the overview), then the class sheet, "Casting & Reagents" and
    -- "Window" under it, each its own canvas (#116 steps 2 and 3).
    local sheetName = UnitClass("player") .. " buffs"
    H.eq(#S.categories, 4, class .. ": four categories")
    H.eq(S.categories[1].name, "Buffy", class .. ": the parent first")
    H.eq(S.categories[2].name, sheetName, class .. ": then the class sheet, named for the class")
    H.eq(S.categories[3].name, "Casting & Reagents", class .. ": then Casting & Reagents")
    H.eq(S.categories[4].name, "Window", class .. ": then Window")
    H.eq(O.categories.Casting, S.categories[3], class .. ": kept as Casting inside Buffy")
    H.eq(O.categories.Casting.parent, S.Buffy, class .. ": Casting is Buffy's child")
    H.eq(O.categories.Buffs, S.categories[2], class .. ": kept as Buffs inside Buffy")
    H.eq(O.categories.Buffs.parent, S.Buffy, class .. ": the class sheet is Buffy's child")
    H.eq(S.Window.parent, S.Buffy, class .. ": Window is Buffy's child")
    H.eq(S.Buffy.frame, O.pages.Buffy, class .. ": Buffy shows the overview")
    H.check(S.Buffy.frame ~= O.categories.Buffs.frame, class .. ": not the class sheet's canvas")
    H.eq(B.optionsPanel, O.pages.Buffs, class .. ": optionsPanel is the class sheet")
    for _, key in ipairs({ "Buffy", "Buffs", "Window" }) do
        H.eq(O.pages[key]:IsShown(), false, class .. ": " .. key .. " hidden at creation")
        H.eq(O.pages[key].built, nil, class .. ": " .. key .. " not built before a visit")
        H.eq(O.pages[key]:GetName(), nil, class .. ": " .. key .. "'s canvas has no global name")
    end

    -- Each page shows its own canvas, built on its first visit, and a revisit creates nothing.
    H.openSettings("Buffy")
    H.check(O.pages.Buffy:IsVisible() and O.pages.Buffy.built, class .. ": Buffy shows the overview, built")
    H.eq(O.pages.Buffs.built, nil, class .. ": the class sheet waits for its own visit")
    H.openSettings("Buffs")
    H.check(O.pages.Buffs:IsVisible() and O.pages.Buffs.built, class .. ": the class sheet shown and built")
    H.eq(O.pages.Buffy:IsVisible(), false, class .. ": the overview hidden")
    H.openSettings("Window")
    H.check(O.pages.Window:IsVisible() and O.pages.Window.built, class .. ": Window shown and built")
    H.eq(O.pages.Buffs:IsVisible(), false, class .. ": the class sheet hidden when Window shows")
    local made = frames()
    H.closeSettings()
    H.openSettings("Buffy")
    H.openSettings("Buffs")
    H.openSettings("Window")
    H.eq(frames(), made, class .. ": showing the pages again creates nothing")
    H.eq(S.wipes, 0, class .. ": moving between the pages never reopens the panel")

    -- The way in: in place when Settings is open, OpenToCategory only when it's closed.
    local selected = #S.selected
    B.OpenConfig()
    H.eq(S.wipes, 0, class .. ": /buffy config with Settings open keeps its pending changes")
    H.eq(S.selected[#S.selected], O.categories.Buffs, class .. ": it selects the class sheet in place")
    H.eq(#S.selected, selected + 1, class .. ": once")
    H.check(O.pages.Buffs:IsVisible(), class .. ": Buffs shown")
    H.closeSettings()
    B.OpenConfig()
    H.eq(S.wipes, 1, class .. ": with Settings closed it opens the panel")
    H.eq(WoW.settingsOpenedTo, O.categories.Buffs:GetID(), class .. ": on the class sheet")
    H.check(O.pages.Buffs:IsVisible(), class .. ": Buffs shown after opening")
    H.closeSettings()

    -- The Window page's controls write their keys.
    H.openSettings("Window")
    local c = O.controls
    for _, key in ipairs({ "showSolo", "lockFrame", "showClickHints", "showReagents" }) do
        local cb = c[key]
        H.check(cb ~= nil, class .. ": " .. key .. " on the Window page")
        local before = B.Get(key) == true
        H.eq(cb:GetChecked(), before, class .. ": " .. key .. " shows its value")
        cb:SetChecked(not before)
        cb:GetScript("OnClick")(cb)
        H.eq(B.Get(key) == true, not before, class .. ": " .. key .. " writes")
        cb:SetChecked(before)
        cb:GetScript("OnClick")(cb)
    end
    local list, selectedText = WoW.choices(c.popoverSide)
    H.eq(table.concat(list, ","), "Automatic,Left,Right", class .. ": member list choices")
    H.eq(selectedText, "Automatic", class .. ": member list shows the saved side")
    H.check(WoW.pick(c.popoverSide, "Left"), class .. ": pick Left")
    H.eq(B.Get("popoverSide"), "left", class .. ": the member list side is written")
    H.eq(c.popoverSide:GetText(), "Left", class .. ": and shown")
    H.check(WoW.pick(c.growDirection, "Up"), class .. ": pick Up")
    H.eq(B.Get("growDirection"), "up", class .. ": the growth is written")
    -- A slider's refresh neither writes nor rounds the saved value; the player's move snaps.
    B.SetConfig("frameScale", 1.234)
    H.closeSettings()
    H.openSettings("Window")
    H.near(B.Get("frameScale"), 1.234, class .. ": a refresh leaves the saved scale alone")
    H.near(c.frameScale.Slider:GetValue(), 1.234, class .. ": and shows it")
    H.eq(H.steps(c.frameScale), 40, class .. ": scale moves in 5% steps")
    H.eq(H.steps(c.frameAlpha), 100, class .. ": opacity in 1% steps")
    H.slide(c.frameScale, 1.31)
    H.near(B.Get("frameScale"), 1.3, class .. ": the player's move snaps to 5%")
    H.slide(c.frameAlpha, 0.503)
    H.near(B.Get("frameAlpha"), 0.5, class .. ": opacity snaps to 1%")
    H.eq(c.frameAlpha.sliderEnabled, nil, class .. ": opacity usable when not following GlassUI")

    -- The picture of the window: complete colours, the local opacity, 5 or 8 groups, the footer.
    local page = O.pages.Window
    local p = page.preview
    local look = p.look
    for _, k in ipairs({ "body", "border", "header", "headerLine", "footerLine" }) do
        H.check(colourOK(look[k], 4), class .. ": the picture's " .. k .. " colour is complete")
    end
    H.check(colourOK(look.groupText, 3), class .. ": its group text colour is complete")
    H.check(colourOK(p.body._colorTexture, 4), class .. ": the body is painted")
    H.check(colourOK(p.header._colorTexture, 4), class .. ": the header is painted")
    H.near(p.body._colorTexture[4], 0.5, class .. ": the body shows the local opacity")
    H.eq(type(look.title), "string", class .. ": a title")
    H.check(look.icon ~= nil, class .. ": an icon")
    local function shownRows()
        local n = 0
        for _, r in ipairs(p.rows) do if r.box:IsShown() then n = n + 1 end end
        return n
    end
    H.eq(shownRows(), 5, class .. ": five groups by default")
    page.groupRadios[2]:GetScript("OnClick")(page.groupRadios[2])
    H.eq(shownRows(), 8, class .. ": eight after picking 8 groups")
    H.eq(page.groupRadios[1]:GetChecked(), false, class .. ": the radio pair follows")
    H.check(p.footerIcon:IsShown(), class .. ": the reagent footer with counts shown")
    -- Every reagent the window's footer lists, each with a count, as the window shows them: the
    -- character's own when its window has a footer, else the class's sample.
    local items = B.class.footerItems()
    if #items == 0 then items = B.class.previewFooterItems() end
    local footerShown = 0
    for _, slot in ipairs(p.footer) do
        if slot.icon:IsShown() then
            footerShown = footerShown + 1
            H.check(tonumber(slot.count:GetText()) ~= nil, class .. ": footer slot " .. footerShown .. " has a count")
        end
    end
    H.eq(footerShown, math.min(#items, 3), class .. ": the footer shows each reagent the window lists")
    -- The rows and header buttons in the window's own glass: a masked, rounded row with its
    -- gloss and edge; buttons with the edge alone (no mask: too small to slice).
    H.check(B.Material() ~= nil, class .. ": the window has its material")
    local r1 = p.rows[1]
    H.eq(r1.glass.glass, true, class .. ": a row is drawn in the window's glass")
    H.check(r1.bar._masks ~= nil and #r1.bar._masks > 0, class .. ": its fill masked to the rounded shape")
    H.check(r1.glass.edge ~= nil and r1.glass.gloss ~= nil, class .. ": with its edge and gloss")
    H.eq(#p.buttons, 2, class .. ": the close and minimize buttons")
    H.check(p.buttons[1].glass.edge ~= nil and p.buttons[1].glass.gloss == nil,
        class .. ": a header button has the edge and no masked fill")
    local cb = c.showReagents
    cb:SetChecked(false)
    cb:GetScript("OnClick")(cb)
    H.eq(p.footerIcon:IsShown(), false, class .. ": no footer when reagent counts are hidden")
    cb:SetChecked(true)
    cb:GetScript("OnClick")(cb)
    H.check(p.footerIcon:IsShown(), class .. ": the footer back")
    H.eq(protectedUnder(page), false, class .. ": the Window page holds no secure frame")
    -- Every frame on the page with a single anchor has a height: one with no height can't be
    -- placed, and the picture anchored to such a holder was never drawn in game (#117's run).
    -- The template frames are sized by their XML, the stub's aren't: left out.
    local function unplaceable()
        local bad = {}
        for _, w in ipairs(WoW.frames) do
            local q, under = w, false
            while q do if q == page then under = true break end; q = q._parent end
            if under and w ~= page and not w._template and w._points and #w._points == 1
                and not (w._parent and w._parent._template) and w:IsShown()
                and not ((w._height or 0) > 0) then
                bad[#bad + 1] = (w._type or "?") .. "@" .. tostring(w._points[1][1])
            end
        end
        return table.concat(bad, ", ")
    end
    H.eq(unplaceable(), "", class .. ": no frame on the Window page lacks a height")
    H.check(p.frame:GetParent():GetHeight() > 1, class .. ": the picture's holder has the picture's height")

    -- The polish (the mockups on #117): a darker backing, each section's rows in a bordered
    -- panel split by lines, taller rows, the page's own subtitle, no scroll bar when all fits.
    H.check(page.backing._colorTexture[4] >= 0.4, class .. ": a darker backing behind the page")
    H.check(page.header.sub:GetText():find("Window position and visibility are per character.", 1, true) ~= nil,
        class .. ": the Window page says what is per character")
    H.eq(page.header.sub:GetText():find("shared by characters", 1, true), nil, class .. ": and only that")
    local function separators(panel)
        local n = 0
        for _, item in ipairs(panel.items) do
            if item.separator and item.separator:IsShown() then n = n + 1 end
        end
        return n
    end
    H.eq(separators(page.panels.visibility), 3, class .. ": four check rows, three lines between them")
    H.eq(separators(page.panels.layout), 3, class .. ": the layout rows split the same way")
    H.eq(separators(page.panels.preview), 0, class .. ": the preview's panel has none")
    H.near(c.showSolo:GetParent():GetHeight(), 34, class .. ": a check row in a panel is 34 high")
    H.eq(c.frameScale:GetParent().stacked, false, class .. ": Scale fits on one line in its panel")
    H.eq(page.opacityLock, nil, class .. ": no lock when not following Glass UI")
    H.check(c.frameAlpha:GetParent():IsShown(), class .. ": the Opacity slider shows")
    local bar = page.scroll.ScrollBar
    page.scroll:SetHeight(5000)
    page.Relayout()
    H.eq(bar:IsShown(), false, class .. ": no scroll bar when the page fits")
    page.scroll:SetHeight(60)
    page.Relayout()
    H.eq(bar:IsShown(), true, class .. ": the scroll bar when it doesn't")
    -- No spacing after the last panel (the critique on #117: 8 groups fitted, yet a bar): each
    -- column ends at its last panel's border, and the page adds 8 under the taller one.
    page.groupRadios[2]:GetScript("OnClick")(page.groupRadios[2])
    page.scroll:SetHeight(5000)
    page.Relayout()
    local colBottom = math.max(page.columns.left.frame:GetHeight(), page.columns.right.frame:GetHeight())
    local lastPanel = page.panels.preview.box
    H.near(page.columns.right.frame:GetHeight(), -select(5, lastPanel:GetPoint(1)) + lastPanel:GetHeight(),
        class .. ": the preview's column ends at its panel's border")
    H.near(page.content:GetHeight(), colBottom + 8, class .. ": the page ends 8 under the taller column")
    page.scroll:SetHeight(page.content:GetHeight())
    page.Relayout()
    H.eq(bar:IsShown(), false, class .. ": 8 groups that just fit get no scroll bar")
    page.groupRadios[1]:GetScript("OnClick")(page.groupRadios[1])
    page.scroll:SetHeight(5000)
    page.Relayout()
    -- The picture's frame is the window's: LibGlass's rounded surface, its rim in the border
    -- colour, the body and header masked to its shape, no flat lines.
    H.check(p.glass ~= nil and p.glass.rim ~= nil, class .. ": the picture has the window's glass frame")
    H.check(p.glass.rim._vertex ~= nil and math.abs(p.glass.rim._vertex[1] - look.border[1]) < 0.001
        and math.abs(p.glass.rim._vertex[3] - look.border[3]) < 0.001, class .. ": its rim in the border colour")
    H.check(p.body._masks ~= nil and #p.body._masks > 0, class .. ": the body rounded")
    H.check(p.header._masks ~= nil and #p.header._masks > 0, class .. ": the header rounded")
    local flat = 0
    for _, t in ipairs(p.edges) do if t:IsShown() then flat = flat + 1 end end
    H.eq(flat, 0, class .. ": no flat border lines")
    -- The 5 / 8 labels in the settings labels' font.
    for _, rb in ipairs(page.groupRadios) do
        H.eq(rb.text._fontObject, "GameFontHighlight", class .. ": " .. rb.text:GetText() .. " in the labels' font")
    end
    -- The dropdowns keep the template's hover handlers, with the tooltip after them.
    local dd = c.popoverSide
    dd:GetScript("OnEnter")(dd)
    H.eq(dd.over, true, class .. ": the dropdown's own hover state still runs")
    H.check(GameTooltip:IsShown(), class .. ": and the tooltip shows")
    dd:GetScript("OnLeave")(dd)
    H.eq(dd.over, nil, class .. ": and clears")
    -- Narrow: the picture goes under the controls, scaled to fit, and each control row puts its
    -- control under the label, narrowed to the column (Codex on #117).
    local wide = page.content:GetHeight()
    page:SetWidth(200)
    page.Relayout()
    local inner = page.content:GetWidth()
    H.check(page.content:GetHeight() > wide, class .. ": a narrow page stacks its columns")
    H.check(p.frame:GetScale() < 1, class .. ": and scales the picture to fit")
    for _, key in ipairs({ "frameScale", "frameAlpha" }) do
        local s = c[key]
        H.check(s:GetParent().stacked, class .. ": " .. key .. " goes under its label")
        H.check(s:GetWidth() + 52 <= inner, class .. ": " .. key .. " and its value fit the column")
        H.eq(s._points[1][1], "TOPLEFT", class .. ": " .. key .. " starts at the column's left")
    end
    for _, key in ipairs({ "popoverSide", "growDirection" }) do
        H.check(c[key]:GetParent().stacked and c[key]:GetWidth() <= inner, class .. ": " .. key .. " fits the column")
    end
    -- The 5 / 8 selector: each radio and its label (5 to the right of a 20-wide button, as
    -- UIRadioButtonTemplate anchors it) inside the column; at 200 the second goes under the first.
    local function radiosFit()
        local out = {}
        for _, rb in ipairs(page.groupRadios) do
            local x = rb._points[1][4]
            if x < 0 or x + 25 + rb.text:GetStringWidth() > inner then out[#out + 1] = rb.text:GetText() end
        end
        return table.concat(out, ", ")
    end
    local pick = page.groupRadios[1]:GetParent()
    H.eq(pick.stacked, true, class .. ": narrow, the 8 groups radio goes under the 5")
    H.eq(radiosFit(), "", class .. ": narrow, both radios and their labels fit the column")
    H.near(pick:GetHeight(), 50, class .. ": and the selector is two lines high")
    H.eq(unplaceable(), "", class .. ": narrow, no frame lacks a height")
    page:SetWidth(nil)
    page.Relayout()
    H.eq(c.frameScale:GetParent().stacked, false, class .. ": wide again, the row is one line")
    H.eq(pick.stacked, false, class .. ": wide again, the radios share a line")
    H.check(page.groupRadios[2]._points[1][4] >= 110, class .. ": with the 8 at its usual place")
    H.closeSettings()

    -- The casting and restock controls are on the Casting & Reagents page (#116 step 3). The
    -- member count and the restock target show only in their mode (Codex F4 on step 3).
    H.openSettings("Casting")
    for _, key in ipairs({ "buffDuration", "groupMode", "groupMinCount",
        B.class.restock.enabledKey, B.class.restock.targetKey }) do
        H.check(c[key] ~= nil, class .. ": " .. key .. " on the Casting page")
    end
    B.SetConfig("groupMode", "min")
    B.SetConfig(B.class.restock.enabledKey, true)
    B.Options.pages.Casting.Relayout()
    H.near(c.groupMinCount.Slider:GetValue(), 3, class .. ": the member count shows 3")
    H.eq(H.steps(c.groupMinCount), 39, class .. ": the member count moves by one")
    H.slide(c.groupMinCount, 5.2)
    H.eq(B.Get("groupMinCount"), 5, class .. ": the member count writes whole numbers")
    H.slide(c[B.class.restock.targetKey], 120)
    H.eq(B.Get(B.class.restock.targetKey), 120, class .. ": the restock target writes")
    H.eq(#WoW.purchases, 0, class .. ": no settings change buys anything")
    H.closeSettings()
end

-- Building the Window page reads no unit but the player's class, and creates no secure frame.
do
    local B = H.load("PRIEST")
    local seen = {}
    local wrapped = {}
    for name, fn in pairs(_G) do
        if type(name) == "string" and name:match("^Unit") and type(fn) == "function" then
            wrapped[name] = fn
            _G[name] = function(unit, ...)
                seen[#seen + 1] = name .. "(" .. tostring(unit) .. ")"
                return fn(unit, ...)
            end
        end
    end
    H.openSettings("Window")
    for name, fn in pairs(wrapped) do _G[name] = fn end
    local others = {}
    for _, call in ipairs(seen) do if call ~= "UnitClass(player)" then others[#others + 1] = call end end
    H.eq(table.concat(others, ", "), "", "the Window page reads no unit")
    H.check(B.Options.pages.Window.built, "built")
end

-- Following GlassUI: the picture takes the suite's accent and body, whatever the local opacity.
do
    local suite = {
        API = 1,
        Theme = function() return { preset = "pearl" } end,
        Look = function() return { tint = "smoked", accent = "ice" } end,
        Body = function() return { tint = { 0.05, 0.06, 0.08, 0.62 }, wash = 0.14/0.18, backing = { 0.04, 0.05, 0.07, 0.92 } } end,
        Accent = function() return { 0.65, 0.835, 0.905 } end,
        Report = function() end,
    }
    local B = H.load("PRIEST", suite)
    H.check(B.FollowingSuite(), "following GlassUI")
    B.SetConfig("frameAlpha", 0.2)
    H.openSettings("Window")
    local page = B.Options.pages.Window
    local look = page.preview.look
    H.near(look.body[4], 0.62, "the picture's body is the suite's opacity, not the local 0.2")
    H.near(page.preview.body._colorTexture[4], 0.62, "and is painted so")
    H.near(look.border[1], 0.65, "the border is the suite's accent")
    H.near(look.border[3], 0.905, "accent blue")
    H.near(look.header[1], 0.05, "the header is the suite's body tint")
    H.check(look.title:find("Buffy", 1, true) ~= nil, "the accent title")
    local alpha = B.Options.controls.frameAlpha
    H.eq(alpha.sliderEnabled, false, "opacity greyed while following")
    H.slide(alpha, 0.9)
    H.near(B.Get("frameAlpha"), 0.2, "and writes nothing")
    H.near(look.body[4], 0.62, "the picture keeps the suite's opacity")
    -- The Opacity row: the lock and its note in place of the slider, the reason in its tooltip.
    H.check(page.opacityLock ~= nil and page.opacityLock:IsShown(), "the lock row shows while following")
    H.eq(alpha:GetParent():IsShown(), false, "the slider is out of the way")
    H.eq(page.opacityLock.note:GetText(), "Managed by Glass UI", "the note")
    H.eq(page.opacityLock.lock:GetTexture(), "Interface\\LFGFrame\\UI-LFG-ICON-LOCK", "the client's lock")
    page.opacityLock:GetScript("OnEnter")(page.opacityLock)
    H.check(GameTooltip:IsShown(), "its tooltip says how to set it here")
    local tipLines = {}
    for _, l in ipairs(GameTooltip._lines or {}) do tipLines[#tipLines + 1] = tostring(l) end
    local lastLine = (table.concat(tipLines, "\n"):match("[^\n]*$"))
    H.eq(lastLine, "Then type /reload.", "/reload on a short line of its own, so a wrap can't split it")
    page.opacityLock:GetScript("OnLeave")(page.opacityLock)
    H.eq(page.opacityLock.stacked, false, "wide, the lock row is one line")
    -- Narrow, the note goes under the label beside the lock, bounded by the panel and wrapped,
    -- the row as tall as its lines (Codex on #117: it spilled past the panel at 200).
    -- LibGroupBuffs' shared stub answers 12 for any string's height and keeps no word-wrap
    -- flag, so this block measures as the client does: lines of the string's width wrapped at
    -- the width set, 14 each, one line when wrapping is off or no width is set.
    local M = WoW.Methods
    local height, wrap = M.GetStringHeight, M.SetWordWrap
    M.SetWordWrap = function(fs, on) fs._wrapOn = on == true end
    M.GetStringHeight = function(fs)
        local w = fs._width or 0
        if not fs._wrapOn or w <= 0 then return 14 end
        return math.max(1, math.ceil(fs:GetStringWidth() / w)) * 14
    end
    page:SetWidth(200)
    page.Relayout()
    local lock = page.opacityLock
    local room = lock:GetWidth() - 22
    H.eq(lock.stacked, true, "narrow, the lock row stacks")
    H.check(lock.note:GetWidth() > 0 and lock.note:GetWidth() <= room, "the note is bounded by what the lock leaves")
    H.check(lock.note:GetStringWidth() > room, "the note is wider than that room (the case to cover)")
    H.check(lock.note:GetStringHeight() > 16, "so it wraps")
    H.check(lock:GetHeight() >= 26 + lock.note:GetStringHeight(), "the row holds every line")
    H.eq(lock.note._points[1][1], "TOPLEFT", "the note hangs from the lock's top")
    page:SetWidth(nil)
    page.Relayout()
    H.eq(lock.stacked, false, "wide again, one line")
    H.eq(lock.note:GetWidth(), 0, "and the note unbounded")
    H.near(lock:GetHeight(), 38, "at the one-line height")
    M.GetStringHeight, M.SetWordWrap = height, wrap
end

-- The footer counts the reagents the window tracks for this character, from the bags, and
-- follows them while the page is open (Codex on #117): a Druid with Gift rank 2 counts Wild
-- Thornroot, never the sample's Wild Berries.
do
    local B = H.load("DRUID")
    WoW.Know(21849, "Gift of the Wild", "Rank 2")
    WoW.dispatch("SPELLS_CHANGED")
    WoW.itemCounts[17021] = 0
    WoW.itemCounts[17026] = 60
    H.openSettings("Window")
    local p = B.Options.pages.Window.preview
    local slot = p.footer[1]
    H.eq(p.footerLive, true, "the footer is the character's own")
    H.eq(slot.itemID, 17026, "Gift rank 2: Wild Thornroot")
    H.eq(p.footer[2].icon:IsShown(), false, "and nothing else")
    H.eq(slot.count:GetText(), "60", "its count from the bags")
    local r, g = slot.count:GetTextColor()
    H.check(g > 0.9 and r < 0.5, "in the window's colour for plenty")
    WoW.itemCounts[17026] = 10
    WoW.dispatch("BAG_UPDATE", 0)
    H.eq(slot.count:GetText(), "10", "the count follows the bags while the page is open")
    r, g = slot.count:GetTextColor()
    H.check(r > 0.9 and g < 0.5, "red when low, as the window shows it")
    H.closeSettings()
    WoW.itemCounts[17026] = 99
    WoW.dispatch("BAG_UPDATE", 0)
    H.eq(slot.count:GetText(), "10", "a hidden page doesn't repaint")
end

-- Without the group spell the window has no footer: the picture shows the class's sample
-- reagent with a sample count, never a bag count of an item the window doesn't track.
do
    local B = H.load("DRUID")
    WoW.itemCounts[17021] = 7
    H.openSettings("Window")
    local p = B.Options.pages.Window.preview
    H.eq(p.footerLive, false, "no group spell: the sample footer")
    H.eq(p.footer[1].itemID, 17021, "the sample reagent")
    H.eq(p.footer[1].count:GetText(), "40", "with the sample count, not the bags'")
    WoW.dispatch("BAG_UPDATE", 0)
    H.eq(p.footer[1].count:GetText(), "40", "which a bag change leaves alone")
end

-- A column ends at its last shown item: the gap after it isn't part of its height.
do
    local B = H.load("PRIEST")
    local col = B.Options.Column(UIParent)
    local a, b, c = CreateFrame("Frame"), CreateFrame("Frame"), CreateFrame("Frame")
    col:Add(a, 10, { gap = 6 })
    col:Add(b, 20, { gap = 16 })
    local hidden = false
    col:Add(c, 30, { gap = 9, shown = function() return hidden end })
    H.eq(col:Layout(100), 36, "two items, one gap between them, none after")
    H.eq(col.frame:GetHeight(), 36, "and the column's frame as tall")
    hidden = true
    H.eq(col:Layout(100), 36 + 16 + 30, "a third shown: the second's gap, then the third")
end
-- A resize while a page is still being built (in game, a checkbox's SetNormalTexture fired the
-- page's OnSizeChanged mid-build: "attempt to call a nil value", #117's run) lays nothing out
-- until the build returns, then the page lays out as usual.
do
    local B = H.load("DRUID")
    local resized
    local page = B.Options.NewPage("Resize test", function(pg, content)
        resized = pcall(pg:GetScript("OnSizeChanged"), pg)
        local col = B.Options.Column(content)
        B.Options.Check(col, "showSolo", "Show while solo")
        return function(w) return col:Layout(w) end
    end)
    page:SetParent(UIParent)
    page:Show()
    H.eq(resized, true, "a resize during the build doesn't error")
    H.check(page.content:GetHeight() > 16, "the page lays out once built")
    WoW.flushTimers()
    H.check(page.content:GetHeight() > 16, "and again on the next frame")
end

H.done("options")
